# IranProxy

**نسخهٔ توسعهٔ خصوصی ۱٫۲٫۰** | Android arm64, Windows x64, macOS

این پروژه هنوز نسخهٔ عمومی یا تضمین جلوگیری از نشت ترافیک ندارد. کلاینت به سرور متعلق به کاربر نیاز دارد. در حالت پروکسی محلی فقط برنامه‌هایی که از پورت ۲۰۸۰ روی 127.0.0.1 استفاده می‌کنند از تونل می‌گذرند. فعال شدن هسته به معنی تأیید اینترنت یا امنیت تمام ترافیک نیست.

برای افزودن سرور، دکمهٔ + را بزنید. لینک، متن چندخطی، فایل، تصویر QR یا اشتراک HTTPS را انتخاب کنید. در صفحهٔ سرورها، یک مورد را انتخاب و دکمهٔ اتصال را لمس کنید. آزمون TCP فقط دسترسی به پورت را می‌سنجد. حالت انتخاب خودکار به ۲ تا ۲۰ سرور ستاره‌دار نیاز دارد و درخواست آزمایشی به www.gstatic.com می‌فرستد.

پشتیبان رمزگذاری‌شده فقط شامل پروفایل‌ها، نام‌ها و پوشه‌هاست. آن را از کلیپ‌بورد در فایل ذخیره کنید. بازیابی، پروفایل‌ها را به‌صورت محلی ادغام می‌کند. رمز فراموش‌شده قابل بازیابی نیست. لینک و کد QR عادی حاوی اطلاعات اتصال هستند.

## انتخاب نسخه

برای کمترین حجم، بستهٔ Lite متناسب با دستگاه را دریافت کنید. اگر پروفایل به Xray یا XHTTP وابسته است نسخهٔ کامل لازم است. در هر دو نسخه برای فایل‌های OpenVPN روی ویندوز و مک نصب OpenVPN Connect لازم است. در اندروید موتور OpenVPN داخل هر دو APK قرار دارد. حجم برنامه پس از نصب از حجم دانلود بیشتر است.

## Development

Use a clean checkout, Python 3.12+, curl and Flutter 3.50.4. Generated platform runners are intentionally ignored. The preparation script refuses to replace an existing runner. It pins engine archives by SHA-256. Platform build steps and internal packaging live in [.github/workflows/check.yml](.github/workflows/check.yml). No tag or public release is created. The Android test build is debug signed. Never use its identity for public distribution.

For a Linux CI host with network namespace access, system SQLite and curl:

```sh
python3 tool/prepare.py test
flutter pub get --enforce-lockfile
dart analyze lib test
SB="$PWD/build/tool/sing-box" XR="$PWD/build/tool/xray" flutter test --no-pub -r expanded
```

Use `python tool/prepare.py android`, `windows` or `macos` on the matching builder. Android needs SDK and NDK 28.2.13676358 on Linux. Place the desktop engine binaries alongside the application executable as in CI. macOS uses unsandboxed child processes for local/system proxy and an ad hoc build. There is no signed Network Extension.

## Roadmap and release gates

| Stage | Implemented in development | Still required |
|---|---|---|
| 0.1 | Flutter, Persian and English, responsive navigation, themes, SQLite, AES-GCM with OS key storage | Native key storage and upgrade tests |
| 0.2 | Single-peer WireGuard (without DNS or hooks), URI and batch import, QR images, bulk actions, files, favorites, filters, groups, profile QR, encrypted export | Additional transport-specific forms and device validation |
| 0.3 | HTTPS refresh with a size limit, shared ownership, usage metadata | OS background jobs and full Clash support |
| 0.4 | sing-box process, loopback mixed listener, stdin configuration | Extended transport and platform matrix |
| 0.5 | Android VPN permission, foreground service, tun2socks, app exclusions | Device validation, revocation, reboot and network handoff |
| 0.6 | Windows local, system and TUN configuration | Service, elevation and proxy restoration tests |
| 0.7 | macOS desktop proxy configuration | Native packet tunnel, entitlements, signing and notarization |
| 0.8 | Bounded TCP probes, automatic URL testing among favorites | UDP quality, packet loss and upload benchmark |
| 0.9 | Optional direct LAN, custom suffix and .ir rules, HTTPS DNS for intercepted port 53 | Kill switch, verified leak prevention, domain/IP datasets, native lock validation |
| 1.0 | Automated checks and internal build pipeline | Stable signing identity, regression and physical-device acceptance |
| 1.1 | Xray adapter including basic XHTTP, SOCKS5 local listener | Full protocol parity, advanced XHTTP options and routing |
| 1.2 | Live chart, per-profile totals and rolling usage for sing-box or Android | Complete background statistics and desktop Xray metrics |

## Limits

Only import profiles from trusted providers. The app may omit unsupported transport options. Machine-wide proxy settings or routes can require manual recovery after forced shutdown. Do not depend on fail-closed behavior. Android excludes the client itself to prevent loops. DNS bootstrap uses the local resolver. Traffic totals are sampled while the UI is active and may miss background activity. A single app instance is expected. Automatic feed updates run while the app is open and disconnected. No Xray desktop traffic API is enabled.

Dependencies include [sing-box](https://github.com/SagerNet/sing-box), [Xray-core](https://github.com/XTLS/Xray-core), [hev-socks5-tunnel](https://github.com/heiher/hev-socks5-tunnel), [Vazirmatn](https://github.com/rastikerdar/vazirmatn) and the Flutter packages in pubspec.lock. Before external distribution, ship all required notices, licenses and corresponding source, review distribution terms and replace all development signing with persistent protected identities.

## 1.2.0 internal build notes

The dashboard adapts to compact and wide layouts. QR camera import is enabled on Android and macOS. A device authentication gate can be enabled in Settings. Feed intervals are configured by tapping a feed. Active automatic refresh is limited to a running, disconnected app. Three TCP attempts produce a failure ratio and latency variation, not a packet loss measurement. The sing-box download check is opt-in and reads up to approximately 2 MiB from a user-supplied HTTPS file.

Import a trusted self-contained .ovpn file with embedded CA using + and File. The Android build includes openvpn_flutter 2.0.2 and its OpenVPN engine, including in Lite. Windows and macOS require OpenVPN Connect installed. Desktop handoff writes an unencrypted temporary profile inside the app support directory. Failure triggers immediate cleanup. Accepted imports expire after 90 seconds. Startup retries cleanup of stale transfers after an interrupted session. OpenVPN Connect manages its imported copy. OpenVPN uses its own routes and DNS. Do not import untrusted files. External scripts, referenced files, and unsupported options are rejected. The UI does not report a desktop handoff as an active tunnel.

Lite omits Xray on all platforms. Android Lite and Full share the application ID and build code. Install only one. The internal build defaults to an ephemeral development certificate. Upgrading earlier debug builds is not assured. Export an encrypted backup before switching. For a managed build, set IRAN_KEYSTORE to an absolute path and inject IRAN_ALIAS, IRAN_STORE_PASSWORD and IRAN_KEY_PASSWORD securely on the signing machine. Never commit signing keys or passwords. Windows uses per-user installers or a full portable ZIP. Switching Windows Full to Lite disables Xray but may leave a previously installed binary on disk. Choose one macOS DMG for your CPU. An ad hoc signature is not Apple notarization. Desktop crash recovery, device handoff and leak testing remain open. No stable distribution is authorized by this build.

OpenVPN plugin source and licensing: https://pub.dev/packages/openvpn_flutter/versions/2.0.2 and https://github.com/nizwar/openvpn_library/tree/b556517829
