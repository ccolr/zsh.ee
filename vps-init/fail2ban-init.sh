#!/usr/bin/env bash
set -Eeuo pipefail

source "$(dirname -- "${BASH_SOURCE[0]}")/lib/module.sh" fail2ban

# 单独执行时只读取本脚本添加的 SSH — WireGuard 限速规则。
if [[ ${VPS_INIT_FULL:-0} != 1 ]]; then
  source "$SCRIPT_DIR/lib/ssh.sh"
  ssh_port="$(configured_port)" || die '请先运行 SSH 模块生成端口'
  command -v ufw >/dev/null || die '请先配置 UFW'
  rules="$(ufw show added)"
  ssh_sources=()
  while IFS= read -r rule; do
    [[ "$rule" == "ufw limit in on wg0 "*" comment "* ]] || continue
    comment="${rule#* comment }"
    comment="${comment//\'/}"
    [[ "$comment" == ssh.WireGuard || "$comment" == ssh.WireGuard.?* ]] || continue
    cmd="${rule%% comment *}"
    [[ " $cmd " == *" proto tcp "* && "$cmd " == *" to "*" port $ssh_port "* ]] || continue
    [[ "$cmd" =~ " from "([0-9.]+)(/32)?" " ]] || continue
    ip="${BASH_REMATCH[1]}"
    [[ " ${ssh_sources[*]} " == *" $ip "* ]] || ssh_sources+=("$ip")
  done <<< "$rules"
fi
(( ${#ssh_sources[@]} )) || die '未找到 SSH — WireGuard 规则，请先配置 UFW'
apt_install fail2ban python3-systemd
sed -e "s/__SSH_PORT__/$ssh_port/" -e "s/<WG IP>/${ssh_sources[*]}/" \
  "$CONFIG_DIR/ssh/jail.local" > /etc/fail2ban/jail.local
fail2ban-client -t
systemctl enable fail2ban
systemctl restart fail2ban
done_msg "Fail2ban 已启用  ·  SSH $ssh_port  ·  白名单 ${ssh_sources[*]}"
