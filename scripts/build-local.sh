#!/usr/bin/env bash
set -euo pipefail
umask 022
cd "$(dirname "$0")/.."
apk="${APK:-apk}"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ipkdir=dist/openwrt-24.10.8/local
apkdir=dist/openwrt-25.12.6/local
mkdir -p "$ipkdir" "$apkdir"
python3 scripts/build-ipk.py
packages=()
ipks=()
while read -r _ file; do
    name=${file%%_*}
    version=${file#*_}
    version=${version%_all.ipk}
    config=/etc/config/${name#luci-app-}
    root="$tmp/$name"
    mkdir -p "$root/lib/apk/packages"
    tar -xOzf "dist/local/$file" ./data.tar.gz | tar -xzf - -C "$root"
    tar -xOzf "dist/local/$file" ./control.tar.gz | tar -xzf - -C "$tmp"
    meta="$root/lib/apk/packages/$name"
    (cd "$root" && find . -type f | sed 's/^\.//' | LC_ALL=C sort) > "$tmp/list"
    mv "$tmp/list" "$meta.list"
    cp "$tmp/conffiles" "$meta.conffiles"
    echo "$config $(shasum -a 256 "$root$config" | cut -d' ' -f1)" > "$meta.conffiles_static"
    cp "$tmp/preinst" "$tmp/pre-install"
    cat > "$tmp/common" <<'EOF'
[ -s "$IPKG_INSTROOT/lib/functions.sh" ] || exit 0
. "$IPKG_INSTROOT/lib/functions.sh"
export root="$IPKG_INSTROOT"
EOF
    echo "export pkgname='$name'" >> "$tmp/common"
    {
        echo '#!/bin/sh'
        # shellcheck disable=SC2016
        echo '[ "$IPKG_NO_SCRIPT" = 1 ] && exit 0'
        cat "$tmp/common"
        echo add_group_and_user
        echo default_postinst
    } > "$tmp/post-install"
    {
        echo '#!/bin/sh'
        cat "$tmp/common"
        echo default_prerm
    } > "$tmp/pre-deinstall"
    for phase in pre post; do
        { echo '#!/bin/sh'; echo 'export PKG_UPGRADE=1'; tail -n +2 "$tmp/$phase-install"; } > "$tmp/$phase-upgrade"
    done
    hooks=()
    for action in pre-install post-install pre-upgrade post-upgrade pre-deinstall; do
        sh -n "$tmp/$action"
        hooks+=(--script "$action:$tmp/$action")
    done
    target="$name-$version.apk"
    "$apk" mkpkg --xattrs=no -F "$root" -o "$tmp/$target" \
        -I "name:$name" -I "version:$version" -I arch:noarch -I "provides:$name-any" \
        -I "description:LuCI support for ${name#luci-app-}" \
        -I 'depends:libc luci-base luci-compat luci-lua-runtime lua curl ca-bundle usign' "${hooks[@]}"
    "$apk" verify --allow-untrusted "$tmp/$target"
    "$apk" adbdump "$tmp/$target" > "$tmp/dump"
    if ! awk '/^[ ]+(user|group): / { n++; if ($2 != "root") exit 1 } END { if (!n) exit 1 }' "$tmp/dump"; then
        echo 'APK files must belong to root:root. Use fakeroot or the macOS helper.' >&2
        exit 1
    fi
    cp "$tmp/$target" "$apkdir/"
    cp "dist/local/$file" "$ipkdir/"
    packages+=("$target")
    ipks+=("$file")
done < dist/local/SHA256SUMS
(cd "$ipkdir" && shasum -a 256 "${ipks[@]}" > SHA256SUMS)
(cd "$apkdir" && "$apk" mkndx --allow-untrusted -o frp-packages.adb "${packages[@]}" && shasum -a 256 "${packages[@]}" frp-packages.adb > SHA256SUMS)
for dir in "$ipkdir" "$apkdir"; do
    echo "$dir"
    (cd "$dir" && shasum -a 256 -c SHA256SUMS)
done
