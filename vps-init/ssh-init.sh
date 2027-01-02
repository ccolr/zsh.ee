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
show_module
require_role
command -v sshd >/dev/null || die '请先安装并启动 openssh-server'
if [[ -d /etc/ssh/sshd_config.d ]]; then
  log "清理 SSH 配置片段，仅保留 00-default.conf"
  find /etc/ssh/sshd_config.d -mindepth 1 -maxdepth 1 ! -name '00-default.conf' \( -type f -o -type l \) -delete
fi
sshd -t
if ! allow_write "$ssh_config"; then
  skip "保留 SSH 配置，不修改账户和公钥。"
  [[ "${1:-}" == --with-ufw ]] || exit 0
  exec bash "$SCRIPT_DIR/ufw-init.sh"
fi
apt_install sudo adduser iproute2 openssh-client python3 wireguard
configure_user
ssh_port="$(configured_port || generate_port)"
log "SSH 端口  $ssh_port"
configure_wg
if [[ "${1:-}" == --with-ufw ]]; then
  apt_install ufw
fi
switch_ssh "$@"
install -d -m 0700 "$STATE_DIR"
printf '%s\n' "$login_user" > "$STATE_DIR/ssh-user"
done_msg "SSH 连接命令  ssh -p $ssh_port $login_user@$server_ip"
