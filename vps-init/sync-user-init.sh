#!/usr/bin/env bash
set -Eeuo pipefail

source "$(dirname -- "${BASH_SOURCE[0]}")/lib/module.sh" sync-user
source "$SCRIPT_DIR/lib/users.sh"

[[ -d "$HOME/.config" ]] || die '缺少 /root/.config'
[[ -n "${login_user:-}" ]] || select_user
user_home="$(getent passwd "$login_user" | cut -d: -f6)"
log "同步目标  $login_user  ·  $user_home"
tar -C "$HOME" -cf - .config | as_user tar --no-same-owner -C "$user_home" -xf -

sync_block() {
  local file="$1" name="$2" body
  body="$(bash "$SCRIPT_DIR/lib/shell-block.sh" "$HOME/$file" "$name")"
  [[ -n "$body" ]] || return 0
  as_user bash -s -- "$user_home/$file" "$name" "$body" < "$SCRIPT_DIR/lib/shell-block.sh"
}

for block in nvim fzf bat-theme starship; do
  sync_block .bashrc "$block"
done
sync_block .profile fzf
if command -v bat >/dev/null; then
  as_user bat cache --build
fi
done_msg "$login_user 的终端配置处理完毕"
