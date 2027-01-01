import 'package:iranproxy/engine.dart';
import 'dart:ffi' show DynamicLibrary;
import 'package:sqlite3/open.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:iranproxy/main.dart';
import 'package:iranproxy/vault.dart';
import 'package:iranproxy/profiles.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  open.overrideFor(
    OperatingSystem.linux,
    () => DynamicLibrary.open('libsqlite3.so.0'),
  );
  for (final size in [
    const Size(320, 600),
    const Size(360, 680),
    const Size(720, 412),
    const Size(640, 360),
    const Size(1200, 820),
  ]) {
    testWidgets('Keyboard visibility at $size', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final v = Vault(
        sqlite3.openInMemory(),
        await AesGcm.with256bits().newSecretKey(),
      );
      final s = await v.load();
      s['lang'] = 'en';
      s['feeds'].add(<String, dynamic>{
        'url': 'https://example.test/hidden',
        'id': 'sample',
        'name': 'Demo',
        'last': 1230000,
      });
      merge(s, parse('socks5://host.test:1080#Demo').$1, feed: 'sample');
      final desktop = size.width > 800;
      final mock =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      mock.setMockMethodCallHandler(
        Engine.channel,
        (call) async => [
          {'id': 'org.test.demo', 'name': 'Demo'},
        ],
      );
      addTearDown(() => mock.setMockMethodCallHandler(Engine.channel, null));
      await tester.pumpWidget(
        App(
          v,
          s,
          platform: desktop ? TargetPlatform.windows : TargetPlatform.android,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Servers').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'demo');
      if (!desktop)
        tester.view.viewInsets = FakeViewPadding(bottom: size.height * .47);
      await tester.pumpAndSettle();
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bypass').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('route-only')));
      await tester.pumpAndSettle();
      if (!desktop)
        tester.view.viewInsets = FakeViewPadding(bottom: size.height * .47);
      await tester.pumpAndSettle();
      expect(find.text('Cancel'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      v.db.dispose();
    });
  }
}
