#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/module.sh"

[[ ${VPS_INIT_FULL:-0} == 1 ]] || ensure_bat
apt_install ca-certificates wget

bat_config_dir="$(bat --config-dir)"
install -d -m 0755 "${bat_config_dir}/themes"

for theme in Latte Frappe Macchiato Mocha; do
  wget -q -O "${bat_config_dir}/themes/Catppuccin ${theme}.tmTheme" \
    "https://github.com/catppuccin/bat/raw/main/themes/Catppuccin%20${theme}.tmTheme"
done

bat cache --build
append_managed_block "${CONFIG_DIR}/bat/bashrc.sh" "${HOME}/.bashrc" bat-theme

done_msg 'Catppuccin bat 主题和缓存已配置'
