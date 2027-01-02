#!/usr/bin/env bash

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
CONFIG_DIR="${SCRIPT_DIR}/configs"

source "$SCRIPT_DIR/lib/ui.sh"

confirm() {
  local reply
  while true; do
    ask "$1 [y/N]" reply || die '输入中断'
    case "$reply" in
      y|Y|yes|YES) return 0 ;;
      n|N|'') return 1 ;;
      *) warn '请输入 y、Y、yes、YES、n 或 N，直接回车默认为 n。' ;;
    esac
  done
}

choose_role() {
  local answer
  heading 'VPS 初始化'
  printf '  1  线路机      2  落地机\n'
  while true; do
    ask '选择机型' answer || die '需要交互终端'
    case "$answer" in
      1) export VPS_ROLE=line; break ;;
      2) export VPS_ROLE=exit; break ;;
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
  unset VPS_INIT_FULL VPS_INIT_APT_UPDATED login_user ssh_port ssh_sources peer_ip server_ip
  unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_CACHE_HOME
  require_apt
}

require_apt() {
  if ! command -v apt-get >/dev/null 2>&1; then
    die '未找到 apt-get，请在 Debian 系统上运行。'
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

apt_update() {
  log "正在更新 APT 软件包索引…"
  apt-get -qq update
  VPS_INIT_APT_UPDATED=1
}

# 同一次执行中，每个包只检查一次。
declare -A checked_packages=()
apt_install() {
  local package missing=() installed=()
  if [[ "$1" != -* ]]; then
    for package in "$@"; do
      [[ -z "${checked_packages[$package]:-}" ]] || continue
      checked_packages[$package]=1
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
  [[ ${VPS_INIT_APT_UPDATED:-0} == 1 ]] || apt_update
  DEBIAN_FRONTEND=noninteractive apt-get -qq install -y "$@"
}

install_config() {
  local source_file="$1"
  local target_file="$2"
  local mode="${3:-0644}"

  install -D -m "${mode}" "${source_file}" "${target_file}"
}

append_managed_block() {
  bash "$SCRIPT_DIR/lib/shell-block.sh" "$2" "$3" "$(<"$1")"
}

read_ip() {
  local dest="$1" prompt="$2" family="$3" value
  shift 3
  while true; do
    ask "$prompt（不含掩码）" value || die '输入中断'
    if ! valid_ip "$value" "$family"; then
      warn 'IP 地址格式不正确，请重新输入。'
    elif [[ " $* " == *" $value "* ]]; then
      warn '该 WG 地址已使用，请重新输入。'
    else
      printf -v "$dest" '%s' "$value"
      return
    fi
  done
}
