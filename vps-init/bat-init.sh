#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root
show_module
apt_install bat ca-certificates wget
if [[ ! /usr/local/bin/bat -ef "$(command -v batcat)" ]] && allow_write /usr/local/bin/bat; then
  ln -sfn "$(command -v batcat)" /usr/local/bin/bat
fi

bat_config_dir="$(bat --config-dir)"
install -d -m 0755 "${bat_config_dir}/themes"

for theme in Latte Frappe Macchiato Mocha; do
  allow_write "$bat_config_dir/themes/Catppuccin $theme.tmTheme" || continue
  wget -q -O "${bat_config_dir}/themes/Catppuccin ${theme}.tmTheme" \
    "https://github.com/catppuccin/bat/raw/main/themes/Catppuccin%20${theme}.tmTheme"
done

bat cache --build
append_managed_block "${CONFIG_DIR}/bat/bashrc.sh" "${HOME}/.bashrc" bat-theme

done_msg 'Catppuccin bat 主题和缓存已配置'
