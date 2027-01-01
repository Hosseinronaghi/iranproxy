part of 'main.dart';

extension _WindowsPage on _AppState {
  Widget desktop(
    BuildContext c,
    BoxConstraints box,
    List<String> labels,
    List<IconData> icons,
  ) {
    final colors = Theme.of(c).colorScheme;
    final compact = box.maxWidth < 940;
    final dark = Theme.of(c).brightness == Brightness.dark;
    final routes = [t('نمای کلی', 'Overview'), ...labels.skip(1)];
    final rail = Material(
      color: const Color(0xff0a2c31),
      child: SizedBox(
        width: compact ? 74 : 218,
        child: Column(
          children: [
            Padding(
              padding: EdgeInsets.symmetric(
                vertical: compact ? 17 : 25,
                horizontal: compact ? 8 : 20,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.asset(
                      'assets/dove.png',
                      width: 43,
                      height: 43,
                      filterQuality: FilterQuality.high,
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(width: 12),
                    const Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          'IranProxy',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Divider(indent: 18, endIndent: 18, color: Colors.white12),
            Expanded(
              child: ListView(
                padding: EdgeInsets.symmetric(
                  vertical: 18,
                  horizontal: compact ? 10 : 13,
                ),
                children: [
                  for (int i = 0; i < routes.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: Tooltip(
                        message: '${routes[i]}   Ctrl+${i + 1}',
                        child: Semantics(
                          selected: page == i,
                          button: true,
                          label: compact ? routes[i] : null,
                          child: Material(
                            color: i == page ? lime : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: () => go(i),
                              hoverColor: Colors.white10,
                              child: Padding(
                                padding: EdgeInsets.symmetric(
                                  vertical: 13,
                                  horizontal: compact ? 4 : 14,
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      i == 0
                                          ? Icons.space_dashboard_outlined
                                          : icons[i],
                                      size: 21,
                                      color: i == page
                                          ? petrol
                                          : const Color(0xffbdd4d6),
                                    ),
                                    if (!compact) ...[
                                      const SizedBox(width: 13),
                                      Expanded(
                                        child: Text(
                                          routes[i],
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: i == page
                                                ? FontWeight.bold
                                                : FontWeight.w500,
                                            color: i == page
                                                ? petrol
                                                : const Color(0xffe1f2f1),
                                          ),
                                        ),
                                      ),
                                      if (i == 1 || i == 2)
                                        Text(
                                          number(
                                            i == 1
                                                ? list.length
                                                : s['feeds'].length,
                                          ),
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: i == page
                                                ? petrol
                                                : const Color(0xffbad4d3),
                                          ),
                                        ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (!compact && box.maxHeight > 500)
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          online
                              ? Icons.shield_outlined
                              : Icons.shield_moon_outlined,
                          size: 19,
                          color: online ? lime : const Color(0xffafcccb),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            online
                                ? engine.blocked
                                      ? t('مسدود', 'Blocked')
                                      : t('متصل', 'Connected')
                                : t('قطع', 'Disconnected'),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(color: Colors.white12),
                    const SizedBox(height: 16),
                    Text(
                      'Windows  ·  ${widget.lite ? 'Lite' : 'Full'}  ·  1.3.0+17',
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xffafcccb),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
    const digits = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
    ];
    return Focus(
      autofocus: true,
      canRequestFocus: !locked,
      onKeyEvent: (node, event) {
        if (event is! KeyDownEvent ||
            busy ||
            locked ||
            ModalRoute.of(c)?.isCurrent != true ||
            !HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isAltPressed ||
            HardwareKeyboard.instance.isShiftPressed)
          return KeyEventResult.ignored;
        final key = event.logicalKey;
        final digit = digits.indexOf(key);
        if (digit >= 0) {
          go(digit);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.keyF) {
          openSearch();
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.keyV &&
            !online &&
            FocusManager.instance.primaryFocus != searchNode &&
            FocusManager.instance.primaryFocus?.context
                    ?.findAncestorWidgetOfExactType<EditableText>() ==
                null) {
          act(() => import('paste'));
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              rail,
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1450),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: compact ? 3 : 14,
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: EdgeInsets.fromLTRB(
                              17,
                              compact ? 10 : 18,
                              10,
                              compact ? 8 : 13,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    routes[page],
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: compact ? 21 : 25,
                                      color: colors.onSurface,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (!online)
                                  IconButton(
                                    icon: const Icon(
                                      Icons.content_paste_rounded,
                                    ),
                                    tooltip: t(
                                      'ورود از کلیپ‌بورد · Ctrl+V',
                                      'Paste · Ctrl+V',
                                    ),
                                    onPressed: busy
                                        ? null
                                        : () => act(() => import('paste')),
                                  ),
                                IconButton(
                                  tooltip: t('تغییر ظاهر', 'Change theme'),
                                  onPressed: busy
                                      ? null
                                      : () => act(() {
                                          s['theme'] = dark ? 1 : 2;
                                        }),
                                  icon: Icon(
                                    dark
                                        ? Icons.light_mode_outlined
                                        : Icons.dark_mode_outlined,
                                  ),
                                ),
                                ...headerActions(),
                              ],
                            ),
                          ),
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
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget windowsHome(
    BuildContext c,
    double width,
    String action,
    String status,
    String mode,
    String duration,
    Widget data,
    bool auto,
    bool external,
  ) {
    final colors = Theme.of(c).colorScheme;
    final row = activeRow;
    final wide = width >= 800;
    final empty = row == null;
    final name = auto
        ? smartName ?? t('انتخاب خودکار', 'Automatic selection')
        : row?['name'] ??
              t('اولین سرور را اضافه کنید', 'Add your first server');
    final items = <J>[
      if (row != null) row,
      ...list.where((v) => v != row && v['star'] == true).take(4).cast<J>(),
      ...list.where((v) => v != row && v['star'] != true).take(4).cast<J>(),
    ].take(4);
    final shortMode = external
        ? 'OpenVPN Connect'
        : s['mode'] == 'tun'
        ? 'Windows TUN'
        : s['mode'] == 'system'
        ? t('پروکسی سیستم', 'System proxy')
        : t('پروکسی محلی', 'Local proxy');
    final hero = Container(
      key: const ValueKey('windows-overview'),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: AlignmentDirectional.centerStart,
          end: AlignmentDirectional.centerEnd,
          colors: [
            const Color(0xff092e35),
            online ? const Color(0xff08745f) : const Color(0xff15555a),
          ],
        ),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: _StreamLines(fa)),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(
              horizontal: wide ? 28 : 20,
              vertical: 24,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.circle,
                            size: 9,
                            color: online ? lime : const Color(0xffacc7cc),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              online
                                  ? '$status    ${number(duration)}'
                                  : status,
                              style: const TextStyle(
                                color: Color(0xffd0e8e3),
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: wide ? 30 : 23,
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        [
                          if (row != null && !auto)
                            row['out']['type'].toString().toUpperCase(),
                          shortMode,
                          if (!external && s['mode'] != 'tun') '127.0.0.1:2080',
                        ].join('   ·   '),
                        style: const TextStyle(
                          color: Color(0xffc7e4e0),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 18),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: lime,
                    foregroundColor: petrol,
                    minimumSize: Size(wide ? 157 : 115, 50),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 16,
                    ),
                  ),
                  onPressed: busy
                      ? null
                      : () => act(
                          empty && !online ? () => import('manual') : connect,
                        ),
                  icon: Icon(
                    empty
                        ? Icons.add
                        : external
                        ? Icons.open_in_new
                        : Icons.power_settings_new_rounded,
                  ),
                  label: Text(
                    action,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    final quick = Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      t('انتخاب سریع', 'Quick select'),
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => go(1),
                    child: Text(t('همهٔ سرورها', 'All servers')),
                  ),
                ],
              ),
            ),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 25),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 9,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: online
                          ? null
                          : () => act(() => import('paste')),
                      icon: const Icon(Icons.content_paste),
                      label: Text(t('چسباندن', 'Paste')),
                    ),
                    OutlinedButton.icon(
                      onPressed: online
                          ? null
                          : () => act(() => import('file')),
                      icon: const Icon(Icons.file_open_outlined),
                      label: Text(t('باز کردن فایل', 'Open file')),
                    ),
                    OutlinedButton.icon(
                      onPressed: online ? null : () => act(() => editFeed()),
                      icon: const Icon(Icons.rss_feed),
                      label: Text(t('اشتراک جدید', 'New feed')),
                    ),
                  ],
                ),
              ),
            for (final v in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Material(
                  color: v == row && !auto
                      ? colors.primaryContainer.withValues(alpha: .62)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: online ? null : () => selectServer(v),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 13,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            v == row && !auto
                                ? Icons.check_circle
                                : Icons.radio_button_unchecked_rounded,
                            size: 19,
                            color: v == row && !auto
                                ? colors.primary
                                : colors.outline,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              v['name'],
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ),
                          Text(
                            v['out']['type'].toString().toUpperCase(),
                            style: TextStyle(
                              fontSize: 12,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 12),
                          delayLabel(v, colors),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    final summary = Card(
      child: Row(
        children: [
          Expanded(
            child: ListTile(
              leading: const Icon(Icons.call_split_rounded),
              title: Text(t('مسیریابی', 'Bypass')),
              subtitle: Text(
                routeSummary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => go(3),
            ),
          ),
          if (wide) ...[
            const SizedBox(height: 40, child: VerticalDivider()),
            Expanded(
              child: ListTile(
                leading: const Icon(Icons.rss_feed),
                title: Text(t('اشتراک‌ها', 'Feeds')),
                subtitle: Text(
                  t(
                    '${number(s['feeds'].length)} اشتراک',
                    '${s['feeds'].length} subscriptions',
                  ),
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => go(2),
              ),
            ),
          ],
          Expanded(
            child: ListTile(
              leading: const Icon(Icons.memory_rounded),
              title: Text(t('هستهٔ اتصال', 'Connection core')),
              subtitle: Text(
                external
                    ? 'OpenVPN Connect'
                    : s['xray'] == true && row?['out']['type'] != 'ssh'
                    ? 'Xray'
                    : 'sing-box',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => go(4),
            ),
          ),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        hero,
        const SizedBox(height: 16),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 6, child: quick),
              const SizedBox(width: 16),
              Expanded(flex: 5, child: data),
            ],
          )
        else ...[
          quick,
          const SizedBox(height: 14),
          data,
        ],
        const SizedBox(height: 16),
        summary,
      ],
    );
  }

  Widget serverRow(J? v) {
    final colors = Theme.of(ui).colorScheme;
    final chosen = v != null && v['id'] == s['selected'] && s['pool'] != true;
    final title = v == null;
    Widget cell(String value, {int weight = 1}) => Expanded(
      flex: weight,
      child: Text(
        value,
        style: TextStyle(
          fontSize: title ? 12 : 14,
          fontWeight: weight > 1 ? FontWeight.w700 : FontWeight.w500,
          color: title ? colors.onSurfaceVariant : colors.onSurface,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 2),
      child: Material(
        borderRadius: BorderRadius.circular(9),
        clipBehavior: Clip.antiAlias,
        color: title
            ? Colors.transparent
            : chosen
            ? colors.primaryContainer
            : colors.surface,
        child: InkWell(
          onTap: v == null || online ? null : () => selectServer(v),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  child: v == null
                      ? null
                      : IconButton(
                          tooltip: t('ستاره', 'Favorite'),
                          icon: Icon(
                            v['star']
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            color: v['star'] ? colors.primary : colors.outline,
                          ),
                          onPressed: () => act(() {
                            v['star'] = !v['star'];
                          }),
                        ),
                ),
                const SizedBox(width: 6),
                cell(v == null ? t('سرور', 'Server') : v['name'], weight: 2),
                cell(
                  v == null
                      ? t('پروتکل', 'Protocol')
                      : v['out']['type'].toString().toUpperCase(),
                ),
                cell(v == null ? t('پوشه', 'Folder') : v['group'] ?? '—'),
                cell(
                  v == null
                      ? t('خطای TCP', 'TCP loss')
                      : v['failure'] == null
                      ? '—'
                      : '${number(v['failure'])}%',
                ),
                v == null
                    ? SizedBox(
                        width: 72,
                        child: Text(
                          t('تأخیر', 'Latency'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      )
                    : delayLabel(v, colors),
                SizedBox(
                  width: 24,
                  child: chosen
                      ? Icon(
                          Icons.check_circle,
                          size: 18,
                          color: colors.primary,
                        )
                      : null,
                ),
                SizedBox(width: 44, child: v == null ? null : profileMenu(v)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget delayLabel(J p, ColorScheme colors) {
    final ms = p['failure'] == null && p['ms'] == -1 ? null : p['ms'] as int?;
    return SizedBox(
      width: 72,
      child: Text(
        ms == null
            ? '—'
            : ms > 0
            ? '${number(ms)} ms'
            : t('ناموفق', 'Failed'),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: ms == null
              ? colors.onSurfaceVariant
              : ms > 0
              ? colors.primary
              : colors.error,
        ),
      ),
    );
  }
}

class _StreamLines extends CustomPainter {
  final bool rtl;
  const _StreamLines(this.rtl);
  @override
  void paint(Canvas canvas, Size size) {
    if (rtl) {
      canvas.translate(size.width, 0);
      canvas.scale(-1, 1);
    }
    final w = size.width, h = size.height;
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (int i = 0; i < 26; i++) {
      final d = i / 25;
      final p = Path()
        ..moveTo(.18 * w, h * 1.1)
        ..cubicTo(
          .48 * w,
          h * (1.15 - d * .85),
          .56 * w,
          h * (d - .46),
          w * 1.08,
          h * (.04 + 1.10 * d),
        );
      ink.color = mint.withValues(alpha: .1 + .15 * d);
      canvas.drawPath(p, ink);
    }
  }

  @override
  bool shouldRepaint(_StreamLines old) => old.rtl != rtl;
}
