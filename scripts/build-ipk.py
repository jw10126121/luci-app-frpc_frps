"""Build local test IPKs for the two architecture-independent Lua applications."""
import gzip
import hashlib
import io
from pathlib import Path
import re
import tarfile

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / 'dist' / 'local'


def archive(files):
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode='w', format=tarfile.GNU_FORMAT) as tar:
        directories = {parent for name in files for parent in Path(name).parents}
        for directory in sorted(directories):
            info = tarfile.TarInfo('.' if directory == Path('.') else './' + str(directory))
            info.type = tarfile.DIRTYPE
            info.mode = 0o755
            tar.addfile(info)
        for name, (content, mode) in files.items():
            info = tarfile.TarInfo('./' + name)
            info.mode = mode
            info.size = len(content)
            tar.addfile(info, io.BytesIO(content))
    return gzip.compress(buf.getvalue(), mtime=0)


def build(app):
    package = 'luci-app-' + app
    src = ROOT / package
    make = (src / 'Makefile').read_text()
    version = re.search(r'^PKG_VERSION:=(.+)$', make, re.M)[1]
    release = re.search(r'^PKG_RELEASE:=(.+)$', make, re.M)[1]
    version += '-r' + release
    config = 'etc/config/' + app
    data = {}
    for subdir, prefix in [('root', ''), ('luasrc', 'usr/lib/lua/luci/')]:
        source = src / subdir
        for path in sorted(source.rglob('*')):
            if not path.is_file() or path.name.startswith('.'):
                continue
            name = prefix + path.relative_to(source).as_posix()
            mode = 0o755 if name.startswith(('etc/init.d/', 'usr/libexec/')) else 0o644
            data[name] = (path.read_bytes(), 0o600 if name == config else mode)
    preinst = make.split('define Package/$(PKG_NAME)/preinst\n')[1].split('endef')[0]
    control = f'''Package: {package}
Version: {version}
Architecture: all
Depends: libc, luci-base, luci-compat, lua, curl, ca-bundle, usign
Section: luci
Maintainer: Local build
Installed-Size: {sum(len(content) for content, _ in data.values())}
Description: LuCI support for {app} (local test)
'''
    scripts = {
        'control': (control.encode(), 0o644),
        'conffiles': (f'/{config}\n'.encode(), 0o644),
        'preinst': (preinst.encode(), 0o755),
    }
    for action in ('postinst', 'prerm'):
        hook = '''#!/bin/sh
[ "$IPKG_NO_SCRIPT" = 1 ] && exit 0
[ -s "$IPKG_INSTROOT/lib/functions.sh" ] || exit 0
. "$IPKG_INSTROOT/lib/functions.sh"
''' + 'default_' + action + ' "$0" "$@"\n'
        scripts[action] = (hook.encode(), 0o755)
    payload = archive({
        'debian-binary': (b'2.0\n', 0o644),
        'control.tar.gz': (archive(scripts), 0o644),
        'data.tar.gz': (archive(data), 0o644),
    })
    target = OUTPUT / f'{package}_{version}_all.ipk'
    target.write_bytes(payload)
    print(target)
    return hashlib.sha256(payload).hexdigest() + '  ' + target.name + '\n'


if __name__ == '__main__':
    OUTPUT.mkdir(exist_ok=True, parents=True)
    (OUTPUT / 'SHA256SUMS').write_text(''.join(build(app) for app in ('frpc', 'frps')))
