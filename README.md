# zsh.ee

`vps-init/` 提供面向 Debian/Ubuntu VPS 的模块化初始化脚本，涵盖系统环境、Nginx、证书工具、转发与代理服务、终端工具以及 SSH 配置。可通过菜单选择单个模块，也可以按固定顺序执行全部模块。

## 目录

- [运行要求](#运行要求)
- [使用方法](#使用方法)
- [执行流程与目录结构](#执行流程与目录结构)
- [模块一览](#模块一览)
- [配置模板与安装后操作](#配置模板与安装后操作)
- [重复执行与故障排查](#重复执行与故障排查)
- [Vercel 部署](#vercel-部署)

## 运行要求

- **系统**：使用 `apt-get` 和 systemd 的 Debian/Ubuntu。Realm、Neovim 模块使用固定的 x86_64 安装包，并会检查架构；完整初始化请使用 x86_64 VPS。
- **权限**：所有模块均要求 root 权限。下文使用 `sudo -H` 执行，使用户配置写入 root 的家目录；若已登录 root，可去掉命令中的 `sudo -H` 或 `sudo`。
- **基础工具**：远程入口依赖 `curl`、`tar`、`mktemp` 和 Bash，解压 `.tar.gz` 还需要 gzip 支持。模块所需的其他 apt 软件包会在执行时安装。
- **网络**：需要访问 apt 软件源、初始化包下载地址，以及各模块使用的 GitHub、acme.sh、Starship、sing-box 等下载源。
- **交互终端**：不传编号时需要输入菜单选项；Nginx 模块即使传了编号，也仍需输入域名。执行全部模块也会在此处等待输入。
- **SSH 前提**：SSH 模块使用已有的 OpenSSH 服务，不会安装 `openssh-server`。

基础工具缺失时，可先安装：

```bash
sudo apt-get update
sudo apt-get install -y bash ca-certificates curl gzip tar
```

脚本会覆盖对应的系统配置和用户配置文件，不自动备份。已有服务的 VPS 应先备份下文列出的目标文件，并检查模板中的占位符。模块安装成功后，仍需完成域名、凭据、证书和服务启用等配置。

## 使用方法

### 远程执行

部署到 Vercel 并绑定 `zsh.ee` 后，运行以下命令打开菜单：

```bash
curl -fsSL https://zsh.ee/vps-init/main-init.sh | sudo -H sh
```

入口接收一个菜单编号。例如，只运行 Nginx 模块：

```bash
curl -fsSL https://zsh.ee/vps-init/main-init.sh | sudo -H sh -s -- 3
```

按菜单顺序执行全部模块：

```bash
curl -fsSL https://zsh.ee/vps-init/main-init.sh | sudo -H sh -s -- 13
```

菜单每次只执行一次选择，完成后退出；不支持一次传入多个编号。传入编号会跳过选项输入，但仍会显示菜单，也不会跳过模块自己的交互。

### 本地执行与自定义模板

需要先调整模板时，在本地仓库中修改 `vps-init/configs/`，再从仓库根目录运行：

```bash
# 打开菜单
sudo -H sh vps-init/main-init.sh

# 只执行 locale 模块
sudo -H sh vps-init/main-init.sh 1

# 执行全部模块
sudo -H sh vps-init/main-init.sh 13
```

也可以绕过菜单，直接用 Bash 执行模块：

```bash
sudo -H bash vps-init/nginx-init.sh
```

`main-init.sh` 支持 POSIX sh，其余模块和菜单程序使用 Bash。单独执行模块时，必须保留同目录下的 `lib/`、`configs/` 等依赖；不要只下载某一个模块脚本运行。

### 指定下载地址

远程入口默认从 `https://zsh.ee/vps-init` 下载初始化包。使用预览部署或其他静态站点时，通过 `VPS_INIT_BASE_URL` 指定包含 `vps-init.tar.gz` 的目录：

```bash
curl -fsSL https://PROJECT.vercel.app/vps-init/main-init.sh \
  | sudo -H env VPS_INIT_BASE_URL=https://PROJECT.vercel.app/vps-init sh
```

如需选择模块，在上例最后使用 `sh -s -- 编号`。仅替换 `curl` 的 URL 不会改变压缩包的下载地址，必须同时设置该变量。本地入口找到相邻的 `runner-init.sh` 时，直接执行本地文件，不下载压缩包。

## 执行流程与目录结构

远程入口 [main-init.sh](vps-init/main-init.sh) 按以下流程运行：

1. 从下载基址获取 `vps-init.tar.gz`，解压到 `${TMPDIR:-/tmp}/vps-init.XXXXXX` 临时目录。
2. 用 Bash 启动包内的 [runner-init.sh](vps-init/runner-init.sh)。存在可读取的 `/dev/tty` 时，从该终端读取输入，因此管道执行仍可操作菜单和输入 Nginx 域名。
3. 根据编号调用模块。选择 `13` 时，先执行一次 `apt-get update`，再设置内部变量 `VPS_INIT_APT_UPDATED=1`，按 `1` 至 `12` 的顺序执行，避免每个模块重复更新索引。
4. 正常退出时清理下载包和临时目录，并返回执行状态。模块发生错误会中止当前执行；选择全部时不会继续运行后续模块，也不会回滚已完成的更改。

没有可用终端时，入口使用原有标准输入；需要交互的操作不能仅靠传入 `13` 实现无人值守安装。

```text
vps-init/
├── main-init.sh          # POSIX sh 入口，本地调度或远程下载
├── runner-init.sh        # Bash 菜单与模块调度
├── lib/common.sh         # 权限/架构检查、apt 安装、配置复制、配置块管理
├── *-init.sh             # 各功能模块
└── configs/
    ├── nginx/           # 网站及默认拒绝配置
    ├── certificate/     # 证书申请、安装脚本
    ├── realm/           # 转发配置、sysctl、systemd 单元
    ├── xray/            # Xray 服务端配置
    ├── sing-box/        # sing-box 服务端配置
    ├── nvim/            # Neovim、lazy.nvim 与插件配置
    ├── starship/        # 四套提示符主题及 Bash 初始化
    ├── fzf/             # Bash 补全、快捷键、预览及辅助函数
    ├── env/             # TERM_PROGRAM 传递
    └── ssh/             # SSH 与 Fail2ban 模板
```

## 模块一览

| 编号 | 模块 / 脚本 | 执行内容与完成状态 |
| --- | --- | --- |
| 1 | [locale](vps-init/locale-init.sh) | 安装 `locales`，在 `/etc/locale.gen` 中启用 `en_US.UTF-8`，执行 `locale-gen`，设置系统 `LANG=en_US.UTF-8`。 |
| 2 | [ufw](vps-init/ufw-init.sh) | 安装 UFW；不启用防火墙、不添加规则。 |
| 3 | [nginx](vps-init/nginx-init.sh) | 安装 Nginx，执行 `systemctl enable --now nginx`；输入域名后写入两个配置文件，写入后不自动测试或重载。 |
| 4 | [certificate](vps-init/certificate-init.sh) | 安装 `ca-certificates`、`cron`、`curl`，启用并启动 cron，安装 acme.sh 并开启自动升级；将证书申请和安装脚本复制到 `/root`，不自动申请证书。 |
| 5 | [realm](vps-init/realm-init.sh) | 配置 IPv4 转发、`fq` 和 BBR，并立即执行 `sysctl --system`；下载 Realm，安装二进制、转发配置与 systemd 单元，执行 `daemon-reload`，不启用或启动 Realm 服务。 |
| 6 | [xray](vps-init/xray-init.sh) | 调用 Xray 上游安装脚本的 `install` 操作，再覆盖 `/usr/local/etc/xray/config.json`；覆盖后不重载或重启服务。 |
| 7 | [sing-box](vps-init/sing-box-init.sh) | 调用 sing-box 上游安装脚本，覆盖 `/etc/sing-box/config.json`，创建日志目录和文件并设置 `sing-box:sing-box` 所有权；覆盖后不重载或重启服务。 |
| 8 | [nvim](vps-init/nvim-init.sh) | 下载 Neovim 到 `/opt/nvim-linux-x86_64`，写入当前 `HOME` 下的配置和 Bash PATH，安装或更新 lazy.nvim，并以 headless 模式同步插件。 |
| 9 | [starship](vps-init/starship-init.sh) | 安装 Starship，将四套主题写入 `$HOME/.config/starship/`，在 `.bashrc` 中按 `TERM_PROGRAM` 选择主题并初始化提示符。 |
| 10 | [fzf](vps-init/fzf-init.sh) | 安装 `bat`、`fd-find`、`git`、`tree`、`wget` 等依赖，创建 `fd`、`bat` 命令链接；安装四套 Catppuccin bat 主题、fzf 及 Bash 集成。 |
| 11 | [env](vps-init/env-init.sh) | 安装 sudo，写入并校验 `/etc/sudoers.d/term-program`，在 `.bashrc` 中添加传递 `TERM_PROGRAM` 的 `su` 函数。 |
| 12 | [ssh](vps-init/ssh-init.sh) | 生成或复用符合规则的高位 SSH 端口，写入 SSH 与 Fail2ban 配置，校验两者配置；不重载 SSH，也不重启 Fail2ban 应用新配置。 |
| 13 | 执行全部 | 按上述顺序执行 `1` 至 `12`，包含 Nginx 的域名输入。 |

Xray、sing-box 的安装阶段可能由上游脚本操作服务；本项目保证的是**复制自己的配置后没有追加重载或重启**，不能据此推断服务始终处于停止状态。

## 配置模板与安装后操作

### 模板替换和文件位置

模板中的 `<your domain>`、`<your main domain>`、`<your dir>`、`<host name>`、UUID、私钥、short ID、密码等占位内容需要自行替换。除 SSH 模板中的 `__SSH_PORT__` 外，脚本不会自动生成或替换这些值，也不会生成客户端代理配置或部署网站内容。

可以先修改仓库中的模板再本地执行，也可以执行模块后编辑目标文件；再次执行模块会用模板覆盖目标文件。

| 模板 | 安装位置 | 需要核对的内容 |
| --- | --- | --- |
| [nginx/domain.conf](vps-init/configs/nginx/domain.conf) | `/etc/nginx/conf.d/<输入的域名>.conf` | `server_name`、跳转目标、网站根目录、监听端口和证书路径。 |
| [nginx/00-default-deny.conf](vps-init/configs/nginx/00-default-deny.conf) | `/etc/nginx/conf.d/00-default-deny.conf` | 默认 HTTP 拒绝、回环地址 HTTPS 握手拒绝配置，以及与已有默认站点的关系。 |
| [certificate/](vps-init/configs/certificate/) | `/root/ca_apply.sh`、`/root/ca_install.sh`，权限 `0700` | 申请域名、证书安装路径；acme.sh 注册邮箱位于 `certificate-init.sh` 的安装命令中。 |
| [realm/](vps-init/configs/realm/) | `/etc/realm/config.toml`、`/etc/sysctl.d/99-realm.conf`、`/etc/systemd/system/realm.service` | 转发监听地址、远端主机与端口，及内核参数适用性。 |
| [xray/config.json](vps-init/configs/xray/config.json) | `/usr/local/etc/xray/config.json` | VLESS 用户 UUID、Reality 域名、私钥、short ID、回落目标，以及 DNS 和路由规则。 |
| [sing-box/config.json](vps-init/configs/sing-box/config.json) | `/etc/sing-box/config.json` | AnyTLS 用户名/密码、TLS 域名、证书路径及路由规则。 |
| [ssh/](vps-init/configs/ssh/) | `/etc/ssh/sshd_config.d/00_custom.conf`、`/etc/fail2ban/jail.local` | 登录策略、生成的端口及 Fail2ban `ignoreip` 白名单。 |

### Nginx、证书与代理服务的配合

**Nginx 提示输入的域名仅用于配置文件名。** 例如输入 `example.com` 会生成 `/etc/nginx/conf.d/example.com.conf`，不会替换文件正文中的域名、网站目录或证书路径，也不会配置 DNS。

当前模板的主要监听关系如下，实际使用前应统一规划：

| 组件 | 模板监听地址 / 端口 | 用途 |
| --- | --- | --- |
| Nginx | `80`，IPv4 / IPv6 | HTTP-01 验证路径、普通请求跳转 HTTPS、默认请求拒绝。 |
| Nginx | `127.0.0.1:10443`、`[::1]:10443` | 本机 HTTPS 网站，供 Xray Reality 目标使用。 |
| Nginx 最后一个重定向块 | `443`、`[::1]:443` | HTTPS 重定向；按配置实际的 `listen` 指令生效。 |
| Xray | `0.0.0.0:443` | VLESS + Reality，目标为 `127.0.0.1:10443`。 |
| sing-box | `0.0.0.0:8443` | AnyTLS。 |
| Realm | `0.0.0.0:3443` | TCP / UDP 转发至模板中的远端 `443`。 |

Nginx 最后一个重定向块与 Xray 的公网 `443` 监听会冲突；同时，该块的私钥路径包含额外的 `/cert/`，与证书安装脚本的输出路径不一致。启用前按所选方案修改或移除该重定向块，并统一证书路径。Nginx 的默认拒绝配置也需要与系统已有的默认站点一起检查。

证书模块只安装工具和辅助脚本。实际申请流程是：

1. 编辑 `/root/ca_apply.sh` 和 `/root/ca_install.sh`，替换其中的域名及路径占位符。
2. 准备对应域名的 Cloudflare `CF_Token`、`CF_Zone_ID`，在执行申请脚本的 root 环境中导出。
3. 创建证书目标目录，再运行申请与安装脚本。例如，目标域名与脚本中的路径已统一为 `example.com` 时：

```bash
sudo -i
export CF_Token='替换为自己的 Cloudflare API Token'
export CF_Zone_ID='替换为自己的 Cloudflare Zone ID'
install -d -m 0755 /etc/nginx/ssl/example.com
bash /root/ca_apply.sh
bash /root/ca_install.sh
exit
```

申请脚本使用 Let's Encrypt、Cloudflare DNS 验证和 EC-256 密钥，并带有 `--force`；重复运行会再次强制申请。Nginx 模板虽然保留 HTTP-01 路径，当前辅助脚本实际使用的是 DNS 验证。

证书安装脚本写出 `cert.crt`、`cert.key` 和 `fullchain.crt`，没有设置 `--reloadcmd`；证书安装或续期后的服务重载需要另行安排。sing-box 以其服务用户运行时，还需确认该用户能读取证书、私钥和上级目录。

网站文件、域名、证书和端口配置完成后，检查并重载 Nginx：

```bash
sudo nginx -t
sudo systemctl reload nginx
```

Realm、Xray、sing-box 的配置需要按安装版本校验后，再按需启用并重启服务。以 Realm 为例；其他两者的服务名分别是 `xray`、`sing-box`：

```bash
sudo systemctl enable realm
sudo systemctl restart realm
sudo systemctl status realm --no-pager
sudo journalctl -u realm -n 100 --no-pager
```

Realm 模块即使没有启动服务，也已应用 IPv4 转发、`fq`、BBR 参数；执行 `sysctl --system` 还会加载系统中其他 sysctl 配置。

### Neovim、Starship、fzf 与终端环境

这几个模块使用执行进程的 `$HOME`，不会根据 `SUDO_USER` 自动安装到原登录用户目录。按上文 `sudo -H` 的示例运行时，配置位于 `/root`。它们写入 Bash 的 `.bashrc` / `.profile`；使用其他 Shell 时需要自行适配初始化配置。

- **Neovim**：配置位于 `$HOME/.config/nvim/`，包含 lazy.nvim、vim-airline、Catppuccin Mocha 和 Startify；启用行号、四空格缩进、鼠标和 OSC 52 剪贴板。Bash PATH 指向 `/opt/nvim-linux-x86_64/bin`。
- **Starship**：`TERM_PROGRAM=Apple_Terminal`、`ghostty`、`vscode` 时分别选择 `apple.toml`、`ghostty.toml`、`vscode.toml`；其他情况选择 `default.toml`。
- **fzf / bat**：fzf 安装到 `$HOME/.fzf`，补全和快捷键写入 `.bashrc`，搜索与预览选项及 `ef`、`cf` 辅助函数写入 `.profile`。bat 安装 Latte、Frappe、Macchiato、Mocha 四套主题；Ghostty 下选择 `Catppuccin Mocha`，其他终端选择 `GitHub`。
- **TERM_PROGRAM**：sudoers 保留该变量，Bash 的 `su` 包装函数通过 `--whitelist-environment=TERM_PROGRAM` 传递它；SSH 配置接受该变量。SSH 客户端仍需自行配置 `SendEnv TERM_PROGRAM`，并确保本地已设置变量。

修改后可重新登录，或在对应用户的 Bash 中加载配置：

```bash
source ~/.bashrc
source ~/.profile
```

终端字体需要自行配置，以显示主题使用的图标。fzf 的 SSH 补全预览调用 `dig`，`ef` 使用 `fzf-tmux`；需要这些功能时，还需准备 `dig` 和相应的 tmux 环境，模块不会安装它们。

### SSH 与 Fail2ban 的生效步骤

SSH 模块从 `49152`–`65535` 中随机选择十进制表示不含 `1`、`4`、`7` 的端口。若已有 `00_custom.conf` 中的首个数字 `Port` 值符合规则，则复用；否则重新生成。它不会检查该端口是否已被其他服务占用。

写入的 SSH 策略包括：禁止 root 登录、启用公钥认证、禁用密码认证、接受 `TERM_PROGRAM`，并设置 `ClientAliveInterval 120`、`ClientAliveCountMax 30`。Fail2ban 使用相同端口和 systemd 日志后端；默认 10 分钟内失败 5 次封禁 1 小时，重复违规逐步延长，最长 7 天。模板还包含固定 `ignoreip` 地址，使用前应按自己的白名单调整。

模块会执行 `sshd -t` 和 `fail2ban-client -t`，但不重载 SSH、不重启 Fail2ban，也不修改防火墙。要让新配置生效：

1. 确认已有可用公钥登录的普通用户，并具备所需的 sudo 权限。
2. 查看生成的端口，在云安全组和已有防火墙中放行该端口，并检查端口占用情况。
3. 保留当前连接，在确认配置后手动重载 SSH、重启 Fail2ban；重新连接验证普通用户的公钥登录，再关闭旧连接。

```bash
# 查看写入的端口；这不代表服务已经监听该端口
sudo awk '$1 == "Port" { print $2 }' /etc/ssh/sshd_config.d/00_custom.conf

# 完成上述检查后执行
sudo /usr/sbin/sshd -t
sudo fail2ban-client -t
sudo systemctl reload ssh
sudo systemctl restart fail2ban
sudo systemctl status ssh fail2ban --no-pager
sudo ss -lntp
```

实际生效配置还取决于主 `sshd_config` 是否包含该片段、其他配置文件及服务的启动方式，应以配置检查和实际监听结果为准。

## 重复执行与故障排查

- **配置覆盖**：`install_config` 直接覆盖目标文件，没有差异合并或备份。重新运行后，安装目录中的手动修改可能被模板替换。
- **用户配置块**：`.bashrc` / `.profile` 中由本项目管理的内容使用 `# >>> vps-init: 名称 >>>` 标记；重复执行会替换同名配置块，保留块外内容。
- **版本变化**：Realm、Neovim 下载 latest 发布包，其他工具使用上游安装脚本或 Git 更新；没有统一锁定版本，重复执行可能升级工具。失败后可修正问题并重跑对应模块，无须从全部模块重新开始。
- **下载失败**：检查下载基址下是否存在 `vps-init.tar.gz`、是否设置了 `VPS_INIT_BASE_URL`，以及 VPS 到 apt / 上游下载源的连接。
- **执行中断**：脚本使用遇错退出策略，已安装的软件和已写入的配置会保留；配置校验失败也不会自动还原文件。
- **服务未应用新配置**：检查域名、凭据、证书、文件权限和端口冲突，再查看对应服务的 `systemctl status`、`journalctl` 输出。UFW 模块只安装软件，SSH 模块也不会放行端口。
- **主题或命令未生效**：先确认检查的是执行时的 `$HOME`，再加载 Bash 配置，并检查 PATH、`TERM_PROGRAM` 和终端字体。

## Vercel 部署

仓库根目录的 [vercel.json](vercel.json) 将构建命令设为 `bash scripts/build-vercel.sh`，静态输出目录设为 `public`。在 Vercel 导入此 GitHub 仓库时，可使用仓库中的配置，无需另外填写这两项。

构建脚本 [scripts/build-vercel.sh](scripts/build-vercel.sh) 会：

1. 创建 `public/`，将整个 `vps-init/` 复制到 `public/vps-init/`。
2. 将源目录打包为 `public/vps-init/vps-init.tar.gz`，包内保留顶层 `vps-init/`，供远程入口解压执行。
3. 若存在 `SurgeModules/`，将其复制到 `public/SurgeModules/`。

本地生成发布文件：

```bash
bash scripts/build-vercel.sh
```

脚本只会重建带有 `.vps-init-build-output` 标记的已有 `public/` 目录；若该目录已存在但没有标记，会拒绝覆盖。生成目录已加入 `.gitignore`。

部署后提供两个主要入口：

- `https://zsh.ee/vps-init/main-init.sh`：引导脚本。
- `https://zsh.ee/vps-init/vps-init.tar.gz`：包含全部模块、公共函数与配置模板的发布包。

这两个路径分别配置为纯文本和 gzip 类型，并设置 `Cache-Control: public, max-age=0, must-revalidate`。构建脚本不会生成根路径的首页，README 也不会自动变成网页。

部署完成后，在项目的 **Settings → Domains** 中添加 `zsh.ee`，并按 Vercel 提示配置 DNS。绑定域名前，使用前文的 `VPS_INIT_BASE_URL` 示例测试预览部署；仅访问预览入口而不指定基址，仍会从默认的 `zsh.ee` 下载压缩包。

发布会包含整个 `vps-init/`，所有模板及写入其中的域名、UUID、私钥、口令等内容都会公开可下载。真实凭据应在 VPS 上配置，避免写入公开仓库和发布包；若已公开过真实凭据，需要替换。
