part of 'main.dart';

extension _BypassPage on _AppState {
  AppMode get routingMode => AppRoutes.readMode(s, android: android);
  String get appKey => android ? 'exclude' : 'processes';
  String get modeKey => android ? 'appMode' : 'processMode';
  List<String> get savedApps => (s[appKey] as String? ?? '')
      .split(separators)
      .map((x) => x.trim())
      .where(
        (x) => x.isNotEmpty && (!android || x != 'org.iranproxy.iranproxy'),
      )
      .toSet()
      .toList();
  String routeLabel(AppMode m) => switch (m) {
    AppMode.all => t('همهٔ برنامه‌ها', 'All apps'),
    AppMode.bypass => t('عبور مستقیم منتخب‌ها', 'Bypass selected'),
    AppMode.only => t('فقط منتخب‌ها در تونل', 'Tunnel selected only'),
  };
  String get routeSummary => routingMode == AppMode.all
      ? routeLabel(routingMode)
      : '${routeLabel(routingMode)} · ${number(savedApps.length)}';
  void saveApps(AppMode mode, List<String> names) {
    final patch = <String, dynamic>{
      modeKey: mode.name,
      appKey: names.join(','),
      if (android) 'allow': mode == AppMode.only,
    };
    AppRoutes.fromState(patch, android: android, windows: windows);
    s.addAll(patch);
  }

  Future<void> chooseApps(AppMode mode) async {
    if (online) return;
    if (mode == AppMode.all) {
      saveApps(mode, savedApps);
      return;
    }
    final result = await showDialog<List<String>>(
      context: ui,
      builder: (c) => _AppPicker(
        android: android,
        windows: windows,
        fa: fa,
        initial: savedApps,
        title: routeLabel(mode),
      ),
    );
    if (result != null && !online) saveApps(mode, result);
  }

  Future<void> directEdit(bool network) async {
    final field = network ? 'networks' : 'domains';
    final value = await showDialog<String>(
      context: ui,
      builder: (c) {
        var draft = (s[field] as String? ?? '')
            .split(separators)
            .map((v) => v.trim())
            .join('\n');
        String? error;
        return StatefulBuilder(
          builder: (c, update) => AlertDialog(
            title: Text(
              network
                  ? t('نشانی‌ها و شبکه‌ها', 'IP addresses and networks')
                  : t('دامنه‌های مستقیم', 'Direct domains'),
            ),
            content: SingleChildScrollView(
              child: SizedBox(
                width: 420,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      network
                          ? t(
                              'هر نشانی یا شبکهٔ CIDR را در یک خط بنویسید.',
                              'Enter one IP address or CIDR network per line.',
                            )
                          : t(
                              'هر دامنه در یک خط، بدون https یا ستاره. زیردامنه‌ها هم مستقیم می‌شوند.',
                              'One domain per line, without a scheme or wildcard. Includes subdomains.',
                            ),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      autofocus: true,
                      initialValue: draft,
                      maxLines: 6,
                      maxLength: 16000,
                      autocorrect: false,
                      enableSuggestions: false,
                      textDirection: TextDirection.ltr,
                      decoration: InputDecoration(
                        errorText: error,
                        errorMaxLines: 3,
                        hintText: network
                            ? '192.0.2.0/24\n2001:db8::1'
                            : 'example.org\nexample.net',
                        hintTextDirection: TextDirection.ltr,
                      ),
                      onChanged: (v) {
                        draft = v;
                        if (error != null) update(() => error = null);
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: Text(t('لغو', 'Cancel')),
              ),
              FilledButton(
                onPressed: () {
                  try {
                    final items = network
                        ? directNetworks(draft)
                        : directDomains(draft);
                    Navigator.pop(c, items.join(','));
                  } on FormatException {
                    update(
                      () => error = network
                          ? t(
                              'نشانی یا محدوده نامعتبر است. ابتدای شبکه را وارد کنید.',
                              'Invalid address or prefix. Use the network base address.',
                            )
                          : t('نام دامنه معتبر نیست.', 'Invalid domain name.'),
                    );
                  }
                },
                child: Text(t('ذخیره', 'Save')),
              ),
            ],
          ),
        );
      },
    );
    if (value != null && !online) s[field] = value;
  }

  Widget bypass(BuildContext c) {
    final colors = Theme.of(c).colorScheme;
    final blocked = !android && s['xray'] == true;
    final ov = selected?['out']['type'] == 'openvpn';
    final names = savedApps;
    final m = routingMode;
    final canPick = !online && !blocked;
    Widget note(String message, IconData icon) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: colors.primary),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                height: 1.55,
                fontSize: 13,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
    Widget rule(bool ip) {
      final v = s[ip ? 'networks' : 'domains'] as String? ?? '';
      return ListTile(
        leading: Icon(ip ? Icons.lan_outlined : Icons.language_outlined),
        title: Text(
          ip
              ? t('نشانی IP و شبکه', 'IP and CIDR')
              : t('دامنه‌ها و زیردامنه‌ها', 'Domains and subdomains'),
        ),
        subtitle: Text(
          v.isEmpty
              ? t('موردی اضافه نشده', 'No entries')
              : v.split(',').join(' · '),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.edit_outlined, size: 19),
        onTap: online ? null : () => act(() => directEdit(ip)),
      );
    }

    final applications = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        section(t('مسیریابی برنامه‌ها', 'Per-app routing')),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (final v in AppMode.values)
                ListTile(
                  key: ValueKey('route-${v.name}'),
                  selected: v == m,
                  selectedTileColor: colors.primaryContainer.withValues(
                    alpha: .42,
                  ),
                  leading: Icon(
                    v == AppMode.all
                        ? Icons.apps_rounded
                        : v == AppMode.bypass
                        ? Icons.call_split_rounded
                        : Icons.shield_outlined,
                  ),
                  title: Text(
                    routeLabel(v),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  subtitle: v == AppMode.all
                      ? null
                      : Text(
                          v == AppMode.bypass
                              ? t(
                                  'برنامه‌های انتخابی از تونل خارج می‌شوند.',
                                  'Selected apps connect directly.',
                                )
                              : t(
                                  'بقیهٔ برنامه‌ها مستقیم وصل می‌شوند.',
                                  'Other apps connect directly.',
                                ),
                        ),
                  trailing: Icon(
                    v == m
                        ? Icons.check_circle_rounded
                        : Icons.radio_button_unchecked_rounded,
                    size: 20,
                  ),
                  onTap: online || blocked && v != AppMode.all
                      ? null
                      : () => act(() => chooseApps(v)),
                ),
              if (m != AppMode.all || names.isNotEmpty) ...[
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.checklist_rounded),
                  title: Text(
                    t(
                      'فهرست منتخب‌ها · ${number(names.length)}',
                      'Selected apps · ${names.length}',
                    ),
                  ),
                  subtitle: Text(
                    m == AppMode.all
                        ? t(
                            'فهرست ذخیره شده و غیرفعال است.',
                            'Saved list is inactive.',
                          )
                        : names.join(' · '),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.edit_outlined, size: 19),
                  onTap: !canPick
                      ? null
                      : () => act(
                          () =>
                              chooseApps(m == AppMode.all ? AppMode.bypass : m),
                        ),
                ),
              ],
            ],
          ),
        ),
        if (blocked)
          note(
            t(
              'برای انتخاب برنامه در دسکتاپ، Xray را از تنظیمات خاموش کنید.',
              'Switch off Xray in Settings for desktop app rules.',
            ),
            Icons.info_outline,
          )
        else if (android)
          note(
            t(
              'فهرست برنامه‌ها روی همین دستگاه می‌ماند. مسدودسازی اتصال بدون VPN در اندروید می‌تواند دسترسی مستقیم را ببندد.',
              'App selection stays on this device. Android can block direct connections when blocking traffic outside the VPN.',
            ),
            Icons.privacy_tip_outlined,
          )
        else
          note(
            s['mode'] == 'tun'
                ? t(
                    'در TUN تشخیص با نام فایل اجرایی انجام می‌شود. دسترسی مدیر لازم است.',
                    'TUN matches executable names. Run as administrator.',
                  )
                : t(
                    'فقط ارتباط‌هایی که به پروکسی می‌رسند با نام فرایند بررسی می‌شوند.',
                    'Process rules apply only to connections that reach this proxy.',
                  ),
            Icons.desktop_windows_outlined,
          ),
        if (!android && m == AppMode.only)
          note(
            t(
              'ارتباط‌هایی که فرایندشان شناسایی نشود مسدود می‌شوند.',
              'Connections with no process identity are blocked.',
            ),
            Icons.shield_outlined,
          ),
      ],
    );
    final destinations = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        section(t('مقصدهای مستقیم', 'Direct destinations')),
        Card(
          child: Column(
            children: [
              SwitchListTile(
                title: Text(t('شبکهٔ محلی', 'Local network')),
                subtitle: Text(
                  t('نشانی‌های خصوصی و محلی', 'Private and local IP addresses'),
                ),
                value: s['lan'] == true,
                onChanged: online
                    ? null
                    : (v) => act(() {
                        s['lan'] = v;
                      }),
              ),
              SwitchListTile(
                title: Text(t('دامنه‌های ‎.ir', 'Domains ending in .ir')),
                subtitle: Text(
                  t(
                    'فقط دامنهٔ قابل تشخیص، مستقل از موقعیت سرور',
                    'When the hostname is visible, regardless of server location',
                  ),
                ),
                value: s['iran'] == true,
                onChanged: online
                    ? null
                    : (v) => act(() {
                        s['iran'] = v;
                      }),
              ),
              const Divider(height: 1),
              rule(false),
              rule(true),
            ],
          ),
        ),
        note(
          t(
            'مقصدهای مستقیم بر قانون برنامه‌ها اولویت دارند و با IP واقعی شبکه باز می‌شوند.',
            'Direct destinations take priority over app rules and use your network’s public IP.',
          ),
          Icons.info_outline,
        ),
      ],
    );
    return LayoutBuilder(
      builder: (c, box) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          if (online)
            note(
              t(
                'برای ویرایش ابتدا اتصال را قطع کنید.',
                'Disconnect before editing rules.',
              ),
              Icons.lock_outline,
            ),
          if (ov)
            note(
              android
                  ? t(
                      'در OpenVPN فقط قانون برنامه‌ها اعمال می‌شود.',
                      'OpenVPN supports only the app list here.',
                    )
                  : t(
                      'در OpenVPN Connect، مسیریابی در خود آن برنامه تنظیم می‌شود.',
                      'OpenVPN Connect manages its own routing.',
                    ),
              Icons.info_outline,
            ),
          if (box.maxWidth >= 790)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: applications),
                const SizedBox(width: 18),
                Expanded(child: destinations),
              ],
            )
          else ...[
            applications,
            destinations,
          ],
        ],
      ),
    );
  }
}

class _AppPicker extends StatefulWidget {
  final bool android, windows, fa;
  final List<String> initial;
  final String title;
  const _AppPicker({
    required this.android,
    required this.windows,
    required this.fa,
    required this.initial,
    required this.title,
  });
  @override
  State<_AppPicker> createState() => _AppPickerState();
}

class _AppPickerState extends State<_AppPicker> {
  final input = TextEditingController();
  late final selected = widget.initial.toSet();
  final labels = <String, String>{};
  bool loading = false, failed = false, chosen = false;
  String? error;
  String t(String f, String e) => widget.fa ? f : e;
  @override
  void initState() {
    super.initState();
    if (widget.android) readApps();
  }

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> readApps() async {
    setState(() {
      loading = true;
      failed = false;
    });
    try {
      final apps = await Engine.channel
          .invokeListMethod<dynamic>('apps')
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      for (final entry in apps ?? []) {
        final id = entry['id'] as String;
        if (id != 'org.iranproxy.iranproxy')
          labels[id] = entry['name'] as String;
      }
    } catch (_) {
      failed = true;
    }
    if (mounted) setState(() => loading = false);
  }

  List<String> parseNames(String raw) {
    final entries = widget.android
        ? appList(raw, true).split(',')
        : processList(raw, windows: widget.windows);
    if (entries.isEmpty) throw const FormatException();
    return entries;
  }

  void addName(String raw) {
    try {
      final next = parseNames([...selected, ...parseNames(raw)].join(','));
      setState(() {
        selected
          ..clear()
          ..addAll(next);
        input.clear();
        error = null;
      });
    } on FormatException {
      setState(
        () => error = widget.android
            ? t('شناسهٔ بسته را بررسی کنید.', 'Check the package ID.')
            : t(
                'نام فایل اجرایی را بدون مسیر وارد کنید.',
                'Use the executable name without its path.',
              ),
      );
    }
  }

  Future<void> pickFile() async {
    try {
      final file = await openFile(
        acceptedTypeGroups: [
          const XTypeGroup(label: 'Application', extensions: ['exe']),
        ],
      );
      if (mounted && file != null) {
        if (file.name.contains(separators)) throw const FormatException();
        addName(file.name);
      }
    } catch (_) {
      if (mounted)
        setState(
          () => error = t(
            'فایل قابل انتخاب نیست.',
            'Unable to select this file.',
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = input.text.toLowerCase().trim();
    final entries = <String>{...labels.keys, ...selected}
        .where(
          (id) =>
              (!chosen || selected.contains(id)) &&
              (!widget.android ||
                  id.toLowerCase().contains(q) ||
                  (labels[id] ?? '').toLowerCase().contains(q)),
        )
        .toList();
    final colors = Theme.of(context).colorScheme;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 510, maxHeight: 600),
        child: LayoutBuilder(
          builder: (c, box) {
            final slim = box.maxHeight < 370;
            final content = Column(
              children: [
                if (!slim)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.title,
                            style: Theme.of(c).textTheme.titleMedium,
                          ),
                        ),
                        if (widget.android)
                          IconButton(
                            tooltip: t('بارگیری دوباره', 'Reload'),
                            onPressed: loading ? null : readApps,
                            icon: const Icon(Icons.refresh),
                          ),
                      ],
                    ),
                  ),
                if (failed && !slim)
                  Text(
                    t(
                      'فهرست در دسترس نیست. شناسه را وارد کنید.',
                      'List unavailable. Enter a package ID.',
                    ),
                  ),
                if (loading) const LinearProgressIndicator(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: input,
                          autocorrect: false,
                          enableSuggestions: false,
                          decoration: InputDecoration(
                            isDense: true,
                            errorText: error,
                            errorMaxLines: 2,
                            hintText: widget.android
                                ? t(
                                    'جست‌وجو یا شناسهٔ بسته',
                                    'Search or package ID',
                                  )
                                : widget.windows
                                ? 'firefox.exe'
                                : 'Safari',
                            suffixIcon: IconButton(
                              tooltip: t('افزودن دستی', 'Add manually'),
                              icon: const Icon(Icons.add),
                              onPressed: q.isEmpty
                                  ? null
                                  : () => addName(input.text),
                            ),
                          ),
                          onChanged: (_) => setState(() => error = null),
                          onSubmitted: (v) {
                            if (!widget.android) addName(v);
                          },
                        ),
                      ),
                      if (widget.windows)
                        IconButton(
                          onPressed: pickFile,
                          tooltip: t('انتخاب فایل اجرایی', 'Choose executable'),
                          icon: const Icon(Icons.folder_open),
                        ),
                    ],
                  ),
                ),
                if (widget.android && !slim)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: FilterChip(
                        label: Text(t('فقط منتخب‌ها', 'Show selected')),
                        selected: chosen,
                        onSelected: (v) => setState(() => chosen = v),
                      ),
                    ),
                  ),
                Expanded(
                  child: entries.isEmpty
                      ? Center(
                          child: Text(
                            widget.android
                                ? t('موردی پیدا نشد', 'No matches')
                                : t(
                                    'نام فرایند را اضافه کنید.',
                                    'Add a process name.',
                                  ),
                            textAlign: TextAlign.center,
                          ),
                        )
                      : ListView.builder(
                          itemCount: entries.length,
                          itemBuilder: (c, i) {
                            final id = entries[i];
                            return CheckboxListTile(
                              value: selected.contains(id),
                              title: Text(
                                labels[id] ?? id,
                                overflow: TextOverflow.ellipsis,
                                maxLines: 1,
                              ),
                              subtitle: widget.android
                                  ? Text(
                                      id,
                                      textDirection: TextDirection.ltr,
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 1,
                                      style: TextStyle(
                                        color: colors.onSurfaceVariant,
                                        fontSize: 12,
                                      ),
                                    )
                                  : null,
                              onChanged: (v) => setState(() {
                                if (v == true) {
                                  selected.add(id);
                                } else {
                                  selected.remove(id);
                                }
                              }),
                            );
                          },
                        ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 7,
                  ),
                  child: Wrap(
                    spacing: 6,
                    alignment: WrapAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: Text(t('لغو', 'Cancel')),
                      ),
                      FilledButton(
                        onPressed:
                            selected.isEmpty || !widget.android && q.isNotEmpty
                            ? null
                            : () => Navigator.pop(context, selected.toList()),
                        child: Text(
                          t('ذخیره', 'Save') + ' · ${selected.length}',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
            if (box.maxHeight < 234)
              return SingleChildScrollView(
                child: SizedBox(height: 234, child: content),
              );
            return content;
          },
        ),
      ),
    );
  }
}
