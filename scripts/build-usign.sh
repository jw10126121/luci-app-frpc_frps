#!/usr/bin/env bash
# Build the standalone OpenWrt signing tool for CI or local release tests.
set -euo pipefail
out=${1:?Specify an output directory}
mkdir -p "$out"
out=$(cd "$out" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
curl -fsSL --retry 3 -o src.tar.xz https://downloads.openwrt.org/sources/usign-2020-05-23-f1f65026.tar.xz
echo '3f6569a5e63fdfd032976ac0f79d736d3935101ac1b97fb370514b013c5e6bb6  src.tar.xz' | sha256sum -c -
tar -xf src.tar.xz --strip-components=1
cc -O2 -std=gnu99 ed25519.c edsign.c f25519.c fprime.c sha512.c main.c base64.c -o "$out/usign"
