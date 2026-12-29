# LuCI App FRP

[![构建状态](https://github.com/jw10126121/luci-app-frpc_frps/actions/workflows/build-openwrt.yml/badge.svg?branch=main)](https://github.com/jw10126121/luci-app-frpc_frps/actions/workflows/build-openwrt.yml) [![最新版本](https://img.shields.io/github/v/release/jw10126121/luci-app-frpc_frps)](https://github.com/jw10126121/luci-app-frpc_frps/releases/latest) [![下载量](https://img.shields.io/github/downloads/jw10126121/luci-app-frpc_frps/total)](https://github.com/jw10126121/luci-app-frpc_frps/releases)

提供 FRP 0.72.1 客户端、服务端及对应的 LuCI 插件，可在「服务」菜单中配置代理、查看运行状态和日志。

| 用途 | 程序包 | LuCI 插件 |
| --- | --- | --- |
| 客户端 | `frpc` | `luci-app-frpc` |
| 服务端 | `frps` | `luci-app-frps` |

[界面截图](luci_frp.jpeg) · [交互预览](docs/frp-preview.html)（下载后用浏览器打开）

## 安装

Actions 和 Release 提供两种下载。请按 OpenWrt 版本选择 IPK 或 APK。

- 首次安装请选择匹配设备架构且含 `-full-` 的完整包，内含客户端、服务端和两个 LuCI 插件。
- 已有 FRP 程序时，可下载不含 `-full-` 的独立插件包，四种架构通用。只安装所需插件，并在 LuCI 中指定程序路径。

升级前请备份 `/etc/config/frpc` 和 `/etc/config/frps`。以客户端为例，将安装包上传至 `/tmp`，按系统选择一条命令。

```sh
# OpenWrt 24.10
opkg install /tmp/frpc_*.ipk /tmp/luci-app-frpc_*.ipk

# OpenWrt 25.12，仅用于已核实来源的 APK
apk add --allow-untrusted /tmp/frpc-*.apk /tmp/luci-app-frpc-*.apk
```

### 在线更新

从旧版升级时，请先手动安装一次带更新公钥的 v3.1.1 或后续正式版，并确保设备已安装 `lua`、`curl`、`ca-bundle`、`usign` 和 LuCI 兼容组件。

1. 使用 root 登录 LuCI，打开「服务 → Frpc / Frps → 设置」，点击顶部状态栏的「检查更新」。设备会访问 GitHub，可查看正式版说明、本机 FRP、项目配套 FRP 和上游正式版。
2. 保存并应用设置，再确认安装。OpenWrt 24.10 使用 IPK，25.12 使用 APK。仅升级当前插件，FRP 程序保持原版本。服务可能暂时中断，建议在局域网操作。
3. 从 v3.1.2 开始，确认后台任务启动后可以关闭弹窗或浏览器。重新打开设置页，点击「查看进度」即可继续查看。升级期间请勿重启设备或修改配置。从 v3.1.1 首次升级仍由旧版执行，请保持页面打开。
4. 更新器遇到临时网络错误时最多重试 3 次。安装结束后，即使包管理器报错，也会尝试恢复配置、服务运行状态和开机自启动设置。请刷新页面并核对服务状态。最近一次安装前的配置保存在 `/etc/luci-app-frpc/config.backup` 或 `/etc/luci-app-frps/config.backup`，含凭据，请妥善保管。安装失败时检查包管理器和配置，LuCI 插件包不会自动回滚。

从 v3.2.0 起，点击「更新核心」可单独升级当前服务的 frpc 或 frps。请先保存并应用配置。仅支持本项目发布的四种架构、包管理器安装的默认路径和有签名回滚包的版本。上游版本仅供参考。v3.2.0 首次提供 `0.72.1-r2` 签名回滚包，同版本不会显示升级按钮。

安装前会核对旧包与本机程序的 SHA-256，并用新核心验证临时生成的 TOML。安装或服务状态检查失败时，更新器会尝试恢复旧包和服务状态。若回滚失败，请在重启前保存弹窗提示的临时旧包。进程运行检查无法确认隧道连通性，请另行核对连接。

更新器校验签名、文件名、大小和 SHA-256。未内置公钥的开发包无法在线更新。预发布版不进入正式版更新渠道，若已手动安装同包版本的预发布版，请手动切换正式版。

### 迁移日期版插件

从 v3.0.0 附带的 `20261228-r2` 迁移到 `3.2.0-r1` 时，包管理器会判定为降级。先备份 UCI 配置到设备外，核对发布包 SHA256，解压并上传所需插件到 `/tmp`。通过本地网络操作，避免重启服务时中断远程连接。

以客户端为例，按系统选择一条命令。服务端将文件名中的 `frpc` 换为 `frps`。

```sh
# OpenWrt 24.10，仅此次迁移允许降级
opkg --force-downgrade install /tmp/luci-app-frpc_3.2.0-r1_all.ipk

# OpenWrt 25.12，直接指定已核验的本地文件
apk add --allow-untrusted /tmp/luci-app-frpc-3.2.0-r1.apk
```

安装后核对设置和服务状态。若出现 `.apk-new` 或 `-opkg` 文件，请对比后按需合并。后续正常升级无需强制降级。若软件源仍提供日期版，升级前请检查候选版本，避免被旧包覆盖。

## 构建

推送到 `main` 或手动运行「构建与发布 LuCI App FRP」后，可从 Artifacts 下载测试包。构建目标为 OpenWrt 24.10.8（IPK）和 25.12.6（APK），架构包括 `x86_64`、`aarch64_generic`、`aarch64_cortex-a53` 和 `aarch64_cortex-a72`。

SDK 使用 [FRP 官方正式版](https://github.com/fatedier/frp/releases) 的 Linux 二进制。Actions 核对发布状态、版本、SHA256 和 ELF 架构，缓存并共享 amd64、arm64 两份归档。每个 SDK 仍校验暂存程序版本和配置。固件集成保留源码编译。

升级核心时，在 [frp/Makefile](frp/Makefile) 同步更新 PKG_VERSION、源码 PKG_HASH 和两个 FRP_SHA256 值，调整 PKG_RELEASE，并在 `core-history.txt` 追加核心包版本和首次发布它的正式插件版本。保留历史记录与对应 Release 附件。CI 拒绝草稿、预发布和摘要不符的附件。

本地可用 [Linux SDK 脚本](scripts/build-openwrt.sh) 生成四个包（默认 `x86_64`，可用 `FRP_ARCH` 指定架构），或用 [macOS 脚本](scripts/build-macos.sh) 仅打包 LuCI 插件。产物位于 `dist/`。

## 发布

标签的基础版本须与两个插件的 `PKG_VERSION` 和页面版本一致。正式版用 `v3.2.0`，预发布版用 `v3.2.0-beta.1` 或 `v3.2.0-rc.1`。FRP 保留上游版本号，OpenWrt 软件包中的 `-r1` 表示该上游版本的第一次打包修订。

首次发布前请按[签名配置说明](docs/update-signing.md)初始化公钥和 GitHub 环境密钥。每次发布更新 `release-notes.txt`，并在已通过安装测试的提交上创建和推送标签。

```sh
git tag -a v3.2.0 -m "LuCI App FRP v3.2.0"
git push origin v3.2.0
```

八项构建和测试全部通过后，Actions 会校验安装包并发布对应的 [Release](https://github.com/jw10126121/luci-app-frpc_frps/releases)，附带八个完整包、两个独立插件压缩包、四个插件安装包、十六个核心安装包、五个 APK 索引、签名更新清单和 `SHA256SUMS`。手动运行工作流仅生成测试包。
