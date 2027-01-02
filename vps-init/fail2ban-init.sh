#!/usr/bin/env bash
set -Eeuo pipefail

source "$(dirname -- "${BASH_SOURCE[0]}")/lib/module.sh" fail2ban
source "$SCRIPT_DIR/lib/wireguard.sh"

if [[ ${VPS_INIT_FULL:-0} != 1 ]]; then
  source "$SCRIPT_DIR/lib/ssh.sh"
  ssh_port="$(configured_port)" || die '请先运行 SSH 模块生成端口'
fi
apt_install python3
load_wg_addresses
apt_install fail2ban python3-systemd
sed -e "s/__SSH_PORT__/$ssh_port/" -e "s/<WG IP>/${ssh_sources[*]}/" \
  "$CONFIG_DIR/ssh/jail.local" > /etc/fail2ban/jail.local
fail2ban-client -t
systemctl enable fail2ban
systemctl restart fail2ban
done_msg "Fail2ban 已启用  ·  SSH $ssh_port  ·  白名单 ${ssh_sources[*]}"
