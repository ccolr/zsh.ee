#!/usr/bin/env bash

# 追加时排除已有的公钥、本机地址和对端地址。
load_wg_peers() {
  mapfile -t used_keys < <(sed -nE 's/^[[:space:]]*PublicKey[[:space:]]*=[[:space:]]*([^[:space:]#]+).*/\1/p' "$config")
  mapfile -t used_ips < <(sed -nE 's/^[[:space:]]*(Address|AllowedIPs)[[:space:]]*=([^#]*).*/\2/p' "$config" |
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
  if [[ -f "$config" ]]; then chmod 600 "$config"; fi
  if [[ "$mode" == 3 ]]; then
    [[ -z "$(tail -c 1 "$config")" ]] || peers=$'\n'"$peers"
    printf '%s' "$peers" >> "$config"
  else
    cat > "$config" <<CONFIG
[Interface]
Address = $server_ip/24
ListenPort = 62820
PrivateKey = $(</etc/wireguard/server.key)
${peers%$'\n'}
CONFIG
  fi
)
