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
    local recipe=$1
    case $recipe in frpc|frps) recipe=frp ;; esac
    awk -F ':=' '/^PKG_VERSION:=/ {v=$2} /^PKG_RELEASE:=/ {r=$2} END {print v "-r" r}' "$repo/$recipe/Makefile"
}
base=${tag#v}
for plugin in luci-app-frpc luci-app-frps; do
    pkg_version=$(package_version "$plugin")
    if [[ ${pkg_version%-r*} != "${base%%-*}" ]]; then
        echo "$tag does not match $plugin $pkg_version" >&2
        exit 1
    fi
done
mkdir "$3"
out=$(cd "$3" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
shopt -s nullglob
for arch in x86_64 aarch64_generic aarch64_cortex-a53 aarch64_cortex-a72; do
    for sdk in 24.10.8-ipk 25.12.6-apk; do (
        cd "$input/luci-app-frp-full-$arch-openwrt-$sdk"
        ext=${sdk##*-}
        files=()
        for pkg in frpc frps luci-app-frpc luci-app-frps; do
            matches=("$pkg"[-_]*."$ext")
            if (( ${#matches[@]} != 1 )); then
                echo "$arch $sdk: expected one $pkg package" >&2
                exit 1
            fi
            expected=$(package_version "$pkg")
            if [[ $ext == ipk ]]; then
                pkg_arch=$arch
                if [[ $pkg == luci-app-* ]]; then pkg_arch=all; fi
                expected="${pkg}_${expected}_$pkg_arch.ipk"
            else
                expected="$pkg-$expected.apk"
            fi
            if [[ ${matches[0]} != "$expected" ]]; then
                echo "Expected $expected, got ${matches[0]}" >&2
                exit 1
            fi
            files+=("$expected")
            if [[ $pkg == frpc || $pkg == frps ]]; then
                # APK filenames omit the target architecture.
                cp "$expected" "$out/$arch-$expected"
            fi
        done
        if [[ $ext == apk ]]; then
            files+=(frp-packages.adb)
            cp frp-packages.adb "$out/$arch-frp-packages.adb"
        fi
        sha256sum "${files[@]}" | diff -u SHA256SUMS -
        zip -q "$out/luci-app-frp-$base-full-openwrt-$sdk-$arch.zip" "${files[@]}" SHA256SUMS
        if [[ $arch == x86_64 ]]; then
            bash "$repo/scripts/prepare-luci.sh" . "$work/$sdk" "$ext"
            if [[ $ext == apk ]]; then cp frp-packages.adb "$out/"; fi
            cd "$work/$sdk"
            cp luci-app-* "$out/"
            zip -q "$out/luci-app-frp-${tag#v}-openwrt-$sdk.zip" luci-app-* SHA256SUMS
        fi
    ); done
done
cd "$out"
python3 - "$base" "$version" "$repo/release-notes.txt" "$(package_version luci-app-frpc)" "$(package_version luci-app-frps)" "$(package_version frp)" "$repo/core-history.txt" <<'PYTHON'
import hashlib, json, sys
from pathlib import Path

version, core, notes, client, server, revision_core, history = sys.argv[1:]

def asset(name, limit=2097152):
    data = Path(name).read_bytes()
    if not 0 < len(data) <= limit:
        raise SystemExit(f"Invalid online update asset size: {name}")
    return dict(file=name, size=len(data), sha256=hashlib.sha256(data).hexdigest())

packages = []
for name, revision in [('luci-app-frpc', client), ('luci-app-frps', server)]:
    packages.append(dict(name=name, version=revision, format='ipk', openwrt='24.10',
                         arch='all', **asset(f'{name}_{revision}_all.ipk')))
    packages.append(dict(name=name, version=revision, format='apk', openwrt='25.12',
                         arch='noarch', **asset(f'{name}-{revision}.apk')))
cores = []
for arch in "x86_64 aarch64_generic aarch64_cortex-a53 aarch64_cortex-a72".split():
    for name in ('frpc', 'frps'):
        cores.append(dict(name=name, version=revision_core, format='ipk', openwrt='24.10', arch=arch,
                          **asset(f'{arch}-{name}_{revision_core}_{arch}.ipk', 32 << 20)))
        cores.append(dict(name=name, version=revision_core, format='apk', openwrt='25.12', arch=arch,
                          index=asset(f'{arch}-frp-packages.adb'),
                          **asset(f'{arch}-{name}-{revision_core}.apk', 32 << 20)))
rollback = dict(line.split() for line in Path(history).read_text().splitlines() if line and not line.startswith('#'))
manifest = dict(cores=cores, rollback=rollback, schema=1, channel='prerelease' if '-' in version else 'stable',
                version=version, frp=core, notes=Path(notes).read_text(encoding='utf-8').strip(),
                packages=packages, index=asset('frp-packages.adb'))
payload = (json.dumps(manifest, ensure_ascii=False, indent=2) + '\n').encode('utf-8')
if len(payload) > 65536:
    raise SystemExit('Update manifest exceeds 64 KiB. Shorten release-notes.txt.')
Path('update.json').write_bytes(payload)
PYTHON
sha256sum ./*.zip ./*.apk ./*.ipk ./*.adb ./update.json > SHA256SUMS
cat > notes.md <<EOF_NOTES
LuCI App FRP $tag 配套 [FRP $version](https://github.com/fatedier/frp/releases/tag/v$version)。软件包版本中的 -rN 表示 OpenWrt 打包修订号。

$(cat "$repo/release-notes.txt")

| 组件 | OpenWrt 软件包版本 |
| --- | --- |
| frpc / frps | $(package_version frp) |
| luci-app-frpc | $(package_version luci-app-frpc) |
| luci-app-frps | $(package_version luci-app-frps) |

- OpenWrt 24.10.8 请选择 IPK，25.12.6 请选择 APK。完整包按设备架构选择。
- 仅更新插件时，下载对应系统版本的 luci-app-frp 压缩包，四种架构通用。
- 客户端安装 frpc 和 luci-app-frpc，服务端安装 frps 和 luci-app-frps。
- 升级前请备份 /etc/config/frpc 和 /etc/config/frps。下载后可使用 SHA256SUMS 核对文件。

从日期版插件（如 20261228-r2）迁移时，包管理器会视为降级。请先备份配置，再按 [迁移说明](https://github.com/jw10126121/luci-app-frpc_frps/blob/$tag/README.md#迁移日期版插件) 单独安装插件，无需重装 FRP。
EOF_NOTES
