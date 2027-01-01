part of 'main.dart';

class PortableStart extends StatefulWidget {
  final Directory root;
  final bool lite;
  final bool existing;
  const PortableStart(
    this.root, {
    required this.lite,
    required this.existing,
    super.key,
  });
  @override
  State<PortableStart> createState() => _PortableStartState();
}

class _PortableStartState extends State<PortableStart> {
  bool fa = true;
  PortableVault? opened;
  J? data;
  Future<void> start(String password, bool copy) async {
    J? initial;
    if (copy && !widget.existing) {
      initial = await readInstalledState(
        authorize: () => LocalAuthentication().authenticate(
          localizedReason: fa
              ? 'کپی اطلاعات ویندوز به ایران‌پروکسی همراه'
              : 'Copy Windows settings into IranProxy Portable',
          persistAcrossBackgrounding: true,
        ),
      );
    }
    final v = widget.existing
        ? await PortableVault.unlock(widget.root, password)
        : await PortableVault.create(
            widget.root,
            password,
            initial: initial ?? (Vault.defaults()..['lang'] = fa ? 'fa' : 'en'),
          );
    try {
      final state = await v.load();
      if (!mounted) {
        v.db.dispose();
        return;
      }
      setState(() {
        opened = v;
        data = state;
      });
    } catch (_) {
      v.db.dispose();
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (opened != null) return App(opened!, data!, lite: widget.lite);
    return MaterialApp(
      title: 'IranProxy Portable',
      debugShowCheckedModeBanner: false,
      locale: Locale(fa ? 'fa' : 'en'),
      supportedLocales: const [Locale('fa'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: iranTheme(Brightness.light, desktop: true),
      darkTheme: iranTheme(Brightness.dark, desktop: true),
      home: Scaffold(
        body: PortableForm(
          fa: fa,
          lite: widget.lite,
          creating: !widget.existing,
          onLanguage: () => setState(() => fa = !fa),
          onSubmit: start,
        ),
      ),
    );
  }
}

class PortableForm extends StatefulWidget {
  final bool fa, lite, creating;
  final VoidCallback? onLanguage;
  final Future<void> Function(String, bool) onSubmit;
  const PortableForm({
    required this.fa,
    required this.lite,
    required this.creating,
    required this.onSubmit,
    this.onLanguage,
    super.key,
  });
  @override
  State<PortableForm> createState() => _PortableFormState();
}

class _PortableFormState extends State<PortableForm> {
  final password = TextEditingController(), repeat = TextEditingController();
  bool busy = false, copy = false, show = false;
  String? error;
  String t(String f, String e) => widget.fa ? f : e;
  @override
  void dispose() {
    password.dispose();
    repeat.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (busy) return;
    final value = password.text;
    if (value.trim().runes.length < 12) {
      setState(
        () => error = t(
          'رمز باید حداقل ۱۲ نویسه باشد.',
          'Use at least 12 characters.',
        ),
      );
      return;
    }
    if (widget.creating && value != repeat.text) {
      setState(
        () => error = t('دو رمز یکسان نیستند.', 'Passwords do not match.'),
      );
      return;
    }
    setState(() {
      busy = true;
      error = null;
      show = false;
    });
    try {
      await widget.onSubmit(value, copy);
    } catch (e) {
      if (!mounted) return;
      error = switch (e) {
        PortableFailure.invalid => t(
          'رمز درست نیست یا فایل اطلاعات آسیب دیده است.',
          'Wrong password or damaged data file.',
        ),
        PortableFailure.missing => t(
          'اطلاعات قبلی پیدا نشد. برای شروع تازه، گزینهٔ کپی را بردارید.',
          'No previous data found. Uncheck Copy to start fresh.',
        ),
        PortableFailure.legacy => t(
          'خواندن اطلاعات قبلی ممکن نشد. از همان حساب ویندوز قبلی استفاده کنید.',
          'Cannot read the previous profile. Use the original Windows account.',
        ),
        PortableFailure.locked => t(
          'برای کپی اطلاعات قبلی، تأیید هویت ویندوز لازم است.',
          'Windows authentication is required to copy the locked profile.',
        ),
        PortableFailure.exists => t(
          'پوشه از قبل اطلاعات دارد. برنامه را ببندید و دوباره باز کنید.',
          'A profile already exists. Close and reopen IranProxy.',
        ),
        _ => t(
          'پوشهٔ UserData قابل دسترسی نیست. فضای خالی، مجوز نوشتن و باز نبودن برنامه در جای دیگر را بررسی کنید.',
          'Cannot access UserData. Check free space, write permission and other running copies.',
        ),
      };
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.surfaceContainerLow,
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 454),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.asset(
                            'assets/dove.png',
                            width: 44,
                            height: 44,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'IranProxy',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                'Portable  ·  ${widget.lite ? 'Lite' : 'Full'}',
                                textDirection: TextDirection.ltr,
                                style: TextStyle(color: colors.primary),
                              ),
                            ],
                          ),
                        ),
                        if (widget.onLanguage != null)
                          TextButton(
                            onPressed: busy
                                ? null
                                : () {
                                    setState(() => error = null);
                                    widget.onLanguage!();
                                  },
                            child: Text(t('English', 'فارسی')),
                          ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Text(
                      widget.creating
                          ? t('ساخت مخزن همراه', 'Create portable storage')
                          : t('باز کردن مخزن همراه', 'Unlock portable storage'),
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      widget.creating
                          ? t(
                              'تنظیمات، سرورها و اشتراک‌ها در UserData کنار برنامه ذخیره می‌شوند. رمزی با حداقل ۱۲ نویسه بسازید. رمز فراموش‌شده قابل بازیابی نیست.',
                              'Settings, servers and feeds travel in UserData next to the app. Choose at least 12 characters. A lost password cannot be recovered.',
                            )
                          : t(
                              'رمز همین پوشه را وارد کنید.',
                              'Enter the password for this folder.',
                            ),
                      style: TextStyle(
                        color: colors.onSurfaceVariant,
                        height: 1.55,
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      key: const ValueKey('portable-password'),
                      controller: password,
                      autofocus: true,
                      obscureText: !show,
                      autocorrect: false,
                      enableSuggestions: false,
                      enabled: !busy,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: t('رمز مخزن', 'Storage password'),
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: show
                              ? t('پنهان کردن', 'Hide')
                              : t('نمایش رمز', 'Show password'),
                          onPressed: busy
                              ? null
                              : () => setState(() => show = !show),
                          icon: Icon(
                            show
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                        ),
                      ),
                      textInputAction: widget.creating
                          ? TextInputAction.next
                          : TextInputAction.done,
                      onSubmitted: widget.creating ? null : (_) => submit(),
                    ),
                    if (widget.creating) ...[
                      const SizedBox(height: 12),
                      TextField(
                        key: const ValueKey('portable-repeat'),
                        controller: repeat,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        enabled: !busy,
                        textDirection: TextDirection.ltr,
                        decoration: InputDecoration(
                          labelText: t('تکرار رمز', 'Repeat password'),
                          prefixIcon: const Icon(Icons.lock_outline),
                        ),
                        onSubmitted: (_) => submit(),
                      ),
                      const SizedBox(height: 6),
                      CheckboxListTile(
                        key: const ValueKey('portable-copy'),
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: copy,
                        onChanged: busy
                            ? null
                            : (v) => setState(() => copy = v == true),
                        title: Text(
                          t(
                            'کپی اطلاعات نسخهٔ قبلی از این رایانه',
                            'Copy previous data from this PC',
                          ),
                        ),
                        subtitle: Text(
                          t(
                            'نسخهٔ اصلی بدون تغییر باقی می‌ماند.',
                            'The original profile remains unchanged.',
                          ),
                        ),
                      ),
                    ],
                    if (error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(
                          error!,
                          style: TextStyle(color: colors.error),
                        ),
                      ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      key: const ValueKey('portable-open'),
                      onPressed: busy ? null : submit,
                      icon: busy
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              widget.creating
                                  ? Icons.create_new_folder_outlined
                                  : Icons.lock_open,
                            ),
                      label: Text(
                        widget.creating
                            ? t('ساخت و ادامه', 'Create and continue')
                            : t('باز کردن', 'Unlock'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

extension PortablePreferences on _AppState {
  Future<void> changePortablePassword(PortableVault vault) async {
    final old = await prompt(
      t('رمز فعلی مخزن', 'Current storage password'),
      secret: true,
    );
    if (old == null) return;
    final next = await prompt(
      t('رمز جدید، حداقل ۱۲ نویسه', 'New password, at least 12 characters'),
      secret: true,
    );
    if (next == null) return;
    if (next.trim().runes.length < 12) {
      notice(t('رمز کوتاه است', 'Password too short'));
      return;
    }
    final repeat = await prompt(
      t('تکرار رمز جدید', 'Repeat new password'),
      secret: true,
    );
    if (repeat == null) return;
    if (next != repeat) {
      notice(t('دو رمز یکسان نیستند', 'Passwords do not match'));
      return;
    }
    await vault.changePassword(old, next);
    notice(
      t('رمز مخزن این پوشه تغییر کرد.', 'Password changed for this folder.'),
    );
  }
}
