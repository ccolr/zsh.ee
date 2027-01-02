# zsh.ee

[VPS 初始化脚本](vps-init/README.md) 适用于使用 apt 和 systemd 的 x86_64 VPS。完整流程按 Debian 12 和 13 编写。需要已有的 OpenSSH 服务和交互终端。

## 快速开始

在 VPS 上以 root 登录，直接通过绑定到 Vercel 的 `zsh.ee` 域名运行完整流程。启动后先选择线路机或落地机。

```bash
curl -fsSL https://zsh.ee/vps-init.sh | sh -s -- 20
```

如果以普通用户登录，使用 sudo 运行同一入口。

```bash
curl -fsSL https://zsh.ee/vps-init.sh | sudo -H sh -s -- 20
```

去掉 `-s -- 20` 可打开模块菜单。请准备普通用户的 SSH 公钥、WireGuard 对端公钥和 IP，并保留当前 SSH 会话。**再次执行会跳过已安装的软件包和程序，直接覆盖所选模块管理的配置。** 修改密码仍会询问。完整流程遇到已有 wg0.conf 时会显示含私钥的原文，供你选择保留、覆盖或追加 Peer。脚本会清空并重建 UFW 规则，并将 `/root/.config` 全部同步给所选普通用户，请先确认其中没有需要隔离的凭据。

Vercel 构建时自动打包。入口脚本从同一域名自动下载发布包，核对 SHA256 后解压到临时目录，通过 `/dev/tty` 读取交互输入，退出时清理临时目录。无需手动上传文件到 VPS。原入口 `https://zsh.ee/vps-init/main-init.sh` 仍然可用。

[模块清单和手动配置说明](vps-init/README.md) 包含两种机型的访问规则、服务状态和模板位置。sing-box、Xray、Nginx 由官方安装器或软件包决定安装后的服务状态，初始化脚本不额外操作这三个服务。

## 本地校验

在仓库根目录运行下面的命令，检查脚本语法，并逐字节对比流程文档里的 JSON、Nginx 和 TOML 模板。也可以将文档路径作为参数传入。校验无需 root，不会运行安装命令。

```bash
python3 scripts/check-vps-init.py
```

## Vercel 部署

[vercel.json](vercel.json) 已配置构建命令 `bash scripts/build-vercel.sh` 和静态输出目录 `public`。Vercel 应以仓库根目录作为项目根目录。已绑定的 `zsh.ee` 继续用作生产域名。

构建时先检查 Shell 语法，将 `vps-init/` 整体打包，再把下载基址和发布包的 SHA256 写入两个入口。发布包与入口版本不匹配时会在解压前停止。若存在 `SurgeModules/`，仍会复制到静态目录。

| 路径 | 用途 |
| --- | --- |
| `/vps-init.sh` | 推荐的命令行入口 |
| `/vps-init/main-init.sh` | 兼容原命令，内容与短入口一致 |
| `/vps-init/vps-init.tar.gz` | 由脚本自动获取的模块和配置模板 |

预览构建有 `VERCEL_ENV=preview` 和 `VERCEL_URL` 时，入口自动使用该次预览部署的地址。若需覆盖下载基址，可在执行入口时设置 `VPS_INIT_BASE_URL`，值需包含末尾的 `/vps-init` 路径。

本地可用 `bash scripts/build-vercel.sh` 检查构建。生成的 `public/` 已加入 `.gitignore`，只需将源码和构建配置交给 Vercel。

发布包包含全部模板，域名和 IP 也会公开可下载。真实凭据应在 VPS 上填写。
