#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

require_root
trap 'rm -f /var/lib/vps-init/ssh-user /var/lib/vps-init/ufw' EXIT
choose_role
choice="${1:-}"
if [[ -z "$choice" ]]; then
  show_menu
  while true; do
    ask '选择操作编号' choice || die '输入中断'
    [[ "$choice" =~ ^[1-9][0-9]?$ ]] && (( choice <= all_choice )) && break
    warn "请输入 1 至 $all_choice 的编号。"
  done
fi

if [[ "$choice" == "$all_choice" ]]; then
  require_x86_64
  VPS_INIT_FULL=1
  heading "完整初始化  ·  共 ${#MODULES[@]} 项"
  log "正在更新 APT 软件包索引…"
  quiet_apt update
  VPS_INIT_APT_UPDATED=1

  # 只在当前 shell 中传递用户名、WG 地址和 SSH 来源。其余模块在子 shell 中独立运行。
  for entry in "${MODULES[@]}"; do
    module="${entry%% *}"
    case "$module" in
      ssh|wireguard|ufw) source "$SCRIPT_DIR/$module-init.sh" ;;
      *) ( source "$SCRIPT_DIR/$module-init.sh" ) ;;
    esac
  done
  source "$SCRIPT_DIR/lib/local-reminders.sh"
  show_local_reminders
elif [[ "$choice" =~ ^[1-9][0-9]?$ ]] && (( choice < all_choice )); then
  ( source "$SCRIPT_DIR/${MODULES[choice-1]%% *}-init.sh" )
else
  die "无效编号 $choice"
fi
