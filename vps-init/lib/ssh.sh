#!/usr/bin/env bash

sshd_main=/etc/ssh/sshd_config
ssh_config=/etc/ssh/sshd_config.d/00-default.conf

valid_ssh_port() {
  [[ "$1" =~ ^[0-9]{5}$ && ! "$1" =~ [147] ]] && (( 10#$1 >= 49152 && 10#$1 <= 65535 ))
}

configured_port() {
  local port
  [[ -f "$ssh_config" ]] || return 1
  port="$(sed -nE 's/^[[:space:]]*Port[[:space:]]+([0-9]+).*/\1/ip' "$ssh_config" | head -n 1)"
  valid_ssh_port "$port" || return 1
  printf '%s\n' "$port"
}

generate_port() {
  local candidate listeners
  listeners="$(ss -H -ltn)" || return 1
  while true; do
    candidate=$((49152 + RANDOM % 16384))
    if valid_ssh_port "$candidate" && ! grep -q ":$candidate " <<< "$listeners"; then
      printf '%s\n' "$candidate"
      return
    fi
  done
}
