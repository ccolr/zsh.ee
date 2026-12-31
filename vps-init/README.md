# VPS 初始化

适用于 x86_64、apt、systemd 和 OpenSSH，主要面向 Debian 12 和 13。保留当前 SSH 会话，在另一个窗口测试新的登录方式。重复执行会覆盖同名配置文件，建议先备份。

```bash
# 在 VPS 上以 root 执行完整初始化
curl -fsSL https://zsh.ee/vps-init.sh | sh -s -- 18

# 以 root 打开模块菜单
curl -fsSL https://zsh.ee/vps-init.sh | sh

# 以普通用户执行完整初始化
curl -fsSL https://zsh.ee/vps-init.sh | sudo -H sh -s -- 18
```

Vercel 构建时自动打包，脚本从 `zsh.ee` 自动下载并校验本次发布的文件。原入口 `https://zsh.ee/vps-init/main-init.sh` 仍可用。交互输入由当前终端提供，无需手动上传文件。

## 完整流程

先选 `1` 线路机或 `2` 落地机。菜单最后一项 `18` 执行完整初始化。单独执行时将命令末尾的 `18` 换成对应编号。下表按完整流程的执行顺序排列。

| 编号 | 模块 | 自动执行的操作 |
| --- | --- | --- |
| 1 | locale | 配置 en_US.UTF-8 和 America/Los_Angeles |
| 12 | 用户、SSH、WireGuard | 选择或创建普通用户，修改两个账户的密码，配置公钥、wg0 和 SSH |
| 2 | UFW | 使用 SSH 模块的端口添加对应机型的规则，处理 ICMP，验证登录后启用 |
| 13 | Fail2ban | 根据 UFW 步骤保存的地址设置白名单，校验并启用 sshd 防护 |
| 14 | 系统调优 | 在 99-ip-forward.conf 开启 IPv4 转发，将终端交给 tcpfit，由你选择全部选项 |
| 5 | Realm | 安装并启用服务，端点保持注释，可自行编辑 /etc/realm/config.toml |
| 8 | Neovim | 安装 Neovim、lazy.nvim、插件和主题 |
| 11 | TERM_PROGRAM | 配置并校验 sudo 保留 TERM_PROGRAM |
| 10 | fzf、bat | 安装 fzf、fd、tree、bat 和 Catppuccin 主题，配置 Bash |
| 9 | Starship | 根据 TERM_PROGRAM 切换四套主题 |
| 7、6、3 | sing-box、Xray、Nginx | 安装并放置机型对应的模板，保持停止且禁用自启 |
| 4 | acme.sh | 安装 cron 和 acme.sh，显示本机公网 IPv4、IPv6，申请并安装证书 |
| 15 | logrotate | 配置 proxy-core 和 nginx，启用定时任务，强制轮转测试需确认 |
| 16 | 网络 | 仅通过 apt 安装 netplan.io 和 systemd-resolved |
| 17 | 同步用户配置 | 将 root 的 .config 和终端配置同步到所选普通用户 |

## 登录与防火墙

- 普通用户按本地 UID 范围和登录 shell 筛选。只有一个时直接复用，有多个时选择一个，没有时提示创建，默认名为 `otmno`。通过系统 `passwd` 交互修改两个密码。需要时可加入 sudo 组。
- 请在本地准备 SSH 密钥。没有有效公钥时需粘贴一行公钥。脚本只需要 SSH 和 WireGuard 的公钥，请勿输入私钥。Ghostty terminfo 和本地 SSH 的 `SendEnv TERM_PROGRAM` 自行处理。
- 初次配置 wg0 时生成并显示服务端公钥，按提示输入对端公钥和地址。若要主动连接其他服务器，可以继续添加 Peer。已有 `/etc/wireguard/wg0.conf` 会保留。完整流程只询问一遍 WG 地址，单独运行 UFW 时需重新输入。
- SSH 使用 `/etc/ssh/sshd_config.d/00-default.conf` 中的随机高位端口，首次生成后复用。若主配置中的 Port 或其他指令冲突，需先检查并处理。完整流程先准备规则，再重载 SSH，确认从 WG 新开窗口登录成功后启用 UFW。取消确认会恢复 SSH 配置，已完成的密码、WireGuard 和防火墙规则修改会保留。
- 脚本不会重置原有 UFW 规则。请检查 `ufw status verbose` 中是否有旧的公网放行规则。单独运行 Fail2ban 使用上次 UFW 保存的机型和地址。状态文件位于 `/var/lib/vps-init/`。

| 机型 | WireGuard UDP 62820 | 通过 wg0 访问 SSH | 其他新增入站规则 | Fail2ban 额外白名单 |
| --- | --- | --- | --- | --- |
| 线路机 | 限速 | 本地 Mac WG IP → 线路机 WG IP | TCP 80、443 | 本地 Mac WG IP |
| 落地机 | 仅线路机公网 IP，限速 | 线路机 WG IP → 落地机 WG IP | 线路机公网 IP → TCP 8443 | 线路机公网 IP |

## 手动完成服务配置

- sing-box 使用 `/etc/sing-box/config.json`，Xray 使用 `/usr/local/etc/xray/config.json`。请手动补全占位符。落地机 Xray 原文中 `routing.rules` 的 `user` 数组首项缺一个双引号，模板第 145 行按原文保留，需要在启动前修正。
- Nginx 使用官方稳定源。两种机型都安装 `nginx.conf` 和 `stream-conf.d/443-sni.conf`。线路机监听 443，落地机仅将两条外部监听改为 8443。落地机跳过网站配置。
- 线路机默认将 evacm 版本放在 `/etc/nginx/conf.d/main.conf` 和 `/etc/nginx/snippets/custom.*.conf`。两套完整版本分别保存在 `/etc/nginx/templates/evacm/` 和 `/etc/nginx/templates/AniGallery/`。切换时同时替换 main.conf 和两个 custom 文件，并使 snippets 文件名与模板引用的域名一致。
- acme.sh 首次安装会询问邮箱。看到出口地址后，请在 Cloudflare 放行并准备 DNS，随后输入 CF_Token、CF_Zone_ID 和域名。令牌隐藏输入，acme.sh 会为续期保存凭据。证书放在 `/etc/nginx/ssl/<域名>/` 下，分别为 cert.pem、key.pem、fullchain.pem。启动前请检查服务账户的证书读取权限。
- logrotate 按文档使用 `rotate 0`，强制测试会清空代理日志。网络模块只执行软件包安装，软件包自身的安装脚本仍可能改变系统的 DNS 设置。

## 终端配置同步

完整流程最后以普通用户身份解包 `/root/.config`，同步其实际主组，保留目标目录内其他文件。请留意 root 的整个配置目录都会复制，包括可能存在的凭据。仅向普通用户的 `.bashrc` 同步 nvim、starship、bat 和 fzf 的管理块，并同步 `.profile` 的 fzf 配置。其他内容保留，重新登录后生效。
