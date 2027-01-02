#!/usr/bin/env bash

login_users() {
  local min=1000 max=60000 key value rest user uid shell
  while read -r key value rest; do
    case "$key" in
      UID_MIN) min="$value" ;;
      UID_MAX) max="$value" ;;
    esac
  done < /etc/login.defs
  while IFS=: read -r user _ uid _ _ _ shell; do
    (( uid >= min && uid <= max && uid != 0 && uid != 65534 )) || continue
    case "$shell" in */false|*/nologin|*/sync|*/halt|*/shutdown) continue ;; esac
    echo "$user"
  done < /etc/passwd
}

select_user() {
  local users=() name
  mapfile -t users < <(login_users)
  case "${#users[@]}" in
    0)
      [[ "${1:-}" == create ]] || die '没有可同步的普通用户，请先运行 SSH 模块。'
      ask '请输入新用户的用户名（直接回车使用 otmno）' login_user || die '输入中断'
      login_user="${login_user:-otmno}"
      [[ "$login_user" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || die '用户名格式无效'
      adduser "$login_user"
      created_user=1
      ;;
    1) login_user="${users[0]}" ;;
    *)
      for name in "${!users[@]}"; do printf '  %d  %s\n' "$((name+1))" "${users[name]}"; done
      while true; do
        ask '选择普通用户编号' name || die '输入中断'
        if [[ "$name" =~ ^[1-9][0-9]*$ ]] && (( name <= ${#users[@]} )); then
          login_user="${users[name-1]}"
          break
        fi
        warn '请输入有效的用户编号。'
      done
      ;;
  esac
  log "普通用户  $login_user"
}

# 以目标用户身份写入家目录，避免 root 跟随用户控制的链接。
as_user() {
  runuser -u "$login_user" -- "$@"
}

configure_user() {
  local key created_user=0
  log "用户与密码"
  select_user create
  if ! id -nG "$login_user" | tr ' ' '\n' | grep -qx sudo &&
      confirm "是否将 $login_user 加入 sudo 组？"; then
    usermod -aG sudo "$login_user"
  fi
  if (( ! created_user )) && confirm "是否修改 $login_user 的密码？"; then passwd "$login_user"; fi
  if confirm '是否修改 root 的密码？'; then passwd root; fi

  as_user bash -ec '
    umask 077
    mkdir -p "$HOME/.ssh"
    chmod 700 "$HOME/.ssh"
    touch "$HOME/.ssh/authorized_keys"
    chmod 600 "$HOME/.ssh/authorized_keys"
  '
  log "SSH 公钥"
  if ! as_user bash -c 'ssh-keygen -lf "$HOME/.ssh/authorized_keys"' ||
      confirm '已有 SSH 公钥，是否再添加一把？'; then
    while true; do
      ask "粘贴 $login_user 的 SSH 公钥（单行）" key
      if ssh-keygen -lf - <<< "$key"; then
        printf '%s\n' "$key" | as_user bash -ec '
          file="$HOME/.ssh/authorized_keys"
          if [[ -s "$file" && -n "$(tail -c 1 "$file")" ]]; then echo >> "$file"; fi
          cat >> "$file"
        '
        break
      fi
      warn '公钥无效，请重新粘贴。'
    done
  fi
}
