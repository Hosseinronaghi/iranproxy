# IranProxy

IranProxy is an open-source proxy and VPN client for Android, Windows and macOS. Bring your own servers or subscriptions.

[Code signing policy](SIGNING.md) · [Privacy policy | حریم خصوصی](PRIVACY.md) · [GPL-3.0-only](LICENSE)

Windows v1.3.3 is unsigned. The project is seeking SignPath Foundation support for Lite and Full installers and portable executables.

[English website](https://hosseinronaghi.github.io/iranproxy/en/) · [وب‌سایت ایران‌پروکسی](https://hosseinronaghi.github.io/iranproxy/) · [انتخاب نسخه و دانلود](https://hosseinronaghi.github.io/iranproxy/#downloads) · [راهنمای شروع](https://hosseinronaghi.github.io/iranproxy/#guide)

**[اندروید ۱٫۳٫۴ · بیلد ۲۱](https://github.com/Hosseinronaghi/iranproxy/releases/tag/v1.3.4)** · [ویندوز و مک ۱٫۳٫۳](https://github.com/Hosseinronaghi/iranproxy/releases/tag/v1.3.3)

جلوگیری از نشت ترافیک در همهٔ شرایط شبکه تضمین نمی‌شود. کلاینت به سرور متعلق به کاربر نیاز دارد. در حالت پروکسی محلی فقط برنامه‌هایی که از پورت ۲۰۸۰ روی 127.0.0.1 استفاده می‌کنند از تونل می‌گذرند. فعال شدن هسته به معنی تأیید اینترنت یا امنیت تمام ترافیک نیست.

برای افزودن سرور، دکمهٔ + را بزنید. لینک، متن چندخطی، فایل، تصویر QR یا اشتراک HTTPS را انتخاب کنید. در صفحهٔ سرورها، یک مورد را انتخاب و دکمهٔ اتصال را لمس کنید. آزمون TCP فقط دسترسی به پورت را می‌سنجد. حالت انتخاب خودکار به ۲ تا ۲۰ سرور ستاره‌دار نیاز دارد و درخواست آزمایشی به www.gstatic.com می‌فرستد.

[راهنمای اندروید ۱٫۳٫۴](docs/v1.3.4.md) · [دانلود ویندوز و مک](docs/v1.3.3.md) · [راهنمای نسخهٔ پرتابل ویندوز و به‌روزرسانی اندروید](docs/portable-fa.md)

[راهنمای اتصال هوشمند، دامنهٔ محافظ و ارتقای اندروید](docs/build17-fa.md)

[راهنمای مسیریابی، میان‌برهای ویندوز و گزارش بازبینی بیلد ۱۶](docs/build16-fa.md)

در تنظیمات، پشتیبان رمزگذاری‌شدهٔ سرورها یا سرورها همراه اشتراک‌ها را انتخاب کنید. متن را از کلیپ‌بورد در فایل امن ذخیره کنید. بازیابی، موارد جدید را ادغام می‌کند. به‌روزرسانی خودکار اشتراک‌های بازیابی‌شده ابتدا غیرفعال است. رمز فراموش‌شده قابل بازیابی نیست. لینک و کد QR عادی حاوی اطلاعات اتصال هستند.

## انتخاب نسخه

برای کمترین حجم، بستهٔ Lite متناسب با دستگاه را دریافت کنید. اگر پروفایل به Xray یا XHTTP وابسته است نسخهٔ کامل لازم است. در هر دو نسخه برای فایل‌های OpenVPN روی ویندوز و مک نصب OpenVPN Connect لازم است. در اندروید موتور OpenVPN داخل هر دو APK قرار دارد. حجم برنامه پس از نصب از حجم دانلود بیشتر است.

## 1.3.3+20 · SSH host verification

برای ورود با رمز در حالت مستقیم، TLS، WS یا WSS، آدرس، پورت، نام کاربری و رمز عبور را وارد کنید. برای وب‌سوکت مسیر مناسب و برای TLS نام میزبان گواهی را از سرویس‌دهنده بگیرید. کادر «کلید عمومی میزبان» اختیاری است. می‌توانید از لینک عادی SSH، قالب `sn://ssh` یا پروفایل پشتیبانی‌شده هم استفاده کنید.

در نخستین اتصال، برنامه کلید میزبان را از مسیر انتخابی دریافت می‌کند. اثر انگشت را با مدیر سرور تطبیق دهید و فقط در صورت تطابق تأیید کنید. اگر واسط SSH تنظیم شده باشد ابتدا هویت واسط و سپس مقصد بررسی می‌شود. در صورت تغییر کلید، پیش از بازبینی در منوی «کلید میزبان»، اثر انگشت جدید را از راه مطمئن بررسی کنید. رمز عبور یا کلید خصوصی را در کادر کلید عمومی وارد نکنید. اگر سرور ورود با رمز را غیرفعال کرده باشد، به روش ورود پشتیبانی‌شدهٔ همان سرور نیاز دارید.

«تونل فعال» وضعیت هسته را نشان می‌دهد. «بررسی اینترنت» پاسخ HTTPS با کد ۲۰۴ را از طریق پروکسی محلی با گوگل و کلادفلر آزمایش می‌کند. برای اجرای آن در شروع اتصال معمولی، گزینهٔ مربوط را در تنظیمات فعال کنید. این بررسی از مسیر داخل هسته می‌گذرد و پوشش برنامه‌ها توسط VPN اندروید را ثابت نمی‌کند. شکست بررسی اتصال را قطع یا دوباره برقرار نمی‌کند.

In Lite and Full, leave the host key blank for automatic discovery on direct, TLS, WS and WSS connections. Supply any SNI or WebSocket path required by your provider. The discovery exchange stops before account authentication. Compare the fingerprint with your provider before approving it. When a first hop is configured, IranProxy verifies any SSH first hop before using it to reach the final host. Discovery never retries the destination directly if the first hop fails. The actual SSH session checks the saved key. A server that only permits public-key authentication still requires a client key.

### Android VPN · 1.3.4+21

در تنظیمات ← حالت اتصال، «کلاسیک» یک سرور را با MTU برابر ۱۴۰۰ به کار می‌گیرد. انتخاب خودکار، پروفایل شبکه، Smart DNS و DNS مجازی در این حالت متوقف می‌شوند و تنظیماتشان حفظ می‌شود. با انتخاب «پیشرفته» دوباره در دسترس هستند. برای تغییر حالت ابتدا اتصال را قطع کنید. اگر آزمون پروکسی موفق است اما سایت‌ها باز نمی‌شوند، مسیریابی مرورگر را هم بررسی کنید.

Select Classic in Settings for a single server with MTU 1400. Advanced retains automatic routing, per-network settings and Compatible DNS. On upgrade, users with explicit automation or mapped DNS keep Advanced. Disconnect before switching modes. The in-app check tests the proxy separately from browser routing.

## 1.2.0+15 • SSH, subscriptions and disconnect

**فارسی**

* در بخش افزودن، «از کلیپ‌بورد» را انتخاب کنید. لینک‌های SSH ساده و `sn://ssh?` در پیام چندخطی و QR شناخته می‌شوند. متن نمونه یا لینک خراب رد می‌شود. هر لینک ممکن است شامل رمز یا کلید خصوصی باشد.
* برای سرور جدید SSH، نام کاربری، میزبان، پورت و رمز یا فایل کلید OpenSSH را انتخاب کنید. درج کلید عمومی میزبان اختیاری است. در نخستین اتصال، اثر انگشت نمایش‌داده‌شده را با اثر انگشت اعلام‌شده توسط مدیر سرور تطبیق دهید. امکان بازبینی از منوی «کلید میزبان» هر سرور وجود دارد. تغییر کلید از طریق اشتراک به‌صورت خودکار تأیید نمی‌شود.
* برای اتصال با واسط HTTP CONNECT یا دو سرور SSH، سرور مقصد را انتخاب کنید و از تنظیمات، سرور واسط را به عنوان گام نخست تعیین کنید. برای SSH از sing-box استفاده می‌شود. وب‌سوکت به سرور سازگار با فریم باینری نیاز دارد.
* «اشتراک‌ها» لینک HTTPS و لینک نصب اشتراک را می‌پذیرد. از منوی هر کارت، نام، نشانی، فیلتر نمایشی، زمان‌بندی و User-Agent را تغییر دهید. لمس تعداد سرورها همان گروه را باز می‌کند. هنگام خطای دریافت یا محتوای ناقص، آخرین فهرست معتبر باقی می‌ماند.
* «قطع» درخواست توقف سرویس را ثبت می‌کند. پاسخ آماری دیررس مجاز به برگرداندن رابط به حالت متصل نیست. برای OpenVPN روی دسکتاپ از کنترل‌های OpenVPN Connect استفاده کنید.

**Scope and verification**

Both editions use the same SSH implementation. Only transport establishment and TLS/WS framing use the optional ephemeral loopback relay. The bundled sing-box verifies the SSH server, authenticates and forwards TCP. Direct SSH uses an OS TCP keepalive (30 s idle, 10 s interval) and opens a fresh SSH session on demand after connection loss. Manual stop takes precedence. There is no general UDP forwarding in SSH. Wrapped SSH destinations use an authenticated loopback listener for the upstream hop. In Windows TUN mode the core opens the outer connection on the physical interface. Keep the app running during relay use. No remote shell or command execution is provided.

NekoBox SSH v0 records use a bounded zlib and Kryo string codec. Custom embedded config overrides are rejected. Sharing plain SSH generates an sn link. Extended transports share a JSON profile or the original URI. Oversize QR data is copy-only. Shared data is sensitive.

Subscription controls support plain lines, Base64, supported JSON and Clash subsets, HTTPS conditional requests, at most two same-origin HTTPS redirects, profile titles, announcement text, provider refresh intervals and traffic/expiry metadata. Paste install-sub URLs from V2Box or v2rayNG. No system URL registration. Provider-locked links and arbitrary full Xray configs are unsupported. Refresh runs while the app is open and disconnected. A disabled group is skipped by scheduled and bulk refresh. Its cached profiles are retained.

Run `dart run tool/icons.dart test` after package resolution for tests or pass `android`, `windows` or `macos` for platform assets. Only the small in-app mark and target launcher sizes ship in packages. CI uses disposable keys with a loopback-only OpenSSH fixture. Device VPN consent, system proxy recovery, sleep, background transitions, DNS and IP leaks, independent OpenVPN interoperability and desktop publisher signing still require platform acceptance.

## Development

Use a clean checkout, Python 3.12+, curl and Flutter 3.50.4. Generated platform runners are intentionally ignored. The preparation script refuses to replace an existing runner. It pins engine archives by SHA-256. Platform build steps and internal packaging live in [.github/workflows/check.yml](.github/workflows/check.yml). This build workflow alone creates no tags or releases. Download published builds from [GitHub Releases](https://github.com/Hosseinronaghi/iranproxy/releases). Android build outputs from check.yml are unsigned staging files. Use the certificate-verified packages produced by distribute.yml after offline signing. Never distribute an UNSIGNED artifact.

For a disposable Linux CI runner with network namespace access, sudo, OpenSSH, system SQLite and curl:

```sh
python3 tool/prepare.py test
flutter pub get --enforce-lockfile
dart run tool/icons.dart test
dart analyze lib test tool/icons.dart
bash tool/ssh_check.sh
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
| 1.0 | Automated checks and internal build pipeline | Regression and physical-device acceptance |
| 1.1 | Xray adapter including basic XHTTP, SOCKS5 local listener | Full protocol parity, advanced XHTTP options and routing |
| 1.2 | Live chart, per-profile totals and rolling usage for sing-box or Android | Complete background statistics and desktop Xray metrics |

## Limits

Only import profiles from trusted providers. The app may omit unsupported transport options. Machine-wide proxy settings or routes can require manual recovery after forced shutdown. Do not depend on fail-closed behavior. Android excludes the client itself to prevent loops. DNS bootstrap uses the local resolver. Traffic totals are sampled while the UI is active and may miss background activity. A single app instance is expected. Automatic feed updates run while the app is open and disconnected. No Xray desktop traffic API is enabled.

Dependencies include [sing-box](https://github.com/SagerNet/sing-box), [Xray-core](https://github.com/XTLS/Xray-core), [hev-socks5-tunnel](https://github.com/heiher/hev-socks5-tunnel), [Vazirmatn](https://github.com/rastikerdar/vazirmatn) and the Flutter packages in pubspec.lock. See the [component sources and notices](docs/components.md) for this release. Review distribution terms before redistributing binaries.

## Android 1.3.4 and desktop 1.3.3

The dashboard adapts to compact and wide layouts. QR camera import is enabled on Android and macOS. A device authentication gate can be enabled in Settings. Feed intervals are configured by tapping a feed. Active automatic refresh is limited to a running, disconnected app. Three TCP attempts produce a failure ratio and latency variation, not a packet loss measurement. The sing-box download check is opt-in and reads up to approximately 2 MiB from a user-supplied HTTPS file.

Import a trusted self-contained .ovpn file with embedded CA using + and File. The Android build includes openvpn_flutter 2.0.2 and its OpenVPN engine, including in Lite. Windows and macOS require OpenVPN Connect installed. Desktop handoff writes an unencrypted temporary profile under the app support directory for installed builds or the system temporary directory for Windows portable builds. The app attempts to delete it immediately on failure or after 90 seconds on success. Startup retries cleanup of stale transfers after an interrupted session. OpenVPN Connect manages its imported copy. OpenVPN uses its own routes and DNS. Do not import untrusted files. External scripts, referenced files, and unsupported options are rejected. The UI does not report a desktop handoff as an active tunnel.

Lite omits Xray on all platforms. Android Lite and Full share the application ID, release certificate and version code. Install one edition at a time. Both signed build 21 packages passed in-place installation over their respective build 20 packages on an Android 11 emulator. Build 16 used a different key. Export an encrypted backup before removing any older build. Keep the signing key and passwords outside the repository. The distribution workflow checks the pinned public certificate in `tool/android-cert.sha256`.

Windows offers per-user installers and separate Lite and Full portable ZIPs. Use a fresh writable folder for each ZIP. To upgrade a portable copy, exit the app and copy only `UserData` into the new folder beside `iranproxy.exe`. To switch PCs, move the whole folder after exiting and unlock it with the same password. See the [transfer guide](docs/portable-fa.md). The Windows executable has no Authenticode signature. Choose the macOS DMG for your CPU. The macOS build uses ad hoc signing and has no Apple notarization. Physical device handoff and leak testing remain open.

OpenVPN plugin source and licensing: https://pub.dev/packages/openvpn_flutter/versions/2.0.2 and https://github.com/nizwar/openvpn_library/tree/b556517829

## License

Copyright © IranProxy contributors. The original IranProxy source and build scripts, including those in v1.3.4, are free software. You may redistribute and modify them under the GNU General Public License, version 3 only, as published by the Free Software Foundation (SPDX: GPL-3.0-only). They are distributed without warranty. See the [full license](LICENSE). Third-party code, fonts, tools and assets retain their [respective licenses and notices](docs/components.md).

کد اصلی ایران‌پروکسی و اسکریپت‌های ساخت آن تحت مجوز عمومی گنو، فقط نسخهٔ سوم، منتشر می‌شوند. مجوز و حقوق اجزای دیگر محفوظ است.
