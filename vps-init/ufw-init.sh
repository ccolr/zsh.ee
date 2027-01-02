#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/module.sh"
source "$SCRIPT_DIR/lib/ssh.sh"
source "$SCRIPT_DIR/lib/firewall.sh"

require_role
apt_install ufw python3
ssh_port="$(configured_port)" || die '请先运行 SSH 模块生成端口'
[[ -n "${server_ip:-}" ]] || read_ip server_ip '本机 WG IPv4' 4
[[ -n "${peer_ip:-}" ]] || read_ip peer_ip 'SSH 来源 WG IPv4' 4
ssh_sources=("$peer_ip")
prepare_ufw
ufw --force enable
ufw status verbose
done_msg "UFW 已启用  ·  SSH 来源 ${ssh_sources[*]}"
