#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/lib/common.sh"
source "$SCRIPT_DIR/lib/users.sh"

require_root
if [[ -s "$STATE_DIR/ssh-user" ]]; then
  login_user="$(<"$STATE_DIR/ssh-user")"
  login_users | grep -Fx -- "$login_user" >/dev/null || die '上次的 SSH 用户已不存在'
else
  select_user
fi
[[ -d "$HOME/.config" ]] || die '缺少 /root/.config'
user_home="$(getent passwd "$login_user" | cut -d: -f6)"
if ! as_user test -d "$user_home/.config" || confirm "$user_home/.config 已存在，是否同步并覆盖同名文件？"; then
  tar -C "$HOME" -cf - .config | as_user tar --no-same-owner -C "$user_home" -xf -
  as_user chgrp -hR "$(id -gn "$login_user")" "$user_home/.config"
fi

sync_block() {
  local file="$1" name="$2"
  [[ -f "$HOME/$file" ]] || return 0
  grep -Fqx "# >>> vps-init: $name >>>" "$HOME/$file" || return 0
  if as_user grep -Fsqx "# >>> vps-init: $name >>>" "$user_home/$file"; then
    confirm "$user_home/$file 已有 $name 配置，是否覆盖该部分？" || return 0
  fi
  awk -v name="$name" '
    $0 == "# >>> vps-init: " name " >>>" {inside=1; next}
    $0 == "# <<< vps-init: " name " <<<" {inside=0}
    inside
  ' "$HOME/$file" | as_user bash -ec "$(declare -f die append_managed_block)"$'\n''
    append_managed_block - "$HOME/$1" "$2"
  ' bash "$file" "$name"
}

for block in nvim starship bat-theme fzf; do
  sync_block .bashrc "$block"
done
sync_block .profile fzf
if command -v bat >/dev/null; then
  as_user bat cache --build
fi
log "已同步 $login_user 的终端配置"
