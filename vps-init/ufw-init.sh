#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/ssh.sh"
source "$SCRIPT_DIR/lib/wireguard.sh"
source "$SCRIPT_DIR/lib/firewall.sh"

require_root
require_role
if package_installed ufw; then
  confirm '已安装 UFW，是否继续配置防火墙规则？' || exit 0
fi
ssh_port="$(configured_port)" || die '请先运行 SSH 模块生成端口'
apt_install iproute2 python3 wireguard ufw
configure_wg
prepare_ufw
if [[ -s "$STATE_DIR/ssh-user" ]]; then
  login_user="$(<"$STATE_DIR/ssh-user")"
fi
verify_login
enable_ufw
