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
mkdir -p mock/scripts
cp "$repo/scripts/"{init-update-key,sign-update}.sh mock/scripts/
if bash mock/scripts/init-update-key.sh mock/key; then exit 1; fi
bash mock/scripts/init-update-key.sh key
if bash mock/scripts/init-update-key.sh key; then exit 1; fi
if bash mock/scripts/init-update-key.sh other; then exit 1; fi
python3 -c 'import os; assert os.stat("key").st_mode & 0o777 == 0o600'
pub="$work/mock/luci-app-frps/root/etc/luci-app-frps/update.pub"
sign() { FRP_UPDATE_PRIVATE_KEY="$(cat key)" bash mock/scripts/sign-update.sh "$1"; }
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
            for file in "${files[@]}"; do echo "$arch $file" > "$file"; done
            sha256sum "${files[@]}" > SHA256SUMS
        )
    done
done
prepare() { bash "$repo/scripts/prepare-release.sh" "$1" artifacts "$2"; }
for suffix in "$plugin" "$plugin-beta.2" "$plugin-rc.1"; do
    prepare "v$suffix" "$suffix"
    if FRP_UPDATE_PRIVATE_KEY='' bash mock/scripts/sign-update.sh "$suffix"; then exit 1; fi
    mv "$pub" saved.pub
    if sign "$suffix"; then exit 1; fi
    usign -G -p "$pub" -s unrelated.key
    if sign "$suffix"; then exit 1; fi
    mv saved.pub "$pub"
    sign "$suffix"
    (
        cd "$suffix"
        usign -V -p "$pub" -m update.json
        python3 - "$suffix" "$version" "$client" "$server" "$repo/release-notes.txt" <<'PYTHON'
import hashlib, json, sys
from pathlib import Path

version, core, client, server, notes = sys.argv[1:]
m = json.loads(Path('update.json').read_text())
assert m['schema'] == 1 and m['version'] == version and m['frp'] == core
assert m['channel'] == ('stable' if '-' not in version else 'prerelease')
assert m['notes'] == Path(notes).read_text().strip()
assert m['rollback']['0.72.1-r1'] == '3.0.1'
assert m['rollback']['0.72.1-r2'] == '3.2.0'
assert m['rollback']['0.73.0-r1'] == '3.3.0'
variants = m['rollbackApks']
assert len(variants) == 8
for core_pkg in m['cores']:
    if core_pkg['format'] != 'apk':
        continue
    filename = core_pkg['file'].replace(core_pkg['version'], '0.72.1-r1')
    variant = variants[filename]
    assert variant['file'] == 'local-' + filename and 0 < variant['size'] <= 32 << 20
    assert variant['standardBinary'] != variant['localBinary']
    for field in ('sha256', 'standardBinary', 'localBinary'):
        assert len(bytes.fromhex(variant[field])) == 32
assert m['index']['file'] == 'frp-packages.adb'
assert len(m['cores']) == 16 and len(m['packages']) == 4
assert len({(c['name'], c['format'], c['arch']) for c in m['cores']}) == 16
for c in m['cores']:
    assert c['version'].startswith(core + '-r')
    for a in [c, c['index']] if c['format'] == 'apk' else [c]:
        payload = Path(a['file']).read_bytes()
        assert payload.decode().strip() == c['arch'] + ' ' + a['file'][len(c['arch'])+1:]
        assert len(payload) == a['size'] and hashlib.sha256(payload).hexdigest() == a['sha256']
assert {(p['name'], p['format']) for p in m['packages']} == {
    (n, f) for n in ('luci-app-frpc', 'luci-app-frps') for f in ('ipk', 'apk')}
for p in m['packages']:
    name = p['name']
    revision = client if name == 'luci-app-frpc' else server
    assert p['version'] == revision
    if p['format'] == 'ipk':
        assert (p['openwrt'], p['arch'], p['file']) == ('24.10', 'all', f'{name}_{revision}_all.ipk')
    else:
        assert (p['openwrt'], p['arch'], p['file']) == ('25.12', 'noarch', f'{name}-{revision}.apk')
for item in m['packages'] + [m['index']]:
    data = Path(item['file']).read_bytes()
    assert data.decode().strip() == 'x86_64 ' + item['file']
    assert len(data) == item['size'] and hashlib.sha256(data).hexdigest() == item['sha256']
PYTHON
        grep -F "FRP $version" notes.md
        if compgen -G '*.zip' >/dev/null; then exit 1; fi
        sha256sum -c SHA256SUMS
        test "$(wc -l < SHA256SUMS)" -eq 27
        echo changed >> update.json
        if usign -V -p "$pub" -m update.json; then exit 1; fi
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
