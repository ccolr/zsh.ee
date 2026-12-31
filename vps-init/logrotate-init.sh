#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

require_root
apt_install logrotate
install_config "$CONFIG_DIR/logrotate/proxy-core" /etc/logrotate.d/proxy-core
install_config "$CONFIG_DIR/logrotate/nginx" /etc/logrotate.d/nginx
logrotate --debug /etc/logrotate.conf
systemctl enable --now logrotate.timer
systemctl --no-pager list-timers logrotate.timer
if confirm '文档中的强制轮转测试会清空现有代理日志，是否执行？'; then
  logrotate -v -f /etc/logrotate.d/proxy-core
  ls -lh /var/log/sing-box/ /var/log/xray/
fi
