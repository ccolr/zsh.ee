#!/usr/bin/env bash

# 仅处理 INPUT 的指定 ICMP 类型，不改动转发规则和其他控制报文。
drop_echo() {
  local file="$1" rule="$2" pattern
  pattern="${rule% -j DROP}"
  if grep -q "^$pattern -j " "$file"; then
    # 原位替换第一条匹配规则，移除后续同类重复项。
    sed -i -e "0,/^$pattern -j /{s|^$pattern -j .*$|$rule|;b;}" \
           -e "/^$pattern -j /d" "$file"
  else
    sed -i "0,/^-A /s|^-A |$rule\\n-A |" "$file"
  fi
  grep -Fxq -- "$rule" "$file" || die "未能写入 $file 的 ICMP 规则"
}

prepare_ufw() {
  local line_ip line_name answer source_ip ssh_comment='ssh.WireGuard'
  local ssh_sources=("$peer_ip")
  if [[ "$VPS_ROLE" == exit ]]; then
    read_ip line_ip '线路机公网 IP'
    ask '线路机名称（用于规则备注）' line_name
    [[ -n "$line_name" && "$line_name" != *"'"* ]] || die '线路机名称无效'
    ssh_comment+=".$line_name"
  fi

  # 先收齐输入，避免重置后停在交互提示上。
  log "SSH — WireGuard  $peer_ip → $server_ip:$ssh_port"
  while true; do
    ask '继续添加 SSH — WireGuard 规则？[y/n]' answer || die '输入中断'
    case "$answer" in
      y|Y)
        read_ip source_ip '下一条规则的来源 WG IPv4' 4
        ssh_sources+=("$source_ip")
        log "SSH — WireGuard  $source_ip → $server_ip:$ssh_port"
        ;;
      n|N) break ;;
      *) warn '请输入 y/Y 继续添加，或输入 n/N 结束。' ;;
    esac
  done

  warn "即将清空 UFW 旧规则，按$(role_name)配置重建。"
  ufw --force reset
  rm -f -- "$STATE_DIR/ufw"
  if [[ "$VPS_ROLE" == line ]]; then
    trusted_ip="$peer_ip"
    ufw allow 80/tcp
    ufw allow 443/tcp
    ufw limit in 62820/udp comment 'WireGuard'
  else
    trusted_ip="$line_ip"
    ufw allow in from "$line_ip" to any port 8443 proto tcp comment "https.$line_name"
    ufw limit in from "$line_ip" to any port 62820 proto udp comment "WireGuard.$line_name"
  fi
  for source_ip in "${ssh_sources[@]}"; do
    ufw limit in on wg0 from "$source_ip" to "$server_ip" port "$ssh_port" proto tcp comment "$ssh_comment"
  done

  drop_echo /etc/ufw/before.rules '-A ufw-before-input -p icmp --icmp-type echo-request -j DROP'
  drop_echo /etc/ufw/before6.rules '-A ufw6-before-input -p icmpv6 --icmpv6-type echo-reply -j DROP'
  drop_echo /etc/ufw/before6.rules '-A ufw6-before-input -p icmpv6 --icmpv6-type echo-request -j DROP'
}

enable_ufw() {
  log "正在启用 UFW…"
  ufw --force enable
  ufw reload
  ufw status verbose
  install -d -m 0700 "$STATE_DIR"
  printf '%s %s\n' "$VPS_ROLE" "$trusted_ip" > "$STATE_DIR/ufw"
  done_msg "UFW 已启用  ·  Fail2ban 白名单 $trusted_ip"
}
