#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/module.sh"

ensure_bat
apt_install fd-find tree tmux

if [[ ! /usr/local/bin/fd -ef "$(command -v fdfind)" ]]; then
  ln -sfn "$(command -v fdfind)" /usr/local/bin/fd
fi

if [[ -x /usr/local/bin/fzf && -x /usr/local/bin/fzf-tmux && -x /usr/local/bin/fzf-preview.sh ]]; then
  skip "fzf 程序已安装"
else
  apt_install ca-certificates curl git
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
