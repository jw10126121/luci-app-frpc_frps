# 配置在线更新签名

## 首次发布

在可信电脑上从仓库根目录执行。脚本会拒绝覆盖已有密钥，也会拒绝把私钥写入仓库。

```sh
bash scripts/build-usign.sh dist/tools
export PATH="$PWD/dist/tools:$PATH"
mkdir -p "$HOME/.config/luci-app-frp"
bash scripts/init-update-key.sh "$HOME/.config/luci-app-frp/update.key"
```

将两个插件各自的 `update.pub` 一起提交。私钥保留在仓库外，另做离线备份。请勿上传私钥到仓库、构建产物或聊天窗口。

在 GitHub 仓库的 Settings → Environments 中创建 `FRP_UPDATE_PRIVATE_KEY` 环境，建议限制为受保护的发布标签并启用发布审核。在该环境添加 Secret `FRP_UPDATE_PRIVATE_KEY`，值为私钥文件的完整原文，含注释行。若已配置 GitHub CLI，可在创建环境后执行以下命令。

```
gh secret set FRP_UPDATE_PRIVATE_KEY --env FRP_UPDATE_PRIVATE_KEY < "$HOME/.config/luci-app-frp/update.key"
```

未配置密钥仍可构建开发包。只有带公钥的安装包支持在线更新。标签发布时若缺少私钥、公钥或公私钥不匹配，签名步骤会阻止发布。请长期保留此密钥对，更换信任公钥后，旧设备需要通过可信途径手动安装新公钥对应的插件。

## 验证与发布

在两个插件的 Makefile 和 status_header.htm 同步版本，更新 release-notes.txt。先测试，再按 README 创建标签。以下命令使用临时密钥，不需要生产私钥。依赖 Lua 5.1、lua-cjson、usign、Python 3、zip 和 unzip。

```
lua5.1 tests/update.lua
bash tests/release.sh
```

正式版更新使用 GitHub Releases 的 latest/download/update.json 及 update.json.sig。设备先用内置公钥验证清单，再下载指定标签的插件，仅 APK 需要额外下载 frp-packages.adb。设备在安装前重复验签，并检查版本是否仍与用户确认的目标一致。预发布版签名清单的 channel 为 prerelease，设备会拒绝安装。
