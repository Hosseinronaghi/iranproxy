[Code signing policy](https://hosseinronaghi.github.io/iranproxy/policies.html#code-signing) · [حریم خصوصی](https://hosseinronaghi.github.io/iranproxy/policies.html#privacy) · [GPL-3.0-only](https://github.com/Hosseinronaghi/iranproxy/blob/main/LICENSE)

نسخه‌های ویندوز این انتشار امضای رسمی ندارند. استفاده از خدمات SignPath Foundation منوط به پذیرش پروژه و تأیید امضاست.

# ایران‌پروکسی همراه ویندوز، نسخهٔ ۱٫۳٫۱

هر دو بستهٔ Portable برای ویندوز x64 اطلاعات را کنار برنامه، در پوشهٔ `UserData` ذخیره می‌کنند. تنظیمات، سرورها، رمزهای اتصال، اشتراک‌ها و نشانی‌های جایگزین، عضویت در گروه‌ها، ستاره‌ها، کلیدهای مورد اعتماد SSH، مسیرهای مستقیم، پروفایل‌های شبکه و تاریخچهٔ مصرف در یک پایگاه دادهٔ رمزگذاری‌شده می‌مانند.

## [دریافت بیلد ۱۸ از گیت‌هاب](https://github.com/Hosseinronaghi/iranproxy/releases/tag/v1.3.1)

| سیستم‌عامل | سبک | کامل |
| --- | --- | --- |
| ویندوز x64 پرتابل | [Lite ZIP](https://github.com/Hosseinronaghi/iranproxy/releases/download/v1.3.1/IranProxy-1.3.1-18-Windows-x64-Portable-Lite.zip) | [Full ZIP](https://github.com/Hosseinronaghi/iranproxy/releases/download/v1.3.1/IranProxy-1.3.1-18-Windows-x64-Portable-Full.zip) |
| ویندوز x64 نصبی | [Lite EXE](https://github.com/Hosseinronaghi/iranproxy/releases/download/v1.3.1/IranProxy-1.3.1-18-Windows-x64-Setup-Lite.exe) | [Full EXE](https://github.com/Hosseinronaghi/iranproxy/releases/download/v1.3.1/IranProxy-1.3.1-18-Windows-x64-Setup-Full.exe) |
| اندروید arm64 | [Lite APK](https://github.com/Hosseinronaghi/iranproxy/releases/download/v1.3.1/IranProxy-1.3.1-18-Lite.apk) | [Full APK](https://github.com/Hosseinronaghi/iranproxy/releases/download/v1.3.1/IranProxy-1.3.1-18-Full.apk) |
| مک Apple Silicon | [Lite DMG](https://github.com/Hosseinronaghi/iranproxy/releases/download/v1.3.1/IranProxy-1.3.1-18-macOS-arm64-Lite.dmg) | [Full DMG](https://github.com/Hosseinronaghi/iranproxy/releases/download/v1.3.1/IranProxy-1.3.1-18-macOS-arm64-Full.dmg) |
| مک Intel | [Lite DMG](https://github.com/Hosseinronaghi/iranproxy/releases/download/v1.3.1/IranProxy-1.3.1-18-macOS-x86_64-Lite.dmg) | [Full DMG](https://github.com/Hosseinronaghi/iranproxy/releases/download/v1.3.1/IranProxy-1.3.1-18-macOS-x86_64-Full.dmg) |

برای استفاده بدون نصب روی ویندوز، یکی از دو فایل ZIP پرتابل را دانلود و استخراج کنید. اگر از Xray یا XHTTP استفاده می‌کنید، نسخهٔ کامل را بگیرید. برای اندروید فقط یکی از دو فایل APK را نصب کنید.

[سورس سازندهٔ بسته‌ها](https://github.com/Hosseinronaghi/iranproxy/commit/3df1076902649e8ce8572b2d0329d9807c7d3124) · [گزارش ساخت و آزمون‌ها](https://github.com/Hosseinronaghi/iranproxy/actions/runs/53141783101) · [بررسی امضا و به‌روزرسانی اندروید](https://github.com/Hosseinronaghi/iranproxy/actions/runs/53143330192)

## اولین اجرا و انتقال از نسخهٔ قبلی

۱. از نسخهٔ قدیمی در صورت امکان پشتیبان رمزگذاری‌شده بگیرید. برنامه را کاملاً ببندید. کوچک کردن پنجره فقط آن را در کنار ساعت نگه می‌دارد.

۲. ZIP را در یک پوشهٔ قابل‌نوشتن روی رایانه یا حافظهٔ همراه استخراج کنید. فایل `iranproxy.exe` را از همان پوشه اجرا کنید.

۳. برای مخزن یک رمز مستقل با حداقل ۱۲ نویسه بسازید و آن را در محل امنی جداگانه نگه دارید. بدون رمز امکان بازیابی مخزن همراه وجود ندارد.

۴. برای کپی اطلاعات نسخه‌های قبلی، بار اول روی رایانه و حساب ویندوز قبلی گزینهٔ «کپی اطلاعات نسخهٔ قبلی از این رایانه» را علامت بزنید. اگر پروفایل قبلی قفل است، تأیید هویت ویندوز لازم است. اطلاعات قبلی حذف یا ویرایش نمی‌شود. در صورت شکست انتقال، پیش از ساخت مخزن خالی، حساب ویندوز و در دسترس بودن داده‌های قبلی را بررسی کنید.

## استفاده روی رایانهٔ دیگر

پس از خروج کامل از برنامه کل پوشه را با `UserData` جابه‌جا کنید. اگر از حافظهٔ همراه استفاده می‌کنید، پیش از جدا کردن آن از گزینهٔ خروج ایمن ویندوز استفاده کنید. در رایانهٔ مقصد همان رمز را وارد کنید. برای تغییر رمز به «تنظیمات ← حریم خصوصی ← تغییر رمز مخزن» بروید. تغییر رمز روی نسخه‌های جداگانهٔ قبلی اثر ندارد. نسخه‌های مختلف یک پوشه با هم همگام نمی‌شوند.

برای ارتقا ZIP جدید را در پوشه‌ای خالی استخراج کنید و در حالت بسته، پوشهٔ `UserData` قبلی را کنار فایل اجرایی آن کپی کنید. قبل از جایگزین کردن هر پوشه از داده‌های آن نسخهٔ پشتیبان بگیرید. پوشهٔ `data` فایل‌های برنامه و شناسهٔ ویرایش را نگه می‌دارد. فقط `UserData` را از نسخهٔ قبلی منتقل کنید. انتقال میان Lite و Full مجاز است. پروفایل‌هایی که به Xray نیاز دارند در Full قابل استفاده‌اند.

## محدودیت‌ها

- برنامهٔ نصب‌شدهٔ ویندوز همچنان از مخزن حساب ویندوز استفاده می‌کند. نسخهٔ همراه هنگام باز کردن مخزن به آن حساب وابسته نیست.
- روی رایانهٔ مقصد باید ویندوز x64 و کتابخانه‌های اجرای Visual C++ موجود باشند. تنظیمات پروکسی سیستم، دسترسی مدیر، نام برنامه‌های مسیریابی و مجوز VPN به رایانهٔ مقصد وابسته‌اند. وضعیت اتصال زنده منتقل نمی‌شود.
- استفاده از OpenVPN در دسکتاپ نیاز به OpenVPN Connect دارد. برای تحویل پروفایل، یک فایل موقت در مسیر موقت سیستم نوشته می‌شود که پس از تحویل برای حذف زمان‌بندی می‌شود. برنامهٔ خارجی می‌تواند کپی خود را نگه دارد. فقط از رایانه‌های مورد اعتماد استفاده کنید.
- رمز مخزن در کنار داده‌ها ذخیره نمی‌شود. برای حفاظت از داده‌ها از Argon2id و AES-256-GCM استفاده می‌شود. در صورت خطای رمز یا خرابی، برنامه نباید مخزن را جایگزین کند.
- اندروید شناسهٔ `org.iranproxy.iranproxy` و گواهی ثابت بیلد ۱۷ را حفظ می‌کند. بیلد ۱۸ کد نسخهٔ ۲۰۱۸ دارد. فقط APK تأییدشدهٔ مرحلهٔ امضای آفلاین را نصب کنید. کلید و رمز امضا خارج از مخزن نگهداری می‌شوند.
- روی شبیه‌ساز اندروید ۱۱، هر دو ویرایش از بیلد ۱۷ به بیلد ۱۸ بدون حذف برنامه ارتقا یافتند. زمان نصب اولیه ثابت ماند و کد نسخه از ۲۰۱۷ به ۲۰۱۸ رسید. نسخه‌های قدیمی‌تر با امضای متفاوت قابلیت ارتقای مستقیم به این بیلد را ندارند.

## بررسی یکپارچگی فایل‌ها

برای مقایسهٔ فایل‌های دانلودشده با خروجی تأییدشده، از [فهرست SHA-256](https://github.com/Hosseinronaghi/iranproxy/releases/download/v1.3.1/SHA256SUMS.txt) استفاده کنید. در PowerShell می‌توانید دستور `Get-FileHash .\IranProxy-1.3.1-18-Windows-x64-Portable-Lite.zip` را اجرا کنید. برای نسخهٔ دیگر نام فایل را جایگزین کنید.

| نام فایل | SHA-256 |
| --- | --- |
| IranProxy-1.3.1-18-Windows-x64-Portable-Lite.zip | `ee11de8da455ed093f3aa287db5b29d151ab0abfb84eb15783ff65a086192194` |
| IranProxy-1.3.1-18-Windows-x64-Portable-Full.zip | `8b790ba4cbaa85466a2c81cc6e058c294e75e3219d9e61d27048d736ca96b783` |
| IranProxy-1.3.1-18-Windows-x64-Setup-Lite.exe | `6af5f96f6197eb5c5f61d1483a0347389e17ec65b2fb151a7dc9e87e4857ac38` |
| IranProxy-1.3.1-18-Windows-x64-Setup-Full.exe | `810e52070f618f5fcd37b45cc043f16605a7d766bf813ac43e8562a5ceb402fd` |
| IranProxy-1.3.1-18-Lite.apk | `a2c6afe31230cbbef7aff956abb54fce3a40c30fb5f14ac429b75b257681f11c` |
| IranProxy-1.3.1-18-Full.apk | `1a5f4d529e2f0c3356a474c686ee9f021fab93ae9a27304e9e3be44342ab1352` |
| IranProxy-1.3.1-18-macOS-arm64-Lite.dmg | `7a2844d5732603c085d2721921f4446861adfe04abe3a3fa7e9e089134b4afc0` |
| IranProxy-1.3.1-18-macOS-arm64-Full.dmg | `ca59dd0fcca91297988a862144324146415419880a8972ab942b89903b5c711e` |
| IranProxy-1.3.1-18-macOS-x86_64-Lite.dmg | `b6db2dbe324809c945117d051e32fac3c59ff37bacf3bcde11926ab7435bbccd` |
| IranProxy-1.3.1-18-macOS-x86_64-Full.dmg | `a2822e84f902e7a53b1d1cc1d2e49015a3bffa62b4f1f42e69a8ed6ab56e83e2` |
