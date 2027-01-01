part of 'main.dart';

extension SmartSettings on _AppState {
  String networkName(String kind) => switch (kind) {
    'wifi' => t('وای‌فای', 'Wi-Fi'),
    'mobile' => t('اینترنت همراه', 'Mobile'),
    'ethernet' => t('کابلی', 'Ethernet'),
    _ => t('سایر شبکه‌ها', 'Other networks'),
  };
  Future<J> connectionPlan() async {
    dnsResult = null;
    currentNetwork = 'other';
    final base = android ? androidPlan(s) : {...s};
    if (base['perNetwork'] != true) return base;
    currentNetwork = await detectNetwork().timeout(
      const Duration(seconds: 6),
      onTimeout: () => 'other',
    );
    return networkState(base, currentNetwork, lite: widget.lite);
  }

  Future<void> domesticEditor(bool update) async {
    final initial = s['domestic'] ?? sampleIran;
    final value = await prompt(
      update
          ? t('نشانی HTTPS فهرست معتبر', 'Trusted HTTPS list URL')
          : t('دامنه یا شبکه، هر کدام در یک خط', 'Domain or CIDR per line'),
      initial: update ? s['domesticUrl'] ?? '' : initial,
      lines: update ? 2 : 8,
    );
    if (value == null) return;
    final next = update
        ? await fetchDomestic(value)
        : DomesticList.parse(value);
    if (!await confirm(
      t(
            'این مقصدها و زیردامنه‌هایشان IP واقعی شما را می‌بینند. فهرست جایگزین شود؟',
            'These destinations and subdomains see your real IP. Replace the list?',
          ) +
          '\n\n' +
          next.text,
    ))
      return;
    if (update) s['domesticUrl'] = value;
    s['domestic'] = next.text;
  }

  Future<void> diagnose() async {
    if (diagnosing) return;
    diagnosisBusy(true);
    final epoch = session.generation;
    final wasOnline = online;
    final result = <String>[];
    try {
      final net = await detectNetwork().timeout(
        const Duration(seconds: 6),
        onTimeout: () => 'other',
      );
      result.add(networkName(net));
      if (!wasOnline) {
        if (plan['perNetwork'] == true) {
          try {
            networkState(s, net, lite: widget.lite);
            result.add(
              t('پروفایل شبکه آماده است', 'Network profile available'),
            );
          } catch (_) {
            result.add(
              t(
                'پروفایل این شبکه را دوباره ذخیره کنید',
                'Save this network profile again',
              ),
            );
          }
        }
        if (!android) {
          for (final port in [2080, 2091]) {
            final used = await listening(port);
            result.add(
              '${number(port)} · ${used ? t('اشغال', 'Busy') : t('آزاد', 'Available')}',
            );
          }
        }
        if (selected == null)
          result.add(t('ابتدا سرور اضافه کنید', 'Add a server first'));
        if (engine.guardLost)
          result.add(
            t('محافظ به‌طور غیرمنتظره متوقف شد', 'Guard exited unexpectedly'),
          );
        if (engine.restoreFailed)
          result.add(
            t('پروکسی ویندوز بازیابی نشد', 'Windows proxy was not restored'),
          );
        result.add(
          t('آزمون مسیر به اتصال نیاز دارد', 'Connect to test the route'),
        );
      } else if (engine.blocked) {
        result.add(
          t(
            'هسته از دسترس خارج شده و مسیر تحت پوشش مسدود است. برای خروج، قطع را بزنید.',
            'Backend stopped. Covered traffic is blocked until you disconnect.',
          ),
        );
      } else if (engine.ovpn.attached) {
        result.add(
          t(
            'وضعیت OpenVPN را در سیستم بررسی کنید',
            'Check OpenVPN status in the system',
          ),
        );
      } else {
        final port = engine.localPort;
        if (port != null) {
          final ready = await socksReady(
            port,
            auth: engine.localPassword != null,
          );
          result.add(
            ready
                ? t('پروکسی محلی آماده است', 'Local proxy ready')
                : t('پروکسی محلی پاسخ نداد', 'Local proxy did not respond'),
          );
        }
        if (engine.secret != null && session.current(epoch)) {
          final samples = await Future.wait(
            checkUrls.map((u) async {
              final uri = Uri.parse(u);
              try {
                final delay = await tunnelDelay(engine, uri);
                return '${uri.host} · ${number(delay)} ms';
              } on TimeoutException {
                return '${uri.host} · ${t('پایان مهلت', 'Timed out')}';
              } catch (_) {
                return '${uri.host} · ${t('مسیر پاسخ نداد', 'Route failed')}';
              }
            }),
          );
          result.addAll(samples);
        } else {
          result.add(
            t(
              'آزمون HTTPS در این جلسه در دسترس نیست',
              'HTTPS probe unavailable for this session',
            ),
          );
        }
      }
      if (mounted && epoch == session.generation && wasOnline == online) {
        diagnostic = result;
      }
    } finally {
      diagnosisBusy(false);
    }
  }

  Widget diagnostics() => ExpansionTile(
    title: Text(t('عیب‌یابی اتصال', 'Connection diagnostics')),
    leading: const Icon(Icons.monitor_heart_outlined),
    children: [
      if (online && plan['perNetwork'] == true)
        ListTile(title: Text(networkName(currentNetwork))),
      if (online && dnsResult != null)
        ListTile(
          title: const Text('Smart DNS'),
          subtitle: Text('${dnsResult!.$1} · ${number(dnsResult!.$2)} ms'),
        ),
      if (online && monitor != null)
        ListTile(
          title: Text(
            monitor!.selectionFailed
                ? t('تعویض مسیر ناموفق بود', 'Route switch failed')
                : smartName ?? 'Smart Connect',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            t(
              'مسیرهای پاسخ‌گو در آخرین بررسی ${number(monitor!.healthy)} از ${number(monitor!.rows.length)} · شکست پی‌درپی ${number(monitor!.misses)} · تغییر مسیر ${number(monitor!.switches)}',
              'Last scan ${monitor!.healthy}/${monitor!.rows.length} reachable · ${monitor!.misses} consecutive misses · ${monitor!.switches} switches',
            ),
          ),
        ),
      ListTile(
        title: Text(t('آزمون اتصال', 'Run checks')),
        subtitle: Text(
          t(
            'در اتصال sing-box، دو مقصد Google و Cloudflare از داخل مسیر بررسی می‌شوند.',
            'When connected via sing-box, test Google and Cloudflare through the route.',
          ),
        ),
        onTap: diagnosing ? null : diagnose,
        trailing: const Icon(Icons.play_arrow_rounded),
      ),
      if (diagnosing) const LinearProgressIndicator(),
      if (diagnostic.isNotEmpty)
        ListTile(title: SelectableText(diagnostic.join('\n'))),
      for (final item in issues.take(3)) ListTile(subtitle: Text(item)),
    ],
  );

  Widget smartSettings(
    bool x,
  ) => settingGroup(Icons.auto_awesome_rounded, t('اتصال هوشمند', 'Smart connection'), [
    diagnostics(),
    SwitchListTile(
      title: const Text('Kill Switch'),
      value: s['kill'] == true,
      subtitle: Text(
        android
            ? t(
                'با توقف هسته، مسیر VPN تا قطع دستی بسته می‌ماند. برای پوشش بیشتر تنظیمات VPN سیستم را بررسی کنید.',
                'Hold VPN routes on core failure until manual stop. Check Android VPN settings for OS protection.',
              )
            : t(
                'فقط مسیرهای پروکسی یا TUN را هنگام توقف هسته مسدود می‌کند. بسته شدن خود محافظ و ترافیک خارج از مسیر پوشش ندارند.',
                'Block covered proxy or TUN traffic on backend failure. Traffic outside this route and guard failure are not covered.',
              ),
      ),
      onChanged: online
          ? null
          : (v) => act(() {
              s['kill'] = v;
            }),
    ),
    SwitchListTile(
      title: const Text('Smart Connect'),
      subtitle: Text(
        t(
          '۲ تا ۲۰ ستاره‌دار بر اساس تأخیر، نوسان و موفقیت اتصال HTTPS به Google و Cloudflare. جایگزین انتخاب دوره‌ای و سرور واسط می‌شود.',
          'Rank 2–20 favorites by HTTPS success, latency and jitter via Google and Cloudflare. Replaces URL Test and first hop.',
        ),
      ),
      value: !classic && s['smart'] == true,
      onChanged: online || x || classic
          ? null
          : (v) => act(() {
              s['smart'] = v;
              s['pool'] = v;
              if (v) {
                s.remove('via');
              } else {
                s['failover'] = false;
              }
            }),
    ),
    if (!classic && s['smart'] == true)
      SwitchListTile(
        title: const Text('Smart Failover'),
        subtitle: Text(
          t(
            'هر ۴۵ ثانیه، تغییر مسیر پس از دو بار شکست هر دو آزمون. قطع دستی همیشه اولویت دارد.',
            'Check every 45 seconds. Switch after both targets fail twice. Manual stop takes priority.',
          ),
        ),
        value: s['failover'] == true,
        onChanged: online
            ? null
            : (v) => act(() {
                s['failover'] = v;
              }),
      ),
    if (!classic)
      ExpansionTile(
      leading: const Icon(Icons.wifi_rounded),
      title: Text(t('پروفایل شبکه', 'Network profiles')),
      subtitle: Text(
        s['perNetwork'] == true
            ? t('فعال در شروع اتصال دستی', 'Applied on manual connect')
            : t('وای‌فای، موبایل و کابل', 'Wi-Fi, mobile and Ethernet'),
      ),
      children: [
        toggle(
          'perNetwork',
          'اعمال تنظیمات ذخیره‌شده برای نوع شبکه',
          'Apply saved settings for this network type',
        ),
        ListTile(
          subtitle: Text(
            t(
              'سرور، هسته، انتخاب خودکار و DNS فعلی را برای هر شبکه ذخیره کنید. اگر پروفایل موجود نباشد اتصال متوقف می‌شود.',
              'Save the current server, core, auto-selection and DNS per network. Missing profiles prevent connection.',
            ),
          ),
        ),
        for (final k in networkKinds)
          ListTile(
            title: Text(networkName(k)),
            subtitle: Text(
              s['presets']?[k] == null
                  ? t('ذخیره نشده', 'Not saved')
                  : list
                            .where(
                              (p) => p['id'] == s['presets'][k]['selected'],
                            )
                            .firstOrNull?['name'] ??
                        t('سرور حذف شده', 'Missing server'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: t('ذخیرهٔ تنظیمات فعلی', 'Save current settings'),
                  onPressed: online || selected == null
                      ? null
                      : () => act(() => saveNetwork(s, k)),
                  icon: const Icon(Icons.save_outlined),
                ),
                if (s['presets']?[k] != null)
                  IconButton(
                    tooltip: t('حذف پروفایل شبکه', 'Forget network settings'),
                    onPressed: online
                        ? null
                        : () => act(() {
                            s['presets'].remove(k);
                          }),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
          ),
      ],
    ),
    SwitchListTile(
      title: const Text('Smart DNS'),
      subtitle: Text(
        t(
          'پیش از اتصال، سرعت پاسخ مستقیم Cloudflare و Google به example.org سنجیده می‌شود. DNS تونل از HTTPS استفاده می‌کند.',
          'Before connecting, time direct example.org checks to Cloudflare and Google. Tunnel DNS uses HTTPS.',
        ),
      ),
      value: !classic && s['smartDns'] == true,
      onChanged: online || x || classic
          ? null
          : (v) => act(() {
              s['smartDns'] = v;
              if (v) {
                s['doh'] = true;
                s['resolver'] = 'https';
              }
            }),
    ),
    ExpansionTile(
      leading: const Icon(Icons.call_split_rounded),
      title: const Text('Iran Direct'),
      subtitle: Text(
        t(
          'مقصدهای منتخب با IP واقعی شما',
          'Selected destinations see your real IP',
        ),
      ),
      children: [
        SwitchListTile(
          title: Text(t('اتصال مستقیم به فهرست', 'Use direct list')),
          value: s['iranList'] == true,
          onChanged: online
              ? null
              : (v) => act(() async {
                  if (v &&
                      !await confirm(
                        t(
                              'اتصال مستقیم برای این مقصدها فعال شود؟',
                              'Enable direct connections for these destinations?',
                            ) +
                            '\n\n' +
                            (s['domestic'] ?? sampleIran),
                      ))
                    return;
                  s['iranList'] = v;
                }),
        ),
        ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: Text(t('ویرایش فهرست', 'Edit list')),
          onTap: online ? null : () => act(() => domesticEditor(false)),
        ),
        ListTile(
          leading: const Icon(Icons.refresh),
          title: Text(t('دریافت و بازبینی فهرست', 'Fetch and review list')),
          onTap: online ? null : () => act(() => domesticEditor(true)),
        ),
      ],
    ),
  ]);
}
