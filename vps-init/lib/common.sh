#!/usr/bin/env bash

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_DIR="${PROJECT_DIR}/configs"
STATE_DIR=/var/lib/vps-init

source "$PROJECT_DIR/lib/ui.sh"

confirm() {
  local reply
  ask "$1 [y/N]" reply || die '输入中断'
  [[ "$reply" == [yY] || "$reply" == yes ]]
}

choose_role() {
  local answer
  heading 'VPS 初始化'
  printf '  1  线路机      2  落地机\n'
  while true; do
    ask '选择机型' answer || die '需要交互终端'
    case "$answer" in
      1|线路机) export VPS_ROLE=line; break ;;
      2|落地机) export VPS_ROLE=exit; break ;;
      *) warn '请输入 1 或 2。' ;;
    esac
  done
  log "机型  $(role_name)"
}

require_role() {
  case "${VPS_ROLE:-}" in
    line|exit) ;;
    *) choose_role ;;
  esac
}

valid_ip() {
  python3 - "$1" "${2:-}" <<'PY'
import ipaddress
import sys

address, version = sys.argv[1:]
try:
    ip = ipaddress.ip_address(address)
except ValueError:
    sys.exit(1)
if "%" in address or (version and str(ip.version) != version):
    sys.exit(1)
PY
}

require_root() {
  if [[ "${EUID}" -ne 0 ]]; then
    die '请使用 root 或 sudo 运行。'
  fi
  export HOME=/root
  export PATH="$PATH:/usr/local/sbin:/usr/sbin:/sbin"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME
}

require_apt() {
  if ! command -v apt-get >/dev/null 2>&1; then
    die '仅支持使用 apt 的 Debian 或 Ubuntu 系统。'
  fi
}

require_x86_64() {
  if [[ "$(uname -m)" != "x86_64" ]]; then
    die '此模块仅提供 x86_64 安装包。'
  fi
}

package_installed() {
  [[ "$(dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null)" == installed ]]
}

apt_install() {
  local package missing=() installed=()
  require_apt
  if [[ "$1" != -* ]]; then
    for package in "$@"; do
      if package_installed "$package"; then
        installed+=("$package")
      else
        missing+=("$package")
      fi
    done
    if (( ${#installed[@]} )); then
      skip "已安装  ${installed[*]}"
    fi
    (( ${#missing[@]} )) || return 0
    log "正在安装  ${missing[*]}"
    set -- "${missing[@]}"
  fi
  if [[ "${VPS_INIT_APT_UPDATED:-0}" != "1" ]]; then
    log "正在更新 APT 软件包索引…"
    quiet_apt update
    VPS_INIT_APT_UPDATED=1
  fi
  DEBIAN_FRONTEND=noninteractive quiet_apt install -y "$@"
}

allow_write() {
  [[ ! -e "$1" && ! -L "$1" ]] || confirm "覆盖已有文件 $1？"
}

install_config() {
  local source_file="$1"
  local target_file="$2"
  local mode="${3:-0644}"

  allow_write "$target_file" || return 0
  install -D -m "${mode}" "${source_file}" "${target_file}"
}

append_managed_block() (
  local source_file="$1"
  local target_file="$2"
  local block_name="$3"
  local start_marker="# >>> vps-init: ${block_name} >>>"
  local end_marker="# <<< vps-init: ${block_name} <<<"

  [[ -e "$target_file" ]] || touch "$target_file"
  if grep -Fqx "$start_marker" "$target_file"; then
    grep -Fqx "$end_marker" "$target_file" || die "$target_file 中存在未闭合的 $block_name 配置块"
    if [[ "$source_file" != - ]]; then
      confirm "覆盖 $target_file 中的 $block_name 配置？" || return 0
    fi
  fi

  # 原位替换旧段，缺少时追加。只在 .bashrc 段落两侧缺少空行时补齐。
  local tmp
  tmp="$(mktemp)"
  trap 'rm -f -- "$tmp"' EXIT
  awk -v start="$start_marker" -v stop="$end_marker" -v file="${target_file##*/}" '
    FILENAME == ARGV[1] { body = body $0 ORS; next }
    function write_block() {
      if (file == ".bashrc" && prev ~ /[^[:space:]]/) print ""
      print start
      printf "%s", body
      print stop
      written = 1
    }
    $0 == start { inside = 1; next }
    inside && $0 == stop {
      inside = 0
      if (!written) write_block()
      after = 1
      next
    }
    inside { next }
    {
      if (file == ".bashrc" && after && /[^[:space:]]/) print ""
      print
      prev = $0
      after = 0
    }
    END {
      if (inside) exit 1
      if (!written) write_block()
    }
  ' "$source_file" "$target_file" > "$tmp" || die "无法更新 $target_file 中的 $block_name 配置"
  cat "$tmp" > "$target_file"
)
