#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/services.sh"

require_root
show_module
require_role
apt_install ca-certificates curl
if command -v sing-box >/dev/null; then
  skip 'sing-box 已安装'
  disable_service sing-box
else
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf -- "$tmp_dir"' EXIT
  curl -fsSL https://sing-box.app/install.sh -o "$tmp_dir/install.sh"
  install_stopped sing-box sh "$tmp_dir/install.sh"
fi
ensure_account sing-box
install_proxy_config sing-box /etc/sing-box/config.json sing-box.log
