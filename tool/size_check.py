"""Fail packaging if a Lite artifact stops saving space or a size budget regresses."""
from pathlib import Path
import sys

packages = {
    'windows': [('Setup-x64.exe', 43, 34),('windows-x64.zip',59,44)],
    'android': [('arm64.apk', 62, 49)],
    'macos': [('macOS-arm64.dmg', 56, 46), ('macOS-x86_64.dmg', 62, 52)],
}
for suffix, full_limit, lite_limit in packages[sys.argv[1]]:
    full = Path('IranProxy-' + suffix).stat().st_size
    lite = Path('IranProxy-Lite-' + suffix).stat().st_size
    print(f'{suffix} full {full} lite {lite} saved {full-lite} bytes')
    if not 0 < lite < full or full > full_limit * 10**6 or lite > lite_limit * 10**6:
        raise ValueError(f'Check package sizes for {suffix}')
