#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

require_root
show_module
require_role
if command -v xray >/dev/null; then
  skip 'Xray 已安装'
else
  apt_install ca-certificates curl sudo
  sudo bash -c "$(curl -L https://github.com/XTLS/Xray-install/raw/main/install-release.sh)" @ install
fi

mkdir -p /usr/local/etc/xray
cat "$CONFIG_DIR/xray/$VPS_ROLE.json" > /usr/local/etc/xray/config.json
mkdir -p /var/log/xray
touch /var/log/xray/access.log /var/log/xray/error.log
chown -R xray:xray /var/log/xray
chmod 750 /var/log/xray
chmod 640 /var/log/xray/*.log
done_msg 'Xray 配置和日志已写入'
