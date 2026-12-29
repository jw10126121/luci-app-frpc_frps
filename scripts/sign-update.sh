#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
cd "${1:?Specify the prepared release directory}"
: "${FRP_UPDATE_PRIVATE_KEY:?Set FRP_UPDATE_PRIVATE_KEY to the usign secret key contents}"
umask 077
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
printf '%s\n' "$FRP_UPDATE_PRIVATE_KEY" > "$work/key"
unset FRP_UPDATE_PRIVATE_KEY
sha256sum -c SHA256SUMS
usign -S -s "$work/key" -m update.json -x "$work/signature"
for plugin in luci-app-frpc luci-app-frps; do
    usign -V -p "$repo/$plugin/root/etc/$plugin/update.pub" -m update.json -x "$work/signature"
done
install -m 644 "$work/signature" update.json.sig
sha256sum ./update.json.sig >> SHA256SUMS
