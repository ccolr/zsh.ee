#!/usr/bin/env bash

# 仅处理 INPUT 的指定 ICMP 类型，不改动转发规则和其他控制报文。
drop_echo() {
  local file="$1" rule="$2" pattern
  pattern="${rule% -j DROP}"
  if grep -Fq -- "$pattern -j " "$file"; then
    sed -i "s|^$pattern -j ACCEPT.*$|$rule|" "$file"
  else
    sed -i "0,/^-A /s|^-A |$rule\\n-A |" "$file"
  fi
  grep -Fxq -- "$rule" "$file" || die "未能写入 $file 的 ICMP 规则"
}

prepare_ufw() {
  local line_ip line_name
  if [[ "$VPS_ROLE" == exit ]]; then
    read_ip line_ip '请输入线路机的公网 IP'
    read -r -p '请输入线路机名称（用于规则备注）> ' line_name
    [[ -n "$line_name" && "$line_name" != *"'"* ]] || die '线路机名称无效'
  fi

  # 先收齐输入，避免重置后停在交互提示上。
  ufw --force reset
  rm -f -- "$STATE_DIR/ufw"
  if [[ "$VPS_ROLE" == line ]]; then
    trusted_ip="$peer_ip"
    ufw limit in 62820/udp comment 'WireGuard'
    ufw limit in on wg0 from "$peer_ip" to "$server_ip" port "$ssh_port" proto tcp comment 'ssh.WireGuard'
    ufw allow 80/tcp
    ufw allow 443/tcp
  else
    trusted_ip="$line_ip"
    ufw limit in from "$line_ip" to any port 62820 proto udp comment "WireGuard.$line_name"
    ufw limit in on wg0 from "$peer_ip" to "$server_ip" port "$ssh_port" proto tcp comment "ssh.WireGuard.$line_name"
    ufw allow in from "$line_ip" to any port 8443 proto tcp comment "https.$line_name"
  fi

  drop_echo /etc/ufw/before.rules '-A ufw-before-input -p icmp --icmp-type echo-request -j DROP'
  drop_echo /etc/ufw/before6.rules '-A ufw6-before-input -p icmpv6 --icmpv6-type echo-reply -j DROP'
  drop_echo /etc/ufw/before6.rules '-A ufw6-before-input -p icmpv6 --icmpv6-type echo-request -j DROP'
}

enable_ufw() {
  ufw --force enable
  ufw reload
  ufw status verbose
  install -d -m 0700 "$STATE_DIR"
  printf '%s %s\n' "$VPS_ROLE" "$trusted_ip" > "$STATE_DIR/ufw"
}
