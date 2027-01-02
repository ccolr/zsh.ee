#!/usr/bin/env bash
set -Eeuo pipefail
set +x

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/module.sh"
source "$SCRIPT_DIR/lib/wireguard.sh"

require_role
apt_install wireguard python3
config=/etc/wireguard/wg0.conf
mode=2
if [[ -f "$config" ]]; then
  warn '以下 wg0.conf 含私钥，请勿分享终端输出。'
  cat "$config"
  printf '\n  1  保留      2  覆盖      3  追加 Peer\n'
  while true; do
    ask '选择 WireGuard 配置方式' mode || die '输入中断'
    case "$mode" in
      1|2|3) break ;;
      *) warn '请输入 1、2 或 3。' ;;
    esac
  done
fi

if [[ "$mode" == 1 ]]; then
  systemctl enable --now wg-quick@wg0
  skip "保留 $config"
else
  if [[ "$mode" == 2 ]]; then
    install -d -m 0700 /etc/wireguard
    peer_name=Mac
    if [[ "$VPS_ROLE" == exit ]]; then peer_name=线路机; fi
    read_ip peer_ip "$peer_name 的 WG IPv4" 4
    read_ip server_ip '本机 WG IPv4' 4
    [[ "$peer_ip" != "$server_ip" ]] || die '本机与对端不能使用相同的 WG IP'
    write_wg_config
  else
    append_peer
  fi
  while confirm '继续追加 WireGuard Peer？'; do
    append_peer
  done
  chmod 600 "$config"
  systemctl enable wg-quick@wg0
  systemctl restart wg-quick@wg0
  done_msg 'WireGuard 已重启'
fi
