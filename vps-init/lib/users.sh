#!/usr/bin/env bash

login_users() {
  local min max
  min="$(awk '$1=="UID_MIN" {print $2; exit}' /etc/login.defs)"
  max="$(awk '$1=="UID_MAX" {print $2; exit}' /etc/login.defs)"
  awk -F: -v min="${min:-1000}" -v max="${max:-60000}" '
    $3 >= min && $3 <= max && $3 != 0 && $3 != 65534 &&
    $7 !~ /\/(false|nologin|sync|halt|shutdown)$/ {print $1}
  ' /etc/passwd
}

select_user() {
  local users=() name
  mapfile -t users < <(login_users)
  case "${#users[@]}" in
    0)
      [[ "${1:-}" == create ]] || die '没有可同步的普通用户，请先运行 SSH 模块。'
      read -r -p '没有普通用户，请输入新用户名 [otmno] > ' login_user
      login_user="${login_user:-otmno}"
      [[ "$login_user" =~ ^[a-z_][a-z0-9_-]{0,31}$ ]] || die '用户名格式无效'
      if adduser --help 2>&1 | grep -F -- '--comment' >/dev/null; then
        adduser --disabled-password --comment '' "$login_user"
      else
        adduser --disabled-password --gecos '' "$login_user"
      fi
      ;;
    1) login_user="${users[0]}" ;;
    *)
      PS3='请选择普通用户的编号 > '
      select name in "${users[@]}"; do
        if [[ -n "$name" ]]; then
          login_user="$name"
          break
        fi
      done
      [[ -n "${login_user:-}" ]] || die '未选择普通用户'
      ;;
  esac
  log "使用普通用户 $login_user"
}

# 以目标用户身份写入家目录，避免 root 跟随用户控制的链接。
as_user() {
  runuser -u "$login_user" -- "$@"
}

configure_user() {
  local key
  select_user create
  if ! id -nG "$login_user" | tr ' ' '\n' | grep -qx sudo &&
      confirm "是否将 $login_user 加入 sudo 组？"; then
    usermod -aG sudo "$login_user"
  fi
  if confirm "是否修改 $login_user 的密码？"; then passwd "$login_user"; fi
  if confirm '是否修改 root 的密码？'; then passwd root; fi

  as_user bash -ec '
    umask 077
    mkdir -p "$HOME/.ssh"
    chmod 700 "$HOME/.ssh"
    touch "$HOME/.ssh/authorized_keys"
    chmod 600 "$HOME/.ssh/authorized_keys"
  '
  if ! as_user bash -c 'ssh-keygen -lf "$HOME/.ssh/authorized_keys"' ||
      confirm '已有 SSH 公钥，是否再添加一把？'; then
    while true; do
      read -r -p "请粘贴 $login_user 的 SSH 公钥（单行）> " key
      if ssh-keygen -lf - <<< "$key"; then
        printf '%s\n' "$key" | as_user bash -ec '
          file="$HOME/.ssh/authorized_keys"
          if [[ -s "$file" && -n "$(tail -c 1 "$file")" ]]; then echo >> "$file"; fi
          cat >> "$file"
        '
        break
      fi
      log '无效公钥，请重新输入'
    done
  fi
}
