#!/usr/bin/env bash

stop_if_installed() {
  if systemctl is-active --quiet "$1.service"; then
    systemctl stop "$1.service"
  fi
}

disable_service() {
  local unit="$1.service"
  systemctl disable --now "$unit"
  if systemctl is-active --quiet "$unit" || systemctl is-enabled --quiet "$unit"; then
    die "$unit 仍在运行或已启用"
  fi
}

# 阻止软件包在安装过程中通过 systemd 启动服务，退出时只撤销本次的屏蔽。
install_stopped() (
  local name="$1" unit="$1.service"
  shift
  stop_if_installed "$name"
  if [[ -L "/etc/systemd/system/$unit" || -e "/etc/systemd/system/$unit" ]]; then
    die "发现自定义或已屏蔽的 $unit，无法安全临时屏蔽"
  fi
  systemctl mask "$unit"
  trap 'systemctl unmask "$unit"' EXIT
  "$@"
  systemctl unmask "$unit"
  trap - EXIT
  disable_service "$name"
)

ensure_account() {
  getent group "$1" >/dev/null || groupadd --system "$1"
  if ! id "$1" >/dev/null 2>&1; then
    useradd --system --gid "$1" --no-create-home --home-dir "/var/lib/$1" --shell /usr/sbin/nologin "$1"
  fi
}

install_proxy_config() {
  local service="$1" target="$2" file
  shift 2
  if allow_write "$target"; then
    install -D -m 0640 "$CONFIG_DIR/$service/$VPS_ROLE.json" "$target"
    chown "root:$service" "$target"
  fi
  [[ -d "/var/log/$service" ]] || install -d -o "$service" -g "$service" -m 0750 "/var/log/$service"
  for file in "$@"; do
    [[ ! -e "/var/log/$service/$file" ]] || continue
    touch "/var/log/$service/$file"
    chown "$service:$service" "/var/log/$service/$file"
    chmod 0640 "/var/log/$service/$file"
  done
  log "$service 配置路径 $target"
}
