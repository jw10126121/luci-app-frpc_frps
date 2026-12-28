#!/usr/bin/env bash
set -euo pipefail
# Prepare assets offline. Only the tag job has permission to publish them.
tag=$1
input=$2
repo=$(cd "$(dirname "$0")/.." && pwd)
version=$(sed -n 's/^PKG_VERSION:=//p' "$repo/frp/Makefile")
number='(0|[1-9][0-9]*)'
pattern="^v${number}[.]${number}[.]${number}(-(beta|rc)[.][1-9][0-9]*)?$"
if [[ ! $tag =~ $pattern ]]; then
    echo "Expected vX.Y.Z, vX.Y.Z-beta.N or vX.Y.Z-rc.N, got $tag" >&2
    exit 1
fi
package_version() {
    awk -F ':=' '/^PKG_VERSION:=/ {v=$2} /^PKG_RELEASE:=/ {r=$2} END {print v "-r" r}' "$repo/$1/Makefile"
}
mkdir "$3"
out=$(cd "$3" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
shopt -s nullglob
for arch in x86_64 aarch64_generic aarch64_cortex-a53 aarch64_cortex-a72; do
    for sdk in 24.10.8-ipk 25.12.6-apk; do (
        cd "$input/frp-$arch-openwrt-$sdk"
        ext=${sdk##*-}
        files=()
        for pkg in frpc frps luci-app-frpc luci-app-frps; do
            matches=("$pkg"[-_]*."$ext")
            if (( ${#matches[@]} != 1 )); then
                echo "$arch $sdk: expected one $pkg package" >&2
                exit 1
            fi
            files+=("${matches[0]}")
        done
        if [[ $ext == apk ]]; then files+=(frp-packages.adb); fi
        sha256sum "${files[@]}" | diff -u SHA256SUMS -
        zip -q "$out/frp-${tag#v}-openwrt-$sdk-$arch.zip" "${files[@]}" SHA256SUMS
        if [[ $arch == x86_64 ]]; then
            bash "$repo/scripts/prepare-luci.sh" . "$work/$sdk" "$ext"
            cd "$work/$sdk"
            zip -q "$out/luci-app-frp-${tag#v}-openwrt-$sdk.zip" luci-app-* SHA256SUMS
        fi
    ); done
done
cd "$out"
sha256sum ./*.zip > SHA256SUMS
cat > notes.md <<EOF_NOTES
本项目 $tag 使用 [FRP $version](https://github.com/fatedier/frp/releases/tag/v$version)。软件包版本中的 -rN 表示 OpenWrt 打包修订号。

| 组件 | OpenWrt 软件包版本 |
| --- | --- |
| frpc / frps | $(package_version frp) |
| luci-app-frpc | $(package_version luci-app-frpc) |
| luci-app-frps | $(package_version luci-app-frps) |

- OpenWrt 24.10.8 请选择 IPK，25.12.6 请选择 APK。完整包按设备架构选择。
- 仅更新插件时，下载对应系统版本的 luci-app-frp 压缩包，四种架构通用。
- 客户端安装 frpc 和 luci-app-frpc，服务端安装 frps 和 luci-app-frps。
- 升级前请备份 /etc/config/frpc 和 /etc/config/frps。下载后可使用 SHA256SUMS 核对文件。
EOF_NOTES
