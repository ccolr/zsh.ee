#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/services.sh"

require_root
show_module
require_role
require_x86_64
apt_install ca-certificates curl unzip
if [[ -x /usr/local/bin/xray && -s /usr/local/share/xray/geoip.dat && -s /usr/local/share/xray/geosite.dat ]]; then
  skip 'Xray 已安装'
else
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf -- "$tmp_dir"' EXIT
  cd "$tmp_dir"

  # 直接安装官方发行包，避开上游安装脚本首次安装时的启动和自启操作。
  url=https://github.com/XTLS/Xray-core/releases/latest/download/Xray-linux-64.zip
  curl -fsSL "$url" -o xray.zip
  curl -fsSL "$url.dgst" -o xray.zip.dgst
  checksum="$(awk -F '= ' '/256=/ {print $2; exit}' xray.zip.dgst | tr -d '\r')"
  [[ "$checksum" =~ ^[a-fA-F0-9]{64}$ ]] || die '无法读取 Xray SHA256'
  printf '%s  xray.zip\n' "$checksum" | sha256sum -c -
  unzip -q xray.zip xray geoip.dat geosite.dat

  stop_if_installed xray
  install -m 0755 xray /usr/local/bin/xray
  install -d /usr/local/share/xray
  install -m 0644 geoip.dat geosite.dat /usr/local/share/xray/
fi
ensure_account xray
install_config "$CONFIG_DIR/xray/xray.service" /etc/systemd/system/xray.service
systemctl daemon-reload
disable_service xray
install_proxy_config xray /usr/local/etc/xray/config.json access.log error.log
