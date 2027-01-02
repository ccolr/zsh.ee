#!/usr/bin/env bash
set -Eeuo pipefail

source "$(dirname -- "${BASH_SOURCE[0]}")/lib/module.sh" ufw
source "$SCRIPT_DIR/lib/firewall.sh"
source "$SCRIPT_DIR/lib/wireguard.sh"

require_role
apt_install ufw python3
if [[ ${VPS_INIT_FULL:-0} != 1 ]]; then
  source "$SCRIPT_DIR/lib/ssh.sh"
  ssh_port="$(configured_port)" || die '请先运行 SSH 模块生成端口'
fi
load_wg_addresses
prepare_ufw
ufw --force enable
ufw status verbose
done_msg "UFW 已启用  ·  SSH 来源 ${ssh_sources[*]}"
