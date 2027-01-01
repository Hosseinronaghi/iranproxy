# IranProxy 1.3.4 · Android build 21

[Application source and build scripts](https://github.com/Hosseinronaghi/iranproxy/archive/refs/tags/v1.3.4.zip) · [Component archives and notices](https://github.com/Hosseinronaghi/iranproxy/releases/download/v1.3.4/IranProxy-1.3.4-21-Components.zip) · [Checksums](https://github.com/Hosseinronaghi/iranproxy/releases/download/v1.3.4/SHA256SUMS.txt)

The component ZIP is for developers. The application downloads already include their runtime components. The paths in this guide are relative to the application source. Retain the upstream copyright notices and license terms.

| Component | Source used in this build | Integration |
| --- | --- | --- |
| sing-box | [1.14.13](https://github.com/SagerNet/sing-box/tree/e154af25aba0511eb2d8efd89178c5e2ed619007) | Lite and Full. See `notices/sing-box.txt` and `notices/GPL-3.txt`. |
| Xray-core | [26.12.31](https://github.com/XTLS/Xray-core/tree/b1ed35bdafa1625a8764fe8df95009fc66df0841) | Full only. See `notices/Xray.txt`. |
| hev-socks5-tunnel | [2.21.0 source archive](https://github.com/heiher/hev-socks5-tunnel/releases/download/2.21.0/hev-socks5-tunnel-2.21.0.tar.xz) | Built with Android NDK 28.2.13676358. See `notices/hev-socks5-tunnel.txt` and `notices/hev-dependencies.txt`. |
| openvpn_flutter | [2.0.2](https://pub.dev/packages/openvpn_flutter/versions/2.0.2) | Flutter plug-in. See the upstream LICENSE in its source archive. |
| OpenVPN Android library | [b556517829](https://github.com/nizwar/openvpn_library/tree/b556517829238b464730cd6e15ad9021254a2f83) | Android engine pinned in the plug-in's Gradle configuration. Desktop users supply OpenVPN Connect separately. |
| dartssh2 | [4.6.0](https://pub.dev/packages/dartssh2/versions/4.6.0) | First-contact host key retrieval for SSH. See the upstream LICENSE in the source archive. |
| Vazirmatn | [Font sources](https://github.com/rastikerdar/vazirmatn) | The build pins the font file by SHA-256. See `notices/Vazirmatn.txt`. |

For the build environment and commands, see `README.md`, `.github/workflows/check.yml`, `tool/prepare.py` and `tool/digests.json`. The app uses [Flutter 3.50.4](https://github.com/flutter/flutter/tree/3.50.4). Flutter packages are pinned in `pubspec.lock`. Use `flutter pub get --enforce-lockfile` after preparing the target. For a hosted package, its source archive is available at `https://pub.dev/api/archives/NAME-VERSION.tar.gz` using the name and version in that lockfile.
