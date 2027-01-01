"""Publish public APK output from an offline signer. Never reads the keystore."""
import base64
import hashlib
import json
from pathlib import Path
import re
import sys
import zipfile

NAMES = ['IranProxy-arm64.apk', 'IranProxy-Lite-arm64.apk']
RECEIPT = Path('tool/receipt.json')


def sha(data):
    return hashlib.sha256(data).hexdigest()


def describe(original, signed):
    with zipfile.ZipFile(original) as z:
        split = z.start_dir
    a = original.read_bytes()
    b = signed.read_bytes()
    extra = len(b) - len(a)
    if not 0 < extra <= 65536 or a[:split] != b[:split] or a[split:-22] != b[split + extra:-22]:
        raise ValueError('Unexpected APK changes. Verify alignment or signer settings.')
    return dict(unsigned=sha(a), signed=sha(b), offset=split,
                addition=base64.b64encode(b[split:split + extra]).decode(),
                tail=base64.b64encode(b[-22:]).decode())


def materialize(data, record):
    if sha(data) != record['unsigned']:
        raise ValueError('Unexpected unsigned package')
    split = record['offset']
    result = (data[:split] + base64.b64decode(record['addition'], validate=True)
              + data[split:-22] + base64.b64decode(record['tail'], validate=True))
    if sha(result) != record['signed']:
        raise ValueError('Unexpected signed package')
    return result


def main(args):
    if args[0] == 'make':
        _, run, source, unsigned, signed, *previous = args
        if not run.isdecimal() or not re.fullmatch('[a-f0-9]{40}', source):
            raise ValueError('Bad source reference')
        data = dict(run=int(run), source=source,
                    files={n: describe(Path(unsigned)/n, Path(signed)/n) for n in NAMES})
        if previous:
            if len(previous)!=1 or not previous[0].isdecimal():
                raise ValueError('Expected previous signed workflow run ID')
            data['previous']=int(previous[0])
        RECEIPT.write_text(json.dumps(data, indent=2) + '\n')
    elif args[0] == 'apply':
        data = json.loads(RECEIPT.read_text())
        for name in NAMES:
            source = (Path(args[1])/name).read_bytes()
            Path(name).write_bytes(materialize(source, data['files'][name]))
            print(name, data['files'][name]['signed'])
    else:
        raise ValueError('Expected make or apply')


if __name__ == '__main__':
    main(sys.argv[1:])
