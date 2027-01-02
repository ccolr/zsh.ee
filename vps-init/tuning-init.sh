#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

require_root
show_module
printf '  1  tcpfit 自动调优\n  2  手动调优（BBR、TCP Fast Open、TCP 缓冲区）\n'
while true; do
  ask '选择调优方式' choice || die '输入中断'
  case "$choice" in
    1|2) break ;;
    *) warn '请输入 1 或 2。' ;;
  esac
done

apt_install procps
install_config "$CONFIG_DIR/sysctl/99-ip-forward.conf" /etc/sysctl.d/99-ip-forward.conf
sysctl -p /etc/sysctl.d/99-ip-forward.conf

manual_conf=/etc/sysctl.d/99-opt.conf
if [[ "$choice" == 2 ]]; then
  log '正在应用文档中的 BBR、TCP Fast Open 和 TCP 缓冲区配置…'
  install_config "$CONFIG_DIR/sysctl/99-opt.conf" "$manual_conf"
  sysctl -p "$manual_conf"
  done_msg "手动调优已应用  $manual_conf"
  exit 0
fi

[[ -t 0 ]] || die '请在交互终端运行 tcpfit，自行输入并选择选项。'
apt_install ca-certificates curl
tmp_dir="$(mktemp -d)"
restore_manual=0
cleanup() {
  rm -rf -- "$tmp_dir"
  if (( restore_manual )); then
    mv -fT "$manual_conf.disabled" "$manual_conf"
    warn 'tcpfit 未正常退出，已恢复手动调优配置文件。'
  fi
}
trap cleanup EXIT
curl -fsSL https://raw.githubusercontent.com/Kylin010/tcpfit/main/tcpfit.sh -o "$tmp_dir/tcpfit.sh"
if [[ -f "$manual_conf" ]]; then
  mv -fT "$manual_conf" "$manual_conf.disabled"
  restore_manual=1
  log "已停用上次的手动调优配置，原文件保留在 $manual_conf.disabled"
fi
log '请在 tcpfit 中手动选择。退出后将继续初始化。'
bash "$tmp_dir/tcpfit.sh" </dev/tty
restore_manual=0
