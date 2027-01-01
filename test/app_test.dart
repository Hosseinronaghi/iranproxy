import 'package:flutter/services.dart';
import 'package:iranproxy/transfer.dart';
import 'package:iranproxy/engine.dart';
import 'dart:ffi' show DynamicLibrary;
import 'package:sqlite3/open.dart';
import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:iranproxy/main.dart';
import 'package:iranproxy/vault.dart';
import 'package:iranproxy/profiles.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Vault vault;
  open.overrideFor(
    OperatingSystem.linux,
    () => DynamicLibrary.open('libsqlite3.so.0'),
  );
  setUp(() async {
    vault = Vault(
      sqlite3.openInMemory(),
      await AesGcm.with256bits().newSecretKey(),
    );
  });
  tearDown(() {
    vault.db.dispose();
  });
  const link1 = 'socks5://user:secret@example.test:8888#Test';
  test('password protected export and recovery', () async {
    const key = 'private-passphrase';
    final data = await exportProfiles(parse(link1).$1, key);
    expect(data, isNot(contains('secret')));
    expect((await importProfiles(data, key)).single['source'], link1);
    await expectLater(
      importProfiles(data, 'wrong-passphrase'),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
  }, timeout: const Timeout(Duration(minutes: 2)));
  test(
    'batch operations preserve unmatched profiles and repair selection',
    () async {
      final s = await vault.load();
      merge(s, parse('$link1\nhttp://test.invalid:8080').$1);
      final one = s['profiles'].take(1).toList();
      bulk(s, one, 'folder', folder: 'A');
      expect(s['profiles'].first['group'], 'A');
      bulk(s, one, 'remove');
      expect(s['selected'], s['profiles'].single['id']);
    },
  );
  test('direct domains normalized and validated', () {
    expect(directDomains('Example.org, example.org'), ['example.org']);
    expect(() => directDomains('*.org'), throwsFormatException);
    expect(() => directDomains('https://example.org'), throwsFormatException);
  });
  test('encrypted persistence and tamper detection', () async {
    final s = await vault.load();
    merge(s, parse(link1).$1);
    await vault.save(s);
    expect((await vault.load())['profiles'].single['source'], link1);
    final box = vault.db.select('select box from state').first['box'];
    expect(latin1.decode(box), isNot(contains('secret')));
    box[0] ^= 1;
    vault.db.execute('update state set box=?', [box]);
    await expectLater(
      vault.load(),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
  });
  test('merge preserves favorite and shared ownership', () async {
    final s = await vault.load();
    merge(s, parse(link1).$1, feed: 'a');
    final p = s['profiles'].first;
    p['star'] = true;
    merge(s, parse(link1).$1, feed: 'b');
    merge(s, [], feed: 'a');
    expect(p['owners'], ['b']);
    merge(s, [], feed: 'b');
    expect(s['profiles'].single['star'], true);
  });
  test('base64, deduplication and mixed invalid input', () {
    final (items, bad) = parse(
      base64Encode(utf8.encode('$link1\n$link1\nnot-a-profile')),
    );
    expect(items.length, 1);
    expect(bad, 1);
  });
  test('reject unsafe outbound fields and invalid ports', () {
    for (final v in [
      'http://local:0',
      'ss://broken',
      '{"type":"ssh","server":"a","server_port":22,"private_key_path":"/tmp/key"}',
      'vless://abc@test:80?type=unknown',
    ]) {
      expect(() => parse(v), throwsFormatException);
    }
  });
  test('clash yaml', () {
    expect(
      parse(
        'proxies:\n  - {name: one, type: socks5, server: host.test, port: 1080}',
      ).$1.single['name'],
      'one',
    );
  });
  testWidgets(
    'Lite disables a previously selected Xray engine and hides the switch',
    (tester) async {
      final s = await vault.load();
      s['lang'] = 'en';
      s['xray'] = true;
      await tester.pumpWidget(App(vault, s, lite: true));
      await tester.pumpAndSettle();
      expect(s['xray'], false);
      await tester.tap(find.text('Settings').first);
      await tester.pumpAndSettle();
      expect(find.text('Xray'), findsNothing);
      expect(find.textContaining('Lite · sing-box'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('compact subscriptions tab selects just the provider group', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 740);
    addTearDown(tester.view.reset);
    final s = await vault.load();
    s['lang'] = 'en';
    s['feeds'] = [
      <String, dynamic>{
        'id': 'x',
        'url': 'https://example.test/secret',
        'name': 'Blue',
        'usage': {'total': 500, 'download': 200},
        'last': 1000,
      },
    ];
    merge(s, parse(link1).$1, feed: 'x');
    merge(s, parse('socks://local.test:1080#Local').$1);
    await tester.pumpWidget(App(vault, s));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Feeds').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('secret'), findsNothing);
    await tester.ensureVisible(find.text('View 1 servers'));
    await tester.tap(find.text('View 1 servers'));
    await tester.pumpAndSettle();
    expect(find.text('Test'), findsOneWidget);
    expect(find.text('Local'), findsNothing);
    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('Local'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  for (final width in [320.0, 360.0, 800.0, 1150.0]) {
    testWidgets('RTL and English navigation $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 740);
      addTearDown(tester.view.reset);
      final s = await vault.load();
      merge(s, parse(link1).$1);
      await tester.pumpWidget(App(vault, s));
      await tester.pumpAndSettle();
      expect(find.text('IranProxy'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.add_circle_outline));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ساخت سرور'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('سرور جدید'), findsOneWidget);
      await tester.tap(find.text('لغو'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('سرورها').first);
      await tester.pumpAndSettle();
      expect(find.text('Test'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.language));
      await tester.pumpAndSettle();
      expect(find.text('Servers'), findsWidgets);
      await tester.tap(find.text('Settings').first);
      await tester.pumpAndSettle();
      expect(find.text('Xray'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });
  }
  testWidgets(
    'Android app list stays local, filtered selections persist and can be disabled',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(340, 740);
      addTearDown(tester.view.reset);
      final state = await vault.load();
      state['lang'] = 'en';
      int calls = 0;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(Engine.channel, (call) async {
        expect(call.method, 'apps');
        calls++;
        return [
          {'id': 'com.demo.mail', 'name': 'Mail'},
          {'id': 'org.iranproxy.iranproxy', 'name': 'Self'},
          {'id': 'com.demo.maps', 'name': 'Map'},
        ];
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(Engine.channel, null),
      );
      await tester.pumpWidget(
        App(vault, state, platform: TargetPlatform.android),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bypass').first);
      await tester.pumpAndSettle();
      expect(calls, 0);
      await tester.tap(find.byKey(const ValueKey('route-only')));
      await tester.pumpAndSettle();
      expect(find.text('Self'), findsNothing);
      expect(find.text('Mail'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'maps');
      await tester.pumpAndSettle();
      expect(find.text('Mail'), findsNothing);
      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save · 1'));
      await tester.pumpAndSettle();
      expect(state['allow'], true);
      expect(state['exclude'], 'com.demo.maps');
      expect((await vault.load())['appMode'], 'only');
      await tester.tap(find.byKey(const ValueKey('route-all')));
      await tester.pumpAndSettle();
      expect(
        AppRoutes.fromState(state, android: true, windows: false).enabled,
        false,
      );
      expect(state['exclude'], 'com.demo.maps');
      await tester.tap(find.byKey(const ValueKey('route-bypass')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(state['appMode'], 'all');
      expect(calls, 2);
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final windows in [true, false]) {
    testWidgets(
      'Desktop per-app picker validates names and keeps previous choice on cancel $windows',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(1160, 780);
        addTearDown(tester.view.reset);
        final state = await vault.load();
        state['lang'] = 'en';
        await tester.pumpWidget(
          App(
            vault,
            state,
            platform: windows ? TargetPlatform.windows : TargetPlatform.macOS,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bypass').first);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('route-bypass')));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), '*.exe');
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Add manually'));
        await tester.pumpAndSettle();
        expect(find.textContaining('without its path'), findsOneWidget);
        final process = windows ? 'Mail.exe' : 'Mail';
        await tester.enterText(find.byType(TextField), process);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Add manually'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save · 1'));
        await tester.pumpAndSettle();
        expect(state['processMode'], 'bypass');
        expect(state['processes'], process);
        await tester.tap(find.byKey(const ValueKey('route-only')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(state['processMode'], 'bypass');
        await tester.pumpWidget(const SizedBox());
      },
    );
  }
  testWidgets(
    'Windows workspace collapses its rail and handles keyboard navigation and search',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1160, 750);
      addTearDown(tester.view.reset);
      final state = await vault.load();
      state['lang'] = 'en';
      merge(state, parse('$link1\nsocks5://example.test:1080#Other').$1);
      await tester.pumpWidget(
        App(vault, state, platform: TargetPlatform.windows),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('windows-overview')), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      Future<void> ctrl(LogicalKeyboardKey key) async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(key);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
      }

      await ctrl(LogicalKeyboardKey.keyF);
      expect(find.text('Protocol'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).focusNode?.hasFocus,
        true,
      );
      await tester.enterText(find.byType(TextFormField), 'no-such-profile');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      expect(find.text('Other'), findsOneWidget);
      await tester.tap(find.text('Other'));
      await tester.pumpAndSettle();
      expect(state['selected'], state['profiles'].last['id']);
      tester.view.physicalSize = const Size(700, 442);
      await tester.pumpAndSettle();
      expect(find.text('IranProxy'), findsNothing);
      for (final key in [
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit4,
        LogicalKeyboardKey.digit5,
        LogicalKeyboardKey.digit1,
      ]) {
        await ctrl(key);
        expect(tester.takeException(), isNull);
      }
      expect(find.byKey(const ValueKey('windows-overview')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'Farsi direct IP rule editor corrects invalid CIDR without losing the draft',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(370, 797);
      addTearDown(tester.view.reset);
      final s = await vault.load();
      s['theme'] = 2;
      await tester.pumpWidget(App(vault, s, platform: TargetPlatform.android));
      await tester.pumpAndSettle();
      await tester.tap(find.text('مسیریابی').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('نشانی IP و شبکه'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('نشانی IP و شبکه'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '192.0.2.1/24');
      await tester.tap(find.text('ذخیره'));
      await tester.pumpAndSettle();
      expect(find.textContaining('ابتدای شبکه'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField),
        '192.0.2.0/24،2001:db8::1',
      );
      await tester.tap(find.text('ذخیره'));
      await tester.pumpAndSettle();
      expect((await vault.load())['networks'], '192.0.2.0/24,2001:db8::1/128');
      await tester.pumpWidget(const SizedBox());
    },
  );

  test(
    'encrypted subscription backup restores cached owners offline and leaves existing settings alone',
    () async {
      const url = 'https://sub.example.test/private_token';
      final id = hash(url);
      final original = await vault.load();
      original['feeds'].add(<String, dynamic>{
        'id': id,
        'url': url,
        'name': 'Provider',
        'hours': 12,
        'enabled': true,
        'last': 5000,
      });
      merge(original, parse(link1).$1, feed: id);
      merge(original, parse('socks://other.test:8080').$1);
      const key = 'backup-fixture-password';
      final data = await exportProfiles(
        original['profiles'],
        key,
        feeds: original['feeds'],
      );
      expect(data, startsWith('IPX2.'));
      expect(data, isNot(contains('private_token')));
      final restored = await readBackup(data, key);
      final target = await vault.load();
      restored.apply(target);
      expect(target['feeds'].single['url'], url);
      expect(target['feeds'].single['enabled'], false);
      expect(target['profiles'].first['owners'], [id]);
      expect(target['profiles'].last['owners'], ['local']);
      expect(target['selected'], isNotNull);
      target['feeds'].single['name'] = 'Do not overwrite';
      restored.apply(target);
      expect(target['feeds'].single['name'], 'Do not overwrite');
      expect(target['profiles'].length, 2);
      expect(target['profiles'].first['owners'], [id]);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
