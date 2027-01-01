# Privacy policy · حریم خصوصی

IranProxy · Lite & Full · 2027-01-02

## Local data

IranProxy is a client for servers you choose. It has no project account, advertising SDK or built-in analytics service. The maintainers do not operate an intermediary server for your connections. The app stores profiles, credentials, subscription URLs, SSH trust decisions, routing and app selections, settings and usage history locally. State is encrypted with AES-256-GCM in SQLite. Installed copies use the platform secure store for the key. Windows Portable keeps encrypted state and key material in UserData next to the executable and derives a wrapping key from your password with Argon2id. Keep a backup and your password separately.

QR scanning, file selection and clipboard import read the data you select. An exported link or QR code can expose credentials. Clipboard history, synced folders and screenshots can retain copies. App lock uses the device authentication prompt. IranProxy does not receive your fingerprint or face image. Android can list apps for per-app routing. System permissions can be revoked in device settings.

## What leaves your device

Connecting sends traffic to your selected servers. They can see your connecting IP address, timing, destinations and any unencrypted content they handle. Direct and bypass traffic can expose your own IP to destinations. Local proxy mode covers only configured apps. System proxy, VPN and TUN can change routing or DNS for other apps. Disconnect before exiting. After an interruption check the OS proxy and VPN settings.

Adding or refreshing subscriptions contacts the provider and possibly redirects or mirrors. The request may include a URL token, user agent and source IP. Scheduled refreshes may run while the client is open and disconnected. Turn off automatic refresh per subscription or remove the subscription. Provider logs and retention are controlled by that provider.

TCP tests contact selected servers. URL Test can contact www.gstatic.com periodically. Smart selection, diagnostics and failover can send HTTPS probes through candidate routes to www.gstatic.com and cp.cloudflare.com. These services see the exit IP and request metadata. Select one server manually, leave smart selection, failover and URL Test off and skip diagnostics to avoid these tests.

On Android, Classic mode uses a preset resolver (normally Cloudflare through the tunnel, using HTTPS for SSH). Advanced mode with Compatible DNS maps names to temporary addresses on the device and passes destination names to the proxy. The proxy can see those names. Explicit DNS settings and IP routing rules take priority. DNS lookups may use the system resolver, including for initial server resolution. Smart DNS tests example.org directly with Google (8.8.8.8) and Cloudflare (1.1.1.1) before connecting. Encrypted DNS may use those providers or AdGuard (94.140.14.14 for QUIC). Android VPN and certain tunnel modes can use a preset resolver. Resolvers can see query names and source addresses. Leave Smart DNS and optional encrypted DNS off to avoid optional checks and overrides. If a mode requires a resolver you do not trust, do not connect in that mode.

Desktop OpenVPN import passes your profile and keys to OpenVPN Connect after confirmation. The temporary plaintext profile is scheduled for deletion after 90 seconds. A crash can leave a copy. Delete imported profiles separately in OpenVPN Connect. Android uses an embedded OpenVPN engine. The [component list](https://github.com/Hosseinronaghi/iranproxy/blob/main/docs/components.md) identifies the network engines.

## Retention and removal

Local state persists between sessions. Remove unwanted profiles, subscriptions and exported backups. For removal, disconnect and exit, then uninstall via Windows Settings → Apps, Android settings or remove the macOS app. Remove remaining app support data and stored keys separately if needed. For Portable, delete the extracted folder including UserData after backing up anything you need. Deleting the app cannot erase remote logs, copies or backups. The project cannot recover your portable password.

## Website and providers

GitHub hosts the source, downloads and Pages site and may log IP addresses and browser information. The site stores your theme choice in local storage (iranproxy:theme). Clear site data to reset it. No third-party analytics script is embedded. SignPath receives no app traffic from IranProxy for code signing. Service policies apply independently.

[GitHub](https://docs.github.com/en/site-policy/privacy-policies/github-general-privacy-statement) · [Google](https://policies.google.com/privacy) · [Cloudflare DNS](https://developers.cloudflare.com/1.1.1.1/privacy/public-dns-resolver/) · [Cloudflare](https://www.cloudflare.com/privacypolicy/) · [AdGuard DNS](https://adguard-dns.io/en/privacy.html) · [OpenVPN](https://openvpn.net/privacy-policy/) · [Microsoft](https://privacy.microsoft.com/privacystatement) · [Apple](https://www.apple.com/legal/privacy/) · [SignPath](https://signpath.io/privacy-policy)

For questions use [GitHub Issues](https://github.com/Hosseinronaghi/iranproxy/issues). Issues are public. Never post credentials, private keys, subscription URLs, unredacted logs or QR codes.

## داده‌ها روی دستگاه

ایران‌پروکسی برای اتصال به سرور انتخابی شماست. پروژه حساب کاربری، سرور واسط برای ترافیک شما، تبلیغات یا سرویس تحلیل رفتار ندارد. تنظیمات، سرورها، رمزها، نشانی اشتراک‌ها، کلیدهای مورد اعتماد SSH، انتخاب برنامه‌ها، مسیرها و سابقهٔ مصرف در پایگاه دادهٔ محلی رمزگذاری می‌شوند. در نسخهٔ نصبی کلید در فضای امن سیستم‌عامل قرار دارد. در نسخهٔ پرتابل اطلاعات و کلید محافظت‌شده با رمز شما کنار برنامه در پوشهٔ UserData قرار دارند. بازیابی رمز فراموش‌شده ممکن نیست.

اسکن دوربین، فایل و کلیپ‌بورد برای ورود اطلاعات انتخابی شما استفاده می‌شوند. لینک، QR، تصویر صفحه و تاریخچهٔ کلیپ‌بورد ممکن است رمزها را آشکار کنند. اندروید برای مسیریابی می‌تواند فهرست برنامه‌ها را نمایش دهد. قفل برنامه از احراز هویت سیستم‌عامل استفاده می‌کند و اثر انگشت یا تصویر چهره را دریافت نمی‌کند.

## ارتباطات شبکه

سرور انتخابی می‌تواند نشانی اینترنتی، زمان اتصال، مقصد و محتوای رمزگذاری‌نشده را ببیند. مسیر مستقیم و برنامه‌های مستثنا ممکن است نشانی واقعی شما را به مقصد نشان دهند. پروکسی محلی فقط برنامه‌های تنظیم‌شده را پوشش می‌دهد. پروکسی سیستم، VPN و TUN می‌توانند مسیر یا DNS برنامه‌های دیگر را تغییر دهند. پس از اختلال، تنظیمات شبکه را بررسی کنید.

دریافت اشتراک، نشانی حاوی توکن و اطلاعات درخواست را به ارائه‌دهنده و گاهی مقصد جایگزین می‌فرستد. به‌روزرسانی خودکار هنگام باز بودن برنامه حتی در حالت قطع ممکن است انجام شود. آن را برای هر اشتراک خاموش کنید یا اشتراک را حذف کنید. زمان نگهداری گزارش‌ها را هر سرویس تعیین می‌کند.

آزمون TCP با سرور انتخابی تماس می‌گیرد. انتخاب خودکار، اتصال هوشمند، آزمون مسیر و تعویض خودکار می‌توانند به گوگل و کلادفلر درخواست آزمایشی بفرستند. برای جلوگیری، یک سرور را دستی انتخاب کنید، گزینه‌های خودکار را خاموش بگذارید و آزمون را اجرا نکنید.

در اندروید، حالت کلاسیک از سرویس از پیش تعیین‌شده استفاده می‌کند (معمولاً کلادفلر از مسیر تونل، برای SSH با HTTPS). در حالت پیشرفته، DNS سازگار برای دامنه‌ها نشانی موقت محلی می‌سازد و نام مقصد را به پروکسی می‌دهد. پروکسی می‌تواند این نام را ببیند. تنظیمات صریح DNS و قواعد مسیریابی IP اولویت دارند. DNS هوشمند پیش از اتصال، دامنهٔ example.org را مستقیم از گوگل و کلادفلر می‌پرسد. DNS رمزگذاری‌شده ممکن است از این دو یا AdGuard استفاده کند. سرویس DNS می‌تواند دامنهٔ درخواستی و نشانی مبدأ را ببیند. گزینه‌های اختیاری را می‌توانید خاموش کنید. برخی حالت‌های تونل و VPN اندروید از DNS از پیش تعیین‌شده استفاده می‌کنند و برای یافتن سرور ممکن است DNS سیستم به کار رود.

در ویندوز و مک، پس از تأیید شما، پروفایل و کلیدها به OpenVPN Connect تحویل داده می‌شوند. برنامه حذف فایل موقت رمزگذاری‌نشده را برای ۹۰ ثانیه بعد زمان‌بندی می‌کند. در صورت توقف ناگهانی ممکن است فایل باقی بماند. پروفایل واردشده را در خود OpenVPN Connect هم پاک کنید.

## حذف اطلاعات و تماس

ابتدا اتصال را قطع کنید و از برنامه خارج شوید. نسخهٔ نصبی را از بخش برنامه‌های سیستم حذف کنید. برای پاک‌سازی کامل، داده‌های باقیمانده، کلیدهای ذخیره‌شده و پشتیبان‌ها را جداگانه بررسی کنید. در نسخهٔ پرتابل، پس از تهیهٔ پشتیبان موردنیاز، پوشهٔ برنامه و UserData را حذف کنید. این کار گزارش‌های سرویس‌های دیگر را پاک نمی‌کند.

سایت روی گیت‌هاب میزبانی می‌شود. گیت‌هاب ممکن است نشانی اینترنتی و اطلاعات مرورگر را ثبت کند. انتخاب حالت روشن یا تیره در مرورگر ذخیره می‌شود. برای بازنشانی آن، داده‌های سایت را پاک کنید. پیوند سیاست هر سرویس در بخش انگلیسی بالاست. [پرسش‌ها و گزارش‌ها](https://github.com/Hosseinronaghi/iranproxy/issues) عمومی‌اند. رمز، کلید، نشانی اشتراک، گزارش خام یا کد QR نفرستید.
