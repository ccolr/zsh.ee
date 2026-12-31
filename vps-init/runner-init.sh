#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

# 菜单、单项调度和完整流程共用文档中的顺序。Ghostty terminfo 在本地处理。
MODULES=(
  'locale locale 与时区'
  'ssh SSH 防护、用户与 WireGuard'
  'ufw UFW 防火墙'
  'fail2ban Fail2ban'
  'tuning 系统调优（IP 转发与 tcpfit）'
  'realm Realm'
  'nvim Neovim'
  'env TERM_PROGRAM 变量接收'
  'fzf fzf'
  'bat bat 主题'
  'starship Starship'
  'sing-box sing-box'
  'xray Xray'
  'nginx Nginx'
  'certificate acme.sh 与证书安装'
  'logrotate logrotate'
  'network 网络重构（仅安装 netplan.io 和 systemd-resolved）'
  'sync-user 同步普通用户配置'
)
all_choice=$((${#MODULES[@]} + 1))

show_menu() {
  local i
  printf '\nVPS 初始化菜单\n\n'
  for i in "${!MODULES[@]}"; do
    printf '%3d) %s\n' "$((i + 1))" "${MODULES[i]#* }"
  done
  printf '\n%3d) 完整初始化（执行全部）\n' "$all_choice"
}

run_module() {
  local module="$1"
  shift
  log "$module"
  bash "$SCRIPT_DIR/$module-init.sh" "$@"
}

run_all() {
  require_x86_64
  apt-get update
  export VPS_INIT_APT_UPDATED=1

  local entry module
  for entry in "${MODULES[@]}"; do
    module="${entry%% *}"
    # SSH 切换时一并准备 UFW 规则并验证登录，避免再次配置 wg0。
    case "$module" in
      ssh) run_module ssh --with-ufw ;;
      ufw) continue ;;
      *) run_module "$module" ;;
    esac
  done
}

require_root
choose_role
choice="${1:-}"
if [[ -z "$choice" ]]; then
  show_menu
  read -r -p '请输入编号 > ' choice
fi

if [[ "$choice" == "$all_choice" ]]; then
  run_all
elif [[ "$choice" =~ ^[1-9][0-9]?$ ]] && (( choice < all_choice )); then
  run_module "${MODULES[choice-1]%% *}"
else
  die "无效编号 $choice"
fi

source "$SCRIPT_DIR/lib/ssh.sh"
source "$SCRIPT_DIR/lib/local-reminders.sh"
show_local_reminders
