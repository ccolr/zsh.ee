#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

# 保留原有菜单编号。完整执行时 SSH 和 UFW 一起切换，避免中断远程连接。
MODULES=(
  '' locale ufw nginx certificate realm xray sing-box nvim starship fzf env ssh
  all fail2ban tuning logrotate network sync-user
)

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
  run_module locale
  run_module ssh --with-ufw
  local module
  for module in fail2ban tuning realm nvim env fzf starship sing-box xray nginx \
                certificate logrotate network sync-user; do
    run_module "$module"
  done
}

require_root
choose_role
choice="${1:-}"
if [[ -z "$choice" ]]; then
  cat <<'EOF'
VPS 初始化菜单

  1) locale 与时区           2) WireGuard 与 UFW
  3) Nginx                   4) acme.sh 与证书
  5) Realm                   6) Xray
  7) sing-box                8) Neovim
  9) Starship               10) fzf 与 bat
 11) TERM_PROGRAM           12) 用户、SSH 与 WireGuard
 13) 按流程执行全部
 14) Fail2ban               15) IP 转发与 tcpfit
 16) logrotate              17) 安装 netplan.io 和 systemd-resolved
 18) 同步普通用户配置
EOF
  read -r -p '请输入编号 > ' choice
fi

case "$choice" in
  13) run_all ;;
  [1-9]|1[0-8]) run_module "${MODULES[choice]}" ;;
  *) die "无效编号 $choice" ;;
esac
