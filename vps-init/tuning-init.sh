#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

require_root
show_module
apt_install ca-certificates curl procps
if allow_write /etc/sysctl.d/99-ip-forward.conf; then
  install -D -m 0644 "$CONFIG_DIR/sysctl/99-ip-forward.conf" /etc/sysctl.d/99-ip-forward.conf
  sysctl -p /etc/sysctl.d/99-ip-forward.conf
fi

confirm '进入 tcpfit 手动调优？' || { skip 'tcpfit'; exit 0; }
[[ -t 0 ]] || die '请在交互终端运行 tcpfit，自行输入并选择选项。'
tmp_dir="$(mktemp -d)"
trap 'rm -rf -- "$tmp_dir"' EXIT
curl -fsSL https://raw.githubusercontent.com/Kylin010/tcpfit/main/tcpfit.sh -o "$tmp_dir/tcpfit.sh"
log '请在 tcpfit 中手动选择。退出后将继续初始化。'
bash "$tmp_dir/tcpfit.sh" </dev/tty
