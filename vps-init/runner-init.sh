#!/usr/bin/env bash
set -Eeuo pipefail

source "$(dirname -- "${BASH_SOURCE[0]}")/lib/common.sh"

require_root
choice="${1:-}"
if [[ -z "$choice" ]]; then
  show_menu
  while true; do
    ask '选择操作编号' choice || die '输入中断'
    [[ "$choice" =~ ^[1-9][0-9]?$ ]] && (( choice <= all_choice )) && break
    warn "请输入 1 至 $all_choice 的编号。"
  done
fi

run_all() {
  local login_user='' ssh_port='' peer_ip='' server_ip='' ssh_sources=() entry
  choose_role
  require_x86_64
  heading "完整初始化  ·  共 ${#MODULES[@]} 项"
  apt_update
  VPS_INIT_FULL=1

  for entry in "${MODULES[@]}"; do
    source "$SCRIPT_DIR/${entry%% *}-init.sh"
  done
  source "$SCRIPT_DIR/lib/local-reminders.sh"
  show_local_reminders
}

if [[ "$choice" == "$all_choice" ]]; then
  run_all
elif [[ "$choice" =~ ^[1-9][0-9]?$ ]] && (( choice < all_choice )); then
  source "$SCRIPT_DIR/${MODULES[choice-1]%% *}-init.sh"
else
  die "无效编号 $choice"
fi
