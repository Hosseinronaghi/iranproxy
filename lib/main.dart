import 'monitor.dart';
import 'route_check.dart';
import 'smart.dart';
import 'session.dart';
import 'sn.dart';
import 'ssh.dart';
import 'dashboard.dart';
import 'style.dart';
import 'ovpn.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter/foundation.dart'
    show LicenseRegistry, LicenseEntryWithLineBreaks;
import 'dart:async';
import 'dart:isolate';
import 'transfer.dart';
import 'dart:convert';
import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'dart:ui' show AppExitResponse;
import 'package:file_selector/file_selector.dart';
import 'package:image/image.dart' as img;
import 'package:zxing2/qrcode.dart' as zx;
import 'package:qr_flutter/qr_flutter.dart';
import 'vault.dart';
import 'add.dart';
import 'usage.dart';
import 'profiles.dart';
import 'engine.dart';

part 'bypass.dart';
part 'desktop.dart';
part 'smart_page.dart';

part 'portable_ui.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    for (final dep in [
      'Vazirmatn',
      'Xray',
      'hev-socks5-tunnel',
      'hev-dependencies',
      'sing-box',
      'GPL-3',
    ]) {
      yield LicenseEntryWithLineBreaks([
        dep,
      ], await rootBundle.loadString('notices/$dep.txt'));
    }
  });
  try {
    final desktop = Platform.isWindows || Platform.isMacOS;
    final root = File(Platform.resolvedExecutable).parent;
    final edition = Platform.isWindows ? await WindowsEdition.read(root) : null;
    final lite =
        const bool.fromEnvironment('IRAN_LITE') ||
        (desktop && !await File(Engine.binary('xray')).exists()) ||
        edition?.lite == true;
    if (edition?.portable == true) {
      await cleanImports(folder: portableHandoff());
      final exists = await PortableVault.exists(root);
      runApp(PortableStart(root, lite: lite, existing: exists));
      return;
    }
    final vault = await Vault.open();
    if (desktop) await cleanImports();
    runApp(App(vault, await vault.load(), lite: lite));
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: Center(child: Text('Storage locked / مخزن قفل است')),
        ),
      ),
    );
  }
}

class App extends StatefulWidget {
  final Vault vault;
  final J state;
  final bool lite;
  final TargetPlatform? platform;
  const App(
    this.vault,
    this.state, {
    this.lite = false,
    this.platform,
    super.key,
  });
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  final nav = GlobalKey<NavigatorState>();
  final notices = GlobalKey<ScaffoldMessengerState>();
  final engine = Engine();
  final session = Session();
  String currentNetwork = 'other';
  (String, int)? dnsResult;
  bool diagnosing = false;
  void diagnosisBusy(bool value) {
    if (mounted) setState(() => diagnosing = value);
  }

  List<String> diagnostic = [];
  SmartMonitor? monitor;
  int? checkedLatency;
  DateTime? checkedAt;
  bool checkingPath = false;

  Future<void> checkPath() async {
    final port = engine.localPort;
    if (checkingPath || port == null || !online || engine.blocked) return;
    final epoch = session.generation;
    final password = engine.localPassword;
    setState(() => checkingPath = true);
    try {
      final delays = await Future.wait(
        checkUrls.map((url) async {
          try {
            return await verifyProxy204(port, password, Uri.parse(url).host);
          } catch (_) {
            return -1;
          }
        }),
      );
      if (!mounted || !session.current(epoch) || !online || engine.blocked)
        return;
      final best = delays.where((v) => v > 0).toList()..sort();
      checkedLatency = best.firstOrNull;
      checkedAt = DateTime.now();
      if (best.isEmpty) {
        notice(
          t(
            'هر دو آزمون ناموفق بود. سرور، رمز، کلید میزبان و DNS را بررسی کنید. تونل قطع نشد.',
            'Both checks failed. Check the server, credentials, host key and DNS. The tunnel remains active.',
          ),
        );
      }
    } finally {
      if (mounted && session.generation == epoch)
        setState(() => checkingPath = false);
    }
  }

  String? get smartName =>
      online && monitor != null ? monitor!.rows[monitor!.index]['name'] : null;
  J? runningPlan;
  bool get classic => android && classicAndroid(s);
  J get plan => online && runningPlan != null
      ? runningPlan!
      : classic
      ? androidPlan(s)
      : s;
  J? get activeRow =>
      list.where((p) => p['id'] == plan['selected']).firstOrNull;
  bool stopping = false;
  DateTime? stoppedAt;
  final usage = Usage();
  final issues = <String>[];
  PortableVault? get portable =>
      widget.vault is PortableVault ? widget.vault as PortableVault : null;
  bool locked = false, checking = false;
  Future<bool> identify() async {
    if (checking) return false;
    checking = true;
    try {
      final storage = portable;
      if (storage != null) {
        final pass = await prompt(
          t('رمز مخزن همراه', 'Portable password'),
          secret: true,
        );
        if (pass == null) return false;
        final correct = await storage.matches(pass);
        if (!correct) notice(t('رمز درست نیست', 'Incorrect password'));
        return correct;
      }
      return await LocalAuthentication().authenticate(
        localizedReason: t('باز کردن ایران‌پروکسی', 'Unlock IranProxy'),
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      notice(t('تأیید هویت انجام نشد', 'Authentication unavailable'));
      return false;
    } finally {
      checking = false;
    }
  }

  void guard() {
    if (mounted && s['lock'] == true && !checking && !locked)
      setState(() => locked = true);
  }

  J get s => widget.state;
  bool get android => widget.platform == null
      ? Platform.isAndroid
      : widget.platform == TargetPlatform.android;
  bool get windows => widget.platform == null
      ? Platform.isWindows
      : widget.platform == TargetPlatform.windows;
  void go(int v) {
    if (!busy && !locked) setState(() => page = v);
  }

  List get list => s['profiles'];
  J? get selected => list.where((p) => p['id'] == s['selected']).firstOrNull;
  bool get fa => s['lang'] == 'fa';
  bool get online => engine.active != null;
  String t(String f, String e) => fa ? f : e;
  String number(Object value) => fa
      ? '$value'.replaceAllMapped(
          RegExp('[0-9]'),
          (m) => '۰۱۲۳۴۵۶۷۸۹'[int.parse(m[0]!)],
        )
      : '$value';
  String bytes(int n) => number(
    n < 1024
        ? '$n B'
        : n < 1048576
        ? '${(n / 1024).toStringAsFixed(1)} KB'
        : n < 1073741824
        ? '${(n / 1048576).toStringAsFixed(2)} MB'
        : '${(n / 1073741824).toStringAsFixed(2)} GB',
  );
  int page = 0, up = 0, down = 0, rate = 0, ticks = 0;
  String query = '';
  final searchNode = FocusNode();
  void openSearch() {
    if (locked || busy) return;
    go(1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && page == 1 && !locked) searchNode.requestFocus();
    });
  }

  bool busy = false, stars = false, polling = false;
  late final Timer timer;
  late final AppLifecycleListener listener;
  BuildContext get ui => nav.currentState!.overlay!.context;
  @override
  void initState() {
    super.initState();
    if (widget.lite) s['xray'] = false;
    locked = portable == null && s['lock'] == true;
    listener = AppLifecycleListener(
      onPause: guard,
      onHide: guard,
      onExitRequested: () async {
        try {
          session.stop();
          await engine.stop();
          await widget.vault.save(s);
          portable?.db.dispose();
          return AppExitResponse.exit;
        } catch (_) {
          if (portable != null)
            notice(
              t(
                'ذخیره انجام نشد. دسترسی به پوشهٔ UserData را بررسی کنید.',
                'Save failed. Check access to UserData.',
              ),
            );
          return AppExitResponse.cancel;
        }
      },
    );
    timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
  }

  @override
  void dispose() {
    engine.closeBridges();
    engine.ovpn.dispose();
    searchNode.dispose();
    timer.cancel();
    listener.dispose();
    super.dispose();
  }

  void notice(String m) => notices.currentState
    ?..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(m)));
  Future<void> act(FutureOr<void> Function() f) async {
    if (busy || !mounted) return;
    setState(() => busy = true);
    final before = jsonEncode(s);
    try {
      await f();
      if (jsonEncode(s) != before) await widget.vault.save(s);
    } catch (e) {
      final label = switch (e) {
        PortableFailure.invalid => t(
          'رمز درست نیست یا مخزن آسیب دیده است.',
          'Incorrect password or damaged storage.',
        ),
        PortableFailure.storage => t(
          'ذخیره انجام نشد. پوشهٔ UserData و فضای خالی را بررسی کنید.',
          'Cannot save. Check UserData and free space.',
        ),
        StateError(message: 'Direct conflict') => t(
          'برای محافظت، مسیریابی را روی همهٔ برنامه‌ها بگذارید و تمام قواعد مستقیم را خاموش کنید.',
          'Select All apps and disable all direct routes to enable the guard.',
        ),
        StateError(message: 'External VPN') => t(
          'محافظ این برنامه OpenVPN را پوشش نمی‌دهد. اتصال متوقف شد.',
          'The guard does not cover OpenVPN. Connection cancelled.',
        ),
        StateError(message: 'Unmapped network') => t(
          'ابتدا تنظیمات ${networkName(currentNetwork)} را در پروفایل شبکه ذخیره کنید.',
          'Save a profile for ${networkName(currentNetwork)} in Settings first.',
        ),
        StateError(message: 'Missing server') => t(
          'سرور ذخیره‌شده حذف شده است. پروفایل شبکه را دوباره ذخیره کنید.',
          'Saved server missing. Save your network profile again.',
        ),
        StateError(message: 'Requires full') => t(
          'این پروفایل شبکه به Xray در نسخهٔ کامل نیاز دارد.',
          'This network profile requires Xray in Full.',
        ),
        StateError(message: 'DNS unavailable') => t(
          'هیچ پاسخ معتبری از دو سرویس DNS امن دریافت نشد.',
          'Neither secure DNS provider returned a valid response.',
        ),
        StateError(message: 'Core unavailable') => t(
          'هسته به‌موقع آماده نشد. تنظیمات سرور و پورت‌ها را بررسی کنید.',
          'Core failed to start. Check the server and local ports.',
        ),
        FormatException() => t(
          'فرمت یا تنظیمات ناسازگار',
          'Invalid profile or settings',
        ),
        PlatformException(code: 'system_proxy') => t(
          'تنظیم پروکسی ویندوز انجام نشد. تنظیمات شبکه را بررسی کنید.',
          'Windows could not update the system proxy. Check network settings.',
        ),
        StateError(message: 'Proxy loop') => t(
          'این نشانی به پورت داخلی ایران‌پروکسی برمی‌گردد.',
          'This would connect back to an IranProxy port.',
        ),
        StateError(message: 'Port in use') => t(
          'پورت محلی ۲۰۸۰ یا ۲۰۹۱ در حال استفاده است.',
          'Local port 2080 or 2091 is already in use.',
        ),
        PlatformException() => t(
          'خطا در سرویس سیستم',
          'Platform service failed',
        ),
        ProcessException() => t(
          'هسته یا برنامهٔ مورد نیاز در دسترس نیست',
          'Required application is unavailable',
        ),
        SocketException() => t(
          'سرویس شبکه در دسترس نیست',
          'Network service unavailable',
        ),
        TimeoutException() => t('زمان انتظار به پایان رسید', 'Timed out'),
        _ => t('عملیات ناموفق', 'Action failed'),
      };
      issues.insert(
        0,
        '${DateTime.now().toLocal().toString().substring(11, 19)} · $label',
      );
      if (issues.length > 20) issues.removeLast();
      s
        ..clear()
        ..addAll(jsonDecode(before));
      notice(label);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> tick() async {
    if (busy || polling || !mounted) return;
    ticks++;
    if (!locked && ticks % 60 == 1 && s['auto'] == true) {
      final due = nextFeed(s['feeds'], DateTime.now().millisecondsSinceEpoch);
      if (due != null && !online) {
        await act(() async {
          await scheduled(s, due);
        });
        return;
      }
    }
    if (session.stopped) return;
    if (!online && !Platform.isAndroid) {
      if (engine.since != null) {
        engine.since = null;
        up = down = rate = 0;
        usage.reset();
        notice(
          engine.guardLost
              ? t(
                  'محافظ متوقف شده است. وضعیت شبکه را بررسی کنید.',
                  'Guard stopped. Check your network.',
                )
              : engine.restoreFailed
              ? t(
                  'پروکسی ویندوز را در تنظیمات شبکه بررسی کنید.',
                  'Check your Windows proxy settings.',
                )
              : t('ارتباط با هسته قطع شد.', 'Connection core stopped.'),
        );
        setState(() {});
      }
      return;
    }
    final epoch = session.generation;
    if (online && monitor != null) unawaited(monitor!.run(DateTime.now()));
    polling = true;
    try {
      final data = await engine.traffic().timeout(const Duration(seconds: 3));
      if (!mounted ||
          busy ||
          !session.accept(epoch, android: Platform.isAndroid, active: online))
        return;
      if (data == null && Platform.isAndroid) {
        session.stop();
        up = down = rate = 0;
        usage.reset();
        engine.closeBridges();
        engine.active = null;
        engine.since = null;
      }
      if (engine.blocked && online) {
        rate = 0;
        if (mounted) setState(() {});
        return;
      }
      if (data != null) {
        engine.active ??= s['selected'] ?? 'vpn';
        engine.since ??= DateTime.now();
        up = data.$1;
        down = data.$2;
        rate = usage.track(
          s,
          plan['pool'] == true ? 'pool' : engine.active!,
          DateTime.now(),
          up + down,
        );
        if (ticks % 15 == 0) {
          try {
            await widget.vault.save(s);
          } on PortableFailure {
            notice(
              t(
                'ثبت مصرف ممکن نشد. دسترسی به UserData را بررسی کنید.',
                'Could not save usage. Check UserData.',
              ),
            );
          }
        }
      }
      if (mounted) setState(() {});
    } catch (_) {
      if (session.current(epoch)) rate = 0;
    } finally {
      polling = false;
    }
  }

  Future<String?> prompt(
    String title, {
    String initial = '',
    int lines = 1,
    bool secret = false,
  }) async {
    var value = initial;
    return showDialog<String>(
      context: ui,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 420,
          child: TextFormField(
            initialValue: value,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            obscureText: secret,
            maxLines: lines,
            textDirection: TextDirection.ltr,
            onChanged: (v) => value = v,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(t('لغو', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, secret ? value : value.trim()),
            child: Text(t('تأیید', 'OK')),
          ),
        ],
      ),
    );
  }

  Future<bool> confirm(String message) async =>
      await showDialog<bool>(
        context: ui,
        builder: (c) => AlertDialog(
          content: SingleChildScrollView(child: SelectableText(message)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(t('لغو', 'Cancel')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(t('ادامه', 'Continue')),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> import(String kind) async {
    String? value;
    if (kind == 'scan') {
      value = await scan(nav.currentState!.overlay!.context);
    } else if (kind == 'form') {
      value = await newProfile(ui, fa);
    } else if (kind == 'paste') {
      value = (await Clipboard.getData('text/plain'))?.text;
    } else if (kind == 'file' || kind == 'qr') {
      final f = await openFile();
      if (f == null) return;
      if (await f.length() > 4194304) bad();
      final data = await f.readAsBytes();
      if (kind == 'qr') {
        final pic = img.decodeImage(data)!;
        final source = zx.RGBLuminanceSource(
          pic.width,
          pic.height,
          pic
              .convert(numChannels: 4)
              .getBytes(order: img.ChannelOrder.rgba)
              .buffer
              .asInt32List(),
        );
        value = zx.QRCodeReader()
            .decode(zx.BinaryBitmap(zx.HybridBinarizer(source)))
            .text;
      } else {
        value = utf8.decode(data);
      }
    } else if (kind == 'feed') {
      await editFeed();
      return;
    } else {
      value = await prompt(
        t('لینک یا پیکربندی JSON', 'Links or JSON'),
        lines: 5,
      );
    }
    if (value == null) return;
    final raw = value.trim();
    final candidate = Uri.tryParse(raw);
    if (candidate != null &&
        !raw.contains(RegExp(r'\s')) &&
        (['v2box', 'v2rayng', 'v2rayn'].contains(candidate.scheme) ||
            candidate.scheme == 'https' &&
                candidate.userInfo.isEmpty &&
                (!candidate.hasPort ||
                    candidate.path.length > 1 ||
                    candidate.hasQuery))) {
      await editFeed(initial: raw);
      return;
    }
    final (items, skipped) = await parseIsolated(raw);
    final count = list.length;
    merge(s, items);
    feedGroup = null;
    query = '';
    stars = false;
    page = 1;
    notice(
      t(
        '${number(list.length - count)} سرور جدید، ${number(skipped)} ورودی رد شد',
        '${list.length - count} added · $skipped rejected',
      ),
    );
  }

  Future<void> action(J p, String key) async {
    switch (key) {
      case 'rename':
        final v = await prompt(
          t('نام سرور', 'Server name'),
          initial: p['name'],
        );
        if (v != null && v.isNotEmpty) p['name'] = v;
      case 'group':
        p['group'] =
            await prompt(t('نام پوشه', 'Folder'), initial: p['group'] ?? '') ??
            p['group'];
      case 'edit':
        final v = await prompt(
          t('ویرایش کانفیگ محلی', 'Edit local profile'),
          initial: p['source'],
          lines: 6,
        );
        if (v == null) return;
        final np = parse(v).$1.single;
        if (list.any((x) => x != p && x['id'] == np['id'])) bad();
        if (s['selected'] == p['id']) s['selected'] = np['id'];
        if (s['via'] == p['id']) s['via'] = np['id'];
        p.addAll({'out': np['out'], 'id': np['id'], 'source': np['source']});
      case 'delete':
        if (await confirm(t('این سرور حذف شود؟', 'Remove this profile?'))) {
          list.remove(p);
          merge(s, []);
        }
      case 'host':
        await trust(p['out'], manage: true);
      case 'share':
        final o = p['out'] as J;
        final share =
            o['type'] == 'ssh' &&
                (o['ip_transport'] ?? 'direct') == 'direct' &&
                !o.containsKey('client_version') &&
                !o.containsKey('cipher') &&
                !o.containsKey('mac') &&
                !o.containsKey('kex_algorithm') &&
                !(o.containsKey('password') && o.containsKey('private_key'))
            ? writeSn({
                ...o,
                if (s['sshPins']?[sshId(o)] != null)
                  'host_key': s['sshPins'][sshId(o)],
              }, p['name'])
            : p['source'] as String;
        if (!await confirm(
          t(
            'کد شامل اطلاعات محرمانهٔ اتصال است. نمایش داده شود؟',
            'The QR contains connection credentials. Show it?',
          ),
        ))
          return;
        if (!mounted) return;
        await showDialog<void>(
          context: ui,
          builder: (c) => AlertDialog(
            title: Text(p['name']),
            content: utf8.encode(share).length > 2000
                ? Text(
                    t(
                      'برای QR بزرگ است. فقط کپی کنید.',
                      'Too large for QR. Copy instead.',
                    ),
                  )
                : QrImageView(
                    data: share,
                    size: 240,
                    backgroundColor: Colors.white,
                  ),
            actions: [
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: share));
                  Navigator.pop(c);
                },
                child: Text(t('کپی لینک', 'Copy profile')),
              ),
            ],
          ),
        );
    }
  }

  Future<void> transfer(bool restore, {bool withFeeds = false}) async {
    final input = restore
        ? (await Clipboard.getData('text/plain'))?.text?.trim()
        : null;
    if (restore && input == null) bad();
    final password = await prompt(
      t('رمز پشتیبان، حداقل ۱۲ نویسه', 'Backup password, 12+ characters'),
      secret: true,
    );
    if (password == null) return;
    if (password.length < 12) bad();
    if (restore) {
      final restored = await Isolate.run(() => readBackup(input!, password));
      restored.apply(s);
      notice(
        restored.feeds.isEmpty
            ? t('سرورها ادغام شدند', 'Profiles merged')
            : t(
                'پشتیبان ادغام شد. به‌روزرسانی خودکار اشتراک‌های جدید خاموش است.',
                'Backup merged. New subscriptions have automatic refresh disabled.',
              ),
      );
    } else {
      final confirmation = await prompt(
        t('تکرار رمز', 'Repeat password'),
        secret: true,
      );
      if (confirmation != password) bad();
      final records = list;
      final feeds = withFeeds ? s['feeds'] as List : const [];
      final data = await Isolate.run(
        () => exportProfiles(records, password, feeds: feeds),
      );
      await Clipboard.setData(ClipboardData(text: data));
      notice(
        t(
          'نسخهٔ رمزگذاری‌شده کپی شد. آن را در فایل ذخیره کنید.',
          'Encrypted backup copied. Save it to a file.',
        ),
      );
    }
  }

  Future<bool> trust(J out, {bool manage = false, J? via}) async {
    final id = sshId(out);
    final approved = s.putIfAbsent('sshPins', () => <String, dynamic>{}) as Map;
    final saved = hostKeys(approved[id]);
    var proposed = hostKeys(out['host_key']);
    if (!manage && saved.isNotEmpty) {
      if (proposed.isEmpty ||
          (proposed.length == saved.length && proposed.every(saved.contains)))
        return true;
      notice(
        t(
          'کلید سرور تغییر کرده است. کلید میزبان را بازبینی کنید.',
          'Server key changed. Review the host key.',
        ),
      );
      return false;
    }
    if (!manage && proposed.isEmpty) {
      try {
        proposed = [await engine.discoverSsh(out, via: via, pins: approved)];
      } catch (_) {
        if (!mounted || locked) return false;
        notice(
          via == null
              ? t(
                  'دریافت کلید SSH ممکن نشد. آدرس، پورت و نوع اتصال را بررسی کنید.',
                  'Could not retrieve the SSH host key. Check address, port and transport.',
                )
              : t(
                  'دریافت کلید SSH از طریق واسط ممکن نشد. واسط و مقصد را بررسی کنید.',
                  'Could not retrieve the SSH key via the first hop. Check both servers.',
                ),
        );
        return false;
      }
      if (!mounted || locked) return false;
    }
    if (manage) {
      final value = await prompt(
        t(
          'کلید عمومی میزبان از منبع معتبر (OpenSSH)',
          'Trusted host public key (OpenSSH)',
        ),
        initial: (proposed.isEmpty ? saved : proposed).join('\n'),
        lines: 4,
      );
      if (value == null) return false;
      proposed = hostKeys(value);
      if (proposed.isEmpty) bad();
    }
    final summary = proposed.map(fingerprint).join('\n');
    if (!await confirm(
      '$id\n\n$summary\n\n' +
          t(
            'اثر انگشت را با مدیر سرور تطبیق دهید. به این سرور اعتماد دارید؟',
            'Check the fingerprint with your provider. Trust this server and save?',
          ),
    ))
      return false;
    approved[id] = proposed;
    return true;
  }

  Future<void> connect() async {
    diagnostic = [];
    checkedLatency = null;
    checkedAt = null;
    checkingPath = false;
    if (online) {
      session.stop();
      setState(() => stopping = true);
      try {
        await engine.stop();
        up = down = rate = 0;
        usage.reset();
        stoppedAt = DateTime.now();
      } catch (_) {
        if (online) session.connected();
        if (engine.restoreFailed) {
          notice(
            t(
              'اتصال قطع شد. پروکسی ویندوز را در تنظیمات شبکه بررسی کنید.',
              'Disconnected. Check your Windows proxy settings.',
            ),
          );
          return;
        }
        notice(
          t(
            'توقف تأیید نشد. وضعیت VPN را در سیستم بررسی کنید.',
            'Stop not confirmed. Check your system VPN.',
          ),
        );
      } finally {
        if (mounted) setState(() => stopping = false);
      }
      return;
    }
    if (stoppedAt != null &&
        DateTime.now().difference(stoppedAt!) <
            const Duration(milliseconds: 500))
      return;
    if (selected == null) {
      page = 1;
      return;
    }
    up = down = rate = 0;
    usage.reset();
    monitor = null;
    final cfg = await connectionPlan();
    final target = list.firstWhere((p) => p['id'] == cfg['selected']) as J;
    final ov = target['out']['type'] == 'openvpn';
    if (cfg['smart'] == true) {
      final stars = list.where((p) => p['star'] == true);
      if (ov ||
          stars.length < 2 ||
          stars.length > 20 ||
          stars.any(
            (p) => ['wireguard', 'openvpn'].contains(p['out']['type']),
          )) {
        notice(
          t(
            'برای اتصال هوشمند، ۲ تا ۲۰ سرور سازگار را ستاره‌دار کنید و پروفایل OpenVPN را از انتخاب خارج کنید. WireGuard و OpenVPN در این گروه پشتیبانی نمی‌شوند.',
            'Star 2–20 compatible servers and select a non-OpenVPN profile. WireGuard and OpenVPN cannot join a smart group.',
          ),
        );
        return;
      }
    }
    if (!ov &&
        cfg['via'] != null &&
        (!list.any((v) => v['id'] == cfg['via']) ||
            cfg['via'] == cfg['selected'])) {
      notice(
        t(
          'سرور واسط حذف شده یا با مقصد یکسان است. آن را از تنظیمات تغییر دهید.',
          'Your first hop is missing or matches the destination. Update it in Settings.',
        ),
      );
      return;
    }
    final apps = AppRoutes.fromState(cfg, android: android, windows: windows);
    verifyGuard(cfg, apps, ov: ov);
    if (apps.enabled && android) {
      try {
        if (await Engine.channel.invokeMethod<bool>('checkApps', {
              'packages': apps.names,
            }) !=
            true)
          bad();
      } catch (_) {
        page = 3;
        notice(
          t(
            'یکی از برنامه‌ها حذف یا غیرفعال شده یا در دسترس نیست. فهرست را بررسی کنید.',
            'A selected app is missing, disabled or unavailable. Check your app list.',
          ),
        );
        return;
      }
    }
    if (!android &&
        apps.enabled &&
        !ov &&
        cfg['xray'] == true &&
        target['out']['type'] != 'ssh') {
      notice(
        t(
          'قانون برنامه‌ها به sing-box نیاز دارد. Xray را خاموش کنید.',
          'Per-app rules need sing-box. Turn off Xray.',
        ),
      );
      return;
    }
    if (windows && !ov && (cfg['mode'] == 'system' || cfg['mode'] == 'tun')) {
      final system = cfg['mode'] == 'system';
      final warning = system
          ? t(
              'پروکسی ویندوز تغییر می‌کند و برنامه‌های سازگار از این مسیر استفاده خواهند کرد. پس از قطع، تنظیمات پروکسی را بررسی کنید. ادامه می‌دهید؟',
              'Change the Windows proxy for apps that use system settings? Check your proxy settings after disconnecting.',
            )
          : t(
              'حالت TUN با دسترسی مدیر می‌تواند مسیر شبکه و DNS برنامه‌های دیگر را تغییر دهد. ادامه می‌دهید؟',
              'TUN needs administrator access and can change network routes and DNS for other apps. Continue?',
            );
      if (!await confirm(warning)) return;
    }
    if (ov && (hasDirectRules(cfg) || !android && apps.enabled)) {
      if (!await confirm(
        android
            ? t(
                'OpenVPN فقط فهرست برنامه‌ها را اعمال می‌کند. بدون قواعد مقصد ادامه می‌دهید؟',
                'Apply the app list without destination rules in OpenVPN?',
              )
            : t(
                'OpenVPN Connect از قواعد مسیریابی ایران‌پروکسی استفاده نمی‌کند. ادامه می‌دهید؟',
                'Continue without IranProxy routing rules in OpenVPN Connect?',
              ),
      ))
        return;
    }
    if (ov) {
      final content = target['source'] as String;
      if (!Platform.isAndroid) {
        if (await confirm(
          t(
            'پروفایل شامل کلیدهای اتصال به OpenVPN Connect تحویل داده شود؟ اتصال در آن برنامه کنترل می‌شود.',
            'Import this profile and its keys into OpenVPN Connect? That app controls this connection.',
          ),
        )) {
          await desktopImport(
            content,
            folder: portable != null ? portableHandoff() : null,
          );
          notice(
            t(
              'اتصال را در OpenVPN Connect تأیید کنید',
              'Confirm in OpenVPN Connect',
            ),
          );
        }
        return;
      }
      String? user, pass, key;
      if (target['out']['auth']) {
        user = await prompt(t('نام کاربری', 'Username'));
        if (user == null) return;
        pass = await prompt(t('رمز عبور', 'Password'), secret: true);
        if (pass == null) return;
      }
      if (content.contains('ENCRYPTED')) {
        key = await prompt(t('رمز کلید', 'Key password'), secret: true);
        if (key == null) return;
      }
      await engine.ovpn.connect(target, apps.names, apps.only, user, pass, key);
      engine.localPort = null;
      engine.active = target['id'];
      engine.since = DateTime.now();
    } else {
      final via = cfg['via'] == null
          ? null
          : list.firstWhere((v) => v['id'] == cfg['via'])['out'] as J;
      if (via != null && cfg['pool'] == true) bad();
      // Verify the first hop before using it, regardless of profile order.
      if (via?['type'] == 'ssh' && !await trust(via!)) return;
      final targets = cfg['pool'] == true
          ? list.where((p) => p['star'] == true)
          : [target];
      for (final row in targets) {
        if (row['out']['type'] == 'ssh' && !await trust(row['out'], via: via))
          return;
      }
      // A connection plan is a snapshot made before the first SSH approval.
      // Carry the approved pins into this attempt, including a new empty vault.
      if (s['sshPins'] != null) cfg['sshPins'] = s['sshPins'];
      if (cfg['smartDns'] == true) {
        dnsResult = await chooseDns(probeDns);
        cfg.addAll({
          'dnsHost': dnsResult!.$1,
          'doh': true,
          'resolver': 'https',
        });
      }
      await engine.start(target, cfg);
    }
    runningPlan = cfg;
    session.connected();
    if (!ov && cfg['verifyAtStart'] == true && cfg['smart'] != true) {
      unawaited(checkPath());
    }
    if (cfg['smart'] == true) {
      final epoch = session.generation;
      final secret = engine.secret;
      bool current() =>
          mounted &&
          online &&
          session.current(epoch) &&
          !engine.blocked &&
          secret != null &&
          engine.secret == secret;
      monitor = SmartMonitor(
        list.where((p) => p['star'] == true).cast<J>().toList(),
        cfg['failover'] == true,
        current,
        (node, url) => tunnelDelay(engine, url, node: node),
        (node) => switchNode(engine, node, current),
      );
      unawaited(monitor!.run(DateTime.now()));
    }
    usage.track(s, engine.active!, DateTime.now(), 0);
  }

  @override
  Widget build(BuildContext context) {
    final labels = [
      t('اتصال', 'Connect'),
      t('سرورها', 'Servers'),
      t('اشتراک‌ها', 'Feeds'),
      t('مسیریابی', 'Bypass'),
      t('تنظیمات', 'Settings'),
    ];
    const icons = [
      Icons.power_settings_new,
      Icons.dns_outlined,
      Icons.rss_feed,
      Icons.call_split_rounded,
      Icons.tune,
    ];
    return MaterialApp(
      navigatorKey: nav,
      scaffoldMessengerKey: notices,
      debugShowCheckedModeBanner: false,
      title: 'IranProxy',
      locale: Locale(s['lang']),
      supportedLocales: const [Locale('fa'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      themeMode: ThemeMode.values[s['theme']],
      theme: iranTheme(Brightness.light, desktop: windows),
      darkTheme: iranTheme(Brightness.dark, desktop: windows),
      builder: (context, child) => Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: locked,
            child: ExcludeSemantics(
              excluding: locked,
              child: IgnorePointer(ignoring: locked, child: child!),
            ),
          ),
          if (locked && portable != null)
            Material(
              child: PortableForm(
                fa: fa,
                lite: widget.lite,
                creating: false,
                onSubmit: (pass, _) async {
                  if (!await portable!.matches(pass))
                    throw PortableFailure.invalid;
                  if (mounted) setState(() => locked = false);
                },
              ),
            )
          else if (locked)
            Material(
              color: Theme.of(context).colorScheme.surface,
              child: Center(
                child: FilledButton.icon(
                  icon: const Icon(Icons.lock_open),
                  label: Text(t('باز کردن ایران‌پروکسی', 'Unlock IranProxy')),
                  onPressed: () async {
                    if (await identify() && mounted)
                      setState(() => locked = false);
                  },
                ),
              ),
            ),
        ],
      ),
      home: LayoutBuilder(
        builder: (c, box) {
          if (windows && box.maxWidth >= 580)
            return desktop(c, box, labels, icons);
          final wide = box.maxWidth >= 800 && box.maxHeight >= 520;
          return Scaffold(
            appBar: AppBar(
              leading: Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(11),
                  child: Image.asset(
                    'assets/dove.png',
                    width: 38,
                    height: 38,
                    filterQuality: FilterQuality.high,
                  ),
                ),
              ),
              titleSpacing: 2,
              title: const Text(
                'IranProxy',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              actions: headerActions(),
            ),
            body: SafeArea(
              child: Row(
                children: [
                  if (wide)
                    NavigationRail(
                      groupAlignment: -0.7,
                      backgroundColor: Colors.transparent,
                      labelType: NavigationRailLabelType.all,
                      selectedIndex: page,
                      onDestinationSelected: go,
                      destinations: [
                        for (int i = 0; i < labels.length; i++)
                          NavigationRailDestination(
                            icon: Icon(icons[i]),
                            label: Text(labels[i]),
                          ),
                      ],
                    ),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 820),
                        child: Column(
                          children: [
                            if (busy && ModalRoute.of(c)?.isCurrent == true)
                              progress(),
                            Expanded(
                              child: IgnorePointer(
                                ignoring: busy,
                                child: pageView(c),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            bottomNavigationBar: wide
                ? null
                : NavigationBar(
                    selectedIndex: page,
                    onDestinationSelected: go,
                    destinations: [
                      for (int i = 0; i < labels.length; i++)
                        NavigationDestination(
                          icon: Icon(icons[i]),
                          label: labels[i],
                        ),
                    ],
                  ),
          );
        },
      ),
    );
  }

  Widget pageView(BuildContext c) => switch (page) {
    0 => home(c),
    1 => servers(),
    2 => feeds(),
    3 => bypass(c),
    _ => settings(),
  };
  List<Widget> headerActions() => [
    if (!online)
      PopupMenuButton<String>(
        enabled: !busy,
        tooltip: t('افزودن', 'Add'),
        icon: const Icon(Icons.add_circle_outline),
        onSelected: (k) => act(() => import(k)),
        itemBuilder: (_) =>
            {
                  'form': t('ساخت سرور', 'New profile'),
                  if (android || Platform.isMacOS)
                    'scan': t('اسکن با دوربین', 'Scan QR'),
                  'manual': t('ورود دستی', 'Enter links'),
                  'paste': t('از کلیپ‌بورد', 'Clipboard'),
                  'file': t('فایل، از جمله ‎.ovpn', 'File or .ovpn'),
                  'qr': t('تصویر QR', 'QR image'),
                  'feed': t('اشتراک', 'Subscription'),
                }.entries
                .map((e) => PopupMenuItem(value: e.key, child: Text(e.value)))
                .toList(),
      ),
    IconButton(
      tooltip: t('زبان', 'Language'),
      onPressed: busy
          ? null
          : () => act(() {
              s['lang'] = fa ? 'en' : 'fa';
            }),
      icon: const Icon(Icons.language),
    ),
    const SizedBox(width: 10),
  ];
  Widget section(String title) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Text(
      title,
      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 19),
    ),
  );
  Widget home(BuildContext c) {
    final colors = Theme.of(c).colorScheme;
    final p = activeRow;
    final ov = p?['out']['type'] == 'openvpn';
    final external = ov && !android;
    final auto = plan['pool'] == true && !ov;
    final x = plan['xray'] == true && !ov && p?['out']['type'] != 'ssh';
    final mode = ov
        ? 'OpenVPN · ${p?['out']['protocol']}'
        : android
        ? (classic ? t('کلاسیک · VPN', 'Classic · VPN') : 'Android VPN')
        : x
        ? 'SOCKS5 · 127.0.0.1:2080'
        : '${s['mode'].toUpperCase()} · 127.0.0.1:2080';
    final clock = DateTime.now();
    final duration = clock
        .difference(engine.since ?? clock)
        .toString()
        .split('.')
        .first;
    final status = stopping
        ? t('در حال قطع…', 'Disconnecting…')
        : online && engine.blocked
        ? t('ترافیک متوقف شد', 'Traffic blocked')
        : online && checkingPath
        ? t('آزمون اینترنت…', 'Testing internet…')
        : online &&
              checkedAt != null &&
              clock.difference(checkedAt!) < const Duration(minutes: 1)
        ? checkedLatency == null
              ? t('مسیر تأیید نشد', 'Route unverified')
              : t(
                  'پروکسی پاسخ داد · ${number(checkedLatency!)} ms',
                  'Proxy responded · $checkedLatency ms',
                )
        : online && monitor != null && monitor!.ms == null
        ? (monitor!.running
              ? t('در حال بررسی مسیر', 'Testing routes')
              : t('مسیر تأیید نشد', 'Route unverified'))
        : online
        ? monitor != null && monitor!.ms != null
              ? t('مسیر منتخب فعال', 'Selected route active')
              : t('تونل فعال', 'Tunnel active')
        : external
        ? 'OpenVPN Connect'
        : t('قطع', 'Disconnected');
    final action = online
        ? t('قطع اتصال', 'Disconnect')
        : p == null
        ? t('افزودن سرور', 'Add a server')
        : external
        ? t('باز کردن پروفایل', 'Open profile')
        : t('اتصال', 'Connect');
    final hero = AnimatedContainer(
      duration: const Duration(milliseconds: 280),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: RadialGradient(
          radius: 1.05,
          colors: online
              ? const [Color(0xff107c6c), Color(0xff07292c)]
              : const [Color(0xff24565b), Color(0xff09272e)],
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: SignalField(online)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: online
                            ? const Color(0xff74fac1)
                            : const Color(0xffbccbd9),
                      ),
                      child: const SizedBox.square(dimension: 7),
                    ),
                    const SizedBox(width: 7),
                    Text(
                      status,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 33),
                Semantics(
                  label: action,
                  button: true,
                  child: Material(
                    elevation: 0,
                    color: online ? mint : lime,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: busy
                          ? null
                          : () => act(
                              p == null && !online
                                  ? () => import('manual')
                                  : connect,
                            ),
                      child: SizedBox.square(
                        dimension: 114,
                        child: Icon(
                          p == null && !online
                              ? Icons.add_rounded
                              : external
                              ? Icons.open_in_new_rounded
                              : Icons.power_settings_new_rounded,
                          size: 54,
                          color: const Color(0xff0a303c),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 29),
                Text(
                  online ? number(duration) : action,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  mode,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    color: Color(0xffc3d9eb),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final server = Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: colors.primaryContainer,
          child: Icon(
            auto ? Icons.auto_awesome_rounded : Icons.dns_outlined,
            color: colors.onPrimaryContainer,
          ),
        ),
        title: Text(
          auto
              ? smartName ?? t('انتخاب خودکار', 'Automatic')
              : p?['name'] ?? t('انتخاب سرور', 'Choose a server'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          auto
              ? plan['smart'] == true
                    ? 'Smart Connect'
                    : 'URL Test'
              : p == null
              ? t('لینک، فایل یا QR', 'Link, file or QR')
              : '${p['out']['type'].toUpperCase()}${(p['ms'] ?? 0) > 0 ? '   ·   ${number(p['ms'])} ms' : ''}',
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => setState(() => page = 1),
      ),
    );
    final data = Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t('ترافیک اتصال', 'Session traffic'),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (online && !x && engine.localPort != null)
                  IconButton(
                    tooltip: t('تست دانلود تا ۲ مگابایت', 'Test up to 2 MiB'),
                    onPressed: () => act(() async {
                      final v = await prompt(
                        t('نشانی HTTPS فایل تست', 'HTTPS test file URL'),
                      );
                      if (v != null)
                        notice(
                          '${bytes(await downloadTest(engine, Uri.parse(v)))}/s',
                        );
                    }),
                    icon: const Icon(Icons.speed),
                  ),
              ],
            ),
            if (x && !android)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  t(
                    'آمار ترافیک Xray در دسکتاپ در دسترس نیست.',
                    'Desktop Xray metrics are unavailable.',
                  ),
                ),
              )
            else ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Metric(
                      t('دریافت', 'Received'),
                      bytes(down),
                      Icons.south_west_rounded,
                    ),
                  ),
                  Expanded(
                    child: Metric(
                      t('ارسال', 'Sent'),
                      bytes(up),
                      Icons.north_east_rounded,
                    ),
                  ),
                  Expanded(
                    child: Metric(
                      t('سرعت', 'Rate'),
                      '${bytes(rate)}/s',
                      Icons.bolt_outlined,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                height: 42,
                child: CustomPaint(
                  painter: Wave(usage.samples, colors.primary),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                for (final days in [1, 7, 30])
                  Expanded(
                    child: Column(
                      children: [
                        Text(
                          days == 1
                              ? t('امروز', 'Today')
                              : t('${number(days)} روز', '$days days'),
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        FittedBox(
                          child: Text(
                            bytes(totalFor(s['history'], clock, days)),
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    final details = Column(
      children: [server, const SizedBox(height: 12), data],
    );
    return LayoutBuilder(
      builder: (_, box) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 22),
        children: [
          if (windows && box.maxWidth >= 460) ...[
            windowsHome(
              c,
              box.maxWidth,
              action,
              status,
              mode,
              duration,
              data,
              auto,
              external,
            ),
          ] else if (box.maxWidth >= 740)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: hero),
                const SizedBox(width: 16),
                Expanded(child: details),
              ],
            )
          else ...[
            hero,
            const SizedBox(height: 12),
            details,
          ],
          const SizedBox(height: 14),
          if (!windows && (routingMode != AppMode.all || hasDirectRules(s)))
            Card(
              child: ListTile(
                leading: const Icon(Icons.call_split_rounded),
                title: Text(t('مسیریابی', 'Bypass')),
                subtitle: Text(routeSummary),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => go(3),
              ),
            ),
          if (ov)
            Text(
              external
                  ? t(
                      'اتصال در OpenVPN Connect مدیریت می‌شود.',
                      'Connect using OpenVPN Connect.',
                    )
                  : t(
                      'تنظیمات شبکه از پروفایل OpenVPN خوانده می‌شود.',
                      'Network settings follow the OpenVPN profile.',
                    ),
              textAlign: TextAlign.center,
            ),
          if (!online && p == null && !windows)
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: () => act(() => import('paste')),
                  icon: const Icon(Icons.content_paste),
                  label: Text(t('چسباندن', 'Paste')),
                ),
                TextButton.icon(
                  onPressed: () => act(() => import('file')),
                  icon: const Icon(Icons.file_open_outlined),
                  label: Text(t('باز کردن فایل', 'Open file')),
                ),
              ],
            ),
          if (online && !ov && !engine.blocked && engine.localPort != null)
            TextButton.icon(
              icon: const Icon(Icons.wifi_find),
              label: Text(
                t(
                  'بررسی اینترنت · گوگل و کلادفلر',
                  'Test internet · Google and Cloudflare',
                ),
              ),
              onPressed: checkingPath || busy ? null : checkPath,
            ),
          if (online &&
              !ov &&
              engine.secret != null &&
              engine.localPort != null)
            TextButton.icon(
              icon: const Icon(Icons.network_check),
              label: Text(t('آزمایش مسیر تونل', 'Verify tunnel')),
              onPressed: () => act(() async {
                final url = await prompt(
                  t('نشانی HTTPS برای آزمایش', 'HTTPS test URL'),
                  initial: 'https://www.gstatic.com/generate_204',
                );
                if (url == null) return;
                try {
                  final ms = await tunnelDelay(engine, Uri.parse(url));
                  notice(
                    t(
                      'مسیر تأیید شد · ${number(ms)} میلی‌ثانیه',
                      'Tunnel verified · $ms ms',
                    ),
                  );
                } catch (_) {
                  notice(
                    t(
                      'آزمایش مسیر ناموفق بود. اتصال را بررسی کنید.',
                      'Tunnel test failed. Check connectivity.',
                    ),
                  );
                }
              }),
            ),
          if (online &&
              android &&
              !ov &&
              checkedAt != null &&
              checkedLatency != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Text(
                t(
                  'اگر سایت باز نمی‌شود، فهرست برنامه‌ها را در مسیریابی بررسی کنید. برای مقایسه، بعد از قطع، حالت اتصال را در تنظیمات تغییر دهید.',
                  'If sites fail, check app routing. Disconnect to compare connection modes in Settings.',
                ),
                textAlign: TextAlign.center,
              ),
            ),
          if (p?['out']['type'] == 'ssh')
            Text(
              t(
                'SSH فقط TCP را منتقل می‌کند. برای ورود با رمز، کادر کلید میزبان را خالی بگذارید.',
                'SSH forwards TCP only. For password sign-in you can leave the host key blank.',
              ),
              textAlign: TextAlign.center,
            ),
          if (online)
            Text(
              t(
                'فعال بودن تونل به معنی تأیید اینترنت نیست.',
                'Tunnel status does not verify Internet access.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
            ),
        ],
      ),
    );
  }

  Future<void> selectServer(J v) => act(() {
    if (online) return;
    if (v['id'] == s['via']) {
      notice(
        t(
          'این سرور، واسط فعلی است. ابتدا واسط را از تنظیمات تغییر دهید.',
          'This is your first hop. Change it in Settings first.',
        ),
      );
      return;
    }
    s['pool'] = false;
    s['smart'] = false;
    s['failover'] = false;
    s['selected'] = v['id'];
    page = 0;
  });
  bool testing = false, stopTests = false;
  int tested = 0, totalTests = 0;
  Widget progress() {
    if (!testing) return const LinearProgressIndicator(minHeight: 2);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: [
          Text(
            number('$tested / $totalTests'),
            textDirection: TextDirection.ltr,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: LinearProgressIndicator(
              value: totalTests > 0 ? tested / totalTests : null,
            ),
          ),
          TextButton(
            onPressed: stopTests
                ? null
                : () => setState(() => stopTests = true),
            child: Text(
              stopTests
                  ? t('در حال توقف', 'Stopping')
                  : t('لغو تست', 'Cancel test'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> measure(List filtered, {bool best = false}) async {
    setState(() {
      testing = true;
      stopTests = false;
      tested = 0;
      totalTests = filtered.length;
    });
    try {
      await probe(
        filtered,
        cancelled: () => stopTests || !mounted,
        progress: (value) {
          if (mounted && (value % 8 == 0 || value == totalTests))
            setState(() => tested = value);
        },
      );
      if (!mounted || stopTests || !best) return;
      final ok =
          filtered.where((p) => p['ms'] > 0 && p['id'] != s['via']).toList()
            ..sort((a, b) => a['score'].compareTo(b['score']));
      if (ok.isEmpty) {
        notice(
          t(
            'سرور قابل استفاده‌ای در تست TCP پیدا نشد.',
            'No eligible server passed the TCP test.',
          ),
        );
        return;
      }
      s['pool'] = false;
      s['smart'] = false;
      s['failover'] = false;
      s['selected'] = ok.first['id'];
      page = 0;
    } finally {
      if (mounted) setState(() => testing = false);
    }
  }

  int searchVersion = 0;
  String ordering = 'default';
  Widget servers() {
    final filtered = list
        .where(
          (p) =>
              belongsTo(p, feedGroup, s['feeds']) &&
              (!stars || p['star']) &&
              [
                p['name'],
                p['group'],
                p['out']['type'],
                p['out']['server'],
              ].join(' ').toLowerCase().contains(query.toLowerCase()),
        )
        .toList();
    if (ordering != 'default')
      filtered.sort((a, b) => compareServers(a, b, ordering));
    final desktopTable = windows && MediaQuery.sizeOf(ui).width >= 830;
    return LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxHeight < 238;
        return Column(
          children: [
            if (!compact && s['feeds'].isNotEmpty)
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: [
                    ChoiceChip(
                      label: Text(t('همه', 'All')),
                      selected: feedGroup == null,
                      onSelected: (_) => setState(() => feedGroup = null),
                    ),
                    for (final f in s['feeds'])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 8),
                        child: ChoiceChip(
                          label: Text(feedName(f)),
                          selected: feedGroup == f['id'],
                          onSelected: (_) =>
                              setState(() => feedGroup = f['id']),
                        ),
                      ),
                  ],
                ),
              ),
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: 12,
                vertical: compact ? 3 : 12,
              ),
              child: TextFormField(
                key: ValueKey(searchVersion),
                focusNode: searchNode,
                initialValue: query,
                onChanged: (v) => setState(() => query = v),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: t(
                    'جست‌وجوی نام، پوشه یا پروتکل',
                    'Name, folder, protocol',
                  ),
                  suffixIcon: IconButton(
                    tooltip: t('فقط ستاره‌دارها', 'Favorites only'),
                    onPressed: () => setState(() => stars = !stars),
                    icon: Icon(stars ? Icons.star : Icons.star_border),
                  ),
                ),
              ),
            ),
            if (!compact)
              Wrap(
                spacing: 2,
                children: [
                  PopupMenuButton<String>(
                    icon: Icon(
                      ordering == 'default'
                          ? Icons.sort_rounded
                          : Icons.sort_by_alpha,
                      color: ordering == 'default'
                          ? null
                          : Theme.of(ui).colorScheme.primary,
                    ),
                    tooltip: t('ترتیب سرورها', 'Sort servers'),
                    initialValue: ordering,
                    onSelected: (v) => setState(() => ordering = v),
                    itemBuilder: (_) => [
                      for (final pair in {
                        'default': t('ترتیب ورود', 'Import order'),
                        'name': t('نام', 'Name'),
                        'ms': t('کمترین تأخیر', 'Latency'),
                        'score': t('پایداری و سرعت', 'Reliability and speed'),
                      }.entries)
                        PopupMenuItem(value: pair.key, child: Text(pair.value)),
                    ],
                  ),
                  if (!online && filtered.isNotEmpty)
                    PopupMenuButton<String>(
                      icon: const Icon(Icons.playlist_add_check),
                      tooltip: t(
                        'ویرایش گروهی نتایج',
                        'Edit filtered profiles',
                      ),
                      onSelected: (op) => act(() async {
                        final count = number(filtered.length);
                        final folder = op == 'folder'
                            ? await prompt(t('نام پوشه', 'Folder'))
                            : null;
                        if (op == 'folder' && folder == null) return;
                        if (await confirm(
                          op == 'remove'
                              ? t(
                                  'هر $count سرور نمایش‌داده‌شده حذف شوند؟',
                                  'Remove all $count matching profiles?',
                                )
                              : t(
                                  'روی $count سرور اعمال شود؟',
                                  'Apply to $count matching profiles?',
                                ),
                        )) {
                          bulk(s, filtered, op, folder: folder);
                        }
                      }),
                      itemBuilder: (_) =>
                          {
                                'star': t('ستاره‌دار کردن همه', 'Star all'),
                                'unstar': t('برداشتن ستاره‌ها', 'Unstar all'),
                                'folder': t('انتقال به پوشه', 'Move to folder'),
                                'remove': t('حذف نتایج', 'Remove matches'),
                              }.entries
                              .map(
                                (e) => PopupMenuItem(
                                  value: e.key,
                                  child: Text(e.value),
                                ),
                              )
                              .toList(),
                    ),
                  TextButton.icon(
                    onPressed: filtered.isEmpty
                        ? null
                        : () => act(() => measure(filtered)),
                    icon: const Icon(Icons.speed),
                    label: Text(t('تست TCP', 'TCP test')),
                  ),
                  TextButton(
                    onPressed: online || filtered.isEmpty
                        ? null
                        : () => act(() => measure(filtered, best: true)),
                    child: Text(t('بهترین TCP', 'Best TCP')),
                  ),
                ],
              ),
            if (!compact && desktopTable && filtered.isNotEmpty)
              serverRow(null),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              list.isEmpty
                                  ? Icons.dns_outlined
                                  : Icons.search_off_rounded,
                              size: 40,
                              color: Theme.of(ui).colorScheme.primary,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              list.isEmpty
                                  ? t('هنوز سروری ندارید', 'No servers yet')
                                  : t('موردی پیدا نشد', 'No matching servers'),
                            ),
                            if (list.isNotEmpty)
                              TextButton(
                                onPressed: () => setState(() {
                                  query = '';
                                  stars = false;
                                  feedGroup = null;
                                  searchVersion++;
                                }),
                                child: Text(
                                  t('پاک کردن فیلترها', 'Clear filters'),
                                ),
                              )
                            else if (!online)
                              TextButton.icon(
                                onPressed: () => act(() => import('paste')),
                                icon: const Icon(Icons.content_paste),
                                label: Text(
                                  t(
                                    'افزودن از کلیپ‌بورد',
                                    'Paste from clipboard',
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (c, i) {
                        final p = filtered[i];
                        if (desktopTable) return serverRow(p);
                        return Card(
                          color: p['id'] == s['selected']
                              ? Theme.of(c).colorScheme.primaryContainer
                              : null,
                          margin: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                          child: ListTile(
                            selected: p['id'] == s['selected'],
                            onTap: online ? null : () => selectServer(p),
                            leading: IconButton(
                              icon: Icon(
                                p['star'] ? Icons.star : Icons.star_border,
                              ),
                              onPressed: () => act(() {
                                p['star'] = !p['star'];
                              }),
                            ),
                            title: Text(
                              p['name'],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              [
                                p['out']['type'],
                                if (p['out']['protocol'] != null)
                                  p['out']['protocol'],
                                if (p['group'] != null) p['group'],
                                if (p['failure'] != null)
                                  'Δ ${number(p['jitter'])} ms · ${number(p['failure'])}% ${t('خطا', 'failed')}',
                                if (p['ms'] != null)
                                  p['ms'] > 0 ? '${number(p['ms'])} ms' : '—',
                              ].join(' · '),
                            ),
                            trailing: profileMenu(p),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget profileMenu(J p) => PopupMenuButton<String>(
    onSelected: (k) => act(() => action(p, k)),
    itemBuilder: (_) =>
        {
              'rename': t('نام', 'Rename'),
              'group': t('پوشه', 'Folder'),
              if (!online && p['out']['type'] == 'ssh')
                'host': t('کلید میزبان', 'Host key'),
              if (p['out']['type'] != 'openvpn')
                'share': t('اشتراک‌گذاری', 'Share'),
              if (!online &&
                  p['owners'].length == 1 &&
                  p['owners'].first == 'local')
                'edit': t('ویرایش', 'Edit'),
              if (!online) 'delete': t('حذف', 'Delete'),
            }.entries
            .map((e) => PopupMenuItem(value: e.key, child: Text(e.value)))
            .toList(),
  );
  String? feedGroup;
  void showGroup(String id) {
    setState(() {
      feedGroup = id;
      query = '';
      stars = false;
      page = 1;
    });
  }

  Future<void> editFeed({J? previous, String? initial}) async {
    final (url, label) = initial == null
        ? (previous?['url'] as String? ?? '', '')
        : feedAddress(initial);
    final fields = <String, String>{
      'name': previous?['name'] ?? label,
      'url': url,
      'mirrors': previous?['mirrors'] ?? '',
      'agent': previous?['agent'] ?? '',
      'filter': previous?['filter'] ?? '',
    };
    int? hours = previous?['hours'];
    bool enabled = previous?['enabled'] ?? true, visible = false;
    String? error;
    final accept = await showDialog<bool>(
      context: ui,
      builder: (c) => StatefulBuilder(
        builder: (c, update) => AlertDialog(
          insetPadding: const EdgeInsets.all(12),
          title: Text(
            previous == null
                ? t('افزودن اشتراک', 'Add subscription')
                : t('ویرایش اشتراک', 'Edit subscription'),
          ),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 440,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final field in {
                    'name': t('نام دلخواه', 'Name'),
                    'url': t(
                      'نشانی HTTPS یا لینک نصب',
                      'HTTPS or install link',
                    ),
                    'filter': t('فیلتر نام سرورها', 'Server name filter'),
                    'agent': 'User-Agent',
                  }.entries)
                    TextFormField(
                      key: ValueKey(field.key),
                      initialValue: fields[field.key],
                      onChanged: (v) => fields[field.key] = v.trim(),
                      autocorrect: false,
                      enableSuggestions: false,
                      obscureText: field.key == 'url' && !visible,
                      textDirection:
                          field.key == 'name' || field.key == 'filter'
                          ? null
                          : TextDirection.ltr,
                      decoration: InputDecoration(
                        labelText: field.value,
                        suffixIcon: field.key != 'url'
                            ? null
                            : IconButton(
                                onPressed: () =>
                                    update(() => visible = !visible),
                                icon: Icon(
                                  visible
                                      ? Icons.visibility_off
                                      : Icons.visibility,
                                ),
                              ),
                      ),
                    ),
                  TextButton.icon(
                    icon: const Icon(Icons.sync_alt),
                    label: Text(
                      t(
                        'نشانی‌های جایگزین · ${const LineSplitter().convert(fields['mirrors']!).length}',
                        'Mirrors · ${const LineSplitter().convert(fields['mirrors']!).length}',
                      ),
                    ),
                    onPressed: () async {
                      final links = await prompt(
                        t(
                          'حداکثر ۳ لینک HTTPS، هر کدام در یک خط',
                          'Up to 3 HTTPS URLs, one per line',
                        ),
                        initial: fields['mirrors']!,
                        lines: 4,
                      );
                      if (links != null && c.mounted)
                        update(() => fields['mirrors'] = links.trim());
                    },
                  ),
                  DropdownButtonFormField<int>(
                    initialValue: hours ?? -1,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: t('فاصلهٔ به‌روزرسانی', 'Refresh interval'),
                    ),
                    items: [
                      for (final n in {-1, 0, 1, 3, 6, 12, 24, 48, 168, ?hours})
                        DropdownMenuItem(
                          value: n,
                          child: Text(
                            n < 0
                                ? t('پیشنهاد سرویس', 'Provider default')
                                : n == 0
                                ? t('دستی', 'Manual')
                                : t('${number(n)} ساعت', '$n hours'),
                          ),
                        ),
                    ],
                    onChanged: (v) => update(() => hours = v == -1 ? null : v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      t(
                        'به‌روزرسانی گروهی و خودکار',
                        'Include in bulk and auto updates',
                      ),
                    ),
                    value: enabled,
                    onChanged: (v) => update(() => enabled = v),
                  ),
                  if (error != null) Text(error!),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(t('لغو', 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                try {
                  fields['mirrors'] = mirrorLinks(
                    feedAddress(fields['url']!).$1,
                    fields['mirrors']!,
                  ).join('\n');
                  Navigator.pop(c, true);
                } catch (_) {
                  update(
                    () => error = t(
                      'لینک HTTPS معتبر وارد کنید',
                      'Enter a valid HTTPS link',
                    ),
                  );
                }
              },
              child: Text(t('ذخیره', 'Save')),
            ),
          ],
        ),
      ),
    );
    if (accept != true) return;
    final (target, linkName) = feedAddress(fields['url']!);
    if (fields['name']!.isEmpty) fields['name'] = linkName;
    final options = <String, dynamic>{
      ...?previous,
      ...fields,
      'hours': hours,
      'enabled': enabled,
      'url': target,
    };
    if (previous != null && previous['url'] == target && hours != null) {
      previous.addAll(options);
    } else {
      await refresh(s, target, settings: options);
    }
    page = 2;
    feedGroup = null;
  }

  Future<void> refreshFeeds([J? single]) async {
    final rows = single == null
        ? (s['feeds'] as List).where((f) => f['enabled'] != false).toList()
        : [single];
    int ok = 0;
    for (final f in rows) {
      if (await scheduled(s, f)) ok++;
    }
    notice(
      t(
        '${number(ok)} اشتراک به‌روز شد، ${number(rows.length - ok)} خطا',
        '$ok refreshed · ${rows.length - ok} failed',
      ),
    );
  }

  Widget feeds() => RefreshIndicator(
    onRefresh: () => online ? Future<void>.value() : act(() => refreshFeeds()),
    child: ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(14),
      children: [
        if (!windows) section(t('اشتراک‌ها', 'Subscriptions')),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            FilledButton.icon(
              onPressed: online ? null : () => act(() => editFeed()),
              icon: const Icon(Icons.add),
              label: Text(t('اشتراک جدید', 'New subscription')),
            ),
            IconButton(
              tooltip: t('از کلیپ‌بورد', 'From clipboard'),
              onPressed: online
                  ? null
                  : () => act(() async {
                      final value = (await Clipboard.getData(
                        'text/plain',
                      ))?.text;
                      if (value != null) await editFeed(initial: value);
                    }),
              icon: const Icon(Icons.content_paste),
            ),
            if (s['feeds'].isNotEmpty)
              OutlinedButton.icon(
                onPressed: online ? null : () => act(() => refreshFeeds()),
                icon: const Icon(Icons.sync),
                label: Text(t('به‌روزرسانی همه', 'Refresh all')),
              ),
          ],
        ),
        toggle(
          'auto',
          'به‌روزرسانی زمان‌بندی‌شده در برنامهٔ باز و بدون اتصال',
          'Scheduled updates while open and disconnected',
        ),
        if (online)
          Text(
            t(
              'برای تغییر اشتراک، ابتدا اتصال را قطع کنید.',
              'Disconnect before updating subscriptions.',
            ),
          ),
        if (s['feeds'].isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              t(
                'لینک اشتراک را وارد کنید. سرورهای هر اشتراک در یک گروه جدا نمایش داده می‌شوند.',
                'Import a subscription to organize its servers in a separate group.',
              ),
              textAlign: TextAlign.center,
            ),
          ),
        LayoutBuilder(
          builder: (c, box) {
            final width = box.maxWidth;
            if (!windows || width < 750)
              return Column(
                children: [for (final f in s['feeds']) feedCard(f)],
              );
            return Wrap(
              spacing: 16,
              children: [
                for (final f in s['feeds'])
                  SizedBox(width: (width - 16) / 2, child: feedCard(f)),
              ],
            );
          },
        ),
      ],
    ),
  );
  Widget feedCard(J f) {
    final u = f['usage'] as Map? ?? {};
    final used = (u['upload'] ?? 0) + (u['download'] ?? 0),
        total = u['total'] ?? 0;
    final count = list.where((p) => belongsTo(p, f['id'], s['feeds'])).length;
    final expires = u['expire'] ?? 0;
    final expiry = expires > 0
        ? DateTime.fromMillisecondsSinceEpoch(expires * 1000)
        : null;
    final now = DateTime.now();
    final expired = expiry?.isBefore(now) ?? false;
    final when = DateTime.fromMillisecondsSinceEpoch(
      f['last'],
    ).toString().substring(0, 16);
    final h = f['hours'] ?? 6;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    feedName(f),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: t('به‌روزرسانی', 'Refresh'),
                  onPressed: online ? null : () => act(() => refreshFeeds(f)),
                  icon: const Icon(Icons.refresh),
                ),
                PopupMenuButton<String>(
                  enabled: !online,
                  onSelected: (key) => act(() async {
                    if (key == 'edit') {
                      await editFeed(previous: f);
                    }
                    if (key == 'remove' &&
                        await confirm(
                          t(
                            'اشتراک و سرورهای اختصاصی آن حذف شوند؟',
                            'Remove subscription and its exclusive servers?',
                          ),
                        )) {
                      merge(s, [], feed: f['id']);
                      s['feeds'].remove(f);
                      if (feedGroup == f['id']) feedGroup = null;
                    }
                  }),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: Text(t('ویرایش', 'Edit')),
                    ),
                    PopupMenuItem(
                      value: 'remove',
                      child: Text(t('حذف', 'Remove')),
                    ),
                  ],
                ),
              ],
            ),
            Text(
              '${Uri.parse(f['url']).host}  ·  ${f['enabled'] == false
                  ? t('متوقف', 'Paused')
                  : h == 0
                  ? t('دستی', 'Manual')
                  : t('هر ${number(h)} ساعت', 'Every $h h')}',
            ),
            const SizedBox(height: 10),
            if (total > 0) ...[
              LinearProgressIndicator(
                value: (used / total).clamp(0.0, 1.0),
                borderRadius: BorderRadius.circular(6),
                minHeight: 7,
              ),
              const SizedBox(height: 6),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  '${bytes(used)} / ${bytes(total)}',
                  textDirection: TextDirection.ltr,
                ),
              ),
              if (used >= total)
                Text(
                  t('حجم اشتراک تمام شده', 'Quota exhausted'),
                  style: TextStyle(color: Theme.of(ui).colorScheme.error),
                )
              else
                Text(
                  t(
                    'باقی‌مانده  ‎${bytes(total - used)}',
                    '${bytes(total - used)} remaining',
                  ),
                ),
            ] else if (u.containsKey('total'))
              Text('${bytes(used)} · ${t('نامحدود', 'Unlimited')}'),
            if (expiry != null)
              Text(
                expired
                    ? t('منقضی شده', 'Expired')
                    : t(
                        '${number((expiry.difference(now).inSeconds / 86400).ceil())} روز تا انقضا',
                        '${(expiry.difference(now).inSeconds / 86400).ceil()} days left',
                      ),
              ),
            if (text(f['announcement']).isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  f['announcement'],
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            if (f['usedMirror'] == true)
              Text(
                t(
                  'آخرین دریافت از نشانی جایگزین',
                  'Last refresh used a mirror',
                ),
              ),
            if (f['retry'] != null)
              Text(
                t(
                  'خطا در دریافت، فهرست قبلی حفظ شد',
                  'Refresh failed. Previous servers kept.',
                ),
                style: TextStyle(color: Theme.of(ui).colorScheme.error),
              ),
            Text(
              t(
                'آخرین دریافت  \u2066${number(when)}\u2069',
                'Last synced  $when',
              ),
              style: Theme.of(ui).textTheme.bodySmall,
            ),
            if (f['added'] != null)
              Text(
                t(
                  '${number(f['added'])} جدید، ${number(f['removed'])} حذف شده',
                  "${f['added']} added · ${f['removed']} removed",
                ),
                style: Theme.of(ui).textTheme.bodySmall,
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => showGroup(f['id']),
                icon: const Icon(Icons.dns_outlined),
                label: Text(
                  t('نمایش ${number(count)} سرور', 'View $count servers'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget toggle(String key, String f, String e, {bool disable = false}) =>
      SwitchListTile(
        title: Text(t(f, e)),
        value: s[key] == true && !(key == 'pool' && (classic || s['smart'] == true)),
        onChanged: online || disable
            ? null
            : (v) => act(() {
                if (key == 'pool' && v) s.remove('via');
                s[key] = v;
              }),
      );
  Widget settingGroup(IconData icon, String name, List<Widget> items) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 0, 6, 12),
                  child: Row(
                    children: [
                      Icon(
                        icon,
                        size: 22,
                        color: Theme.of(ui).colorScheme.primary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 17,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ...items,
              ],
            ),
          ),
        ),
      );
  Widget settings() {
    final x = s['xray'] == true;
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        if (android)
          settingGroup(Icons.bolt_rounded, t('حالت اتصال', 'Connection mode'), [
            SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: true, label: Text(t('کلاسیک', 'Classic'))),
                ButtonSegment(value: false, label: Text(t('پیشرفته', 'Advanced'))),
              ],
              selected: {classic},
              onSelectionChanged: online || busy
                  ? null
                  : (v) => act(() {
                      s['classicAndroid'] = v.single;
                    }),
            ),
            const SizedBox(height: 10),
            Text(
              classic
                  ? t(
                      'سرور انتخابی با MTU ۱۴۰۰. انتخاب خودکار، پروفایل شبکه، DNS هوشمند و DNS مجازی تا بازگشت به حالت پیشرفته متوقف می‌شوند. مسیریابی و محافظ فعال می‌مانند.',
                      'Selected server, MTU 1400. Auto selection, network profiles, Smart DNS and mapped DNS pause until you return to Advanced. Routing and guard settings still apply.',
                    )
                  : t(
                      'تنظیمات هوشمند و DNS سازگار با پروکسی در دسترس‌اند. MTU تونل ۱۲۸۰ است.',
                      'Smart controls and Compatible DNS are available. Tunnel MTU is 1280.',
                    ),
            ),
            if (online)
              Text(t('برای تغییر حالت ابتدا قطع کنید.', 'Disconnect to change mode.')),
          ]),
        settingGroup(Icons.lock_outline, t('حریم خصوصی', 'Privacy'), [
          if (portable case final storage?) ...[
            ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: Text(t('مخزن همراه', 'Portable storage')),
              subtitle: SelectableText(
                storage.directory.path,
                textDirection: TextDirection.ltr,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.key_outlined),
              title: Text(t('تغییر رمز مخزن', 'Change storage password')),
              onTap: online
                  ? null
                  : () => act(() => changePortablePassword(storage)),
            ),
          ],
          SwitchListTile(
            title: Text(
              portable != null
                  ? t('قفل هنگام پنهان شدن پنجره', 'Lock when hidden')
                  : t('قفل با تأیید هویت دستگاه', 'Device authentication lock'),
            ),
            value: s['lock'] == true,
            onChanged: (v) => act(() async {
              if (await identify()) s['lock'] = v;
            }),
          ),
          if (s['lock'] == true)
            ListTile(
              leading: const Icon(Icons.lock),
              title: Text(t('قفل کردن', 'Lock now')),
              onTap: guard,
            ),
          if (android)
            ListTile(
              leading: const Icon(Icons.shield_outlined),
              title: Text(t('تنظیمات VPN اندروید', 'Android VPN settings')),
              subtitle: Text(
                t(
                  'مسدود کردن اتصال بدون VPN در تنظیمات سیستم کنترل می‌شود.',
                  'Blocking connections without VPN is controlled by Android.',
                ),
              ),
              onTap: () =>
                  act(() => Engine.channel.invokeMethod<void>('vpnSettings')),
            ),
        ]),
        settingGroup(Icons.palette_outlined, t('ظاهر', 'Appearance'), [
          SegmentedButton<int>(
            segments: [
              for (final entry in [
                t('سیستم', 'System'),
                t('روشن', 'Light'),
                t('تیره', 'Dark'),
              ].asMap().entries)
                ButtonSegment(value: entry.key, label: Text(entry.value)),
            ],
            selected: {s['theme']},
            onSelectionChanged: (v) => act(() {
              s['theme'] = v.first;
            }),
          ),
        ]),
        settingGroup(Icons.tune_rounded, t('هسته و مسیریابی', 'Core and routing'), [
          if (widget.lite)
            ListTile(
              title: Text(
                android
                    ? 'Lite · sing-box + OpenVPN'
                    : 'Lite · sing-box + OpenVPN Connect',
              ),
            )
          else
            SwitchListTile(
              title: const Text('Xray'),
              subtitle: Text(
                x
                    ? t(
                        'SOCKS5 با قواعد دامنه و شبکهٔ محلی',
                        'SOCKS5 with domain and LAN routing',
                      )
                    : 'sing-box',
              ),
              value: x,
              onChanged: online
                  ? null
                  : (v) => act(() {
                      if (v && !android && routingMode != AppMode.all) {
                        notice(
                          t(
                            'ابتدا از مسیریابی، همهٔ برنامه‌ها را انتخاب کنید.',
                            'Choose All apps in Bypass before enabling Xray.',
                          ),
                        );
                        return;
                      }
                      s['xray'] = v;
                      if (v) {
                        s['mode'] = 'local';

                        s.remove('via');
                        for (final k in [
                          'doh',
                          'smartDns',
                          'pool',
                          'smart',
                          'failover',
                        ]) {
                          s[k] = false;
                        }
                      }
                    }),
            ),
          if (!android)
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: s['mode'],
              key: ValueKey(s['mode']),
              items: [
                for (final k in ['local', 'system', if (windows) 'tun'])
                  DropdownMenuItem(
                    value: k,
                    child: Text(
                      {
                        'local': t('پروکسی محلی', 'Local proxy'),
                        'system': t('پروکسی سیستم', 'System proxy'),
                        'tun': 'TUN · Administrator',
                      }[k]!,
                    ),
                  ),
              ],
              onChanged: online || x
                  ? null
                  : (v) => act(() {
                      s['mode'] = v;
                    }),
            ),
          if (!x)
            ListTile(
              title: Text(
                t(
                  'سرور واسط · SSH / HTTP / SOCKS',
                  'First hop · SSH / HTTP / SOCKS',
                ),
              ),
              subtitle: Text(
                list.where((p) => p['id'] == s['via']).firstOrNull?['name'] ??
                    (s['via'] == null
                        ? t('خاموش', 'Disabled')
                        : t('واسط در دسترس نیست', 'First hop unavailable')),
              ),
              onTap: online
                  ? null
                  : () => act(() async {
                      final choice = await showDialog<String>(
                        context: ui,
                        builder: (c) => SimpleDialog(
                          title: Text(t('سرور واسط', 'First hop')),
                          children: [
                            SimpleDialogOption(
                              onPressed: () => Navigator.pop(c, ''),
                              child: Text(t('خاموش', 'Disabled')),
                            ),
                            for (final p in list.where(
                              (p) =>
                                  p['id'] != s['selected'] &&
                                  ![
                                    'wireguard',
                                    'openvpn',
                                  ].contains(p['out']['type']),
                            ))
                              SimpleDialogOption(
                                onPressed: () => Navigator.pop(c, p['id']),
                                child: Text(p['name']),
                              ),
                          ],
                        ),
                      );
                      if (choice == null) return;
                      if (choice.isEmpty) {
                        s.remove('via');
                      } else {
                        s['via'] = choice;
                        s['pool'] = false;
                        s['smart'] = false;
                        s['failover'] = false;
                      }
                    }),
            ),
          toggle(
            'pool',
            'انتخاب خودکار بین ۲ تا ۲۰ ستاره‌دار با تست Google هر ۳ دقیقه',
            'Auto-select from 2–20 favorites via gstatic.com every 3 minutes',
            disable: x || classic || s['smart'] == true,
          ),
          ListTile(
            leading: const Icon(Icons.call_split_rounded),
            title: Text(t('مسیریابی و عبور مستقیم', 'Bypass and app routing')),
            subtitle: Text(routeSummary),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => go(3),
          ),
          if (android && !classic)
            SwitchListTile(
              title: Text(t('DNS سازگار با پروکسی', 'Compatible DNS')),
              subtitle: Text(
                t(
                  'نام دامنه را به پروکسی می‌دهد تا مرورگر به DNS روی UDP وابسته نباشد. با DNS هوشمند، DNS رمزگذاری‌شده، قواعد IP، WireGuard یا OpenVPN اعمال نمی‌شود.',
                  'Pass domains to the proxy without relying on UDP DNS. Custom DNS, IP rules, WireGuard and OpenVPN take priority.',
                ),
              ),
              value: s['mappedDns'] != false,
              onChanged: online
                  ? null
                  : (value) => act(() {
                      s['mappedDns'] = value;
                    }),
            ),
          toggle(
            'doh',
            'رمزگذاری درخواست‌های DNS پورت ۵۳',
            'Encrypt port 53 DNS queries',
            disable: x || (!classic && s['smartDns'] == true),
          ),
          if (!x && s['doh'] == true && (classic || s['smartDns'] != true))
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: s['resolver'] ?? 'https',
              items: [
                for (final v in ['https', 'tls', 'quic'])
                  DropdownMenuItem(
                    value: v,
                    child: Text('DNS over ${v.toUpperCase()}'),
                  ),
              ],
              onChanged: online
                  ? null
                  : (v) => act(() {
                      s['resolver'] = v;
                    }),
            ),
        ]),
        SwitchListTile(
          title: Text(
            t('بررسی اینترنت پس از اتصال', 'Test internet after connecting'),
          ),
          subtitle: Text(
            t(
              'آزمون HTTPS از پروکسی به گوگل و کلادفلر، بدون قطع یا اتصال مجدد. شامل OpenVPN نیست.',
              'HTTPS checks via the proxy to Google and Cloudflare. No automatic reconnect. Excludes OpenVPN.',
            ),
          ),
          value: s['verifyAtStart'] == true,
          onChanged: online
              ? null
              : (value) => act(() {
                  s['verifyAtStart'] = value;
                }),
        ),
        smartSettings(x),
        settingGroup(
          Icons.backup_outlined,
          t('پشتیبان رمزگذاری‌شدهٔ سرورها', 'Encrypted profile backup'),
          [
            ListTile(
              leading: const Icon(Icons.copy),
              title: Text(t('کپی پشتیبان سرورها', 'Copy profiles backup')),
              onTap: list.isEmpty ? null : () => act(() => transfer(false)),
            ),
            if (s['feeds'].isNotEmpty)
              ListTile(
                leading: const Icon(Icons.rss_feed),
                title: Text(
                  t(
                    'کپی سرورها همراه اشتراک‌ها',
                    'Copy profiles and subscriptions',
                  ),
                ),
                subtitle: Text(
                  t(
                    'شامل لینک‌های خصوصی و گروه‌ها، با رمز پشتیبان',
                    'Includes private URLs and groups, encrypted with your password',
                  ),
                ),
                onTap: () => act(() => transfer(false, withFeeds: true)),
              ),
            ListTile(
              leading: const Icon(Icons.restore),
              title: Text(t('ادغام از کلیپ‌بورد', 'Merge from clipboard')),
              onTap: online ? null : () => act(() => transfer(true)),
            ),
          ],
        ),
        if (s['totals'] != null) ...[
          section(t('مصرف ثبت‌شدهٔ سرورها', 'Recorded server usage')),
          if (s['totals']['pool'] != null)
            ListTile(
              title: Text(t('گروه خودکار', 'Automatic group')),
              trailing: Text(bytes(s['totals']['pool'])),
            ),
          for (final p
              in list.where((p) => s['totals'][p['id']] != null).take(30))
            ListTile(
              title: Text(p['name']),
              subtitle: SizedBox(
                height: 40,
                child: CustomPaint(
                  painter: Wave(
                    seriesFor(s, p['id'], DateTime.now()),
                    Theme.of(ui).colorScheme.primary,
                  ),
                ),
              ),
              trailing: Text(bytes(s['totals'][p['id']])),
            ),
        ],
        if ((s['history'] as Map).isNotEmpty)
          section(t('مصرف روزانهٔ ثبت‌شده', 'Recorded daily usage')),
        for (final d in (s['history'] as Map).keys.toList().reversed.take(30))
          ListTile(
            title: Text(number(d)),
            trailing: Text(bytes(s['history'][d])),
          ),
        const Divider(),
        ExpansionTile(
          title: Text(t('عیب‌یابی این جلسه', 'Session diagnostics')),
          leading: const Icon(Icons.monitor_heart_outlined),
          children: [
            ListTile(
              title: Text(Platform.operatingSystem),
              subtitle: Text(
                '${list.length} / ${s['feeds'].length} · ${engine.ovpn.attached
                    ? 'OpenVPN'
                    : x
                    ? 'Xray'
                    : 'sing-box'}',
              ),
            ),
            if (issues.isEmpty)
              ListTile(title: Text(t('خطایی ثبت نشده', 'No recorded errors'))),
            for (final item in issues) ListTile(title: Text(item)),
            if (issues.isNotEmpty)
              TextButton(
                onPressed: () => setState(issues.clear),
                child: Text(t('پاک کردن', 'Clear')),
              ),
          ],
        ),
        TextButton(
          onPressed: () => showLicensePage(
            context: ui,
            applicationName: 'IranProxy',
            applicationVersion: '1.3.4+21',
          ),
          child: Text(t('مجوزها', 'Licenses')),
        ),
        const Center(child: Text('IranProxy  ·  1.3.4+21')),
      ],
    );
  }
}
