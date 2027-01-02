#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/module.sh"
source "$SCRIPT_DIR/lib/users.sh"

[[ -d "$HOME/.config" ]] || die '缺少 /root/.config'
[[ -n "${login_user:-}" ]] || select_user
user_home="$(getent passwd "$login_user" | cut -d: -f6)"
log "同步目标  $login_user  ·  $user_home"
tar -C "$HOME" -cf - .config | as_user tar --no-same-owner -C "$user_home" -xf -

sync_block() {
  local file="$1" name="$2" body
  [[ -f "$HOME/$file" ]] || return 0
  body="$(sed -n "/^# >>> vps-init: $name >>>$/,/^# <<< vps-init: $name <<<$/p" "$HOME/$file" | sed '1d;$d')"
  [[ -n "$body" ]] || return 0
  as_user bash -s -- "$user_home/$file" "$name" "$body" < "$PROJECT_DIR/lib/shell-block.sh"
}

for block in nvim fzf bat-theme starship; do
  sync_block .bashrc "$block"
done
sync_block .profile fzf
if command -v bat >/dev/null; then
  as_user bat cache --build
fi
done_msg "$login_user 的终端配置处理完毕"
