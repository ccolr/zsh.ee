# VPS 初始化

适用于 x86_64、apt、systemd 和 OpenSSH，主要面向 Debian 12 和 13。请保留当前 SSH 会话。建议先备份已有配置。

```bash
# 在 VPS 上以 root 执行完整初始化
curl -fsSL https://zsh.ee/vps-init.sh | sh -s -- 19

# 以 root 打开模块菜单
curl -fsSL https://zsh.ee/vps-init.sh | sh

# 以普通用户执行完整初始化
curl -fsSL https://zsh.ee/vps-init.sh | sudo -H sh -s -- 19
```

Vercel 构建时自动打包，脚本从 `zsh.ee` 自动下载并校验本次发布的文件。原入口 `https://zsh.ee/vps-init/main-init.sh` 仍可用。交互输入由当前终端提供，无需手动上传文件。

再次执行时，已安装的软件包和程序跳过安装。**所选模块的同名配置文件、规则和终端配置块直接替换，不再询问。** 手动修改过的 Realm、sing-box、Xray 和 Nginx 配置也会被相应模板覆盖。新建普通用户时由 `adduser` 提示设置密码。已有普通用户和 root 仍分别询问是否修改密码。

## 完整流程

先选 `1` 线路机或 `2` 落地机。菜单按《VPS初始化流程》排序，跳过在本地完成的 Ghostty terminfo，剩余步骤从 1 连续编号。单独执行时将命令末尾的 `19` 换成对应编号。

| 编号 | 模块 | 自动执行的操作 |
| --- | --- | --- |
| 1 | locale | 配置 en_US.UTF-8 和 America/Los_Angeles |
| 2 | SSH 防护 | 选择或创建普通用户，新用户创建时设置密码，已有账户可选改密，配置公钥、wg0 和 SSH |
| 3 | UFW | 单独运行时先重建 wg0。清空旧规则，按机型和 SSH 端口重建规则，处理 ICMP 并启用 |
| 4 | Fail2ban | 根据 UFW 步骤保存的地址设置白名单，校验并启用 sshd 防护 |
| 5 | 系统调优 | 开启 IPv4 转发，选择 tcpfit 自动调优或按文档写入手动调优参数 |
| 6 | Realm | 安装并启用服务，端点保持注释，可自行编辑 /etc/realm/config.toml |
| 7 | Neovim | 安装 Neovim、lazy.nvim、插件和主题 |
| 8 | TERM_PROGRAM | 配置并校验 sudo 保留 TERM_PROGRAM |
| 9 | fzf | 安装 fzf、fd、tree、bat，配置 Bash 集成 |
| 10 | bat 主题 | 安装四套 Catppuccin 主题，重建缓存并配置主题切换 |
| 11 | Starship | 根据 TERM_PROGRAM 切换四套主题 |
| 12 | sing-box | 运行官方安装脚本，写入对应机型的配置模板并设置日志权限 |
| 13 | Xray | 运行官方安装脚本，写入对应机型的配置模板并设置日志权限 |
| 14 | Nginx | 确认候选版本来自 nginx.org 后安装，线路机选择 evacm 或 AniGallery，落地机跳过网站配置 |
| 15 | acme.sh | 安装 cron 和 acme.sh，显示本机公网 IPv4、IPv6，申请并安装证书 |
| 16 | logrotate | 配置 proxy-core 和 nginx，启用定时任务，强制轮转测试需确认 |
| 17 | 网络重构 | 仅通过 apt 安装 netplan.io 和 systemd-resolved |
| 18 | 同步用户配置 | 将 root 的 .config 和终端配置同步到所选普通用户 |
| 19 | 完整初始化 | 按上表顺序执行全部步骤，SSH 和 UFW 联动配置 |

通过菜单或编号执行成功后，终端会显示 Mac 端的 WireGuard、Surge、SSH、Ghostty terminfo 和字体检查提示。完整初始化在同步用户配置后显示。请核对 SSH 私钥路径，替换示例中的尖括号内容。落地机的 `ProxyJump` 使用已配置的线路机 SSH 别名。提示中的命令需要手动执行。

## 登录与防火墙

- SSH 模块在首次检查前直接删除 `/etc/ssh/sshd_config.d/` 下除 `00-default.conf` 外的普通文件和符号链接，包括隐藏文件和备份文件。不会进入子目录。随后自动更新 `00-default.conf`，切换失败时回滚 SSH 主配置和该文件。已删除的其他文件不会恢复。
- 普通用户按本地 UID 范围和登录 shell 筛选。只有一个时直接复用，有多个时选择一个，没有时提示创建，默认名为 `otmno`。创建时直接运行 `adduser` 设置密码，不重复询问。已有普通用户和 root 仅在确认后运行 `passwd`。需要时可加入 sudo 组。
- 请在本地准备 SSH 密钥。没有有效公钥时需粘贴一行公钥。脚本只需要 SSH 和 WireGuard 的公钥，请勿输入私钥。Ghostty terminfo 和本地 SSH 的 `SendEnv TERM_PROGRAM` 自行处理。
- **编号 2、3、19 都会重建 `/etc/wireguard/wg0.conf` 并重启 wg0，可能中断当前 WG 连接。** 完整流程只配置一次。复用已有服务端私钥，缺少时才生成。请重新输入地址、对端公钥和所有需要保留的额外 Peer。
- SSH 使用 `/etc/ssh/sshd_config.d/00-default.conf` 中的随机高位端口，首次生成后复用。脚本会注释 `/etc/ssh/sshd_config` 中的旧端口和模板接管的单值指令，包括重复行和旧别名 `ChallengeResponseAuthentication`、`KeepAlive`。脚本保留原有的 `Include` 行，通过 `sshd -T` 核对实际配置。
- `00-default.conf` 按文档启用 `AcceptEnv TERM_PROGRAM`。`/etc/ssh/sshd_config` 中的所有 `AcceptEnv` 行原样保留。
- 如果 `/etc/ssh/sshd_config` 原有不可变属性 `i`，脚本只在写入或回滚该文件时临时解除，写完立即恢复。写入或自动检查失败时可修正问题后输入 `y` 重试，输入 `n` 或直接回车则回滚退出。检查通过后，完整流程直接添加 UFW 规则、重载 SSH 并启用 UFW，无需手动确认登录。
- **编号 3 和 19 每次都会清空原有 UFW 规则，不询问是否保留。** 收齐地址和规则备注后执行 `ufw --force reset`，按下表重建规则并启用。原先额外放行的端口需要自行重新添加。单独运行 Fail2ban 使用上次 UFW 保存的机型和地址。状态文件位于 `/var/lib/vps-init/`。
- 第一条 SSH — WireGuard 规则使用当前对端的 WG 地址。输入 `y` 或 `Y` 可逐条追加来源 WG IPv4，所有规则共用本机 WG 地址、SSH 端口和备注。输入 `n` 或 `N` 后才重建防火墙，其他输入和直接回车都会重新询问。追加的地址只用于 UFW，不改变 Fail2ban 白名单。

| 机型 | WireGuard UDP 62820 | 通过 wg0 访问 SSH | 其他新增入站规则 | Fail2ban 额外白名单 |
| --- | --- | --- | --- | --- |
| 线路机 | 限速 | 本地 Mac WG IP → 线路机 WG IP | TCP 80、443 | 本地 Mac WG IP |
| 落地机 | 仅线路机公网 IP，限速 | 线路机 WG IP → 落地机 WG IP | 线路机公网 IP → TCP 8443 | 线路机公网 IP |

## 系统调优

单独运行模块 5 或执行完整流程时，都需要选择调优方式。两种方式都会写入并应用 `/etc/sysctl.d/99-ip-forward.conf`。

1. **tcpfit 自动调优**。下载并运行 tcpfit，由你在终端里选择脚本内的选项。若之前用过手动方案，启动 tcpfit 前会将 `99-opt.conf` 改名为 `99-opt.conf.disabled`。tcpfit 返回错误时恢复原文件名。
2. **手动调优**。按流程文档将 BBR、TCP Fast Open 和 TCP 缓冲区参数写入 `/etc/sysctl.d/99-opt.conf`，并用 `sysctl -p` 立即应用。此选项不下载或运行 tcpfit，也不会删除 tcpfit 之前生成的文件。

## 手动完成服务配置

sing-box、Xray 和 Nginx 的安装后状态由官方安装脚本或软件包决定。初始化脚本不会额外操作这三个服务，也不会覆盖官方服务文件。已经安装的程序继续跳过安装，仍会写入所选机型的配置模板。

- sing-box 使用 `/etc/sing-box/config.json`，Xray 使用 `/usr/local/etc/xray/config.json`。请手动补全占位符。落地机 Xray 原文中 `routing.rules` 的 `user` 数组首项缺一个双引号，模板第 145 行按原文保留，需要在启动前修正。
- Nginx 仅配置 Debian 12 和 13 的 nginx.org 官方稳定源。首次安装前显示 `apt-cache policy nginx`，确认后才安装。选择否会跳过当前模块。两种机型都安装 `nginx.conf` 和 `stream-conf.d/443-sni.conf`。线路机监听 443，落地机仅将两条外部监听改为 8443。落地机跳过网站配置。
- 线路机每次运行 Nginx 模块时都需选择 `1` evacm 或 `2` AniGallery，无默认选项。脚本将所选版本写入 `/etc/nginx/conf.d/main.conf` 和 `/etc/nginx/snippets/` 下的 `custom.eva.cm.conf`、`custom.cco.moe.conf`。两套原始模板均保存在 `/etc/nginx/templates/` 下。启动前请手动补全占位符，确保 snippets 文件名与模板中的引用一致。
- acme.sh 首次安装会询问邮箱。输入域名后，看到出口地址时请在 Cloudflare 放行并准备 DNS，随后输入 CF_Token 和 CF_Zone_ID。令牌隐藏输入，acme.sh 会为续期保存凭据。每次都会重新申请，成功后直接覆盖 `/etc/nginx/ssl/<域名>/` 下的 cert.pem、key.pem、fullchain.pem。启动前请检查服务账户的证书读取权限。
- logrotate 按文档使用 `rotate 0`，强制测试会清空代理日志。网络模块只执行软件包安装，软件包自身的安装脚本仍可能改变系统的 DNS 设置。

## 终端配置同步

完整流程最后以普通用户身份解包 `/root/.config`，直接覆盖同名文件，设置为该用户的主组，保留目标目录内其他文件。请留意 root 的整个配置目录都会复制，包括可能存在的凭据。仅向普通用户的 `.bashrc` 同步 nvim、starship、bat 和 fzf 的管理块，并同步 `.profile` 的 fzf 配置。已有配置块原位替换，缺少时追加。其他内容保留，重新登录后生效。
