#!/usr/bin/env bash

wg_config=/etc/wireguard/wg0.conf

# UFW 和 Fail2ban 共用同一份地址列表，只放行单个 IPv4，不放行整段路由。
load_wg_addresses() {
  local addresses sources
  [[ -s "$wg_config" ]] || die "缺少 $wg_config，请先配置 WireGuard"
  addresses="$(python3 - "$wg_config" <<'PY'
from ipaddress import ip_interface
import sys

section = ""
local_ips = []
peers = []
with open(sys.argv[1]) as config:
    for line in config:
        line = line.split("#", 1)[0].strip()
        if line.startswith("["):
            section = line
            continue
        key, _, value = line.partition("=")
        if (section, key.strip()) not in (("[Interface]", "Address"), ("[Peer]", "AllowedIPs")):
            continue
        for item in value.split(","):
            try:
                address = ip_interface(item.strip())
            except ValueError:
                sys.exit(f"{key.strip()} 中的地址格式错误")
            if address.version != 4:
                continue
            if section == "[Interface]":
                local_ips.append(address.ip)
            elif address.network.prefixlen == 32:
                peers.append(address.ip)

if not local_ips:
    sys.exit("未找到本机 WG IPv4")
print(local_ips[0], *(ip for ip in dict.fromkeys(peers) if ip not in local_ips))
PY
  )" || die "请检查 $wg_config 中的 Address 和 AllowedIPs"
  read -r server_ip sources <<< "$addresses"
  read -ra ssh_sources <<< "$sources"
  (( ${#ssh_sources[@]} )) || die "$wg_config 中没有可用的 Peer IPv4 单机地址"
}

# 追加时排除已有的公钥、本机地址和对端地址。
load_wg_peers() {
  mapfile -t used_keys < <(sed -nE 's/^[[:space:]]*PublicKey[[:space:]]*=[[:space:]]*([^[:space:]#]+).*/\1/p' "$wg_config")
  mapfile -t used_ips < <(sed -nE 's/^[[:space:]]*(Address|AllowedIPs)[[:space:]]*=([^#]*).*/\2/p' "$wg_config" |
    tr ',' '\n' | sed -nE 's/^[[:space:]]*([0-9.]+).*/\1/p')
}

prepare_wg_keys() (
  umask 077
  cd /etc/wireguard
  if [[ ! -s server.key && -s wg0.conf ]]; then
    sed -nE 's/^[[:space:]]*PrivateKey[[:space:]]*=[[:space:]]*([^[:space:]]+).*/\1/p' wg0.conf > server.key
  fi
  [[ -s server.key ]] || wg genkey > server.key
  chmod 600 server.key
  wg pubkey < server.key > server.pub
  log "本机 WireGuard 公钥  $(<server.pub)"
)

read_peer() {
  local name="$1" addr="$2" key host=''
  while true; do
    ask "$name 的 WireGuard 公钥" key || die '输入中断'
    if [[ ! "$key" =~ ^[a-zA-Z0-9+/]{43}=$ ]]; then
      warn 'WireGuard 公钥格式不正确，请重新输入。'
    elif [[ " ${used_keys[*]} " == *" $key "* ]]; then
      warn '此公钥已添加，请重新输入。'
    else
      break
    fi
  done
  if [[ -z "$addr" ]]; then
    read_ip addr '对端 WG IPv4' 4 "${used_ips[@]}"
    ask '对端域名或 IP（不含端口，客户端直接回车）' host || die '输入中断'
    if [[ -n "$host" ]]; then
      if valid_ip "$host" 6; then
        host="[$host]"
      elif [[ ! "$host" =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]*$ ]]; then
        die '无效的对端地址'
      fi
    fi
  fi
  used_keys+=("$key")
  used_ips+=("$addr")
  peers+="
[Peer]
PublicKey = $key
AllowedIPs = $addr/32
"
  if [[ -n "$host" ]]; then
    peers+="Endpoint = $host:62820
PersistentKeepalive = 20
"
  fi
}

# 所有交互结束后才写入 wg0.conf。
write_wg_config() (
  umask 077
  if [[ -f "$wg_config" ]]; then chmod 600 "$wg_config"; fi
  if [[ "$mode" == 3 ]]; then
    [[ -z "$(tail -c 1 "$wg_config")" ]] || peers=$'\n'"$peers"
    printf '%s' "$peers" >> "$wg_config"
  else
    cat > "$wg_config" <<CONFIG
[Interface]
Address = $server_ip/24
ListenPort = 62820
PrivateKey = $(</etc/wireguard/server.key)
${peers%$'\n'}
CONFIG
  fi
)
