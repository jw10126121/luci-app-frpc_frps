"""Exercise pinned inputs and the SDK recipe without installing an SDK."""
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile

repo = Path(__file__).resolve().parents[1]
assets = Path(sys.argv[1]).resolve()
api = runpy.run_path(str(repo / 'scripts/frp-assets.py'))
recipe = api['MAKEFILE'].read_text()
version, hashes = api['pins'](recipe)


def reject(func, *args):
    try:
        func(*args)
    except ValueError:
        return
    raise AssertionError(f'{func.__name__} accepted invalid input')


release = dict(tag_name='v' + version, draft=False, prerelease=False, assets=[
    dict(name=f'frp_{version}_linux_{arch}.tar.gz', digest='sha256:' + digest)
    for arch, digest in hashes.items()])
api['check_release'](release, version, hashes)
for change in ({'draft': True}, {'prerelease': True}, {'tag_name': 'v0.0.0'}):
    reject(api['check_release'], {**release, **change}, version, hashes)
reject(api['pins'], recipe.replace(version, version + '-rc.1'))
reject(api['check_release'], release, version, dict(amd64='0' * 64))

for arch, digest in hashes.items():
    name = f'frp_{version}_linux_{arch}.tar.gz'
    reject(api['verify'], assets / name, name, arch, '0' * 64)
    reject(api['verify'], assets / name, name, 'arm64' if arch == 'amd64' else 'amd64', digest)
    with tempfile.TemporaryDirectory() as tmp:
        base = Path(tmp)
        (base / 'rules.mk').touch()
        (base / 'package.mk').touch()
        (base / 'Makefile').write_text('''TOPDIR:=.
INCLUDE_DIR:=.
PKG_BUILD_DIR:=build
INSTALL_DIR:=mkdir -p
INSTALL_BIN:=install -m 755
INSTALL_DATA:=install -m 644
include $(recipe)
all:
	@test "$(PKG_HASH)" = "$(digest)"
	$(call Build/Prepare)
	$(call Build/Compile)
	$(call Package/frpc/install,out)
	$(call Package/frps/install,out)
''')
        subprocess.run(['make', 'all', 'recipe=' + str(api['MAKEFILE']), 'DL_DIR=' + str(assets),
                        'FRP_SDK_GOARCH=' + arch, 'digest=' + digest], cwd=tmp, check=True)
        for app in ('frpc', 'frps'):
            for file, installed in [(app, f'usr/bin/{app}'), (app+'.toml', f'etc/frp/{app}.d/{app}.toml')]:
                assert (base/'build'/file).read_bytes() == (base/'out'/installed).read_bytes()
print('Official FRP asset tests passed')
