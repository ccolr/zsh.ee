#!/usr/bin/env bash
set -Eeuo pipefail
set +x

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/users.sh"
source "$SCRIPT_DIR/lib/ssh.sh"
source "$SCRIPT_DIR/lib/wireguard.sh"
source "$SCRIPT_DIR/lib/firewall.sh"

require_root
require_role
command -v sshd >/dev/null || die '请先安装并启动 openssh-server'
sshd -t
apt_install sudo adduser iproute2 openssh-client python3 wireguard
configure_user
ssh_port="$(configured_port || generate_port)"
log "SSH 端口 $ssh_port"
configure_wg
if [[ "${1:-}" == --with-ufw ]]; then
  apt_install ufw
  prepare_ufw
fi
switch_ssh
install -d -m 0700 "$STATE_DIR"
printf '%s\n' "$login_user" > "$STATE_DIR/ssh-user"
if [[ "${1:-}" == --with-ufw ]]; then
  enable_ufw
fi
log "SSH 已配置，请使用 ssh -p $ssh_port $login_user@$server_ip"
