#!/usr/bin/env bash
set -Eeuo pipefail
set +x

source "$(dirname -- "${BASH_SOURCE[0]}")/lib/module.sh" wireguard
source "$SCRIPT_DIR/lib/wireguard.sh"

require_role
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
  skip "保留 $config"
else
  apt_install wireguard python3
  used_keys=()
  used_ips=()
  peers=''
  if [[ "$mode" == 2 ]]; then
    install -d -m 0700 /etc/wireguard
    peer_name=Mac
    if [[ "$VPS_ROLE" == exit ]]; then peer_name=线路机; fi
    read_ip peer_ip "$peer_name 的 WG IPv4" 4
    read_ip server_ip '本机 WG IPv4' 4 "$peer_ip"
    used_ips+=("$server_ip")
    prepare_wg_keys
    read_peer "$peer_name" "$peer_ip"
  else
    load_wg_peers
    read_peer 对端 ''
  fi
  while confirm '继续追加 WireGuard Peer？'; do
    read_peer 对端 ''
  done
  write_wg_config
  systemctl enable wg-quick@wg0
  systemctl restart wg-quick@wg0
  done_msg 'WireGuard 已重启'
fi
