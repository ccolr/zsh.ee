#!/usr/bin/env bash

sshd_main=/etc/ssh/sshd_config
ssh_config=/etc/ssh/sshd_config.d/00-default.conf

valid_ssh_port() {
  [[ "$1" =~ ^[0-9]{5}$ && ! "$1" =~ [147] ]] && (( 10#$1 >= 49152 && 10#$1 <= 65535 ))
}

configured_port() {
  local port
  [[ -f "$ssh_config" ]] || return 1
  port="$(awk '$1 == "Port" {print $2; exit}' "$ssh_config")"
  valid_ssh_port "$port" || return 1
  printf '%s\n' "$port"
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

reload_ssh() {
  if systemctl is-active --quiet ssh.socket; then
    systemctl daemon-reload && systemctl restart ssh.socket
  else
    systemctl reload ssh
  fi
}

copy_sshd_main() (
  # 只在写入期间解除原有的不可变属性，失败或回滚也要重新加锁。
  if (( main_immutable )); then
    chattr -i "$sshd_main" || exit 1
    trap 'chattr +i "$sshd_main" || exit 1' EXIT
  fi
  cat "$1" > "$sshd_main"
)

write_sshd_main() {
  until copy_sshd_main "$1"; do
    warn "无法写入 $sshd_main，尚未重载 SSH。请保留当前连接。"
    lsattr -d "$sshd_main" 2>/dev/null || true
    findmnt -no TARGET,VFS-OPTIONS -T "$sshd_main" 2>/dev/null || true
    confirm '处理写入限制后重试？选 N 将回滚并退出。' || die '已取消 SSH 切换'
  done
}

prepare_sshd_main() {
  local work="$1" settings
  # 主配置中的旧端口和单值指令交给模板管理。保留所有 AcceptEnv 行。
  awk '
    function keyword(line) {
      sub(/^[[:space:]]+/, "", line)
      sub(/[[:space:]=].*$/, "", line)
      line=tolower(line)
      if (line=="challengeresponseauthentication") return "kbdinteractiveauthentication"
      if (line=="keepalive") return "tcpkeepalive"
      return line
    }
    NR==FNR {
      key=keyword($0)
      if (key!="" && key !~ /^#/ && key!="acceptenv") managed[key]=1
      next
    }
    keyword($0) in managed { $0="# " $0 }
    { print }
  ' "$ssh_config" "$sshd_main" > "$work/main.next"
  if ! cmp -s "$sshd_main" "$work/main.next"; then
    write_sshd_main "$work/main.next"
    log "已注释 $sshd_main 中由 $ssh_config 接管的端口和单值指令"
  fi

  # 实际未加载本次端口时，只引入自己的文件，不启用目录内其他片段。
  if settings="$(sshd -T)" && ! grep -Fxq "port $ssh_port" <<< "$settings"; then
    log "在 $sshd_main 首行补入 Include $ssh_config"
    { printf 'Include %s\n' "$ssh_config"; cat "$work/main.next"; } > "$work/main.include"
    write_sshd_main "$work/main.include"
  fi
}

check_sshd() {
  local settings ports listeners
  sshd -t || return 1
  settings="$(sshd -T)" || return 1
  ports="$(awk '$1=="port" && !seen[$2]++ {print $2}' <<< "$settings")"
  listeners="$(awk '$1=="listenaddress" {print $2}' <<< "$settings")"
  if [[ "$ports" != "$ssh_port" ]] ||
      { [[ -n "$listeners" ]] && grep -Evq ":$ssh_port$" <<< "$listeners"; }; then
    printf 'SSH 端口冲突。预期 %s，sshd -T 返回 %s，监听地址 %s\n' \
      "$ssh_port" "${ports//$'\n'/, }" "${listeners//$'\n'/, }" >&2
    # 只显示端口相关的文件名、行号和指令，不输出其余调试信息。
    sshd -T -ddd 2>&1 >/dev/null | awk '
      tolower($0) ~ /:[0-9]+ setting (port|listenaddress)[ =]/ {
        sub(/^debug[0-9]+: /, ""); print
      }
    ' >&2
    return 1
  fi
  # Port 和监听地址已单独检查。其余指令逐项对照模板，保留 TERM_PROGRAM 的大小写。
  awk '
    NR==FNR { active[tolower($1), $2]=1; next }
    /^[[:space:]]*(#|$)/ { next }
    {
      sub(/^[[:space:]]+/, "")
      sub(/[[:space:]]*=[[:space:]]*/, " ")
      key=tolower($1)
      if (key!="port" && !((key, $2) in active)) {
        printf "sshd 未应用 %s %s，请检查其他配置片段和 Include 顺序。\n", $1, $2
        failed=1
      }
    }
    END { exit failed }
  ' - "$CONFIG_DIR/ssh/00-default.conf" <<< "$settings" >&2
}

switch_ssh() (
  tmp_dir="$(mktemp -d)"
  reload_attempted=0
  main_immutable=0
  if lsattr -d "$sshd_main" 2>/dev/null | grep -Eq '^[^[:space:]]*i'; then
    main_immutable=1
  fi
  restore_ssh() {
    local failed=0
    warn '正在恢复原来的 SSH 配置。'
    if [[ -f "$tmp_dir/original" ]]; then
      cmp -s "$tmp_dir/original" "$ssh_config" || cp -p "$tmp_dir/original" "$ssh_config" || failed=1
    else
      rm -f -- "$ssh_config" || failed=1
    fi
    if ! cmp -s "$tmp_dir/main.original" "$sshd_main"; then
      copy_sshd_main "$tmp_dir/main.original" || failed=1
    fi
    if (( failed )); then
      warn "SSH 配置未完全恢复，备份保留在 $tmp_dir。请保留当前连接，暂勿重载 SSH。" >&2
      return 1
    fi
    if (( reload_attempted )); then
      reload_ssh || warn '恢复后重载失败，请保留当前会话并检查 sshd'
    fi
    rm -rf -- "$tmp_dir"
  }

  trap 'rm -rf -- "$tmp_dir"' EXIT
  cp -p "$sshd_main" "$tmp_dir/main.original"
  if [[ -f "$ssh_config" ]]; then
    cp -p "$ssh_config" "$tmp_dir/original"
  fi
  trap restore_ssh EXIT
  sed "s/__SSH_PORT__/$ssh_port/" "$CONFIG_DIR/ssh/00-default.conf" > "$tmp_dir/new"
  install -D -m 0644 "$tmp_dir/new" "$ssh_config"
  log "正在应用并检查 SSH 配置…"
  prepare_sshd_main "$tmp_dir"
  until check_sshd; do
    warn 'SSH 配置检查失败，尚未重载 SSH。请保留当前会话，修正报错后重试。'
    confirm '是否重新检查？选 N 将恢复原 SSH 配置并退出。' || die '已取消 SSH 切换'
  done
  if [[ "${1:-}" == --with-ufw ]]; then
    show_module ufw
    prepare_ufw
  fi
  log "正在重载 SSH…"
  reload_attempted=1
  reload_ssh
  trap - EXIT
  rm -rf -- "$tmp_dir"
  if [[ "${1:-}" == --with-ufw ]]; then
    enable_ufw
  fi
)
