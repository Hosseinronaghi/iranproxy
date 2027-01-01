"""Pack a user-data-free Windows portable edition without touching the installer tree."""
import hashlib
from pathlib import Path
import sys
import zipfile


def pack(root, lite):
    label = 'lite' if lite else 'full'
    marker = 'data/edition.txt'
    assert (root / marker).read_text('ascii').strip() == label
    assert (root / 'xray.exe').exists() != lite
    name = 'IranProxy-' + ('Lite-' if lite else '') + 'windows-x64.zip'
    with zipfile.ZipFile(name, 'w', compression=zipfile.ZIP_DEFLATED, compresslevel=9) as output:
        for path in sorted(root.rglob('*')):
            dest = path.relative_to(root).as_posix()
            lower = dest.lower()
            if (path.is_symlink() or 'userdata' in lower.split('/') or
                lower.endswith(('.sqlite','.sqlite-wal','.sqlite-shm','.sqlite-journal','.db',
                                '.ovpn','.key','.p12','.pem','.jks','.env','.keystore'))):
                raise ValueError(f'Unexpected file in build: {dest}')
            if path.is_file():
                if dest==marker:
                    output.writestr(marker, f'portable-{label}\r\n'.encode('ascii'))
                else:
                    output.write(path,dest)
    with Path(name).open('rb') as src:
        print(hashlib.file_digest(src,'sha256').hexdigest(), name)


if __name__ == '__main__':
    pack(Path(sys.argv[1]), '--lite' in sys.argv)
