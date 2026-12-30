# LuCI App FRP

[![构建状态](https://github.com/jw10126121/luci-app-frpc_frps/actions/workflows/build-openwrt.yml/badge.svg?branch=main)](https://github.com/jw10126121/luci-app-frpc_frps/actions/workflows/build-openwrt.yml) [![最新版本](https://img.shields.io/github/v/release/jw10126121/luci-app-frpc_frps)](https://github.com/jw10126121/luci-app-frpc_frps/releases/latest)

在 OpenWrt LuCI 中配置和管理 [FRP](https://github.com/fatedier/frp)，支持代理规则、运行状态、日志和在线升级。

| 组件 | 用途 |
| --- | --- |
| `frpc` | FRP 客户端 |
| `frps` | FRP 服务端 |
| `luci-app-frpc` | 客户端 LuCI 页面 |
| `luci-app-frps` | 服务端 LuCI 页面 |

当前配套 FRP 版本为 `0.73.0`。界面预览见 [docs/settings-update-preview.html](docs/settings-update-preview.html)。

## 安装

从 [Release](https://github.com/jw10126121/luci-app-frpc_frps/releases/latest) 下载与系统匹配的 IPK 或 APK。OpenWrt 24.10 使用 IPK，25.12 使用 APK。设备架构可用下面的命令查看。

```sh
grep '^DISTRIB_ARCH=' /etc/openwrt_release
```

首次安装时，客户端需要一个 `frpc` 核心包和 `luci-app-frpc` 插件包。服务端需要一个 `frps` 核心包和 `luci-app-frps` 插件包。核心包文件名带有架构前缀，安装前先用 `SHA256SUMS` 校验，随后去掉 APK 文件名中的架构前缀，IPK 文件名保留末尾架构。

已有 FRP 核心时，只安装对应的 LuCI 插件即可。

```sh
# OpenWrt 24.10
opkg install /tmp/frpc_*.ipk /tmp/luci-app-frpc_*.ipk

# OpenWrt 25.12
apk add --allow-untrusted /tmp/frpc-*.apk /tmp/luci-app-frpc-*.apk
```

请先备份 `/etc/config/frpc` 和 `/etc/config/frps`。服务端安装时，将示例中的 `frpc` 换成 `frps`。

## 在线更新

打开「服务 → Frpc / Frps → 设置」，点击「检查更新」。插件和 FRP 核心可以分别升级。

- 插件升级只替换 LuCI 插件，不替换 FRP 核心。
- 核心升级适用于本项目包管理器安装的 `/usr/bin/frpc` 或 `/usr/bin/frps`。
- 更新器验证签名、文件名、大小和 SHA256，并用新核心校验配置。
- 安装或服务检查失败时，更新器尝试恢复旧核心和服务状态。
- v3.2.0 配套的 `0.72.1-r2` 可以升级到 v3.3.0 配套的 `0.73.0-r1`。

首次使用在线更新时，需要先安装带更新公钥的 v3.1.1 或更高版本，并确保设备有 `lua`、`curl`、`ca-bundle`、`usign` 和 LuCI 依赖。更新期间请通过局域网操作，并避免重启设备。

## 开发原理

Release 中的 FRP 核心来自 FRP 官方 GitHub Release。Actions 下载官方 Linux amd64 和 arm64 归档，校验 SHA256 与 ELF 架构，再使用 OpenWrt SDK 封装为 IPK 和 APK。固件源码编译场景仍可使用 FRP 官方源码构建。

在线更新使用仓库生成的签名 `update.json`。清单记录插件包、核心包、APK 索引和历史回滚版本。更新器先验证清单签名，再下载并校验目标包，失败时使用历史包回滚。

## 本地构建

完整 OpenWrt 构建需要 Linux x86_64 和对应 SDK。默认构建 x86_64，也可以指定支持的架构。

```sh
bash scripts/build-openwrt.sh 24.10.8
FRP_ARCH=aarch64_generic bash scripts/build-openwrt.sh 25.12.6
```

只打包 LuCI 插件可使用 macOS 脚本。

```sh
bash scripts/build-macos.sh
```

产物位于 `dist/`。测试发布流程可运行下面的命令。

```sh
bash tests/release.sh
```

## 发布

插件版本、FRP 版本和标签需要保持对应关系。当前版本使用 `v3.3.0`。

```sh
git tag -a v3.3.0 -m "LuCI App FRP v3.3.0"
git push origin v3.3.0
```

标签工作流会构建 OpenWrt 24.10 IPK、25.12 APK、四种架构的 FRP 核心包、插件包和签名更新清单。Release 只保留独立包和插件 ZIP，完整组合包保存在 Actions Artifacts 中。

签名配置见 [docs/update-signing.md](docs/update-signing.md)。
