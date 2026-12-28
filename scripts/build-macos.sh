#!/usr/bin/env bash
# Build a temporary native apk-tools for local LuCI test packages.
set -euo pipefail
cd "$(dirname "$0")/.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
openssl=$(brew --prefix openssl@3)
archive="$work/apk.tgz"
curl -fsSL --retry 3 https://codeload.github.com/alpinelinux/apk-tools/tar.gz/refs/tags/v3.0.5 -o "$archive"
echo "8795712ce02457d29c0beb18f82851b408d1d47f98a0cbbbd33ab5ea496f665d  $archive" | shasum -a 256 -c -
tar -xzf "$archive" -C "$work"
(
    cd "$work/apk-tools-3.0.5"
    # Use Homebrew OpenSSL and assign root:root inside the APK as fakeroot would on Linux.
    sed -i '' "s|dependency('openssl')|declare_dependency(compile_args: ['-I$openssl/include'],link_args: ['-L$openssl/lib','-lssl','-lcrypto'])|" meson.build
    sed -i '' -e 's/apk_id_cache_resolve_user(idc, fi.uid)/APK_BLOB_STRLIT("root")/g' \
              -e 's/apk_id_cache_resolve_group(idc, fi.gid)/APK_BLOB_STRLIT("root")/g' src/app_mkpkg.c
    meson setup out -Durl_backend=wget -Dhelp=disabled -Ddocs=disabled -Dlua=disabled -Dpython=disabled -Dtests=disabled
    ninja -C out
)
APK="$work/apk-tools-3.0.5/out/src/apk" bash scripts/build-local.sh
