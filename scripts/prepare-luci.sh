#!/usr/bin/env bash
set -euo pipefail
# Select both plugins from a single SDK build and verify the original hashes.
mkdir "$2"
out=$(cd "$2" && pwd)
cd "$1"
shopt -s nullglob
for pkg in luci-app-frpc luci-app-frps; do
    matches=("$pkg"[-_]*."$3")
    if (( ${#matches[@]} != 1 )); then
        echo "Expected one $pkg.$3" >&2
        exit 1
    fi
    cp "${matches[0]}" "$out/"
done
grep '  luci-app-frp[cs][_-]' SHA256SUMS > "$out/SHA256SUMS"
cd "$out"
sha256sum luci-app-* | diff -u SHA256SUMS -
