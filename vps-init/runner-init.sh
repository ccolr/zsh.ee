#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

run_module() {
  local module="$1"
  shift
  bash "$SCRIPT_DIR/$module-init.sh" "$@"
}

run_all() {
  require_x86_64
  export VPS_INIT_FULL=1
  heading "完整初始化  ·  共 ${#MODULES[@]} 项"
  log "正在更新 APT 软件包索引…"
  quiet_apt update
  export VPS_INIT_APT_UPDATED=1

  local entry module
  for entry in "${MODULES[@]}"; do
    module="${entry%% *}"
    # SSH 切换时一并准备 UFW 规则，避免再次配置 wg0。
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
  ask '选择操作编号' choice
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
