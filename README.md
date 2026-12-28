# OpenWrt FRP 与 LuCI 中文管理界面

[![构建状态](https://github.com/jw10126121/luci-app-frpc_frps/actions/workflows/build-openwrt.yml/badge.svg?branch=main)](https://github.com/jw10126121/luci-app-frpc_frps/actions/workflows/build-openwrt.yml) [![最新版本](https://img.shields.io/github/v/release/jw10126121/luci-app-frpc_frps)](https://github.com/jw10126121/luci-app-frpc_frps/releases/latest) [![下载量](https://img.shields.io/github/downloads/jw10126121/luci-app-frpc_frps/total)](https://github.com/jw10126121/luci-app-frpc_frps/releases)

提供 FRP 0.72.1 客户端、服务端及对应的 LuCI 插件，可在「服务」菜单中配置代理、查看运行状态和日志。

| 用途 | 程序包 | LuCI 插件 |
| --- | --- | --- |
| 客户端 | `frpc` | `luci-app-frpc` |
| 服务端 | `frps` | `luci-app-frps` |

[界面截图](luci_frp.jpeg) · [交互预览](docs/frp-preview.html)（下载后用浏览器打开）

## 安装

Actions 和 Release 提供两种下载。请按 OpenWrt 版本选择 IPK 或 APK。

- 首次安装请选择匹配设备架构的 `frp-*` 完整包，内含客户端、服务端和两个 LuCI 插件。
- 已有 FRP 程序时，可下载 `luci-app-frp-*` 独立插件包，四种架构通用。只安装所需插件，并在 LuCI 中指定程序路径。

升级前请备份 `/etc/config/frpc` 和 `/etc/config/frps`。以客户端为例，将安装包上传至 `/tmp`，按系统选择一条命令。

```sh
# OpenWrt 24.10
opkg install /tmp/frpc_*.ipk /tmp/luci-app-frpc_*.ipk

# OpenWrt 25.12，仅用于已核实来源的 APK
apk add --allow-untrusted /tmp/frpc-*.apk /tmp/luci-app-frpc-*.apk
```

## 构建

推送到 `main` 或手动运行「构建与发布 FRP」后，可从 Artifacts 下载测试包。构建目标为 OpenWrt 24.10.8（IPK）和 25.12.6（APK），架构包括 `x86_64`、`aarch64_generic`、`aarch64_cortex-a53` 和 `aarch64_cortex-a72`。

本地可用 [Linux SDK 脚本](scripts/build-openwrt.sh) 生成四个包（默认 `x86_64`，可用 `FRP_ARCH` 指定架构），或用 [macOS 脚本](scripts/build-macos.sh) 仅打包 LuCI 插件。产物位于 `dist/`。

## 发布

项目标签使用独立版本号。正式版用 `v3.0.0`，预发布版用 `v3.0.1-beta.1` 或 `v3.0.1-rc.1`。FRP 保留上游版本号，OpenWrt 软件包中的 `-r1` 表示该上游版本的第一次打包修订。

在已通过安装测试的提交上创建并推送标签。

```sh
git tag -a v3.0.0 -m "OpenWrt FRP v3.0.0"
git push origin v3.0.0
```

八项构建和测试全部通过后，Actions 会校验安装包并发布对应的 [Release](https://github.com/jw10126121/luci-app-frpc_frps/releases)，附带八个完整包、两个独立插件包和 `SHA256SUMS`。手动运行工作流仅生成测试包。
