#!/usr/bin/env bash
set -euo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
# SDK cleanup removes bin/ but preserves the staged package trees.
shopt -s nullglob
roots=("$1"/target-*/frp-"$2"/.pkgdir)
if (( ${#roots[@]} != 1 )); then
    echo "Expected one staged FRP $2 directory in $1, found ${#roots[@]}" >&2
    exit 1
fi
bin=$(mktemp -d)
trap 'rm -rf "$bin"' EXIT
for program in frpc frps; do
    source_file="${roots[0]}/$program/usr/bin/$program"
    if [[ $3 == arm64 ]]; then
        install -m 0755 "$source_file" "$bin/$program.arm64"
        cat > "$bin/$program" <<'WRAPPER'
#!/bin/sh
exec qemu-aarch64-static "$0.arm64" "$@"
WRAPPER
        chmod 0755 "$bin/$program"
    else
        install -m 0755 "$source_file" "$bin/$program"
    fi
    actual=$("$bin/$program" -v)
    [[ $actual == "$2" ]] || { echo "$program: expected $2, got $actual" >&2; exit 1; }
done
cd "$repo"
bash tests/config.sh "$bin"
