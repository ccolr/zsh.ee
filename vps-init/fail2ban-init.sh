#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/module.sh"
source "$SCRIPT_DIR/lib/ssh.sh"

ssh_port="$(configured_port)" || die '请先运行 SSH 模块生成端口'
# 单独执行时直接读取 UFW 的 wg0 SSH 规则。
if [[ ${VPS_INIT_FULL:-0} != 1 ]]; then
  command -v ufw >/dev/null || die '请先配置 UFW'
  rules="$(ufw show added)"
  mapfile -t ssh_sources < <(sed -nE "/^ufw limit in on wg0 /{ / port $ssh_port( |$)/s/.* from ([0-9.]+)(\/32)? .*/\1/p; }" <<< "$rules")
fi
(( ${#ssh_sources[@]} )) || die '未找到 SSH — WireGuard 规则，请先配置 UFW'
apt_install fail2ban python3-systemd
sed -e "s/__SSH_PORT__/$ssh_port/" -e "s/<WG IP>/${ssh_sources[*]}/" \
  "$CONFIG_DIR/ssh/jail.local" > /etc/fail2ban/jail.local
fail2ban-client -t
systemctl enable fail2ban
systemctl restart fail2ban
done_msg "Fail2ban 已启用  ·  SSH $ssh_port  ·  白名单 ${ssh_sources[*]}"
