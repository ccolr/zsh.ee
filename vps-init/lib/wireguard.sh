#!/usr/bin/env bash

read_ip() {
  local value
  while true; do
    ask "$2（不含掩码）" value || die '输入中断'
    if valid_ip "$value" "${3:-}"; then
      printf -v "$1" '%s' "$value"
      return
    fi
    warn 'IP 地址格式不正确，请重新输入。'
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
  read_ip peer_ip "$peer_name 的 WG IPv4" 4
  read_ip server_ip "$server_name 的 WG IPv4" 4
  [[ "$peer_ip" != "$server_ip" ]] || die '本机与对端不能使用相同的 WG IP'
}

read_public_key() {
  local key
  while true; do
    ask "$1 的 WireGuard 公钥" key || die '输入中断'
    if [[ "$key" =~ ^[a-zA-Z0-9+/]{43}=$ ]]; then
      printf '%s\n' "$key"
      return
    fi
    warn 'WireGuard 公钥格式不正确，请重新输入。'
  done
}

create_wg_config() (
  umask 077
  install -d -m 0700 /etc/wireguard
  cd /etc/wireguard
  if [[ ! -s server.key && -s wg0.conf ]]; then
    awk 'sub(/^[[:space:]]*PrivateKey[[:space:]]*=[[:space:]]*/, "") { print $1; exit }' wg0.conf > server.key
  fi
  [[ -s server.key ]] || wg genkey > server.key
  chmod 0600 server.key
  wg pubkey < server.key > server.pub
  log "本机 WireGuard 公钥  $(<server.pub)"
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
    ask '对端域名或 IP（不含端口）' host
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
  log "WireGuard · wg0"
  if [[ -e /etc/wireguard/wg0.conf ]]; then
    warn '将重建 wg0.conf 并重启 wg0，当前 WG 连接可能中断。请重新填写需要保留的 Peer。'
  fi
  read_wg_addresses
  create_wg_config
  systemctl enable wg-quick@wg0
  systemctl restart wg-quick@wg0
  ip -o -4 addr show dev wg0 | awk '{split($4, ip, "/"); print ip[1]}' |
    grep -Fx "$server_ip" >/dev/null || die "wg0 未配置 $server_ip，请检查 wg0.conf"
  [[ "$(wg show wg0 listen-port)" == 62820 ]] || die 'wg0 未监听 UDP 62820'
  done_msg "wg0  本机 $server_ip  ·  对端 $peer_ip  ·  UDP 62820"
  log "本机公钥  $(wg show wg0 public-key)"
}
