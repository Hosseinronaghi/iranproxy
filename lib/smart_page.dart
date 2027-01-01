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
    if (s['perNetwork'] != true) return {...s};
    currentNetwork = await detectNetwork().timeout(
      const Duration(seconds: 6),
      onTimeout: () => 'other',
    );
    return networkState(s, currentNetwork, lite: widget.lite);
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

  Widget smartSettings(
    bool x,
  ) => settingGroup(Icons.auto_awesome_rounded, t('اتصال هوشمند', 'Smart connection'), [
    SwitchListTile(
      title: const Text('Smart Connect'),
      subtitle: Text(
        t(
          '۲ تا ۲۰ ستاره‌دار بر اساس تأخیر، نوسان و موفقیت اتصال HTTPS به Google و Cloudflare. جایگزین انتخاب دوره‌ای و سرور واسط می‌شود.',
          'Rank 2–20 favorites by HTTPS success, latency and jitter via Google and Cloudflare. Replaces URL Test and first hop.',
        ),
      ),
      value: s['smart'] == true,
      onChanged: online || x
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
    if (s['smart'] == true)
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
      value: s['smartDns'] == true,
      onChanged: online || x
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
