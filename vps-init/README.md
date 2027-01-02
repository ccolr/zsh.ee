# VPS 初始化

适用于 x86_64、apt、systemd 和 OpenSSH，主要面向 Debian 12 和 13。请保留当前 SSH 会话。建议先备份已有配置。

```bash
# 在 VPS 上以 root 执行完整初始化
curl -fsSL https://zsh.ee/vps-init.sh | sh -s -- 20

# 以 root 打开模块菜单
curl -fsSL https://zsh.ee/vps-init.sh | sh

# 以普通用户执行完整初始化
curl -fsSL https://zsh.ee/vps-init.sh | sudo -H sh -s -- 20
```

Vercel 构建时自动打包，脚本从 `zsh.ee` 自动下载并校验本次发布的文件。原入口 `https://zsh.ee/vps-init/main-init.sh` 仍可用。交互输入由当前终端提供，无需手动上传文件。

再次执行时，已安装的软件包和程序跳过安装。**除 WireGuard 外，所选模块的同名配置文件、规则和终端配置块直接替换。** 手动修改过的 Realm、sing-box、Xray 和 Nginx 配置也会被相应模板覆盖。新建普通用户时由 `adduser` 提示设置密码。已有普通用户和 root 仍分别询问是否修改密码。

## 完整流程

菜单选项只接受数字。确认时输入 `y`、`Y`、`yes` 或 `YES` 表示同意，输入 `n`、`N` 或直接回车表示否，其他输入会重新询问。

完整初始化先选 `1` 线路机或 `2` 落地机。打开菜单时先选模块，单项只有 3、4、13、14、15 询问机型。菜单按《VPS初始化流程》排序，跳过在本地完成的 Ghostty terminfo，剩余步骤从 1 连续编号。单独执行时将命令末尾的 `20` 换成对应编号。

| 编号 | 模块 | 自动执行的操作 |
| --- | --- | --- |
| 1 | locale | 配置 en_US.UTF-8 和 America/Los_Angeles |
| 2 | SSH 防护 | 选择或创建普通用户，新用户创建时设置密码，已有账户可选改密，配置公钥和 SSH |
| 3 | WireGuard | 新建 wg0.conf，或选择保留、覆盖、追加 Peer |
| 4 | UFW | 清空旧规则，按机型和 SSH 端口重建规则，处理 ICMP 并启用 |
| 5 | Fail2ban | 将 wg0.conf 中的 Peer IPv4 加入白名单，校验并启用 sshd 防护 |
| 6 | 系统调优 | 开启 IPv4 转发，选择 tcpfit 自动调优或按文档写入手动调优参数 |
| 7 | Realm | 安装并启用服务，端点保持注释，可自行编辑 /etc/realm/config.toml |
| 8 | Neovim | 安装 Neovim、lazy.nvim、插件和主题 |
| 9 | TERM_PROGRAM | 配置并校验 sudo 保留 TERM_PROGRAM |
| 10 | fzf | 安装 fzf、fd、tree、bat，配置 Bash 集成 |
| 11 | bat 主题 | 安装四套 Catppuccin 主题，重建缓存并配置主题切换 |
| 12 | Starship | 根据 TERM_PROGRAM 切换四套主题 |
| 13 | sing-box | 运行官方安装脚本，写入对应机型的配置模板并设置日志权限 |
| 14 | Xray | 运行官方安装脚本，写入对应机型的配置模板并设置日志权限 |
| 15 | Nginx | 确认候选版本来自 nginx.org 后安装，线路机选择 evacm 或 AniGallery，落地机跳过网站配置 |
| 16 | acme.sh | 安装 cron 和 acme.sh，显示本机公网 IPv4、IPv6，申请并安装证书 |
| 17 | logrotate | 配置 proxy-core 和 nginx，启用定时任务，强制轮转测试需确认 |
| 18 | 网络重构 | 仅通过 apt 安装 netplan.io 和 systemd-resolved |
| 19 | 同步用户配置 | 将 root 的 .config 和终端配置同步到所选普通用户 |
| 20 | 完整初始化 | 按上表顺序执行全部 19 个模块 |

单项执行结束即退出。只有完整初始化成功后才会显示 Mac 端的 WireGuard、Surge、SSH、Ghostty terminfo 和字体检查提示。请核对 SSH 私钥路径，替换示例中的尖括号内容。落地机的 `ProxyJump` 使用已配置的线路机 SSH 别名。提示中的命令需要手动执行。

## 登录与防火墙

- SSH 仅保留 `/etc/ssh/sshd_config.d/00-default.conf`，直接删除同目录其他普通文件和符号链接。已有端口符合 49152–65535 且不含 1、4、7 时复用，否则生成新端口。主配置中由模板接管的单值指令会被注释，所有 `AcceptEnv` 行保持原样。脚本不添加 Include，不改写指令别名。
- SSH 配置写入后运行 `sshd -t`，通过后启用并重启 SSH。检查失败会停止，已写入的内容不会自动恢复。请保留当前连接，特别是已有防火墙限制 SSH 端口时。
- 普通用户只有一个时直接复用，有多个时选择一个，没有时提示创建，用户名默认 `otmno`。新用户由 `adduser` 提示设置密码。已有普通用户和 root 由你决定是否改密。请在本地准备 SSH 和 WireGuard 公钥。
- 已有 `/etc/wireguard/wg0.conf` 时会原样显示，**包含私钥，请勿分享终端输出**。选 `1` 直接跳过，保留文件和服务状态，选 `2` 复用服务端私钥并覆盖配置，选 `3` 在原文件末尾追加 Peer。追加时客户端的 Endpoint 可留空。所有 Peer 输入完毕后才写入配置，公钥或 WG IPv4 重复时重新输入。写入后重启 wg0，可能中断当前连接。
- UFW 和 Fail2ban 无论单独执行还是完整初始化，都直接读取 `/etc/wireguard/wg0.conf`。本机地址取 `[Interface]` 的第一个 IPv4。来源取所有 `[Peer]` 的 `AllowedIPs` 中的 IPv4 单机地址（`/32` 或无掩码），按出现顺序去重，排除本机地址、IPv6 和整段路由。缺少配置、本机 IPv4 或有效来源时，脚本会在清空规则或覆盖白名单前停止。
- UFW 为每个来源生成一条 SSH 规则，放在其他端口规则之后。落地机仍需输入线路机公网 IP 和名称。Fail2ban 的 `ignoreip` 保留回环地址，再加入同一组来源。单独运行 Fail2ban 无需从 UFW 反查地址。
- 单独运行 WireGuard 只改 WireGuard。修改 Peer 后，分别运行 4 和 5 更新防火墙和白名单，或运行完整流程。
- 完整流程只在内存中传递用户名和 SSH 端口，不读写状态文件。

| 机型 | UFW 规则顺序 |
| --- | --- |
| 线路机 | 80/tcp、443/tcp、62820/udp、所有 wg0 SSH 规则 |
| 落地机 | 8443/tcp、62820/udp、所有 wg0 SSH 规则。前两项仅允许线路机公网 IP |

## 系统调优

单独运行模块 6 或执行完整流程时，都需要选择调优方式。两种方式都会写入并应用 `/etc/sysctl.d/99-ip-forward.conf`。

1. **tcpfit 自动调优**。下载并运行 tcpfit，由你在终端里选择脚本内的选项。若之前用过手动方案，启动 tcpfit 前会将 `99-opt.conf` 改名为 `99-opt.conf.bak`。需要恢复时请手动改回原文件名。
2. **手动调优**。按流程文档将 BBR、TCP Fast Open 和 TCP 缓冲区参数写入 `/etc/sysctl.d/99-opt.conf`，并用 `sysctl -p` 立即应用。此选项不下载或运行 tcpfit，也不会删除 tcpfit 之前生成的文件。

## 手动完成服务配置

sing-box、Xray 和 Nginx 的安装后状态由官方安装脚本或软件包决定。初始化脚本不会额外操作这三个服务，也不会覆盖官方服务文件。已经安装的程序继续跳过安装，仍会写入所选机型的配置模板。

- sing-box 使用 `/etc/sing-box/config.json`，Xray 使用 `/usr/local/etc/xray/config.json`。请手动补全占位符。落地机 Xray 原文中 `routing.rules` 的 `user` 数组首项缺一个双引号，模板第 145 行按原文保留，需要在启动前修正。
- Nginx 仅配置 Debian 12 和 13 的 nginx.org 官方稳定源。首次安装前显示 `apt-cache policy nginx`，确认后才安装。选择否会跳过当前模块。两种机型都安装 `nginx.conf` 和 `stream-conf.d/443-sni.conf`。线路机监听 443，落地机仅将两条外部监听改为 8443。落地机跳过网站配置。
- 线路机确认 Nginx 已安装后，再选择 `1` evacm 或 `2` AniGallery，无默认选项。脚本将所选版本写入 `/etc/nginx/conf.d/main.conf` 和 `/etc/nginx/snippets/` 下的 `custom.eva.cm.conf`、`custom.cco.moe.conf`。脚本删除 `/etc/nginx/conf.d/default.conf`，只写入所选网站的文件。启动前请手动补全占位符，确保 snippets 文件名与模板中的引用一致。
- acme.sh 首次安装会询问邮箱。脚本先显示公网 IPv4 和 IPv6，方便在 Cloudflare 放行并准备 DNS。随后输入域名、CF_Token 和 CF_Zone_ID。令牌隐藏输入，acme.sh 会为续期保存凭据。每次都会重新申请，成功后直接覆盖 `/etc/nginx/ssl/<域名>/` 下的 cert.pem、key.pem、fullchain.pem。启动前请检查服务账户的证书读取权限。
- logrotate 按文档使用 `rotate 0`，强制测试会清空代理日志。网络模块只执行软件包安装，软件包自身的安装脚本仍可能改变系统的 DNS 设置。

## 终端配置同步

完整流程最后以普通用户身份解包 `/root/.config`，由普通用户写入同名文件，保留目标目录内其他文件及所属组。请留意 root 的整个配置目录都会复制，包括可能存在的凭据。仅向普通用户的 `.bashrc` 同步 nvim、starship、bat 和 fzf 的管理块，并同步 `.profile` 的 fzf 配置。已有配置块原位替换，缺少时追加。标记不成对、重复、倒序或嵌套时停止处理并提示文件和配置块名称。其他内容保留，重新登录后生效。
