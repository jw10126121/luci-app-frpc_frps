# OpenWrt FRP 与 LuCI 中文管理界面

本仓库统一维护 FRP 0.72.1 和两个简体中文 Lua CBI 管理界面。三个源码目录生成四个可独立安装的软件包。

| 源码目录 | 安装包 | 内容 |
| --- | --- | --- |
| [frp](frp/Makefile) | `frpc`、`frps` | 客户端和服务端各自的可执行文件、内嵌 Web 界面和 TOML 示例 |
| [luci-app-frpc](luci-app-frpc) | `luci-app-frpc` | 客户端界面、UCI 配置和启动脚本 |
| [luci-app-frps](luci-app-frps) | `luci-app-frps` | 服务端界面、UCI 配置和启动脚本 |

仅运行客户端时安装 `frpc` 和 `luci-app-frpc` 即可。LuCI 仍支持指定已有程序路径。程序包要匹配 CPU 架构，LuCI 包可跨架构使用。

## VWrt 集成

先将三个目录一同推送至本仓库 main，再更新 VWrt 的 `Scripts/Packages.sh`。VWrt 在 OpenWrt 的 package 目录中执行以下调用，保留原有固件选包设置。

    update_package_list "frp luci-app-frpc luci-app-frps" "jw10126121/luci-app-frpc_frps" "main"
    ensure_luci_app_frp_init_permissions

固件构建使用 packages feed 的 Go 和 Node 工具链。升级 FRP 时更新 `frp/Makefile` 的版本、源码 SHA256 和发行号，并核对上游 Go、Node 要求。两个 LuCI 包独立维护版本。

![image](https://github.com/superzjg/luci-app-frpc_frps/blob/main/luci_frp.jpeg)

## 使用 frp 0.72.1

建议先升级 frps，再升级 frpc。升级前备份两端的 /etc/config/frpc 和 /etc/config/frps。原有 UCI 字段可以继续使用，新增选项留空时沿用程序默认值。旧版程序可能无法识别新字段，若原先在额外选项中手写了同名字段，改用表单时请删除重复项。

- 客户端可选内部通信协议 v2，启用前确认服务端支持。两端的 UDP 数据包大小和扩展鉴权范围应一致。
- 令牌文件优先于手填令牌，运行用户需有读取权限。切换至 OIDC 后不写入令牌。扩展鉴权范围可填 `HeartBeats, NewWorkConns`。
- HTTP 请求头和响应头每行填写一个 `名称=值`。TCPMUX 使用服务端的 HTTP CONNECT 端口，请按需设置防火墙。
- 监控和管理端口建议仅监听 127.0.0.1。远程访问时请配置访问控制、账号密码和 TLS。

应用配置时，启动脚本先生成临时 TOML。程序提供 verify 命令时，校验通过才替换 /var/etc/frpc/frpc.main.toml 或 /var/etc/frps/frps.main.toml。失败时可在 LuCI 状态栏查看校验信息。保留上次有效文件不代表服务仍在运行，也不会回滚 UCI。请修正后重新应用。

## 配置回归测试

在仓库根目录运行 `bash tests/config.sh /path/to/frp_0.72.1_linux_amd64`，目录内需包含当前平台可执行的 frpc 和 frps。测试模拟 UCI 输入，调用实际启动脚本和官方 verify 命令。完整的 LuCI 表单、procd 和防火墙行为需要在 OpenWrt 上验证。

## 打包测试

安装包使用当前 Lua CBI 页面。[交互预览](docs/frp-preview.html) 仅供浏览器离线查看，不会打进安装包。frpc 和 frps 可分别安装，程序本体由固件或单独的软件包提供。

### 在 macOS 同时生成 LuCI 的 APK 和 IPK

安装 Xcode 命令行工具、Python 3 和 Homebrew 后，在仓库根目录执行以下命令。已有依赖可跳过第一行。

    brew install meson ninja openssl@3
    bash scripts/build-macos.sh

脚本下载并校验 apk-tools 3.0.5，在临时目录编译打包工具，将包内属主设为 root:root，结束后清理临时目录。无需 Docker。每个目录包含 Frpc、Frps 两个独立的 LuCI 测试包及 SHA256SUMS。

| 目标系统 | 本地测试包目录 | 格式 |
| --- | --- | --- |
| VWrt / OpenWrt 25.12 使用 apk 的固件 | `dist/openwrt-25.12.6/local/` | APK（noarch） |
| OpenWrt 24.10 使用 opkg 的固件 | `dist/openwrt-24.10.8/local/` | IPK（all） |

版本目录表示目标系统。本地测试包直接打包 Lua 和配置，未调用 SDK。安装单个 APK 不需要上传索引文件 frp-packages.adb。Linux 已有 apk-tools 3.0.5、fakeroot、shasum 时也可运行 `fakeroot bash scripts/build-local.sh`。

### 本地仅生成 IPK

在 macOS 或 Linux 的仓库根目录执行以下命令。这个入口直接打包 Lua、模板及 root 目录，适用于使用 opkg 的测试环境，不执行 SDK 编译。

    python3 scripts/build-ipk.py
    (cd dist/local && shasum -a 256 -c SHA256SUMS)

### SDK 一次构建四个包（x86_64）

在 x86_64 Ubuntu 24.04 上准备 Go 1.26.x 和 Node.js 24（含 npm），确保 nobody 用户也能执行这些工具。脚本会用 apt 安装依赖并下载对应版本的 SDK。省略版本参数可构建两个版本。

    sudo FRP_BUILD_PATH="$PATH" bash scripts/build-openwrt.sh 24.10.8
    sudo FRP_BUILD_PATH="$PATH" bash scripts/build-openwrt.sh 25.12.6

产物分别位于 dist/openwrt-24.10.8 和 dist/openwrt-25.12.6。推送工作流到 GitHub 后，可在 Actions 中运行「构建 FRP 测试包」，从 Artifacts 下载并解压。推送 main 或匹配 v*-r* 的标签也会触发双版本测试构建，不创建 Release。每个版本构建四个包，并使用刚编译的程序执行配置回归测试。旧的 Build-OpenWrt-luci-app-frp 手动发布流程仍仅发布 LuCI。

### 在路由器安装

先备份现有 /etc/config/frpc 和 /etc/config/frps。安装脚本可能停止没有 main 配置段的旧服务并把旧配置改名为 .old。确认软件源能提供 luci-compat。将匹配系统版本和架构的客户端两个包上传到 /tmp，按需选用下面的一条命令。已有程序时可省略命令中的程序包。测试服务端时将 frpc 改成 frps。

    opkg install /tmp/frpc_*.ipk /tmp/luci-app-frpc_*.ipk
    apk add --allow-untrusted /tmp/frpc-*.apk /tmp/luci-app-frpc-*.apk

仅对自己构建或已核实来源的 APK 使用 --allow-untrusted。刷新 LuCI 后在「服务」中打开 Frpc 或 Frps，确认程序路径和版本，再按需配置并启用服务。若要重复安装同版本测试包，建议先递增对应 Makefile 的 PKG_RELEASE 后重新构建。
