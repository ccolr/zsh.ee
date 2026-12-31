#!/usr/bin/env bash

read_ip() {
  local value
  while true; do
    read -r -p "$2（不含掩码）> " value || die '输入中断'
    if valid_ip "$value" "${3:-}"; then
      printf -v "$1" '%s' "$value"
      return
    fi
    printf 'IP 地址格式不正确，请重新输入。\n' >&2
  done
}

read_wg_addresses() {
  local server_name
  if [[ "$VPS_ROLE" == line ]]; then
    peer_name=Mac
    server_name=线路机
  else
    peer_name=线路机
    server_name=落地机
  fi
  [[ -n "$peer_ip" ]] && valid_ip "$peer_ip" 4 || read_ip peer_ip "请输入 $peer_name 的 WG IPv4" 4
  [[ -n "$server_ip" ]] && valid_ip "$server_ip" 4 || read_ip server_ip "请输入 $server_name 的 WG IPv4" 4
  [[ "$peer_ip" != "$server_ip" ]] || die '本机与对端不能使用相同的 WG IP'
}

read_public_key() {
  local key
  while true; do
    read -r -p "请输入$1的 WireGuard 公钥 > " key || die '输入中断'
    if [[ "$key" =~ ^[a-zA-Z0-9+/]{43}=$ ]]; then
      printf '%s\n' "$key"
      return
    fi
    printf 'WireGuard 公钥格式不正确。\n' >&2
  done
}

create_wg_config() (
  umask 077
  install -d -m 0700 /etc/wireguard
  cd /etc/wireguard
  if [[ ! -s server.key ]]; then
    wg genkey > server.key
  fi
  chmod 0600 server.key
  wg pubkey < server.key > server.pub
  log "本机 WireGuard 公钥 $(<server.pub)"
  peer_key="$(read_public_key "$peer_name")"
  config="$(mktemp)"
  trap 'rm -f -- "$config"' EXIT
  cat > "$config" <<EOF
[Interface]
Address = $server_ip/24
ListenPort = 62820
PrivateKey = $(<server.key)

[Peer]
PublicKey = $peer_key
AllowedIPs = $peer_ip/32
EOF

  while confirm '是否添加本机主动连接的另一个服务端 Peer？'; do
    key="$(read_public_key '对端服务端')"
    read_ip addr '请输入对端服务端的 WG IPv4' 4
    read -r -p '请输入对端域名或 IP（不含端口）> ' host
    if valid_ip "$host" 6; then
      host="[$host]"
    elif [[ ! "$host" =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]*$ ]]; then
      die '无效的对端地址'
    fi
    cat >> "$config" <<EOF

[Peer]
PublicKey = $key
AllowedIPs = $addr/32
Endpoint = $host:62820
PersistentKeepalive = 20
EOF
  done
  install -m 0600 "$config" wg0.conf
)

configure_wg() {
  local config=/etc/wireguard/wg0.conf
  peer_ip=''
  server_ip=''
  if [[ ! -e "$config" ]]; then
    read_wg_addresses
    create_wg_config
  elif confirm "$config 已存在，是否覆盖并重启 wg0？当前 WG 连接可能中断。"; then
    read_wg_addresses
    create_wg_config
    systemctl restart wg-quick@wg0
  else
    log "保留 $config"
    chmod 0600 "$config"
  fi
  systemctl enable --now wg-quick@wg0
  if [[ -z "$server_ip" ]]; then
    # 多个地址时不猜测登录对端，只询问无法唯一确定的地址。
    server_ip="$(ip -o -4 addr show dev wg0 | awk '{split($4,a,"/"); print a[1]}')"
    peer_ip="$(wg show wg0 allowed-ips | awk '{for(i=2;i<=NF;i++) if (sub(/\/32$/, "", $i)) print $i}')"
    read_wg_addresses
    log "WG 本机 $server_ip，对端 $peer_ip"
  fi
  ip -o -4 addr show dev wg0 | awk '{split($4, ip, "/"); print ip[1]}' |
    grep -Fx "$server_ip" >/dev/null || die "wg0 未配置 $server_ip，请检查 wg0.conf"
  [[ "$(wg show wg0 listen-port)" == 62820 ]] || die 'wg0 未监听 UDP 62820'
  log "wg0 已启用，地址 $server_ip，公钥 $(wg show wg0 public-key)"
}
