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
  if [[ "$VPS_ROLE" == line ]]; then
    read_ip peer_ip '请输入本地 Mac 的 WG IPv4' 4
    read_ip server_ip '请输入线路机的 WG IPv4' 4
    peer_name=Mac
  else
    read_ip peer_ip '请输入线路机的 WG IPv4' 4
    read_ip server_ip '请输入落地机的 WG IPv4' 4
    peer_name=线路机
  fi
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
  read_wg_addresses
  if [[ ! -s /etc/wireguard/wg0.conf ]]; then
    create_wg_config
  elif confirm '/etc/wireguard/wg0.conf 已存在，是否覆盖并重启 wg0？当前 WG 连接可能中断。'; then
    create_wg_config
    systemctl restart wg-quick@wg0
  else
    log '保留现有 /etc/wireguard/wg0.conf'
    chmod 0600 /etc/wireguard/wg0.conf
  fi
  systemctl enable --now wg-quick@wg0
  ip -o -4 addr show dev wg0 | awk '{split($4, ip, "/"); print ip[1]}' |
    grep -Fx "$server_ip" >/dev/null || die "wg0 未配置 $server_ip，请检查 wg0.conf"
  [[ "$(wg show wg0 listen-port)" == 62820 ]] || die 'wg0 未监听 UDP 62820'
  log "wg0 已启用，地址 $server_ip，公钥 $(wg show wg0 public-key)"
}
