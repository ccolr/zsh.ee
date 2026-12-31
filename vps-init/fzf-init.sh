#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root
apt_install bat ca-certificates curl fd-find git tree tmux

ln -sfn "$(command -v fdfind)" /usr/local/bin/fd
ln -sfn "$(command -v batcat)" /usr/local/bin/bat

if [[ -d "${HOME}/.fzf/.git" ]]; then
  git -C "${HOME}/.fzf" pull --ff-only
else
  git clone --depth 1 https://github.com/junegunn/fzf.git "${HOME}/.fzf"
fi
"${HOME}/.fzf/install" --bin
for tool in fzf fzf-tmux fzf-preview.sh; do
  install -m 0755 "${HOME}/.fzf/bin/$tool" "/usr/local/bin/$tool"
done

append_managed_block "${CONFIG_DIR}/fzf/bashrc.sh" "${HOME}/.bashrc" fzf
append_managed_block "${CONFIG_DIR}/fzf/profile.sh" "${HOME}/.profile" fzf

log 'fzf、fd、bat、tree 与 Bash 集成已安装'
