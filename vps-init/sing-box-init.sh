#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

require_root
show_module
require_role
if command -v sing-box >/dev/null; then
  skip 'sing-box 已安装'
else
  apt_install ca-certificates curl sudo
  sudo curl -fsSL https://sing-box.app/install.sh | sh
fi

mkdir -p /etc/sing-box
cat "$CONFIG_DIR/sing-box/$VPS_ROLE.json" > /etc/sing-box/config.json
mkdir -p /var/log/sing-box
touch /var/log/sing-box/sing-box.log
chown -R sing-box:sing-box /var/log/sing-box
chmod 750 /var/log/sing-box
chmod 640 /var/log/sing-box/sing-box.log
done_msg 'sing-box 配置和日志已写入'
