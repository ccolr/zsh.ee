#!/usr/bin/env bash

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_DIR="${PROJECT_DIR}/configs"
STATE_DIR=/var/lib/vps-init

log() {
  printf '==> %s\n' "$*"
}

die() {
  printf '错误：%s\n' "$*" >&2
  exit 1
}

confirm() {
  local reply
  read -r -p "$1 [y/N] " reply || die '输入中断'
  [[ "$reply" == [yY] || "$reply" == yes ]]
}

choose_role() {
  local answer
  while true; do
    read -r -p '请选择 VPS 类型 [1] 线路机 [2] 落地机 > ' answer || die '需要交互终端'
    case "$answer" in
      1|线路机) export VPS_ROLE=line; return ;;
      2|落地机) export VPS_ROLE=exit; return ;;
      *) printf '请输入 1 或 2。\n' >&2 ;;
    esac
  done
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
    printf '此模块需要 root 权限。\n' >&2
    exit 1
  fi
  export HOME=/root
  export PATH="$PATH:/usr/local/sbin:/usr/sbin:/sbin"
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME
}

require_apt() {
  if ! command -v apt-get >/dev/null 2>&1; then
    printf '此脚本仅支持使用 apt 的 Debian/Ubuntu 系统。\n' >&2
    exit 1
  fi
}

require_x86_64() {
  if [[ "$(uname -m)" != "x86_64" ]]; then
    printf '此模块当前只配置了 x86_64 安装包。\n' >&2
    exit 1
  fi
}

package_installed() {
  [[ "$(dpkg-query -W -f='${db:Status-Status}' "$1" 2>/dev/null)" == installed ]]
}

apt_install() {
  local package missing=()
  require_apt
  if [[ "$1" != -* ]]; then
    for package in "$@"; do
      if package_installed "$package"; then
        log "已安装，跳过 $package"
      else
        missing+=("$package")
      fi
    done
    (( ${#missing[@]} )) || return 0
    set -- "${missing[@]}"
  fi
  if [[ "${VPS_INIT_APT_UPDATED:-0}" != "1" ]]; then
    apt-get update
    VPS_INIT_APT_UPDATED=1
  fi
  DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"
}

allow_write() {
  [[ ! -e "$1" && ! -L "$1" ]] || confirm "$1 已存在，是否覆盖？"
}

install_config() {
  local source_file="$1"
  local target_file="$2"
  local mode="${3:-0644}"

  allow_write "$target_file" || return 0
  install -D -m "${mode}" "${source_file}" "${target_file}"
}

append_managed_block() {
  local source_file="$1"
  local target_file="$2"
  local block_name="$3"
  local start_marker="# >>> vps-init: ${block_name} >>>"
  local end_marker="# <<< vps-init: ${block_name} <<<"

  [[ -e "$target_file" ]] || touch "$target_file"
  if grep -Fqx "$start_marker" "$target_file"; then
    grep -Fqx "$end_marker" "$target_file" || die "$target_file 中存在未闭合的 $block_name 配置块"
    if [[ "$source_file" != - ]]; then
      confirm "$target_file 已有 $block_name 配置，是否覆盖该部分？" || return 0
    fi
    sed -i "\\|^${start_marker}$|,\\|^${end_marker}$|d" "${target_file}"
  fi
  {
    if [[ -s "$target_file" && -n "$(tail -c 1 "$target_file")" ]]; then
      printf '\n'
    fi
    printf '%s\n' "${start_marker}"
    cat "${source_file}"
    printf '%s\n' "${end_marker}"
  } >> "${target_file}"
}
