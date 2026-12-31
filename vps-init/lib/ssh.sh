#!/usr/bin/env bash

ssh_config=/etc/ssh/sshd_config.d/00-default.conf
legacy_config=/etc/ssh/sshd_config.d/00_custom.conf

valid_ssh_port() {
  [[ "$1" =~ ^[0-9]{5}$ && ! "$1" =~ [147] ]] && (( 10#$1 >= 49152 && 10#$1 <= 65535 ))
}

configured_port() {
  local file port
  for file in "$ssh_config" "$legacy_config"; do
    [[ -f "$file" ]] || continue
    port="$(awk '$1 == "Port" {print $2; exit}' "$file")"
    if valid_ssh_port "$port"; then
      printf '%s\n' "$port"
      return
    fi
  done
  return 1
}

generate_port() {
  local candidate listeners
  listeners="$(ss -H -ltn | awk '{print $4}')"
  while true; do
    candidate=$((49152 + RANDOM % 16384))
    if valid_ssh_port "$candidate" && ! grep -q ":$candidate$" <<< "$listeners"; then
      printf '%s\n' "$candidate"
      return
    fi
  done
}

verify_login() {
  log "请保留当前连接，另开终端从 $peer_ip 验证公钥登录"
  log "ssh -o PasswordAuthentication=no -p $ssh_port ${login_user:-普通用户}@$server_ip"
  confirm '确认已通过 WireGuard 成功登录？' || die '未确认登录，停止切换'
}

reload_ssh() {
  if systemctl is-active --quiet ssh.socket; then
    systemctl daemon-reload && systemctl restart ssh.socket
  else
    systemctl reload ssh
  fi
}

check_sshd() {
  local settings option
  sshd -t
  settings="$(sshd -T)"
  [[ "$(awk '$1=="port" {print $2}' <<< "$settings")" == "$ssh_port" ]] ||
    die 'sshd 的实际端口不匹配，请检查主配置的 Port、Include 及其他配置片段。'
  for option in 'permitrootlogin no' 'pubkeyauthentication yes' \
                'passwordauthentication no' 'kbdinteractiveauthentication no'; do
    grep -Fxq "$option" <<< "$settings" || die "sshd 未应用 $option，请检查主配置。"
  done
}

switch_ssh() (
  tmp_dir="$(mktemp -d)"
  restore_ssh() {
    log '正在恢复原来的 SSH 配置'
    if [[ -f "$tmp_dir/original" ]]; then
      cp -p "$tmp_dir/original" "$ssh_config"
    else
      rm -f -- "$ssh_config"
    fi
    if [[ -f "$tmp_dir/legacy" ]]; then
      mv "$tmp_dir/legacy" "$legacy_config"
    fi
    reload_ssh || log '恢复后重载失败，请保留当前会话并检查 sshd'
    rm -rf -- "$tmp_dir"
  }

  if [[ -f "$ssh_config" ]]; then
    cp -p "$ssh_config" "$tmp_dir/original"
  fi
  trap restore_ssh EXIT
  # 仅迁移本项目旧版生成的配置，保留用户改动过的文件。
  if [[ -f "$legacy_config" ]] && cmp -s \
      <(sed '/^KbdInteractiveAuthentication /d' "$CONFIG_DIR/ssh/00-default.conf") \
      <(sed 's/^Port [0-9]*$/Port __SSH_PORT__/' "$legacy_config"); then
    mv "$legacy_config" "$tmp_dir/legacy"
  fi
  sed "s/__SSH_PORT__/$ssh_port/" "$CONFIG_DIR/ssh/00-default.conf" > "$tmp_dir/new"
  install_config "$tmp_dir/new" "$ssh_config"
  check_sshd
  reload_ssh
  verify_login
  trap - EXIT
  rm -rf -- "$tmp_dir"
)
