"""Reject incomplete internal CI bundles before upload."""
import hashlib
import sys
import zipfile
from pathlib import Path

target=sys.argv[1]
path=Path({'android':'IranProxy-arm64.apk','windows':'IranProxy-windows-x64.zip','macos':'IranProxy-macos.zip'}[target])
lite='--lite' in sys.argv
if lite:path=Path({'android':'IranProxy-Lite-arm64.apk','windows':'IranProxy-Lite-windows-x64.zip'}[target])
with zipfile.ZipFile(path) as archive:
    corrupt=archive.testzip()
    if corrupt:
        raise ValueError(f'Corrupt entry {corrupt}')
    files={f.filename.lower():f for f in archive.infolist()}
    if target=='android':
        if any(k.startswith('lib/') and not k.startswith('lib/arm64-v8a/') for k in files):
            raise ValueError('Unexpected extra native ABI')
        assert 'lib/arm64-v8a/libapp.so' in files
        assert not any(k.endswith('kernel_blob.bin') for k in files)
    required={
        'android':['AndroidManifest.xml','classes.dex','lib/arm64-v8a/libsingbox.so',
                   'lib/arm64-v8a/libxray.so','lib/arm64-v8a/libhev-socks5-tunnel.so',
                   'lib/arm64-v8a/libflutter.so'],
        'windows':['iranproxy.exe','sing-box.exe','xray.exe','flutter_windows.dll','sqlite3.dll'],
        'macos':['iranproxy.app/Contents/MacOS/iranproxy','iranproxy.app/Contents/MacOS/sing-box',
                 'iranproxy.app/Contents/MacOS/xray','iranproxy.app/Contents/Info.plist']
    }
    if target=='android':
        assert any(k.endswith('libovpnexec.so') for k in files), 'Missing OpenVPN runtime'
    if lite:
        required['android'].remove('lib/arm64-v8a/libxray.so')
        assert 'lib/arm64-v8a/libxray.so' not in files
    if target=='windows':
        assert not any('userdata' in k.split('/') or k.startswith('/') or '..' in k.split('/') for k in files)
        assert len(files)==len(archive.infolist())
        assert archive.read('data/edition.txt').strip()==(b'portable-lite' if lite else b'portable-full')
        if lite:
            required['windows'].remove('xray.exe')
            assert 'xray.exe' not in files
            with zipfile.ZipFile('IranProxy-windows-x64.zip') as full:
                assert set(archive.namelist()) == set(full.namelist()) - {'xray.exe'}
                for entry in archive.namelist():
                    if entry!='data/edition.txt':
                        assert archive.getinfo(entry).CRC==full.getinfo(entry).CRC,entry
    for name in required[target]:
        entry=files.get(name.lower())
        if entry is None or entry.file_size==0:
            raise ValueError(f'Empty or missing {name}')
        with archive.open(entry) as f:
            header=f.read(4)
        if name.endswith('.so') and header!=b'\x7fELF':
            raise ValueError(f'Expected ELF {name}')
        if name.endswith(('.dll','.exe')) and header[:2]!=b'MZ':
            raise ValueError(f'Expected PE {name}')
        if '/MacOS/' in name and not (entry.external_attr>>16)&0o111:
            raise ValueError(f'Executable bit missing {name}')
    if not any(name.endswith('assets/vazirmatn.ttf') for name in files):
        raise ValueError('Vazirmatn is missing')
    if any(name.endswith(('.jks','.keystore','.p12','.env','.sqlite')) for name in files):
        raise ValueError('Unexpected private data in output')
with path.open('rb') as f:
    print(hashlib.file_digest(f,'sha256').hexdigest(),path)
