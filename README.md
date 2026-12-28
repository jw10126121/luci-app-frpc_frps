# OpenWrt FRP 与 LuCI 中文管理界面

提供 FRP 0.72.1 客户端、服务端及对应的 LuCI 插件，可在「服务」菜单中配置代理、查看运行状态和日志。

| 用途 | 程序包 | LuCI 插件 |
| --- | --- | --- |
| 客户端 | `frpc` | `luci-app-frpc` |
| 服务端 | `frps` | `luci-app-frps` |

[界面截图](luci_frp.jpeg) · [交互预览](docs/frp-preview.html)（下载后用浏览器打开）

## 安装

按需安装对应的程序包和插件。程序包须匹配设备架构。已有 FRP 程序时，可只安装插件并在 LuCI 中指定可执行文件路径。

升级前请备份 `/etc/config/frpc` 和 `/etc/config/frps`。以客户端为例，将安装包上传至 `/tmp`，按系统选择一条命令。

```sh
# OpenWrt 24.10
opkg install /tmp/frpc_*.ipk /tmp/luci-app-frpc_*.ipk

# OpenWrt 25.12，仅用于已核实来源的 APK
apk add --allow-untrusted /tmp/frpc-*.apk /tmp/luci-app-frpc-*.apk
```

## 构建

在 GitHub Actions 中运行「构建 FRP 测试包」，成功后从 Artifacts 下载 x86_64 测试包。支持 OpenWrt 24.10.8（IPK）和 25.12.6（APK）。

本地构建可使用 [Linux SDK 脚本](scripts/build-openwrt.sh) 生成全部四个包，或使用 [macOS 脚本](scripts/build-macos.sh) 仅打包 LuCI 插件。产物位于 `dist/`。
