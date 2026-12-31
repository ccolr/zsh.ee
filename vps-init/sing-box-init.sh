#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/services.sh"

require_root
require_role
apt_install ca-certificates curl
tmp_dir="$(mktemp -d)"
trap 'rm -rf -- "$tmp_dir"' EXIT
curl -fsSL https://sing-box.app/install.sh -o "$tmp_dir/install.sh"
install_stopped sing-box sh "$tmp_dir/install.sh"
ensure_account sing-box
install_proxy_config sing-box /etc/sing-box/config.json sing-box.log
