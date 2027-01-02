#!/usr/bin/env bash
set -Eeuo pipefail
set +x

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/module.sh"
source "$SCRIPT_DIR/lib/users.sh"
source "$SCRIPT_DIR/lib/ssh.sh"

require_role
command -v sshd >/dev/null || die '请先安装并启动 openssh-server'
apt_install sudo adduser iproute2 openssh-client
configure_user
ssh_port="$(configured_port || generate_port)"
log "SSH 端口  $ssh_port"

mkdir -p /etc/ssh/sshd_config.d
find /etc/ssh/sshd_config.d -mindepth 1 -maxdepth 1 ! -name '00-default.conf' \( -type f -o -type l \) -delete
sed "s/__SSH_PORT__/$ssh_port/" "$CONFIG_DIR/ssh/00-default.conf" > "$ssh_config"

# 仅注释模板接管的单值指令，保留所有 AcceptEnv。
(
  if lsattr -d "$sshd_main" 2>/dev/null | grep -q '^[^[:space:]]*i'; then
    chattr -i "$sshd_main"
    trap 'chattr +i "$sshd_main"' EXIT
  fi
  sed -Ei '/^[[:space:]]*(Port|PermitRootLogin|PubkeyAuthentication|PasswordAuthentication|KbdInteractiveAuthentication|TCPKeepAlive|ClientAliveInterval|ClientAliveCountMax)[[:space:]=]/I s/^/# /' "$sshd_main"
)
sshd -t
systemctl enable ssh
systemctl restart ssh
done_msg "SSH 已重启  $login_user · 端口 $ssh_port"
