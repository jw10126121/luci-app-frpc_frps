#!/usr/bin/env bash
set -euo pipefail
# Prepare assets offline. Only the tag job has permission to publish them.
tag=$1
input=$2
repo=$(cd "$(dirname "$0")/.." && pwd)
version=$(sed -n 's/^PKG_VERSION:=//p' "$repo/frp/Makefile")
pattern='^v([0-9]+[.][0-9]+[.][0-9]+)-r[1-9][0-9]*(-beta[.][1-9][0-9]*)?$'
if [[ ! $tag =~ $pattern || ${BASH_REMATCH[1]} != "$version" ]]; then
    echo "Expected v$version-rN or v$version-rN-beta.N, got $tag" >&2
    exit 1
fi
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
本版包含 FRP $version 客户端、服务端及对应的 LuCI 中文插件。

- OpenWrt 24.10.8 请选择 IPK，25.12.6 请选择 APK。完整包按设备架构选择。
- 仅更新插件时，下载对应系统版本的 luci-app-frp 压缩包，四种架构通用。
- 客户端安装 frpc 和 luci-app-frpc，服务端安装 frps 和 luci-app-frps。
- 升级前请备份 /etc/config/frpc 和 /etc/config/frps。下载后可使用 SHA256SUMS 核对文件。
EOF_NOTES
