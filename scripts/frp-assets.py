"""Fetch once per release, then recheck each SDK's input before packaging."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tarfile
import tempfile


REPO = 'https://github.com/fatedier/frp/releases/download'
MAKEFILE = Path(__file__).resolve().parents[1] / 'frp/Makefile'


def pins(recipe):
    version, = re.findall(r'^PKG_VERSION:=(.+)$', recipe, re.M)
    if not re.fullmatch(r'(?:0|[1-9][0-9]*)(?:[.](?:0|[1-9][0-9]*)){2}', version):
        raise ValueError('Expected stable FRP version X.Y.Z')
    hashes = {}
    for arch in ('amd64', 'arm64'):
        digest, = re.findall(rf'^FRP_SHA256_{arch}:=([a-f0-9]{{64}})$', recipe, re.M)
        hashes[arch] = digest
    return version, hashes


def check_release(data, version, hashes):
    if (data['tag_name'] != 'v' + version or data['draft'] is not False
            or data['prerelease'] is not False):
        raise ValueError('Expected published stable release v' + version)
    for arch, digest in hashes.items():
        name = f'frp_{version}_linux_{arch}.tar.gz'
        asset, = [item for item in data['assets'] if item['name'] == name]
        if asset['digest'] != 'sha256:' + digest:
            raise ValueError('Unexpected release digest for ' + name)


def verify(path, name, arch, digest):
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError('SHA256 mismatch for ' + name)
    machine = {'amd64': 62, 'arm64': 183}[arch]
    with tarfile.open(path, 'r:gz') as archive:
        for program in ('frpc', 'frps'):
            for suffix in ('', '.toml'):
                entry = archive.getmember(name[:-7] + '/' + program + suffix)
                if not entry.isfile() or not entry.size:
                    raise ValueError('Invalid FRP archive member ' + entry.name)
                if not suffix:
                    header = archive.extractfile(entry).read(20)
                    if header[:6] != b'\x7fELF\x02\x01' or int.from_bytes(header[18:20], 'little') != machine:
                        raise ValueError('Wrong architecture for ' + entry.name)
    print('Verified', name, digest)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path)
    parser.add_argument('--release', type=Path, help='GitHub API release metadata')
    parser.add_argument('--arch', choices=('amd64', 'arm64'))
    parser.add_argument('--offline', action='store_true')
    args = parser.parse_args()
    version, hashes = pins(MAKEFILE.read_text())
    if args.release:
        check_release(json.loads(args.release.read_text()), version, hashes)
    args.directory.mkdir(exist_ok=True, parents=True)
    for arch, digest in hashes.items():
        if args.arch and args.arch != arch:
            continue
        name = f'frp_{version}_linux_{arch}.tar.gz'
        path = args.directory / name
        if path.exists() or args.offline:
            verify(path, name, arch, digest)
            continue
        with tempfile.NamedTemporaryFile(dir=args.directory, delete=False) as tmp:
            source = Path(tmp.name)
        try:
            subprocess.run(['curl', '-q', '-fsSL', '--proto', '=https', '--retry', '3',
                            '--connect-timeout', '15', '--max-time', '180', '-o', str(source),
                            f'{REPO}/v{version}/{name}'], check=True)
            verify(source, name, arch, digest)
            source.chmod(0o644)
            source.replace(path)
        finally:
            source.unlink(missing_ok=True)


if __name__ == '__main__':
    main()
