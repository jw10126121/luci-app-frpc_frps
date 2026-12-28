#!/usr/bin/env bash
# Exercise release preparation without GitHub credentials or network access.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
version=$(sed -n 's/^PKG_VERSION:=//p' "$repo/frp/Makefile")
plugin=$(sed -n 's/^PKG_VERSION:=//p' "$repo/luci-app-frpc/Makefile")
revision() { sed -n 's/^PKG_RELEASE:=//p' "$repo/$1/Makefile"; }
core="$version-r$(revision frp)"
client="$plugin-r$(revision luci-app-frpc)"
server="$plugin-r$(revision luci-app-frps)"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
for arch in x86_64 aarch64_generic aarch64_cortex-a53 aarch64_cortex-a72; do
    for sdk in 24.10.8-ipk 25.12.6-apk; do
        dir="artifacts/luci-app-frp-full-$arch-openwrt-$sdk"
        mkdir -p "$dir"
        (
            cd "$dir"
            if [[ $sdk == *apk ]]; then
                files=("frpc-$core.apk" "frps-$core.apk" "luci-app-frpc-$client.apk" "luci-app-frps-$server.apk" frp-packages.adb)
            else
                files=("frpc_${core}_$arch.ipk" "frps_${core}_$arch.ipk" "luci-app-frpc_${client}_all.ipk" "luci-app-frps_${server}_all.ipk")
            fi
            touch "${files[@]}"
            sha256sum "${files[@]}" > SHA256SUMS
        )
    done
done
prepare() { bash "$repo/scripts/prepare-release.sh" "$1" artifacts "$2"; }
for suffix in "$plugin" "$plugin-beta.2" "$plugin-rc.1"; do
    prepare "v$suffix" "$suffix"
    (
        cd "$suffix"
        grep -F "FRP $version" notes.md
        zips=(*.zip)
        test "${#zips[@]}" -eq 10
        for sdk in 24.10.8-ipk 25.12.6-apk; do
            file="luci-app-frp-$suffix-openwrt-$sdk.zip"
            full="luci-app-frp-$suffix-full-openwrt-$sdk-x86_64.zip"
            unzip -Z1 "$full" | grep -E '^(luci-app-|SHA256SUMS)' > expected
            unzip -Z1 "$file" | diff -u expected -
            unzip -q "$file" -d "$sdk"
            (cd "$sdk" && sha256sum -c SHA256SUMS)
        done
        sha256sum -c SHA256SUMS
        for file in *.zip; do unzip -tq "$file" >/dev/null; done
    )
done
for bad in "v$plugin.0" "v${plugin}0" v0.72.1-r1 v3.0 v03.0.0 v3.0.0-beta.0 v3.0.0-rc v3.0.0-rcX3; do
    if prepare "$bad" "$bad"; then exit 1; fi
done
echo changed > "$dir/frpc-$core.apk"
if prepare "v$plugin" corrupt; then exit 1; fi
rm "$dir/frpc-$core.apk"
if prepare "v$plugin" missing; then exit 1; fi
echo 'Release tests OK'
