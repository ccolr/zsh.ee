## 1. locale配置
先检查区域配置
```bash
sudo locale-gen
```
如果输出没有包含“en_US.UTF-8... done”, 那么就按照一下步骤进行配置:
```bash
# 1. Make sure the locales package is installed
apt install locales

# 2. Enable the locale in the config file
sed -i 's/^# *en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen

# 3. Verify the line is actually uncommented
grep -n '^en_US' /etc/locale.gen

# 4. Generate (no arguments)
locale-gen

# 5. Set the system default
update-locale LANG=en_US.UTF-8
```
然后是时区配置, 不管哪个国家/地区的服务器都配置成美国洛杉矶时区:
```bash
# 查看当前设置
timedatectl

# 搜索可用时区，例如Los_Angeles
timedatectl list-timezones | grep Los_Angeles

# 设置为America/Los_Angeles时区
sudo timedatectl set-timezone America/Los_Angeles

# 验证
timedatectl
date
```

## 2. ghostty terminfo配置
先在普通用户下执行:
```bash
echo $TERM
infocmp xterm-ghostty
```
如果显示 `xterm-ghostty`, 并且第二条命令报 `couldn't open terminfo file`, 就可以确认`terminfo`未配置.
解决方案, 先在本地Mac的Ghossty中执行:
```bash
infocmp -x xterm-ghostty | ssh 用户名@服务器IP 'tic -x -'
```
然后再VPS普通用户下执行:
```bash
infocmp -x xterm-ghostty | sudo tic -x -o /usr/share/terminfo -
```
这样就会将 Ghostty 的终端描述安装到系统全局目录, 所有用户（包括 root）都可以使用, 实现一劳永逸.

## 3. ssh防护配置
先添加一个普通用户, 然后默认使用这个用户登录, 然后关闭root用户登录可减少安全隐患(如果已经有了一个普通用户, 此步骤可以跳过).
```bash
# 创建普通用户, 会提示设置初始密码
sudo adduser otmno

#授予 root 权限, 需要时才执行
sudo adduser otmno sudo

# 撒销 sudo 组授予的权限
sudo deluser otmno sudo

# 查看用户所属的组
id otmno
```
Debian 默认的 `sudo` 配置下, `sudo` 组成员可以用 `sudo -i` 进入 root shell.
也可以使用一下命令检查有哪些sudo权限:
```bash
sudo -l -U otmno
```
不过以上的命令是把新建的用户添加到默认的root组, 使用的是默认的组规则`root ALL=(ALL:ALL) ALL`, 使用 `sudo -i` 进入 root shell是需要输入密码的, 如果不想要输入密码的话可以在终端执行:
```bash
sudo visudo -f /etc/sudoers.d/90-otmno
```
加入这一行并保存:
```
otmno ALL=(ALL) NOPASSWD: ALL
```
<------**接下来是重点**------>
创建公私钥, 然后将公钥放到新创建的普通用户目录的`~/.ssh/authorized_keys`内.
```bash
# 创建公私钥
ssh-keygen -t ed25519 -a 100 -f ~/.ssh/id_ed25519_<server name> -C "server name"

# 自动将公钥放入vps中
ssh-copy-id -i ~/.ssh/id_ed25519_vps <server name>
```
当然, 也可以手动将公钥中的内容复制下来放入用户目录`~/.ssh/authorized_keys`内.

>>>切记, 只有以上步骤配置完才能保证接下来的操作不会被挡在外面!

接下来就是SSH登录相关的限制, 包括禁用root用户登录等等. 在`/etc/ssh/sshd_config.d/`下新建`00-default.conf`来覆盖默认配置: ^ssh-config
```bash
Port __SSH_PORT__
PermitRootLogin no
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
AcceptEnv TERM_PROGRAM

TCPKeepAlive yes
ClientAliveInterval 120
ClientAliveCountMax 30
```
以上配置最危险的是PermitRootLogin, PasswordAuthentication这两项, 将其均配置为no之前得保证已经添加了新的普通用户以及正确配置好了公私钥, 正常按照以上步骤来就不会有问题.
然后, 最好是去`/etc/ssh/sshd_config`把对应的条目都注释掉, 因为有些配置项不会被覆盖.

然后是修改用户密码:
```bash
# 修改当前登录用户的密码
passwd

# 修改指定用户的密码
sudo passwd 用户名

# 修改root密码
sudo passwd root
```

然后是**WireGuard配置**, 分为服务端和客户端, 首先服务端安装WireGuard:
```bash
sudo apt update && sudo apt install wireguard
```
然后生成服务端密钥:
```bash
sudo -i
cd /etc/wireguard
umask 077
wg genkey | tee server.key | wg pubkey > server.pub
```
查看密钥:
```bash
cat server.key
cat server.pub
```
接下来就是配置服务端:
```bash
nvim /etc/wireguard/wg0.conf
```
写入:
```conf
[Interface]
Address = 10.66.66.<num>/24
ListenPort = 62820
PrivateKey = 服务端私钥

[Peer]
PublicKey = Mac端公钥
AllowedIPs = 10.66.66.<num>/32

[Peer]
PublicKey = 主动连接的服务端公钥
AllowedIPs = 10.66.66.<num>/32
Endpoint = <domain/ip>:62820
PersistentKeepalive = 20
```
然后启动并设置开机自启:
```bash
chmod 600 /etc/wireguard/wg0.conf
systemctl enable --now wg-quick@wg0
```
然后是Mac作为客户端与Surge Mac的联动配置.
先安装工具:
```zsh
brew install wireguard-tools
```
然后生成一对公私钥:
```zsh
mkdir -p ~/.wireguard
cd ~/.wireguard
umask 077
wg genkey | tee client.key | wg pubkey > client.pub
```
然后查看私钥和公钥:
```zsh
cat ~/.wireguard/client.key
cat ~/.wireguard/client.pub
```
然后是Mac端Surge配置(关键部分):
```conf
[Proxy]
🔐 WG.Proxy = wireguard, section-name=WG.Proxy

[WireGuard WG.Proxy]
private-key = 客户端私钥
self-ip = 10.66.66.<num>
mtu = 1280
peer = (public-key = 服务端公钥, allowed-ips = "10.66.66.<num>/32", endpoint = <domain>:62820, keepalive = 20)
peer = (public-key = 服务端公钥, allowed-ips = "10.66.66.<num>/32", endpoint = <domain>:62820, keepalive = 20)

[Rule]
IP-CIDR,10.66.66.0/24,"🔐 WG.Proxy",no-resolve
```

## 4. ufw防火墙配置
首先, 通过以下命令安装防火墙:
```bash
sudo apt update && sudo apt install ufw
```
UFW 本质上不是一个持续在后台运行的守护进程（Daemon），而是一个操作底层 `iptables` / `nftables` 的规则管理工具。
它的服务配置文件（`/lib/systemd/system/ufw.service`）中有一个条件判断：它会在启动时检查 `/etc/ufw/ufw.conf` 文件里的 `ENABLED` 字段。如果你没有用 UFW 自带的命令启用过它，该字段默认是 `ENABLED=no`，此时运行 `systemctl start ufw` 会被系统直接忽略跳过。

所以启用ufw需要按照如下操作:
```bash
sudo ufw enable

// 会出现如下提示
root@vps-s1997-n7-vm181:~# sudo ufw enable
Command may disrupt existing ssh connections. Proceed with operation (y|n)? y
Firewall is active and enabled on system startup

// 随后检查ufw状态
sudo ufw status
// 或者
sudo ufw status verbose
```
然后给__SSH_PORT__, 及其他相关端口放行:
**线路机版本**
```bash
sudo ufw limit in 62820/udp comment "WireGuard"
sudo ufw limit in on wg0 from <本地WG IP> to <线路机WG IP> port <__SSH_PORT__> proto tcp comment "ssh.WireGuard"
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
```
**落地机版本**
```bash
sudo ufw limit in from <线路机ip> to any port 62820 proto udp comment "WireGuard.<线路机名称>"
sudo ufw limit in on wg0 from <线路机WG IP> to <落地机WG IP> port <__SSH_PORT__> proto tcp comment "ssh.WireGuard.<线路机名称>"
sudo ufw allow in from <线路机ip> to any port 8443 proto tcp comment "https.<线路机名称>"
```
然后修改ufw对icmp请求为默认DROP, 在`/etc/ufw/`中修改`before.rules`和`before6.rules`两个文件:
**before.rules**
```rules
-A ufw-before-input -p icmp --icmp-type echo-request -j DROP
```
**before6.rules**
```rules
-A ufw6-before-input -p icmpv6 --icmpv6-type echo-reply -j DROP
-A ufw6-before-input -p icmpv6 --icmpv6-type echo-request -j DROP
```

## 5. fail2ban配置
安装fail2ban:
```bash
sudo apt update && sudo apt install fail2ban
```
然后在`/etc/fail2ban/`目录下创建文件`jail.local`:
```bash
touch jail.local
```
然后复制以下配置到`jail.local`中:
```
# /etc/fail2ban/jail.local

[DEFAULT]
# 永远不封禁本机
# 如需加入办公网固定 IP，可追加：203.0.113.10 192.168.1.0/24
ignoreip = 127.0.0.1/8 ::1 <WG IP>
ignoreself = true

# 10 分钟内失败 5 次，初次封禁 1 小时
findtime = 10m
maxretry = 5
bantime  = 1h

# 重复违规时逐步延长封禁时间，最长 7 天
bantime.increment = true
bantime.factor    = 2
bantime.maxtime   = 7d

# 避免对日志中的主机名进行 DNS 解析
usedns = no

# 让 Fail2ban 通过 UFW 添加动态封禁规则
# Fail2ban 的 UFW 动作默认是 reject
# 这里采用静默丢弃 deny
banaction = ufw[blocktype=deny]
banaction_allports = ufw[blocktype=deny]

# SSH 防护
[sshd]
enabled  = true
port     = __SSH_PORT__
backend  = systemd
mode     = normal
maxretry = 5
```
然后启动fail2ban:
```bash
sudo systemctl enable fail2ban && sudo systemctl start --now fail2ban
```

## 6. 系统调优
在`/etc/sysctl.d/`目录下添加配置文件进行优化.
ipv4端口转发 `99-ip-forward.conf`:
```conf
net.ipv4.ip_forward = 1
```

然后使用tcpfit自动调优:
```bash
bash <(curl -fsSL https://raw.githubusercontent.com/Kylin010/tcpfit/main/tcpfit.sh)
```

或者按照以下方式
系统bbr:
```conf
net.core.default_qdisc = fq
net.ipv4.tcp_congestion_control = bbr
```
tcp fast open配置:
```conf
net.ipv4.tcp_fastopen = 3
```
tcp buffer配置:
```conf
net.ipv4.tcp_rmem = 4096 131072 67108864
net.ipv4.tcp_wmem = 4096 16384 67108864
net.core.rmem_default = 212992
net.core.wmem_default = 212992
net.core.rmem_max = 67108864
net.core.wmem_max = 67108864
net.ipv4.tcp_moderate_rcvbuf = 1
net.ipv4.tcp_window_scaling = 1
```

## 7. realm配置
下载并安装realm:
```bash
# 下载并解压 realm 二进制文件
sudo curl -fsSL https://github.com/zhboner/realm/releases/latest/download/realm-x86_64-unknown-linux-musl.tar.gz -o realm.tar.gz
tar -xzvf realm.tar.gz
sudo mv realm /usr/local/bin/
sudo chmod +x /usr/local/bin/realm
```
然后, 创建配置目录:
```bash
sudo mkdir -p /etc/realm
```
然后, 写入配置文件`/etc/realm/config.toml`:
```toml
[log]
level = "info"
output = "stdout"

[network]
no_tcp = false
use_udp = true

# [[endpoints]]
# listen = "0.0.0.0:6900"
# remote = "<domain>:6900"

# 可以监听多个端口, 发送到不同远端
# [[endpoints]]
# listen = "0.0.0.0:9600"
# remote = "1.2.3.4:9600"
```
然后, 创建systemd服务, 设置开机自启并且启动:
```bash
sudo tee /etc/systemd/system/realm.service << 'EOF'
[Unit]
Description=Realm Port Forwarding Service
After=network-online.target
Wants=network-online.target systemd-networkd-wait-online.service

[Service]
Type=simple
User=root
ExecStart=/usr/local/bin/realm -c /etc/realm/config.toml
Restart=on-failure
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now realm && sudo systemctl start realm
```
其他一系列操作:
```bash
// 查看日志
journalctl -u realm -f

// 停止操作
sudo systemctl stop realm
sudo systemctl restart realm
sudo systemctl disable realm
```

## 8. nvim配置
首先检查VPS系统架构:
```bash
uname -m
```
如果输出的是x86_64就可以使用下面的命令安装:
```bash
sudo curl -fsSL https://github.com/neovim/neovim/releases/latest/download/nvim-linux-x86_64.tar.gz -o nvim.tar.gz
sudo tar -C /opt -xzf nvim.tar.gz
echo 'export PATH="/opt/nvim-linux-x86_64/bin:$PATH"' >> ~/.bashrc
source ~/.bashrc
nvim --version
```
接下来配置LazyNvim插件和主题:
```bash
mkdir -p ~/.config/nvim
nvim ~/.config/nvim/init.lua
```
然后在init.lua中加入以下初始化配置:
```bash
require("config.lazy")

vim.g.clipboard = "osc52"
vim.opt.clipboard = "unnamedplus"
vim.opt.number = true
vim.opt.mouse = "a"
vim.opt.expandtab = true
vim.opt.shiftwidth = 4
vim.opt.tabstop = 4
vim.cmd.colorscheme("catppuccin-mocha")
```
然后在`$HOME/.config/nvim/`目录下新建`lua/config/`和`lua/plugins/`目录:
```bash
mkdir -p lua/config/
mkdir -p lus/plugins/
```
然后在`$HOME/.config/nvim/lua/config/lazy.lua`写入Lazy插件配置:
```lua
-- Bootstrap lazy.nvim
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local lazyrepo = "https://github.com/folke/lazy.nvim.git"
  local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
      { out, "WarningMsg" },
      { "\nPress any key to exit..." },
    }, true, {})
    vim.fn.getchar()
    os.exit(1)
  end
end
vim.opt.rtp:prepend(lazypath)

-- Make sure to setup `mapleader` and `maplocalleader` before
-- loading lazy.nvim so that mappings are correct.
-- This is also a good place to setup other settings (vim.opt)
vim.g.mapleader = " "
vim.g.maplocalleader = "\\"

-- Setup lazy.nvim
require("lazy").setup({
  spec = {
    -- import your plugins
    { import = "plugins" },
  },
  -- Configure any other settings here. See the documentation for more details.
  -- colorscheme that will be used when installing plugins.
  install = { colorscheme = { "habamax" } },
  -- automatically check for plugin updates
  checker = { enabled = true },
})
```
然后在`$HOME/nvim/lua/plugins/airline.lua`中写入airline插件配置:
```lua
return {
  {
    "vim-airline/vim-airline",
    lazy = false, -- 确保启动即显示
    dependencies = {
      "vim-airline/vim-airline-themes", -- 主题插件作为依赖
    },
    init = function()
      -- 设置主题与功能（需终端支持 Nerd Fonts）
      vim.g.airline_powerline_fonts = 1
      vim.g.airline_theme = 'dark' -- 可通过 :AirlineTheme 切换
      
      -- 标签栏与功能开关
      vim.g['airline#extensions#tabline#enabled'] = 1
      vim.g['airline#extensions#tabline#formatter'] = 'jsformatter'
      vim.g['airline#extensions#whitespace#enabled'] = 0 -- 提升性能
    end,
  },
}
```
然后在`$HOME/nvim/plugins/catppuccin.lua`中写入catppuccin主题配置:
```lua
return {
  {
    "catppuccin/nvim",
    name = "catppuccin",
    priority = 1000,
    opts = {
      flavour = "mocha",
      transparent_background = true,
      show_end_of_buffer = false,
      integration = {
        treesitter = true,
        mason = true,
        native_lsp = {
          enabled = true,
          underlines = {
            errors = { "undercurl" },
            hints = { "undercurl" },
            warnings = { "undercurl" },
            information = { "undercurl" },
          },
        },
      },
    },
    config = function(_, opts)
      require("catppuccin").setup(opts)
      vim.cmd.colorscheme("catppuccin")
    end,
  },
}
```
然后在`$HOME/nvim/plugins/startify.lua`中写入startify插件配置:
```lua
return {
  "mhinz/vim-startify",
  lazy = false, 
  config = function()
    vim.g.startify_lists = {
      { type = 'files',     header = {'   Recent Files'} },
      { type = 'dir',       header = {'   Current Directory'} },
      { type = 'sessions',  header = {'   Sessions'} },
      { type = 'bookmarks', header = {'   Bookmarks'} },
    }
    vim.g.startify_bookmarks = {
      { c = '~/.config/nvim/init.lua' },
      { z = '~/.zshrc' },
    }
    vim.g.startify_session_persistence = 1
    vim.g.startify_change_to_dir = 1
  end,
}
```
最后在`.bashrc`中添加这行:
```bash
export NVIM_NOTTYFAST=1
```
可以防止打开nvim的时候底部出现黄色的终端色彩加载警告.
## 9. TERM_PROGRAM变量接收
通过传递TERM_PROGRAM变量可以实现配置不同终端不同主题的效果
```bash
sudo visudo -f /etc/sudoers.d/term-program
```
然后添加以下内容:
```
Defaults env_keep += "TERM_PROGRAM"
```
同时需要在本地SSH配置中`~/.ssh/config`添加:
```
Host *
    SendEnv TERM_PROGRAM
```
以及VPS内[[#^ssh-config|SSH的配置]]也需要接收TERM_PROGRAM这个环境变量. 作用是让普通用户通过 `sudo` 提权时, 保留 `TERM_PROGRAM` 环境变量. 退出root后重新执行以下命令:
```bash
sudo -i
echo "$TERM_PROGRAM"
```
就可以看到该环境变量传递到了root用户.

## 10. fzf配置
首先通过git安装fzf:
```bash
git clone --depth 1 https://github.com/junegunn/fzf.git ~/.fzf
~/.fzf/install
```
然后在`.bashrc`中添加这行:
```bash
# Set up fzf key bindings and fuzzy completion
export PATH="$HOME/.fzf/bin:$PATH"
eval "$(fzf --bash)"
```
然后在.profile中添加以下内容:
```bash
### fzf
export FZF_DEFAULT_COMMAND="fd -H --exclude={.git,.idea,.vscode,.sass-cache,node_modules,build} --type f"
export FZF_DEFAULT_OPTS="--style full --layout reverse --preview 'fzf-preview.sh {}'"
# Preview file content using bat (https://github.com/sharkdp/bat)
export FZF_CTRL_T_OPTS="
    --walker-skip .git,node_modules,target
    --preview 'bat -n --color=always {}'"
# CTRL-Y to copy the command into clipboard using pbcopy
export FZF_CTRL_R_OPTS="--no-preview"
# Print tree structure in the preview window
export FZF_ALT_C_OPTS="
    --walker-skip .git,node_modules,target
    --preview 'tree -C {}'"
# Use (( as the trigger sequence instead of the default **
export FZF_COMPLETION_TRIGGER='**'
# Options to fzf command
export FZF_COMPLETION_OPTS='--border --info=inline'
# Options for path completion (e.g. vim **<TAB>)
export FZF_COMPLETION_PATH_OPTS='--walker file,dir,follow,hidden'
# Options for directory completion (e.g. cd **<TAB>)
export FZF_COMPLETION_DIR_OPTS="--walker dir,follow"

# Advanced customization of fzf options via _fzf_comprun function
# - The first argument to the function is the name of the command.
# - You should make sure to pass the rest of the arguments ($@) to fzf.
_fzf_comprun() {
    local command=$1
    shift
    case "$command" in
        cd)           fzf --preview 'tree -C {} | head -200'   "$@" ;;
        export|unset) fzf --preview "eval 'echo \$'{}"         "$@" ;;
        ssh)          fzf --preview 'dig {}'                   "$@" ;;
        *)            fzf --preview 'bat -n --color=always {}' "$@" ;;
    esac
}

# Use fd (https://github.com/sharkdp/fd) for listing path candidates.
# - The first argument to the function ($1) is the base path to start traversal
# - See the source code (completion.{bash,zsh}) for the details.
_fzf_compgen_path() {
    fd --hidden --follow --exclude ".git" . "$1"
}
# Use fd to generate the list for directory completion
_fzf_compgen_dir() {
    fd --type d --hidden --follow --exclude ".git" . "$1"
}

ef() {
    local files
    IFS=$'\n' files=($(
        find . -maxdepth 1 -type f | sed 's|^\./||' | \
        fzf-tmux --query="$1" --multi --select-1 --exit-0
    ))
    [[ -n "$files" ]] && ${EDITOR:-vim} "${files[@]}"
}
cf() {
    local dir
    dir=$(find "${1:-.}" -maxdepth 1 -mindepth 1 -type d 2> /dev/null | fzf --preview 'tree -C {}' +m) &&
    cd "$dir"
}
### fzf end
```
然后接下来需要安装find, bat, tree:
```bash
sudo apt update && sudo apt install fd-find bat tree
sudo ln -s $(which fdfind) /usr/local/bin/fd
# echo "alias fd=fdfind" >> ~/.bashrc && source ~/.bashrc
mkdir -p ~/.local/bin
sudo ln -s /usr/bin/batcat ~/.local/bin/bat
export PATH="$HOME/.local/bin:$PATH"
```
后续更新fzf使用以下命令:
```bash
cd ~/.fzf && git pull && ./install
```

## 11. bat主题配置
首先, 安装catppuccin主题到bat的主题配置目录, 然后重建缓存使bat识别新主题:
```bash
bat_config_dir="$(bat --config-dir)"
install -d -m 0755 "${bat_config_dir}/themes"

for theme in Latte Frappe Macchiato Mocha; do
  wget -q -O "${bat_config_dir}/themes/Catppuccin ${theme}.tmTheme" \
    "https://github.com/catppuccin/bat/raw/main/themes/Catppuccin%20${theme}.tmTheme"
done

bat cache --build
```
然后在`.bashrc`中添加以下内容:
```bash
if [[ "${TERM_PROGRAM:-}" == "ghostty" ]]; then
    export BAT_THEME="Catppuccin Mocha"
else
    export BAT_THEME="GitHub"
fi
```
Finished.

## 12. starship配置
首先安装starship:
```bash
curl -sS https://starship.rs/install.sh | sh
```
然后在`.bashrc`中添加以下内容:
```bash
if [[ "${TERM_PROGRAM:-}" == "Apple_Terminal" ]]; then
    export STARSHIP_CONFIG=~/.config/starship/apple.toml
elif [[ "${TERM_PROGRAM:-}" == "ghostty" ]]; then
    export STARSHIP_CONFIG=~/.config/starship/ghostty.toml
elif [[ "${TERM_PROGRAM:-}" == "vscode" ]]; then
    export STARSHIP_CONFIG=~/.config/starship/vscode.toml
else
    export STARSHIP_CONFIG=~/.config/starship/default.toml
fi

eval "$(starship init bash)"
```
接下来就是配置好主题文件:
### apple.toml
```toml
# Get editor completions based on the config schema
"$schema" = 'https://starship.rs/config-schema.json'

# Inserts a blank line between shell prompts
add_newline = true

# Replace the '❯' symbol in the prompt with '➜'
[character] # The name of the module we are configuring is 'character'
success_symbol = '[➜](bold green)' # The 'success_symbol' segment is being set to '➜' with the color 'bold green'

# Disable the package module, hiding it from the prompt completely
[package]
disabled = true

[python]
python_binary = ["python3", "python"]
```
### ghostty.toml
```toml
"$schema" = 'https://starship.rs/config-schema.json'

format = """
[](red)\
$os\
$username\
[](bg:peach fg:red)\
$directory\
[](bg:yellow fg:peach)\
$git_branch\
$git_status\
[](fg:yellow bg:green)\
$c\
$rust\
$golang\
$nodejs\
$bun\
$php\
$java\
$kotlin\
$haskell\
$python\
[](fg:green bg:sapphire)\
$conda\
[](fg:sapphire bg:lavender)\
$time\
[ ](fg:lavender)\
$cmd_duration\
$line_break\
$character"""

palette = 'catppuccin_mocha'

[os]
disabled = false
style = "bg:red fg:crust"

[os.symbols]
Windows = ""
Ubuntu = "󰕈"
SUSE = ""
Raspbian = "󰐿"
Mint = "󰣭"
Macos = "󰀵"
Manjaro = ""
Linux = "󰌽"
Gentoo = "󰣨"
Fedora = "󰣛"
Alpine = ""
Amazon = ""
Android = ""
AOSC = ""
Arch = "󰣇"
Artix = "󰣇"
CentOS = ""
Debian = "󰣚"
Redhat = "󱄛"
RedHatEnterprise = "󱄛"

[username]
show_always = true
style_user = "bg:red fg:crust"
style_root = "bg:red fg:crust"
format = '[ $user]($style)'

[directory]
style = "bg:peach fg:crust"
format = "[ $path ]($style)"
truncation_length = 3
truncation_symbol = "…/"

[directory.substitutions]
"Documents" = "󰈙 "
"Downloads" = " "
"Music" = "󰝚 "
"Pictures" = " "
"Developer" = "󰲋 "

[git_branch]
symbol = ""
style = "bg:yellow"
format = '[[ $symbol $branch ](fg:crust bg:yellow)]($style)'

[git_status]
style = "bg:yellow"
format = '[[($all_status$ahead_behind )](fg:crust bg:yellow)]($style)'

[nodejs]
symbol = ""
style = "bg:green"
format = '[[ $symbol( $version) ](fg:crust bg:green)]($style)'

[bun]
symbol = ""
style = "bg:green"
format = '[[ $symbol( $version) ](fg:crust bg:green)]($style)'

[c]
symbol = " "
style = "bg:green"
format = '[[ $symbol( $version) ](fg:crust bg:green)]($style)'

[rust]
symbol = ""
style = "bg:green"
format = '[[ $symbol( $version) ](fg:crust bg:green)]($style)'

[golang]
symbol = ""
style = "bg:green"
format = '[[ $symbol( $version) ](fg:crust bg:green)]($style)'

[php]
symbol = ""
style = "bg:green"
format = '[[ $symbol( $version) ](fg:crust bg:green)]($style)'

[java]
symbol = " "
style = "bg:green"
format = '[[ $symbol( $version) ](fg:crust bg:green)]($style)'

[kotlin]
symbol = ""
style = "bg:green"
format = '[[ $symbol( $version) ](fg:crust bg:green)]($style)'

[haskell]
symbol = ""
style = "bg:green"
format = '[[ $symbol( $version) ](fg:crust bg:green)]($style)'

[python]
symbol = ""
style = "bg:green"
python_binary = ["python3", "python"]
format = '[[ $symbol( $version)(\($virtualenv\)) ](fg:crust bg:green)]($style)'

[docker_context]
symbol = ""
style = "bg:sapphire"
format = '[[ $symbol( $context) ](fg:crust bg:sapphire)]($style)'

[conda]
symbol = "  "
style = "fg:crust bg:sapphire"
format = '[$symbol$environment ]($style)'
ignore_base = false

[time]
disabled = false
time_format = "%R"
style = "bg:lavender"
format = '[[  $time ](fg:crust bg:lavender)]($style)'

[line_break]
disabled = false

[character]
disabled = false
success_symbol = '[❯](bold fg:green)'
error_symbol = '[❯](bold fg:red)'
vimcmd_symbol = '[❮](bold fg:green)'
vimcmd_replace_one_symbol = '[❮](bold fg:lavender)'
vimcmd_replace_symbol = '[❮](bold fg:lavender)'
vimcmd_visual_symbol = '[❮](bold fg:yellow)'

[cmd_duration]
show_milliseconds = true
format = " in $duration "
style = "bg:lavender"
disabled = false
show_notifications = true
min_time_to_notify = 45000

[palettes.catppuccin_mocha]
rosewater = "#f5e0dc"
flamingo = "#f2cdcd"
pink = "#f5c2e7"
mauve = "#cba6f7"
red = "#f38ba8"
maroon = "#eba0ac"
peach = "#fab387"
yellow = "#f9e2af"
green = "#a6e3a1"
teal = "#94e2d5"
sky = "#89dceb"
sapphire = "#74c7ec"
blue = "#89b4fa"
lavender = "#b4befe"
text = "#cdd6f4"
subtext1 = "#bac2de"
subtext0 = "#a6adc8"
overlay2 = "#9399b2"
overlay1 = "#7f849c"
overlay0 = "#6c7086"
surface2 = "#585b70"
surface1 = "#45475a"
surface0 = "#313244"
base = "#1e1e2e"
mantle = "#181825"
crust = "#11111b"

[palettes.catppuccin_frappe]
rosewater = "#f2d5cf"
flamingo = "#eebebe"
pink = "#f4b8e4"
mauve = "#ca9ee6"
red = "#e78284"
maroon = "#ea999c"
peach = "#ef9f76"
yellow = "#e5c890"
green = "#a6d189"
teal = "#81c8be"
sky = "#99d1db"
sapphire = "#85c1dc"
blue = "#8caaee"
lavender = "#babbf1"
text = "#c6d0f5"
subtext1 = "#b5bfe2"
subtext0 = "#a5adce"
overlay2 = "#949cbb"
overlay1 = "#838ba7"
overlay0 = "#737994"
surface2 = "#626880"
surface1 = "#51576d"
surface0 = "#414559"
base = "#303446"
mantle = "#292c3c"
crust = "#232634"

[palettes.catppuccin_latte]
rosewater = "#dc8a78"
flamingo = "#dd7878"
pink = "#ea76cb"
mauve = "#8839ef"
red = "#d20f39"
maroon = "#e64553"
peach = "#fe640b"
yellow = "#df8e1d"
green = "#40a02b"
teal = "#179299"
sky = "#04a5e5"
sapphire = "#209fb5"
blue = "#1e66f5"
lavender = "#7287fd"
text = "#4c4f69"
subtext1 = "#5c5f77"
subtext0 = "#6c6f85"
overlay2 = "#7c7f93"
overlay1 = "#8c8fa1"
overlay0 = "#9ca0b0"
surface2 = "#acb0be"
surface1 = "#bcc0cc"
surface0 = "#ccd0da"
base = "#eff1f5"
mantle = "#e6e9ef"
crust = "#dce0e8"

[palettes.catppuccin_macchiato]
rosewater = "#f4dbd6"
flamingo = "#f0c6c6"
pink = "#f5bde6"
mauve = "#c6a0f6"
red = "#ed8796"
maroon = "#ee99a0"
peach = "#f5a97f"
yellow = "#eed49f"
green = "#a6da95"
teal = "#8bd5ca"
sky = "#91d7e3"
sapphire = "#7dc4e4"
blue = "#8aadf4"
lavender = "#b7bdf8"
text = "#cad3f5"
subtext1 = "#b8c0e0"
subtext0 = "#a5adcb"
overlay2 = "#939ab7"
overlay1 = "#8087a2"
overlay0 = "#6e738d"
surface2 = "#5b6078"
surface1 = "#494d64"
surface0 = "#363a4f"
base = "#24273a"
mantle = "#1e2030"
crust = "#181926"
```
### vscode.toml
```toml
"$schema" = 'https://starship.rs/config-schema.json'

format = """
[](color_orange)\
$os\
$username\
[](bg:color_yellow fg:color_orange)\
$directory\
[](fg:color_yellow bg:color_aqua)\
$git_branch\
$git_status\
[](fg:color_aqua bg:color_blue)\
$c\
$cpp\
$rust\
$golang\
$nodejs\
$bun\
$php\
$java\
$kotlin\
$haskell\
$python\
[](fg:color_blue bg:color_bg3)\
$docker_context\
$conda\
$pixi\
[](fg:color_bg3 bg:color_bg1)\
$time\
[ ](fg:color_bg1)\
$line_break$character"""

palette = 'gruvbox_dark'

[palettes.gruvbox_dark]
color_fg0 = '#fbf1c7'
color_bg1 = '#3c3836'
color_bg3 = '#665c54'
color_blue = '#458588'
color_aqua = '#689d6a'
color_green = '#98971a'
color_orange = '#d65d0e'
color_purple = '#b16286'
color_red = '#cc241d'
color_yellow = '#d79921'

[os]
disabled = false
style = "bg:color_orange fg:color_fg0"

[os.symbols]
Windows = "󰍲"
Ubuntu = "󰕈"
SUSE = ""
Raspbian = "󰐿"
Mint = "󰣭"
Macos = "󰀵"
Manjaro = ""
Linux = "󰌽"
Gentoo = "󰣨"
Fedora = "󰣛"
Alpine = ""
Amazon = ""
Android = ""
AOSC = ""
Arch = "󰣇"
Artix = "󰣇"
EndeavourOS = ""
CentOS = ""
Debian = "󰣚"
Redhat = "󱄛"
RedHatEnterprise = "󱄛"
Pop = ""

[username]
show_always = true
style_user = "bg:color_orange fg:color_fg0"
style_root = "bg:color_orange fg:color_fg0"
format = '[ $user ]($style)'

[directory]
style = "fg:color_fg0 bg:color_yellow"
format = "[ $path ]($style)"
truncation_length = 3
truncation_symbol = "…/"

[directory.substitutions]
"Documents" = "󰈙 "
"Downloads" = " "
"Music" = "󰝚 "
"Pictures" = " "
"Developer" = "󰲋 "

[git_branch]
symbol = ""
style = "bg:color_aqua"
format = '[[ $symbol $branch ](fg:color_fg0 bg:color_aqua)]($style)'

[git_status]
style = "bg:color_aqua"
format = '[[($all_status$ahead_behind )](fg:color_fg0 bg:color_aqua)]($style)'

[nodejs]
symbol = ""
style = "bg:color_blue"
format = '[[ $symbol( $version) ](fg:color_fg0 bg:color_blue)]($style)'

[bun]
symbol = ""
style = "bg:color_blue"
format = '[[ $symbol( $version) ](fg:color_fg0 bg:color_blue)]($style)'

[c]
symbol = " "
style = "bg:color_blue"
format = '[[ $symbol( $version) ](fg:color_fg0 bg:color_blue)]($style)'

[cpp]
symbol = " "
style = "bg:color_blue"
format = '[[ $symbol( $version) ](fg:color_fg0 bg:color_blue)]($style)'

[rust]
symbol = ""
style = "bg:color_blue"
format = '[[ $symbol( $version) ](fg:color_fg0 bg:color_blue)]($style)'

[golang]
symbol = ""
style = "bg:color_blue"
format = '[[ $symbol( $version) ](fg:color_fg0 bg:color_blue)]($style)'

[php]
symbol = ""
style = "bg:color_blue"
format = '[[ $symbol( $version) ](fg:color_fg0 bg:color_blue)]($style)'

[java]
symbol = ""
style = "bg:color_blue"
format = '[[ $symbol( $version) ](fg:color_fg0 bg:color_blue)]($style)'

[kotlin]
symbol = ""
style = "bg:color_blue"
format = '[[ $symbol( $version) ](fg:color_fg0 bg:color_blue)]($style)'

[haskell]
symbol = ""
style = "bg:color_blue"
format = '[[ $symbol( $version) ](fg:color_fg0 bg:color_blue)]($style)'

[python]
symbol = ""
style = "bg:color_blue"
python_binary = ["python3", "python"]
format = '[[ $symbol( $version)(\($virtualenv\)) ](fg:color_fg0 bg:color_blue)]($style)'

[docker_context]
symbol = ""
style = "bg:color_bg3"
format = '[[ $symbol( $context) ](fg:#83a598 bg:color_bg3)]($style)'

[conda]
style = "bg:color_bg3"
format = '[[ $symbol( $environment) ](fg:#83a598 bg:color_bg3)]($style)'

[pixi]
style = "bg:color_bg3"
format = '[[ $symbol( $version)( $environment) ](fg:color_fg0 bg:color_bg3)]($style)'

[time]
disabled = false
time_format = "%R"
style = "bg:color_bg1"
format = '[[  $time ](fg:color_fg0 bg:color_bg1)]($style)'

[line_break]
disabled = false

[character]
disabled = false
success_symbol = '[](bold fg:color_green)'
error_symbol = '[](bold fg:color_red)'
vimcmd_symbol = '[](bold fg:color_green)'
vimcmd_replace_one_symbol = '[](bold fg:color_purple)'
vimcmd_replace_symbol = '[](bold fg:color_purple)'
vimcmd_visual_symbol = '[](bold fg:color_yellow)'
```
### default.toml
```toml
"$schema" = 'https://starship.rs/config-schema.json'

continuation_prompt = "[.](bright-black) "

[character]
success_symbol = "[>](bold green)"
error_symbol = "[x](bold red)"
vimcmd_symbol = "[<](bold green)"
vimcmd_visual_symbol = "[<](bold yellow)"
vimcmd_replace_symbol = "[<](bold purple)"
vimcmd_replace_one_symbol = "[<](bold purple)"

[git_commit]
tag_symbol = " tag "

[git_status]
ahead = ">"
behind = "<"
diverged = "<>"
renamed = "r"
deleted = "x"

[aws]
symbol = "aws "

[azure]
symbol = "az "

[battery]
full_symbol = "full "
charging_symbol = "charging "
discharging_symbol = "discharging "
unknown_symbol = "unknown "
empty_symbol = "empty "

[buf]
symbol = "buf "

[bun]
symbol = "bun "

[c]
symbol = "C "

[cpp]
symbol = "C++ "

[cobol]
symbol = "cobol "

[conda]
symbol = "conda "

[container]
symbol = "container "

[crystal]
symbol = "cr "

[cmake]
symbol = "cmake "

[daml]
symbol = "daml "

[dart]
symbol = "dart "

[deno]
symbol = "deno "

[dotnet]
format = "via [$symbol($version )(target $tfm )]($style)"
symbol = ".NET "

[directory]
read_only = " ro"

[docker_context]
symbol = "docker "

[elixir]
symbol = "exs "

[elm]
symbol = "elm "

[erlang]
symbol = "erl "

[fennel]
symbol = "fnl "

[fortran]
symbol = "fortran "

[fossil_branch]
symbol = "fossil "
truncation_symbol = "..."

[gcloud]
symbol = "gcp "

[git_branch]
symbol = "git "
truncation_symbol = "..."

[gleam]
symbol = "gleam "

[golang]
symbol = "go "

[gradle]
symbol = "gradle "

[guix_shell]
symbol = "guix "

[haskell]
symbol = "haskell "

[haxe]
symbol = "hx "

[helm]
symbol = "helm "

[hg_branch]
symbol = "hg "
truncation_symbol = "..."

[hostname]
ssh_symbol = "ssh "

[java]
symbol = "java "

[jobs]
symbol = "*"

[julia]
symbol = "jl "

[kotlin]
symbol = "kt "

[kubernetes]
symbol = "kubernetes "

[lua]
symbol = "lua "

[maven]
symbol = "maven "

[nodejs]
symbol = "nodejs "

[memory_usage]
symbol = "memory "

[meson]
symbol = "meson "
truncation_symbol = "..."

[mojo]
symbol = "mojo "

[nats]
symbol = "nats "

[netns]
symbol = "netns "

[nim]
symbol = "nim "

[nix_shell]
symbol = "nix "

[ocaml]
symbol = "ml "

[odin]
symbol = "odin "

[opa]
symbol = "opa "

[openstack]
symbol = "openstack "

[os.symbols]
AIX = "aix "
Alpaquita = "alq "
AlmaLinux = "alma "
Alpine = "alp "
ALTLinux = "alt "
Amazon = "amz "
Android = "andr "
AOSC = "aosc "
Arch = "rch "
Artix = "atx "
Bluefin = "blfn "
CachyOS = "cach "
CentOS = "cent "
Debian = "deb "
DragonFly = "dfbsd "
Elementary = "elem "
Emscripten = "emsc "
EndeavourOS = "ndev "
Fedora = "fed "
FreeBSD = "fbsd "
Garuda = "garu "
Gentoo = "gent "
HardenedBSD = "hbsd "
Illumos = "lum "
Ios = "ios "
InstantOS = "inst "
Kali = "kali "
Linux = "lnx "
Mabox = "mbox "
Macos = "mac "
Manjaro = "mjo "
Mariner = "mrn "
MidnightBSD = "mid "
Mint = "mint "
NetBSD = "nbsd "
NixOS = "nix "
Nobara = "nbra "
OpenBSD = "obsd "
OpenCloudOS = "ocos "
openEuler = "oeul "
openSUSE = "osuse "
OracleLinux = "orac "
PikaOS = "pika "
Pop = "pop "
Raspbian = "rasp "
Redhat = "rhl "
RedHatEnterprise = "rhel "
RockyLinux = "rky "
Redox = "redox "
Solus = "sol "
SUSE = "suse "
Ubuntu = "ubnt "
Ultramarine = "ultm "
Unknown = "unk "
Uos = "uos "
Void = "void "
Windows = "win "
Zorin = "zorn "

[package]
symbol = "pkg "

[perl]
symbol = "pl "

[php]
symbol = "php "

[pijul_channel]
symbol = "pijul "
truncation_symbol = "..."

[pixi]
symbol = "pixi "

[pulumi]
symbol = "pulumi "

[purescript]
symbol = "purs "

[python]
symbol = "py "
python_binary = ["python3", "python"]

[quarto]
symbol = "quarto "

[raku]
symbol = "raku "

[red]
symbol = "red "

[rlang]
symbol = "r "

[ruby]
symbol = "rb "

[rust]
symbol = "rs "

[scala]
symbol = "scala "

[shlvl]
symbol = "shlvl "

[spack]
symbol = "spack "

[solidity]
symbol = "solidity "

[status]
symbol = "[x](bold red) "
not_executable_symbol = "noexec"
not_found_symbol = "notfound"
sigint_symbol = "sigint"
signal_symbol = "sig"

[sudo]
symbol = "sudo "

[swift]
symbol = "swift "

[typst]
symbol = "typst "

[vagrant]
symbol = "vagrant "

[terraform]
symbol = "terraform "

[xmake]
symbol = "xmake "

[zig]
symbol = "zig "
```

## 13. sing-box配置
首先安装sing-box:
```bash
sudo curl -fsSL https://sing-box.app/install.sh | sh
```
然后编辑sing-box配置`/etc/sing-box/config.json`:
### 线路机服务端配置
```json
{
    "log": {
        "disabled": false,
        "level": "info",
        "output": "/var/log/sing-box/sing-box.log",
        "timestamp": true
    },
    "http_clients": [
        {
            "tag": "default-client",
            "detour": "direct-out"
        }
    ],
    "dns": {
        "servers": [
            {
                "type": "hosts",
                "predefined": {
                    "cco.cco.moe": "75.31.25.246",
                    "she.cco.moe": "68.68.248.70",
                    "cat.cco.moe": "186.241.86.42",
                    "ani.cco.moe": "82.108.155.40",
                    "star.cco.moe": "23.236.72.44",
                    "edge.cco.moe": "80.47.64.106",
                    "blossom.cco.moe": "208.76.154.157"
                },
                "tag": "local-hosts"
            },
            {
                "type": "https",
                "server": "1.1.1.1",
                "server_port": 443,
                "path": "/dns-query",
                "tls": {
                    "enabled": true,
                    "insecure": false
                },
                "detour": "direct-out",
                "tag": "cloudflare-dns"
            },
            {
                "type": "https",
                "server": "8.8.8.8",
                "server_port": 443,
                "path": "/dns-query",
                "tls": {
                    "enabled": true,
                    "insecure": false
                },
                "detour": "direct-out",
                "tag": "google-dns"
            },
            {
                "type": "local",
                "tag": "local-dns"
            }
        ],
        "rules": [
          {
            "action": "evaluate",
            "server": "cloudflare-dns",
            "timeout": "2s"
          },
          {
            "type": "logical",
            "mode": "or",
            "rules": [
              {
                "match_response": true,
                "response_rcode": "NOERROR"
              },
              {
                "match_response": true,
                "response_rcode": "NXDOMAIN"
              }
            ],
            "action": "respond"
          },
          {
            "action": "evaluate",
            "server": "google-dns",
            "timeout": "2s"
          },
          {
            "type": "logical",
            "mode": "or",
            "rules": [
              {
                "match_response": true,
                "response_rcode": "NOERROR"
              },
              {
                "match_response": true,
                "response_rcode": "NXDOMAIN"
              }
            ],
            "action": "respond"
          }
        ],
        "disable_cache": false,
        "optimistic": {
            "enabled": true,
            "timeout": "2d"
        },
        "final": "local-dns"
    },
    "inbounds": [
        {
            "type": "anytls",
            "listen": "127.0.0.1",
            "listen_port": 4443,
            "users": [
                {
                    "name": "",
                    "password": ""
                },
                {
                    "name": "",
                    "password": ""
                }
            ],
            "tls": {
                "enabled": true,
                "server_name": "",
                "certificate_path": "/etc/nginx/ssl/<server_name>/fullchain.pem",
                "key_path": "/etc/nginx/ssl/<server_name>/key.pem"
            },
            "tcp_fast_open": true,
            "tag": ""
        }
    ],
    "outbounds": [
        {
            "type": "direct",
            "tcp_fast_open": true,
            "domain_resolver": "cloudflare-dns",
            "tag": "direct-out"
        },
        {
            "type": "anytls",
            "server": "",
            "server_port": 8443,
            "password": "",
            "tls": {
                "enabled": true,
                "server_name": "",
                "insecure": false,
                "certificate_public_key_sha256": [
                    ""
                ]
            },
            "domain_resolver": "local-hosts",
            "tag": ""
        },
        {
            "type": "block",
            "tag": "block"
        }
    ],
    "route": {
        "default_http_client": "default-client",
        "default_domain_resolver": "local-dns",
        "rules": [
            {
                "action": "sniff"
            },
            {
                "type": "logical",
                "mode": "or",
                "rules": [
                    {
                        "ip_is_private": true
                    },
                    {
                        "port": [
                            25,
                            465,
                            587,
                            2525
                        ]
                    },
                    {
                        "network": "udp",
                        "port": 443
                    }
                ],
                "action": "reject",
                "method": "default",
                "no_drop": false
            },
            {
                "inbound": "",
                "auth_user": [
                    ""
                ],
                "action": "route",
                "outbound": "direct-out"
            },
            {
                "inbound": "",
                "auth_user": [
                    ""
                ],
                "action": "route",
                "outbound": ""
            }
        ],
        "final": "block"
    },
    "experimental": {
        "cache_file": {
            "enabled": true,
            "store_dns": true
        }
    }
}
```
### 落地机服务端配置
```json
{
    "log": {
        "disabled": false,
        "level": "info",
        "output": "/var/log/sing-box/sing-box.log",
        "timestamp": true
    },
    "http_clients": [
        {
            "tag": "default-client",
            "detour": "direct-out"
        }
    ],
    "dns": {
        "servers": [
            {
                "type": "hosts",
                "predefined": {
                    "cco.cco.moe": "75.31.25.246",
                    "she.cco.moe": "68.68.248.70",
                    "cat.cco.moe": "186.241.86.42",
                    "ani.cco.moe": "82.108.155.40",
                    "star.cco.moe": "23.236.72.44",
                    "edge.cco.moe": "80.47.64.106",
                    "blossom.cco.moe": "208.76.154.157"
                },
                "tag": "local-hosts"
            },
            {
                "type": "https",
                "server": "1.1.1.1",
                "server_port": 443,
                "path": "/dns-query",
                "tls": {
                    "enabled": true,
                    "insecure": false
                },
                "detour": "direct-out",
                "tag": "cloudflare-dns"
            },
            {
                "type": "https",
                "server": "8.8.8.8",
                "server_port": 443,
                "path": "/dns-query",
                "tls": {
                    "enabled": true,
                    "insecure": false
                },
                "detour": "direct-out",
                "tag": "google-dns"
            },
            {
                "type": "local",
                "tag": "local-dns"
            }
        ],
        "rules": [
          {
            "action": "evaluate",
            "server": "cloudflare-dns",
            "timeout": "2s"
          },
          {
            "type": "logical",
            "mode": "or",
            "rules": [
              {
                "match_response": true,
                "response_rcode": "NOERROR"
              },
              {
                "match_response": true,
                "response_rcode": "NXDOMAIN"
              }
            ],
            "action": "respond"
          },
          {
            "action": "evaluate",
            "server": "google-dns",
            "timeout": "2s"
          },
          {
            "type": "logical",
            "mode": "or",
            "rules": [
              {
                "match_response": true,
                "response_rcode": "NOERROR"
              },
              {
                "match_response": true,
                "response_rcode": "NXDOMAIN"
              }
            ],
            "action": "respond"
          }
        ],
        "disable_cache": false,
        "optimistic": {
            "enabled": true,
            "timeout": "2d"
        },
        "final": "local-dns"
    },
    "inbounds": [
        {
            "type": "anytls",
            "listen": "127.0.0.1",
            "listen_port": 4443,
            "users": [
                {
                    "name": "",
                    "password": ""
                },
                {
                    "name": "",
                    "password": ""
                },
                {
                    "name": "",
                    "password": ""
                }
            ],
            "tls": {
                "enabled": true,
                "server_name": "",
                "certificate_path": "/etc/nginx/ssl/<server_name>/fullchain.pem",
                "key_path": "/etc/nginx/ssl/<server_name>/key.pem"
            },
            "tcp_fast_open": true,
            "tag": ""
        }
    ],
    "outbounds": [
        {
            "type": "direct",
            "tcp_fast_open": true,
            "domain_resolver": "cloudflare-dns",
            "tag": "direct-out"
        },
        {
            "type": "block",
            "tag": "block"
        }
    ],
    "route": {
        "default_http_client": "default-client",
        "default_domain_resolver": "local-dns",
        "rules": [
            {
                "action": "sniff"
            },
            {
                "type": "logical",
                "mode": "or",
                "rules": [
                    {
                        "ip_is_private": true
                    },
                    {
                        "port": [
                            25,
                            465,
                            587,
                            2525
                        ]
                    },
                    {
                        "network": "udp",
                        "port": 443
                    }
                ],
                "action": "reject",
                "method": "default",
                "no_drop": false
            },
            {
                "inbound": "",
                "auth_user": [
                    "",
                    "",
                    ""
                ],
                "action": "route",
                "outbound": "direct-out"
            }
        ],
        "final": "block"
    },
    "experimental": {
        "cache_file": {
            "enabled": true,
            "store_dns": true
        }
    }
}
```
然后给sing-box的日志目录授权:
```bash
sudo chown -R sing-box:sing-box /var/log/sing-box
```
然后开启自启并运行:
```bash
sudo systemctl enable sing-box && sudo systemctl start --now sing-box
```
查看运行状态:
```bash
sudo systemctl status sing-box
```

## 14. xray配置
首先安装xray:
```bash
sudo bash -c "$(curl -L https://github.com/XTLS/Xray-install/raw/main/install-release.sh)" @ install
```
然后编辑xray配置文件`/usr/local/etc/xray/config.json`:
### 线路机服务端配置
```json
{
    "log": {
        "access": "/var/log/xray/access.log",
        "error": "/var/log/xray/error.log",
        "loglevel": "info",
        "dnsLog": false,
        "maskAddress": "quarter"
    },
    "dns": {
        "hosts": {
            "eva.eva.cm": "75.31.25.246",
            "she.eva.cm": "68.68.248.70",
            "cat.eva.cm": "186.241.86.42",
            "ani.eva.cm": "82.108.155.40",
            "star.eva.cm": "23.236.72.44",
            "edge.eva.cm": "80.47.64.106",
            "blossom.eva.cm": "208.76.154.157"
        },
        "servers": [
            "https+local://1.1.1.1/dns-query",
            "https+local://8.8.8.8/dns-query",
            "tcp+local://1.1.1.1",
            "tcp+local://8.8.8.8",
            "localhost"
        ],
        "queryStrategy": "UseSystem",
        "disableCache": false,
        "serveStale": true,
        "serveExpiredTTL": 172800,
        "disableFallback": false,
        "enableParallelQuery": false,
        "useSystemHosts": false
    },
    "inbounds": [
        {
            "listen": "127.0.0.1",
            "port": 4433,
            "protocol": "vless",
            "settings": {
                "users": [
                    {
                        "id": "",
                        "level": 0,
                        "email": "",
                        "flow": "xtls-rprx-vision"
                    }
                ],
                "flow": "",
                "decryption": ""
            },
            "streamSettings": {
                "method": "xhttp",
                "security": "reality",
                "xhttpSettings": {
                    "path": "/api/v2/"
                },
                "realitySettings": {
                    "target": "127.0.0.1:10443",
                    "serverNames": [
                        ""
                    ],
                    "privateKey": "",
                    "shortIds": [
                        ""
                    ]
                },
                "sockopt": {
                    "tcpFastOpen": true
                }
            },
            "sniffing": {
                "enabled": true,
                "destOverride": [
                    "http",
                    "tls",
                    "quic"
                ],
                "metadataOnly": false,
                "domainsExcluded": [
                    "courier.push.apple.com",
                    "Mijia Cloud",
                    "dlg.io.mi.com"
                ],
                "routeOnly": true
            },
            "tag": ""
        }
    ],
    "outbounds": [
        {
            "protocol": "freedom",
            "settings": {
                "userLevel": 0,
                "finalRules": [
                    {
                        "action": "block",
                        "network": "udp",
                        "port": "443",
                        "delay": "30-90"
                    }
                ]
            },
            "streamSettings": {
                "sockopt": {
                    "tcpFastOpen": true,
                    "domainStrategy": "UseIP"
                }
            },
            "tag": "direct"
        },
        {
            "protocol": "vless",
            "settings": {
                "address": "",
                "port": 8443,
                "id": "",
                "encryption": "",
                "flow": "xtls-rprx-vision",
                "level": 0
            },
            "streamSettings": {
                "method": "raw",
                "security": "tls",
                "tlsSettings": {
                    "serverName": "",
                    "fingerprint": "chrome"
                },
                "sockopt": {
                    "tcpFastOpen": true,
                    "domainStrategy": "UseIP"
                }
            },
            "targetStrategy": "AsIs",
            "tag": ""
        },
        {
            "protocol": "blackhole",
            "tag": "block"
        }
    ],
    "routing": {
        "domainStrategy": "AsIs",
        "rules": [
            {
                "ip": [
                    "geoip:private"
                ],
                "outboundTag": "block"
            },
            {
                "network": "tcp",
                "port": "25,465,587,2525",
                "outboundTag": "block"
            },
            {
                "inboundTag": [
                    ""
                ],
                "user": [
                    ""
                ],
                "vlessRoute": "1",
                "outboundTag": "direct"
            },
            {
                "inboundTag": [
                    ""
                ],
                "user": [
                    ""
                ],
                "vlessRoute": "2",
                "outboundTag": ""
            },
            {
                "network": "tcp,udp",
                "outboundTag": "block"
            }
        ]
    },
    "policy": {
        "levels": {
            "0": {
                "handshake": 60,
                "connIdle": 300,
                "uplinkOnly": 0,
                "downlinkOnly": 0,
                "statsUserUplink": false,
                "statsUserDownlink": false,
                "statsUserOnline": false
            }
        },
        "system": {
            "statsInboundUplink": false,
            "statsInboundDownlink": false,
            "statsOutboundUplink": false,
            "statsOutboundDownlink": false
        }
    }
}
```
### 落地机服务端配置
```json
{
    "log": {
        "access": "/var/log/xray/access.log",
        "error": "/var/log/xray/error.log",
        "loglevel": "info",
        "dnsLog": false,
        "maskAddress": "quarter"
    },
    "dns": {
        "hosts": {
            "eva.eva.cm": "75.31.25.246",
            "she.eva.cm": "68.68.248.70",
            "cat.eva.cm": "186.241.86.42",
            "ani.eva.cm": "82.108.155.40",
            "star.eva.cm": "23.236.72.44",
            "edge.eva.cm": "80.47.64.106",
            "blossom.eva.cm": "208.76.154.157"
        },
        "servers": [
            "https+local://1.1.1.1/dns-query",
            "https+local://8.8.8.8/dns-query",
            "tcp+local://1.1.1.1",
            "tcp+local://8.8.8.8",
            "localhost"
        ],
        "queryStrategy": "UseSystem",
        "disableCache": false,
        "serveStale": true,
        "serveExpiredTTL": 172800,
        "disableFallback": false,
        "enableParallelQuery": false,
        "useSystemHosts": false
    },
    "inbounds": [
        {
            "listen": "127.0.0.1",
            "port": 4433,
            "protocol": "vless",
            "settings": {
                "users": [
                    {
                        "id": "",
                        "level": 0,
                        "email": "",
                        "flow": "xtls-rprx-vision"
                    },
                    {
                        "id": "",
                        "level": 0,
                        "email": "",
                        "flow": "xtls-rprx-vision"
                    },
                    {
                        "id": "",
                        "level": 0,
                        "email": "",
                        "flow": "xtls-rprx-vision"
                    }
                ],
                "flow": "",
                "decryption": ""
            },
            "streamSettings": {
                "method": "raw",
                "security": "tls",
                "tlsSettings": {
                    "serverName": "",
                    "rejectUnknownSni": true,
                    "certificates": [
                        {
                            "certificateFile": "/etc/nginx/ssl/<server_name>/fullchain.pem",
                            "keyFile": "/etc/nginx/ssl/<server_name>/key.pem"
                        }
                    ],
                    "fingerprint": "chrome"
                },
                "sockopt": {
                    "tcpFastOpen": true
                }
            },
            "sniffing": {
                "enabled": true,
                "destOverride": [
                    "http",
                    "tls",
                    "quic"
                ],
                "metadataOnly": false,
                "domainsExcluded": [
                    "courier.push.apple.com",
                    "Mijia Cloud",
                    "dlg.io.mi.com"
                ],
                "routeOnly": true
            },
                "tag": ""
        }
    ],
    "outbounds": [
        {
            "protocol": "freedom",
            "settings": {
                "userLevel": 0,
                "finalRules": [
                    {
                        "action": "block",
                        "network": "udp",
                        "port": "443",
                        "delay": "30-90"
                    }
                ]
            },
            "streamSettings": {
                "sockopt": {
                    "tcpFastOpen": true,
                    "domainStrategy": "UseIP"
                }
            },
            "tag": "direct"
        },
        {
            "protocol": "blackhole",
            "tag": "block"
        }
    ],
    "routing": {
        "domainStrategy": "AsIs",
        "rules": [
            {
                "ip": [
                    "geoip:private"
                ],
                "outboundTag": "block"
            },
            {
                "network": "tcp",
                "port": "25,465,587,2525",
                "outboundTag": "block"
            },
            {
                "inboundTag": [
                    ""
                ],
                "user": [
                    ",
                    "",
                    ""
                ],
                "outboundTag": "direct"
            },
            {
                "network": "tcp,udp",
                "outboundTag": "block"
            }
        ]
    },
    "policy": {
        "levels": {
            "0": {
                "handshake": 60,
                "connIdle": 300,
                "uplinkOnly": 0,
                "downlinkOnly": 0,
                "statsUserUplink": false,
                "statsUserDownlink": false,
                "statsUserOnline": false
            }
        },
        "system": {
            "statsInboundUplink": false,
            "statsInboundDownlink": false,
            "statsOutboundUplink": false,
            "statsOutboundDownlink": false
        }
    }
}
```
然后给xray的日志目录授权:
```bash
sudo mkdir -p /var/log/xray
sudo touch /var/log/xray/access.log
sudo touch /var/log/xray/error.log
sudo chown -R xray:xray /var/log/xray
sudo chmod 750 /var/log/xray
sudo chmod 640 /var/log/xray/*.log
```
然后开启自启并运行:
```bash
sudo systemctl enable xray && sudo systemctl start --now xray
```
查看运行状态:
```bash
sudo systemctl status xray
```

## 15. nginx配置
首先安装官方源nginx:
```bash
# 保存官方公钥, 用于验证软件包签名
sudo curl -fsSL https://nginx.org/keys/nginx_signing.key -o /usr/share/keyrings/nginx.asc
chmod 644 /usr/share/keyrings/nginx.asc
```
如果系统是Debian 12, 则添加Debian 12对应仓库: 
```bash
echo 'deb [signed-by=/usr/share/keyrings/nginx.asc] https://nginx.org/packages/debian bookworm nginx' > /etc/apt/sources.list.d/nginx.list
```
如果系统是Debian 13, 则添加Debian 13对应仓库: 
```bash
echo 'deb [signed-by=/usr/share/keyrings/nginx.asc] https://nginx.org/packages/debian trixie nginx' > /etc/apt/sources.list.d/nginx.list
```
刷新列表并查看候选版本: 
```bash
sudo apt update && sudo apt-cache policy nginx
```
确认候选版本来自 nginx.org 后, 执行:
```bash
sudo apt install nginx
```
遇到 nginx.conf 替换提示, 选 N 保留现有配置. 然后修改`/etc/nginx/nginx.conf`配置:
```nginx
user nginx;
worker_processes auto;
worker_rlimit_nofile 65535;

error_log /var/log/nginx/error.log warn;
pid /run/nginx.pid;

events {
    worker_connections 4096;
}

http {
    include /etc/nginx/mime.types;
    default_type application/octet-stream;

    log_format main '$remote_addr - $remote_user [$time_local] '
                    '"$request" $status $body_bytes_sent '
                    '"$http_referer" "$http_user_agent" '
                    '"$http_x_forwarded_for"';

    access_log /var/log/nginx/access.log main;

    sendfile on;
    tcp_nopush on;

    keepalive_timeout 65;

    types_hash_max_size 2048;
    server_tokens off;

    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_session_cache shared:SSL:10m;
    ssl_session_timeout 1d;

    gzip on;
    gzip_vary on;
    gzip_comp_level 4;
    gzip_min_length 1024;

    gzip_types
        text/plain
        text/css
        text/javascript
        application/javascript
        application/json
        application/xml
        image/svg+xml;

    include /etc/nginx/conf.d/*.conf;
}

# Important! Must be added!
stream {
    include /etc/nginx/stream-conf.d/*.conf;
}
```
然后创建`/etc/nginx/stream-conf.d/443-sni.conf`:
```nginx
map $ssl_preread_server_name $tls_backend {
    she.eva.cm    xray;
    she.cco.moe    sing-box;

    # 空 SNI、IP 直连、未知域名全部送到拒绝后端
    default    reject;
}

map $tls_backend $log_stream_443 {
    reject  0;
    default 1;
}

upstream xray {
    server 127.0.0.1:4433;
}

upstream sing-box {
    server 127.0.0.1:4443;
}

upstream reject {
    server 127.0.0.1:4444;
}

# 必须放在 stream 上下文中、server 外面
log_format stream_route
    '$remote_addr:$remote_port [$time_local] '
    'sni="$ssl_preread_server_name" '
    'alpn="$ssl_preread_alpn_protocols" '
    'route="$tls_backend" '
    'upstream="$upstream_addr" '
    'status=$status '
    'client_sent=$bytes_received '
    'client_received=$bytes_sent '
    'upstream_sent=$upstream_bytes_sent '
    'upstream_received=$upstream_bytes_received '
    'connect_time=$upstream_connect_time '
    'session_time=$session_time';

# 内部静默拒绝器：接受连接后不返回任何内容，直接关闭
server {
    listen 127.0.0.1:4444;
    return "";
    access_log off;
}

server {
	# 如果是线路机则使用443端口, 如果是落地机则使用8443端口
    listen 443 fastopen=256;
    listen [::]:443 fastopen=256;

    ssl_preread on;
    preread_timeout 5s;
    proxy_pass $tls_backend;

    proxy_connect_timeout 2s;
    proxy_timeout 1h;
    proxy_socket_keepalive on;

    access_log /var/log/nginx/stream-443-access.log stream_route if=$log_stream_443;
    error_log  /var/log/nginx/stream-443-error.log warn;
}
```

---

> [!warning] 以下仅需在线路机上配置，落地机请直接跳过

然后添加`/etc/nginx/conf.d/default-deny.conf`配置:
```nginx
# HTTP default reject
server {
	listen 80 default_server;
	listen [::]:80 default_server;

	server_name _;
	return 444;
}
```

然后添加`/etc/nginx/conf.d/main.conf`配置, 这里分两个网站资源两套配置:
**evacm** 
```nginx
# /etc/nginx/conf.d/evacm.conf — load once in http {}.
map $uri $evacm_asset_expires {
    default -1;
    ~*\.(webp|jpg|jpeg|png|gif|ico|svg|woff2)$ 7d;
}

server {
    listen 80;
    listen [::]:80;
    include /etc/nginx/snippets/<>.eva.cm.conf;

    # No HTTP-01 webroot, as in the original deployment.
    location / {
        return 301 https://$server_name$request_uri;
    }
}

server {
    listen 80;
    listen [::]:80;
    include /etc/nginx/snippets/<>.cco.moe.conf;

    # No HTTP-01 webroot, as in the original deployment.
    location / {
        return 301 https://$server_name$request_uri;
    }
}

server {
    listen 127.0.0.1:10443 ssl;
    listen [::1]:10443 ssl;
    include /etc/nginx/snippets/<>.eva.cm.conf;

    index index.html;
    autoindex off;
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_session_cache shared:eva_TLS:10m;
    ssl_session_timeout 1h;
    port_in_redirect off;
    server_tokens off;

    include /etc/nginx/snippets/eva-headers.conf;
    location ~ /\. { return 404; }
    location ~* \.mp4$ { return 404; }

    location = / {
        try_files /index.html =404;
        expires -1;
    }

    location = /index.html {
        return 301 https://$server_name/$is_args$args;
    }

    # Only serve this site's generated HLS directory.
    location ~ ^/media/(?<evacm_requested_dir>[a-zA-Z0-9_-]+)/[^/]+\.(m3u8|m4s)$ {
        if ($evacm_requested_dir != $evacm_media_dir) { return 404; }
        valid_referers server_names;
        if ($invalid_referer) { return 404; }
        if ($http_sec_fetch_dest = document) { return 404; }

        types {
            application/vnd.apple.mpegurl m3u8;
            video/mp4 m4s;
        }
        default_type application/octet-stream;
        try_files $uri =404;
        expires -1;

        include /etc/nginx/snippets/eva-headers.conf;
        add_header Content-Disposition "inline" always;
        add_header Cross-Origin-Resource-Policy "same-origin" always;
    }

    location /content/ {
        if ($uri != $evacm_profile_uri) { return 404; }
        valid_referers server_names;
        if ($invalid_referer) { return 404; }
        if ($http_sec_fetch_dest = document) { return 404; }
        try_files $uri =404;
        expires -1;

        include /etc/nginx/snippets/eva-headers.conf;
        add_header Content-Disposition "inline" always;
        add_header Cross-Origin-Resource-Policy "same-origin" always;
    }

    location ~ ^/assets/.+\.(css|js|webp|jpg|jpeg|png|gif|ico|svg|woff2|txt)$ {
        valid_referers server_names;
        if ($invalid_referer) { return 404; }
        if ($http_sec_fetch_dest = document) { return 404; }
        try_files $uri =404;
        expires $evacm_asset_expires;

        include /etc/nginx/snippets/eva-headers.conf;
        add_header Content-Disposition "inline" always;
        add_header Cross-Origin-Resource-Policy "same-origin" always;
    }

    location / { return 404; }
}
```
**AniGallery**
```nginx
# =========================================================
# Static resource cache
# =========================================================

map $uri $ani_asset_expires {
    default                         off;
    ~*\.(css|js)$                   1d;
    ~*\.(webp|jpg|jpeg|png|gif)$    7d;
    ~*\.(ico|svg|woff|woff2)$       7d;
}

# =========================================================
# HTTP -> HTTPS
# =========================================================

server {
    listen 80;
    listen [::]:80;

    include /etc/nginx/snippets/<>.eva.cm.conf;

    return 301 https://$server_name$request_uri;
}

server {
    listen 80;
    listen [::]:80;

    include /etc/nginx/snippets/<>.cco.moe.conf;

    return 301 https://$server_name$request_uri;
}

# =========================================================
# AniGallery HTTPS
# =========================================================

server {
    listen 127.0.0.1:10443 ssl;
    listen [::1]:10443 ssl;

    include /etc/nginx/snippets/<>.eva.cm.conf;

    index index.html;
    autoindex off;

    # -----------------------------------------------------
    # SSL
    # -----------------------------------------------------

    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_session_cache shared:eva_TLS:10m;
    ssl_session_timeout 1h;

    port_in_redirect off;
    server_tokens off;

    # -----------------------------------------------------
    # Security headers
    # -----------------------------------------------------

    include /etc/nginx/snippets/eva-headers.conf;

    # -----------------------------------------------------
    # Block hidden files
    # -----------------------------------------------------

    location ~ /\.(?!well-known(?:/|$)) {
        return 404;
    }

    # -----------------------------------------------------
    # Block internal project files
    # -----------------------------------------------------

    location ~* ^/(AGENTS\.md|README\.md|vercel\.json)$ {
        return 404;
    }

    # -----------------------------------------------------
    # Homepage
    # -----------------------------------------------------

    location = / {
        try_files /index.html =404;
        expires -1;
    }

    location = /index.html {
        return 302 https://$server_name/$is_args$args;
    }

    # -----------------------------------------------------
    # Redirect .html to clean URL
    # -----------------------------------------------------

    location ~ ^/([a-zA-Z0-9_-]+)\.html$ {
        return 302 https://$server_name/$1$is_args$args;
    }

    # -----------------------------------------------------
    # Extensionless HTML pages
    # /about       -> /about.html
    # /video_qian  -> /video_qian.html
    # /plot_qian   -> /plot_qian.html
    # -----------------------------------------------------

    location ~ ^/[a-zA-Z0-9_-]+$ {
        try_files $uri.html =404;
        expires -1;
    }

    # -----------------------------------------------------
    # CSS, JavaScript, images and fonts
    # -----------------------------------------------------

    location ~* ^/(css|js|images)/.+\.(css|js|webp|jpg|jpeg|png|gif|ico|svg|woff|woff2)$ {
        try_files $uri =404;

        expires $ani_asset_expires;

        include /etc/nginx/snippets/eva-headers.conf;

        add_header Cross-Origin-Resource-Policy "same-origin" always;
    }

    # -----------------------------------------------------
    # MP4 videos
    # Only allow same-site playback
    # -----------------------------------------------------

    location ~* ^/videos/[a-zA-Z0-9_-]+\.mp4$ {
        valid_referers server_names;

        if ($invalid_referer) {
            return 404;
        }

        if ($http_sec_fetch_dest = document) {
            return 404;
        }

        types {
            video/mp4 mp4;
        }

        try_files $uri =404;

        include /etc/nginx/snippets/eva-headers.conf;

        add_header Content-Disposition "inline" always;
        add_header Cross-Origin-Resource-Policy "same-origin" always;
    }

    # -----------------------------------------------------
    # Block MP4 outside the allowed video directory
    # -----------------------------------------------------

    location ~* \.mp4$ {
        return 404;
    }

    # -----------------------------------------------------
    # HLS playlist and fragmented media
    # -----------------------------------------------------

    location /media/ {
        valid_referers server_names;

        if ($invalid_referer) {
            return 404;
        }

        if ($http_sec_fetch_dest = document) {
            return 404;
        }

        types {
            application/vnd.apple.mpegurl m3u8;
            video/mp4 m4s;
            video/mp2t ts;
        }

        default_type application/octet-stream;

        try_files $uri =404;

        include /etc/nginx/snippets/eva-headers.conf;

        add_header Content-Disposition "inline" always;
        add_header Cross-Origin-Resource-Policy "same-origin" always;
    }

    # -----------------------------------------------------
    # Reject all other requests
    # -----------------------------------------------------

    location / {
        return 404;
    }
}
```
然后添加`/etc/nginx/snippets/eva-headers.conf`文件:
```nginx
# Headers shared by every location (add_header is not inherited across levels)
add_header Strict-Transport-Security "max-age=31536000; includeSubDomains" always;
add_header X-Content-Type-Options "nosniff" always;
add_header X-Frame-Options "SAMEORIGIN" always;
add_header Referrer-Policy "strict-origin-when-cross-origin" always;
```
然后在`/etc/nginx/snippets/`添加`custom.eva.cm.conf`和`custom.cco.moe.conf`两个配置文件, 每个配置文件也根据网站资源不同有两套:
**custom.eva.cm.conf** ------ evacm
```nginx
server_name <>.eva.cm;
root /home/otmno/www/evacm/public;

ssl_certificate     /etc/nginx/ssl/<>.eva.cm/fullchain.pem;
ssl_certificate_key /etc/nginx/ssl/<>.eva.cm/key.pem;

set $evacm_profile_uri /content/<>.json;
set $evacm_media_dir <>;
```
**custom.eva.cm.conf** ------ AniGallery
```nginx
# =========================================================
# Website settings
# =========================================================

server_name <>.eva.cm;
root /home/otmno/www/AniGallery;

# =========================================================
# SSL certificates
# =========================================================

ssl_certificate     /etc/nginx/ssl/<>.eva.cm/fullchain.pem;
ssl_certificate_key /etc/nginx/ssl/<>.eva.cm/key.pem;
```
**custom.cco.moe.conf** ------ evacm
```nginx
server_name <>.cco.moe;
```
**custom.cco.moe.conf** ------ AniGallery
```nginx
server_name <>.cco.moe;
```
---

然后允许nginx自启动并检查配置后立即运行: 
```bash
sudo systemctl enable nginx
sudo nginx -t && sudo systemctl start --now nginx

# 重载
sudo systemctl daemon-reload && sudo systemctl restart nginx

# 查看状态
sudo systemctl status nginx
```

## 16. acme.sh及证书安装配置
先安装cron, 因为acme.sh需要用它设定定时任务:
```bash
sudo apt update && sudo apt install cron
```
然后安装acme.sh:
```bash
sudo curl https://get.acme.sh | sh -s email=o@cco.moe
```
然后让acme.sh命令生效:
```bash
. .bashrc
```
然后开启 `acme.sh` 的自动升级:
```bash
acme.sh --upgrade --auto-upgrade
```
然后在cloudflare创建DNS记录后, 进行域名证书申请和安装:
```bash
bash -c '
set -euo pipefail
umask 077

read -rsp "请输入 CF_Token: " CF_Token
echo
read -rp "请输入 CF_Zone_ID: " CF_Zone_ID
read -rp "请输入域名: " DOMAIN

: "${CF_Token:?CF_Token 不能为空}"
: "${CF_Zone_ID:?CF_Zone_ID 不能为空}"
: "${DOMAIN:?域名不能为空}"

[[ "$DOMAIN" =~ ^(\*\.)?[a-zA-Z0-9][a-zA-Z0-9.-]*$ ]] || {
    echo "域名格式错误"
    exit 1
}

export CF_Token CF_Zone_ID

ACME="/root/.acme.sh/acme.sh"
SSL_DIR="/etc/nginx/ssl/$DOMAIN"

echo "========== 开始申请证书 =========="

"$ACME" --issue \
    --server letsencrypt \
    --dns dns_cf \
    -d "$DOMAIN" \
    --keylength ec-256 \
    --force

echo "========== 开始安装证书 =========="

mkdir -p "$SSL_DIR"

"$ACME" --install-cert \
    -d "$DOMAIN" \
    --ecc \
    --cert-file "$SSL_DIR/cert.pem" \
    --key-file "$SSL_DIR/key.pem" \
    --fullchain-file "$SSL_DIR/fullchain.pem"

echo "========== 证书安装成功 =========="
echo "证书文件: $SSL_DIR/cert.pem"
echo "私钥文件: $SSL_DIR/key.pem"
echo "完整证书: $SSL_DIR/fullchain.pem"
'
```
然后可以查看定时任务:
```bash
crontab -l
```
然后可以证书续期任务:
```bash
/root/.acme.sh/acme.sh --list
```

## 17. logrotate配置
首先安装logrotate:
```bash
sudo apt update && sudo apt install logrotate
```
然后修改`/etc/logrotate.d/proxy-core`:
```
/var/log/sing-box/*.log /var/log/xray/*.log {
    daily
    rotate 0
    maxsize 10M

    missingok
    notifempty
    nocompress
    copytruncate
}
```
然后再修改`/etc/logrotate.d/nginx`:
```
/var/log/nginx/*.log {
    daily
    rotate 0
    maxsize 10M

    missingok
    notifempty
    nocompress
    create 640 nginx adm
    sharedscripts
    postrotate
        if [ -f /run/nginx.pid ]; then
            kill -USR1 `cat /run/nginx.pid`
        fi
    endscript
}
```
然后启用:
```bash
sudo systemctl enable --now logrotate.timer
sudo systemctl status logrotate.timer
sudo systemctl list-timers logrotate.timer
```
然后检查:
```bash
sudo logrotate --debug /etc/logrotate.conf
```
然后测试:
```bash
sudo logrotate -v -f /etc/logrotate.d/proxy-core
```
然后确认清空日志:
```bash
ls -lh /var/log/sing-box/ /var/log/xray/
```

## 18. 网络重构
首先安装netplan, systemd-resolved:
```bash
sudo apt update && sudo apt install netplan.io systemd-resolved
```
systemd-networkd不用额外安装, 通常已经包含在systemd软件包当中了.
然后创建netplan配置文件:
```bash
mkdir -p /etc/netplan
nvim /etc/netplan/50-network.yaml
```
输入以下内容:
```
# network-config
network:
    version: 2
    renderer: networkd
    ethernets:
        lo:
            addresses:
            - 127.0.0.1/8
        eth0:
            addresses:
            - <ipv4 addr>/24
            - <ipv6 addr 1>/64
            - <ipv6 addr 2>/64
            - <ipv6 addr 3>/64
            routes:
            - to: "0.0.0.0/0"
              via: "<ipv4 gateway4>"
            - to: "::/0"
              via: "<ipv6 gateway6>"
            match:
                macaddress: <mac addr>
            set-name: eth0
            nameservers:
                addresses: 
                - 1.1.1.1
                - 8.8.8.8
                - 2606:4700:4700::1111
                - 2001:4860:4860::8888
```
然后设置权限并生成配置:
```bash
chmod 600 /etc/netplan/50-network.yaml
netplan generate
```
可以查看生成的配置:
```bash
ls -l /run/systemd/network/
```
正常情况下可以看到`10-netplan-eth0.network`.
然后设置`systemd-networkd`和`systemd-resolved`开机自启:
```bash
sudo systemctl enable systemd-networkd && sudo systemctl start --now systemd-networkd
sudo systemctl enable systemd-resolved && sudo systemctl start --now systemd-resolved
```
然后执行以下命令以应用配置:
```bash
netplan try
```
验证是否配置成功:
```bash
sudo systemctl is-active systemd-networkd
sudo networkctl status eth0
sudo resolvectl status eth0
```
最后禁止/卸载`ifupdown`(如果有的话), 对应`networking.service`这个服务.
先检查是否有安装`ifupdown`:
```bash
dpkg -l | grep ifupdown
```
如果没有输出就不需要卸载.
然后禁止ifupdown开机启动:
```bash
sudo systemctl disable networking.service
sudo systemctl mask networking.service
sudo systemctl mask ifup@.service
sudo systemctl mask ifupdown-wait-online.service
sudo systemctl mask ifupdown-pre.service
```
然后重启:
```bash
sudo reboot
```
然后模拟卸载, 看看会不会连带删除其他需要的软件:
```bash
apt-get -s purge ifupdown
```
确认没有问题后, 执行:
```bash
sudo apt purge ifupdown
sudo systemctl daemon-reload
```


