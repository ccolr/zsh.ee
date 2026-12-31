#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"

# 单项从 1 开始编号，完整初始化放在菜单最后。
MODULES=(
  '' locale ufw nginx certificate realm xray sing-box nvim starship fzf env ssh
  fail2ban tuning logrotate network sync-user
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
 13) Fail2ban               14) IP 转发与 tcpfit
 15) logrotate              16) 安装 netplan.io 和 systemd-resolved
 17) 同步普通用户配置

 18) 完整初始化（执行全部）
EOF
  read -r -p '请输入编号 > ' choice
fi

case "$choice" in
  [1-9]|1[0-7]) run_module "${MODULES[choice]}" ;;
  18) run_all ;;
  *) die "无效编号 $choice" ;;
esac
