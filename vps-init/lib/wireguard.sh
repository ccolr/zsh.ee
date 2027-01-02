#!/usr/bin/env bash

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

# 追加普通客户端时留空 Endpoint，主动连接另一台服务器时填写域名或 IP。
append_peer() {
  local key addr host
  key="$(read_public_key '对端')"
  read_ip addr '对端 WG IPv4' 4
  ask '对端域名或 IP（不含端口，客户端直接回车）' host || die '输入中断'
  if [[ -n "$host" ]]; then
    if valid_ip "$host" 6; then
      host="[$host]"
    elif [[ ! "$host" =~ ^[a-zA-Z0-9][a-zA-Z0-9.-]*$ ]]; then
      die '无效的对端地址'
    fi
  fi
  {
    [[ -z "$(tail -c 1 "$config")" ]] || echo
    printf '\n[Peer]\nPublicKey = %s\nAllowedIPs = %s/32\n' "$key" "$addr"
    if [[ -n "$host" ]]; then
      printf 'Endpoint = %s:62820\nPersistentKeepalive = 20\n' "$host"
    fi
  } >> "$config"
}

write_wg_config() (
  umask 077
  cd /etc/wireguard
  if [[ ! -s server.key && -s wg0.conf ]]; then
    sed -nE 's/^[[:space:]]*PrivateKey[[:space:]]*=[[:space:]]*([^[:space:]]+).*/\1/p' wg0.conf > server.key
  fi
  [[ -s server.key ]] || wg genkey > server.key
  chmod 600 server.key
  wg pubkey < server.key > server.pub
  log "本机 WireGuard 公钥  $(<server.pub)"
  peer_key="$(read_public_key "$peer_name")"
  if [[ -f wg0.conf ]]; then chmod 600 wg0.conf; fi
  cat > wg0.conf <<CONFIG
[Interface]
Address = $server_ip/24
ListenPort = 62820
PrivateKey = $(<server.key)

[Peer]
PublicKey = $peer_key
AllowedIPs = $peer_ip/32
CONFIG
)
