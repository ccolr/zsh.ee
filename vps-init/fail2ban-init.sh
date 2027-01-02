#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/ssh.sh"

require_root
show_module
require_role
ssh_port="$(configured_port)" || die '请先运行 SSH 模块生成端口'
if [[ ! -s "$STATE_DIR/ufw" ]]; then
  skip '缺少白名单地址，请先配置 UFW。'
  exit 0
fi
read -r role trusted_ip < "$STATE_DIR/ufw"
[[ "$role" == "$VPS_ROLE" ]] || die '机型与上次 UFW 配置不符'
valid_ip "$trusted_ip" || die 'UFW 保存的白名单 IP 无效'
allow_write /etc/fail2ban/jail.local || { skip "保留原有 jail.local"; exit 0; }
apt_install fail2ban python3-systemd
sed -e "s/__SSH_PORT__/$ssh_port/" -e "s/<WG IP>/$trusted_ip/" \
  "$CONFIG_DIR/ssh/jail.local" > /etc/fail2ban/jail.local
fail2ban-client -t
systemctl enable fail2ban
systemctl restart fail2ban
done_msg "Fail2ban 已启用  ·  SSH $ssh_port  ·  白名单 $trusted_ip"
