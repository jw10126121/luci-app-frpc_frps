#!/usr/bin/env bash
# Exercise release preparation without GitHub credentials or network access.
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
version=$(sed -n 's/^PKG_VERSION:=//p' "$repo/frp/Makefile")
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
for arch in x86_64 aarch64_generic aarch64_cortex-a53 aarch64_cortex-a72; do
    for sdk in 24.10.8-ipk 25.12.6-apk; do
        dir="artifacts/frp-$arch-openwrt-$sdk"
        mkdir -p "$dir"
        (
            cd "$dir"
            files=()
            for pkg in frpc frps luci-app-frpc luci-app-frps; do
                files+=("$pkg-test.${sdk##*-}")
            done
            if [[ $sdk == *apk ]]; then files+=(frp-packages.adb); fi
            touch "${files[@]}"
            sha256sum "${files[@]}" > SHA256SUMS
        )
    done
done
prepare() { bash "$repo/scripts/prepare-release.sh" "$1" artifacts "$2"; }
for suffix in r1 r12-beta.2; do
    prepare "v$version-$suffix" "$suffix"
    (
        cd "$suffix"
        zips=(*.zip)
        test "${#zips[@]}" -eq 8
        sha256sum -c SHA256SUMS
        for file in *.zip; do unzip -tq "$file" >/dev/null; done
    )
done
for bad in v0.0.0-r1 "v$version-r0" "v$version-r1-betaX3" "v$version-r1-rc"; do
    if prepare "$bad" "$bad"; then exit 1; fi
done
echo changed > "$dir/frpc-test.apk"
if prepare "v$version-r1" corrupt; then exit 1; fi
rm "$dir/frpc-test.apk"
if prepare "v$version-r1" missing; then exit 1; fi
echo 'Release tests OK'
