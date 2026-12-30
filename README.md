# LuCI App FRP

[![构建状态](https://github.com/jw10126121/luci-app-frpc_frps/actions/workflows/build-openwrt.yml/badge.svg?branch=main)](https://github.com/jw10126121/luci-app-frpc_frps/actions/workflows/build-openwrt.yml) [![最新版本](https://img.shields.io/github/v/release/jw10126121/luci-app-frpc_frps)](https://github.com/jw10126121/luci-app-frpc_frps/releases/latest)

在 OpenWrt 上用 [FRP](https://github.com/fatedier/frp) 将内网服务映射到公网。在 LuCI 中配置代理、查看日志并更新程序。

| 部署位置 | 核心 | LuCI 插件 |
| --- | --- | --- |
| 内网客户端 | `frpc` | `luci-app-frpc` |
| 公网服务端 | `frps` | `luci-app-frps` |

## 安装

1. 从 [Release](https://github.com/jw10126121/luci-app-frpc_frps/releases/latest) 下载对应的核心和插件。OpenWrt 24.10 选 IPK，25.12 选 APK。已有核心可只装插件。
2. 按 `/etc/openwrt_release` 中的 `DISTRIB_ARCH` 选择核心包。用 `SHA256SUMS` 校验后，去掉核心文件名开头的 `架构-`，保留 IPK 末尾的架构。
3. 上传到 `/tmp`，按系统执行一条命令。服务端将 `frpc` 换成 `frps`。

```sh
# OpenWrt 24.10
opkg install /tmp/frpc_*.ipk /tmp/luci-app-frpc_*.ipk

# OpenWrt 25.12
apk add --allow-untrusted /tmp/frpc-*.apk /tmp/luci-app-frpc-*.apk
```

## 使用与更新

在 LuCI「服务」中打开对应插件，配置后启用并保存应用。

- **Frps** 设置监听端口和鉴权方式。
- **Frpc** 填写服务端地址、端口和鉴权信息，在「规则」中添加端口映射。
- **在线更新** 备份配置后，在「设置 → 检查更新」中选「立即更新」升级插件，或选「更新核心」升级当前程序。[交互预览](docs/settings-update-preview.html)

v3.2.0 起支持核心升级。需使用包管理器将本项目的核心安装到 `/usr/bin/frpc` 或 `/usr/bin/frps`，且有对应的签名回滚包。

## 开发原理

- LuCI 将设置写入 UCI。启动脚本生成 TOML 并校验，由 procd 管理服务。
- OpenWrt SDK 将 [FRP 官方 Linux 二进制](https://github.com/fatedier/frp/releases) 封装为 IPK 和 APK。集成到固件时可从源码编译。
- 更新器验证 `update.json` 签名和包的 SHA-256。新核心通过配置校验后才安装，安装或服务检查失败时尝试回滚。

[Linux SDK 构建](scripts/build-openwrt.sh) · [macOS 插件打包](scripts/build-macos.sh) · [发布签名](docs/update-signing.md) · [日期版迁移](https://github.com/jw10126121/luci-app-frpc_frps/blob/v3.2.0/README.md#迁移日期版插件)
