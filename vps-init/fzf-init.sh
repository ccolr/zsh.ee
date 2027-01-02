#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib/common.sh
source "${SCRIPT_DIR}/lib/common.sh"

require_root
show_module
apt_install bat ca-certificates curl fd-find git tree tmux

if [[ ! /usr/local/bin/fd -ef "$(command -v fdfind)" ]] && allow_write /usr/local/bin/fd; then
  ln -sfn "$(command -v fdfind)" /usr/local/bin/fd
fi
if [[ ! /usr/local/bin/bat -ef "$(command -v batcat)" ]] && allow_write /usr/local/bin/bat; then
  ln -sfn "$(command -v batcat)" /usr/local/bin/bat
fi

if [[ -x /usr/local/bin/fzf && -x /usr/local/bin/fzf-tmux && -x /usr/local/bin/fzf-preview.sh ]]; then
  skip "fzf 程序已安装"
else
  if [[ -d "${HOME}/.fzf/.git" ]]; then
    git -C "${HOME}/.fzf" pull --ff-only
  else
    git clone --depth 1 https://github.com/junegunn/fzf.git "${HOME}/.fzf"
  fi
  "${HOME}/.fzf/install" --bin
  for tool in fzf fzf-tmux fzf-preview.sh; do
    [[ ! -x "/usr/local/bin/$tool" ]] || continue
    install -m 0755 "${HOME}/.fzf/bin/$tool" "/usr/local/bin/$tool"
  done
fi

append_managed_block "${CONFIG_DIR}/fzf/bashrc.sh" "${HOME}/.bashrc" fzf
append_managed_block "${CONFIG_DIR}/fzf/profile.sh" "${HOME}/.profile" fzf

done_msg 'fzf、fd、bat、tree 与 Bash 集成已安装'
