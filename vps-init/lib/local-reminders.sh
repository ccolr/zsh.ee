#!/usr/bin/env bash

show_local_reminders() {
  local user='' port address alias_name=my-vps role='' mac_ip='' public_key
  if [[ -s "$STATE_DIR/ssh-user" ]]; then
    user="$(<"$STATE_DIR/ssh-user")"
  fi
  port="$(configured_port)" || port='<SSH端口>'
  # 多个地址时不猜测 SSH 目的地址。
  address="$(ip -o -4 addr show dev wg0 2>/dev/null | awk '{split($4,a,"/"); print a[1]}')" || address=''
  if [[ "$address" =~ ^[0-9]+(\.[0-9]+){3}$ ]]; then
    alias_name="vps-${address//./-}"
  else
    address='<本机WG地址>'
  fi

  printf '\n'
  done_msg "$(role_name) · 本次操作已完成"
  heading '本地配置清单'
  log '请保留当前 SSH 连接，以下命令需手动执行。'
  if [[ "$VPS_ROLE" == line ]]; then
    if [[ -s "$STATE_DIR/ufw" ]]; then
      read -r role mac_ip < "$STATE_DIR/ufw" || role=''
    fi
    [[ "$role" == line ]] || mac_ip=''
    public_key="$(wg show wg0 public-key 2>/dev/null)" || public_key=''
    cat <<EOF

1. WireGuard 与 Surge  ·  Mac
   缺少工具时运行 brew install wireguard-tools，沿用已配对的客户端密钥。
   在 Surge 的 WG.Proxy 中核对以下参数
   self-ip = ${mac_ip:-<Mac的WG地址>}
   mtu = 1280
   peer = (public-key = ${public_key:-<线路机公钥>}, allowed-ips = "$address/32", endpoint = <线路机域名>:62820, keepalive = 20)
   确认 WG 网段的 IP-CIDR 规则指向 🔐 WG.Proxy。
EOF
  else
    cat <<'EOF'

1. WireGuard 与 Surge  ·  Mac
   确认 Mac 已通过 Surge 连到线路机。使用线路机的 SSH 别名跳转到落地机。
EOF
  fi

  cat <<EOF

2. SSH  ·  Mac 的 ~/.ssh/config
   请替换尖括号内的内容，已有条目直接更新。

Host $alias_name
    HostName $address
    User ${user:-<普通用户名>}
    Port $port
    IdentityFile ~/.ssh/id_ed25519_<服务器名>
EOF
  if [[ "$VPS_ROLE" == exit ]]; then
    printf '    ProxyJump <线路机SSH别名>\n'
  fi
  cat <<EOF

Host *
    SendEnv TERM_PROGRAM

3. Ghostty terminfo  ·  仅在缺失时安装
   在 Mac 新开 Ghostty 窗口，运行 ssh $alias_name
   在 VPS 普通用户下检查
     echo "\$TERM"
     infocmp xterm-ghostty
   若 TERM 为 xterm-ghostty 且找不到描述，在 Mac 的 Ghostty 中运行
     infocmp -x xterm-ghostty | ssh $alias_name 'tic -x -'
   再回到 VPS 普通用户下安装到系统目录
     infocmp -x xterm-ghostty | sudo tic -x -o /usr/share/terminfo -

4. 终端变量与字体
   重新登录后运行 echo "\$TERM_PROGRAM"，再用 sudo -i 切换到 root 后复查。
   若 Neovim 或 Starship 图标显示异常，请在 Mac 终端中选用 Nerd Font。
EOF
}
