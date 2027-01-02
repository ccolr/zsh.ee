#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root
show_module
apt_install ca-certificates curl

if command -v starship >/dev/null; then
  skip "Starship 程序已安装"
else
  curl -sS https://starship.rs/install.sh | sh
fi

install_config "${CONFIG_DIR}/starship/apple.toml" "${HOME}/.config/starship/apple.toml"
install_config "${CONFIG_DIR}/starship/ghostty.toml" "${HOME}/.config/starship/ghostty.toml"
install_config "${CONFIG_DIR}/starship/vscode.toml" "${HOME}/.config/starship/vscode.toml"
install_config "${CONFIG_DIR}/starship/default.toml" "${HOME}/.config/starship/default.toml"
append_managed_block "${CONFIG_DIR}/starship/bashrc.sh" "${HOME}/.bashrc" starship

done_msg 'Starship 与主题已安装到当前用户目录'
