#!/usr/bin/env bash
set -euo pipefail
umask 077
repo=$(cd "$(dirname "$0")/.." && pwd -P)
key=${1:?Specify a new private key path outside the repository}
parent=$(cd "$(dirname "$key")" && pwd -P)
key="$parent/$(basename "$key")"
if [[ $key == "$repo/"* || -e $key || -L $key ]]; then
    echo 'Choose a new private key file outside the repository.' >&2
    exit 1
fi
public=()
for plugin in luci-app-frpc luci-app-frps; do
    path="$repo/$plugin/root/etc/$plugin/update.pub"
    [[ ! -e $path && ! -L $path ]] || { echo "Refusing to replace $path" >&2; exit 1; }
    public+=("$path")
done
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
usign -G -s "$work/private" -p "$work/public" -c 'LuCI App FRP update'
set -C
cat "$work/private" > "$key"
for path in "${public[@]}"; do
    (umask 022; mkdir -p "$(dirname "$path")"; cat "$work/public" > "$path")
done
echo 'Commit both update.pub files. Save the private key contents as FRP_UPDATE_PRIVATE_KEY in the GitHub environment of the same name.'
