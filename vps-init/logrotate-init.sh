#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

require_root
show_module
apt_install logrotate
install_config "$CONFIG_DIR/logrotate/proxy-core" /etc/logrotate.d/proxy-core
install_config "$CONFIG_DIR/logrotate/nginx" /etc/logrotate.d/nginx
if details="$(logrotate --debug /etc/logrotate.conf 2>&1)"; then
  awk '/^(warning|error):/' <<< "$details" >&2
  done_msg 'logrotate 配置检查通过'
else
  status=$?
  printf '  [错误] logrotate 配置检查失败\n%s\n' "$details" >&2
  exit "$status"
fi
systemctl enable --now logrotate.timer
systemctl --no-pager list-timers logrotate.timer
if confirm '强制轮转会清空现有代理日志。执行测试？'; then
  logrotate -v -f /etc/logrotate.d/proxy-core
  ls -lh /var/log/sing-box/ /var/log/xray/
fi
