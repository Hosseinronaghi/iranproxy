# Code signing policy

IranProxy · Windows x64 · 2027-01-02

## Current status

The IranProxy executables and installers in [v1.3.3 build 20](https://github.com/Hosseinronaghi/iranproxy/releases/tag/v1.3.3) are unsigned. The project is seeking free signing through SignPath Foundation. Approval and production signing are pending. SHA-256 checksums help compare files but do not authenticate the publisher.

The following credit applies only to future releases explicitly verified as signed under this program.

Free code signing provided by [SignPath.io](https://about.signpath.io), certificate by [SignPath Foundation](https://signpath.org).

## Responsibilities

Author and committer, maintainer, reviewer of external changes and manual signing approver — [@Hosseinronaghi](https://github.com/Hosseinronaghi). One maintainer holds all roles. There is no independent second reviewer. GitHub MFA is enabled as confirmed by the maintainer. MFA on SignPath is required before signing.

External changes require maintainer review, including dependencies, scripts and CI configuration. Before approving each request manually, the maintainer must verify the source revision, build logs, test results, requested files and metadata. The maintainer will investigate reported violations with the Foundation.

## Scope and verification

Only IranProxy outputs from [public GitHub Actions builds](https://github.com/Hosseinronaghi/iranproxy/actions/workflows/check.yml) are eligible. The plan is to sign the project launcher iranproxy.exe before packaging both Lite and Full, then sign each Inno Setup executable. Portable ZIPs carry the signed launcher inside. Each signed file must have product name IranProxy and the same product version for that build. Upstream engines, DLLs and externally supplied binaries are excluded from signing requests. No Android or macOS signature is covered by this policy.

For a release marked signed, extract portable archives first. Check Properties → Digital Signatures on the launcher or installer. In PowerShell, run `Get-AuthenticodeSignature .\iranproxy.exe | Format-List Status,SignerCertificate` with the actual file name. Require Valid and the expected SignPath Foundation signer. Check final file hashes against the corresponding release. If verification fails, stop and [report the file and release](https://github.com/Hosseinronaghi/iranproxy/issues) without private data.

[Privacy policy](https://hosseinronaghi.github.io/iranproxy/en/policies.html#privacy) · [License](https://github.com/Hosseinronaghi/iranproxy/blob/main/LICENSE) · [Foundation rules](https://signpath.org/terms)

## سیاست امضای نرم‌افزار

فایل‌های اجرایی ایران‌پروکسی و نصب‌کننده‌های ویندوز نسخهٔ ۱٫۳٫۳ بیلد ۲۰ امضای رسمی ندارند. استفاده از خدمات بنیاد به پذیرش پروژه و تأیید جداگانهٔ هر درخواست امضا وابسته است. مسئول کد، بازبینی تغییرات و تأیید دستی انتشار، حساب Hosseinronaghi است.

برنامه این است که فایل اجرایی برنامه برای نسخه‌های سبک و کامل پیش از بسته‌بندی و هر دو نصب‌کننده پس از ساخت امضا شوند. در نسخهٔ پرتابل، امضای فایل اجرایی داخل ZIP را پس از استخراج بررسی کنید. فایل‌های اجرایی و کتابخانه‌های دیگر پروژه‌ها با امضای ایران‌پروکسی امضا نمی‌شوند.

در نسخه‌ای که امضاشده اعلام می‌شود، از بخش امضاهای دیجیتال در مشخصات فایل، اعتبار امضا و نام SignPath Foundation را بررسی کنید. در صورت مغایرت، فایل را اجرا نکنید. تطبیق SHA-256 به‌تنهایی هویت ناشر را تأیید نمی‌کند.
