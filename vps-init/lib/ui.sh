#!/usr/bin/env bash

# 终端外输出纯文本，避免日志和管道里出现颜色控制符。
ui_title='' ui_ok='' ui_ask='' ui_error='' ui_end=''
if [[ -t 1 && -t 2 && ${TERM:-dumb} != dumb && -z ${NO_COLOR:-} ]]; then
  ui_title=$'\033[1;36m'
  ui_ok=$'\033[32m'
  ui_ask=$'\033[33m'
  ui_error=$'\033[1;31m'
  ui_end=$'\033[0m'
fi

heading() { printf '\n%s── %s ──%s\n' "$ui_title" "$*" "$ui_end"; }
log()     { printf '  · %s\n' "$*"; }
done_msg() { printf '  %s[完成]%s %s\n' "$ui_ok" "$ui_end" "$*"; }
skip()    { printf '  [跳过] %s\n' "$*"; }
warn()    { printf '  %s[注意]%s %s\n' "$ui_ask" "$ui_end" "$*" >&2; }

die() {
  printf '  %s[错误]%s %s\n' "${ui_error:-}" "${ui_end:-}" "$*" >&2
  exit 1
}

# read 直接给调用方变量赋值，提示不混入公钥等命令替换的输出。
ask() {
  local question="$1" destination="$2"
  shift 2
  local LC_ALL=C
  while true; do
    read -r "$@" -p "  ${ui_ask}?${ui_end} $question  " "$destination" || return 1
    [[ "${!destination}" != *[![:print:]]* ]] && return 0
    warn '请使用英文输入法输入。'
  done
}

role_name() {
  if [[ "$VPS_ROLE" == line ]]; then printf '线路机'; else printf '落地机'; fi
}

# APT 的错误和警告照常显示，失败时再输出标准输出中的细节。
quiet_apt() {
  local details status
  details="$(apt-get "$@")" || {
    status=$?
    printf '%s\n' "$details" >&2
    return "$status"
  }
}

# 菜单、单项调度和完整流程共用文档中的顺序。Ghostty terminfo 在本地处理。
MODULES=(
  'locale 系统语言与时区'
  'ssh SSH 防护'
  'wireguard WireGuard'
  'ufw UFW 防火墙'
  'fail2ban Fail2ban'
  'tuning 系统调优（tcpfit 或手动配置）'
  'realm Realm'
  'nvim Neovim'
  'env sudo 保留 TERM_PROGRAM'
  'fzf fzf'
  'bat bat 主题'
  'starship Starship'
  'sing-box sing-box'
  'xray Xray'
  'nginx Nginx'
  'certificate acme.sh 与证书安装'
  'logrotate logrotate'
  'network 网络组件（netplan.io、systemd-resolved）'
  'sync-user 同步普通用户配置'
)
all_choice=$((${#MODULES[@]} + 1))

show_menu() {
  local i
  heading '选择初始化项目'
  for i in "${!MODULES[@]}"; do
    printf '  %2d  %s\n' "$((i + 1))" "${MODULES[i]#* }"
  done
  printf '\n  %s%2d  完整初始化（执行全部）%s\n\n' "$ui_title" "$all_choice" "$ui_end"
}

show_module() {
  local name="${1%-init.sh}" i number
  for i in "${!MODULES[@]}"; do
    [[ "${MODULES[i]%% *}" == "$name" ]] || continue
    printf -v number '%02d' "$((i+1))"
    if [[ "${VPS_INIT_FULL:-0}" == 1 ]]; then number+="/${#MODULES[@]}"; fi
    heading "[$number] ${MODULES[i]#* }"
    return
  done
}
