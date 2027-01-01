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
  for (final os in [
    TargetPlatform.android,
    TargetPlatform.windows,
    TargetPlatform.macOS,
  ]) {
    for (final lite in [true, false]) {
      testWidgets('smart controls ${os.name} ${lite ? 'Lite' : 'Full'}', (
        tester,
      ) async {
        final vault = Vault(
          sqlite3.openInMemory(),
          await AesGcm.with256bits().newSecretKey(),
        );
        addTearDown(() => vault.db.dispose());
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = Size(
          os == TargetPlatform.android ? 320 : 1160,
          780,
        );
        addTearDown(tester.view.reset);
        final s = await vault.load();
        s['lang'] = lite ? 'fa' : 'en';
        merge(
          s,
          parse(
            'socks5://example.org:8080#Demo01\nsocks5://example.com:8080#Demo02',
          ).$1,
        );
        for (final v in s['profiles']) v['star'] = true;
        await tester.pumpWidget(App(vault, s, platform: os, lite: lite));
        await tester.pumpAndSettle();
        await tester.tap(find.text(lite ? 'تنظیمات' : 'Settings').first);
        await tester.pumpAndSettle();
        Future<void> tap(String title) async {
          final item = find.text(title);
          for (int i = 0; i < 14 && item.evaluate().isEmpty; i++) {
            await tester.drag(
              find.byType(ListView).last,
              const Offset(0, -300),
            );
            await tester.pumpAndSettle();
          }
          expect(item, findsWidgets, reason: title);
          await tester.ensureVisible(item.first);
          await tester.pumpAndSettle();
          await tester.tap(item.first);
          await tester.pumpAndSettle();
        }

        if (os == TargetPlatform.android) {
          await tap(lite ? 'پیشرفته' : 'Advanced');
          expect(s['classicAndroid'], false);
          await tap(lite ? 'کلاسیک' : 'Classic');
          expect(s['classicAndroid'], true);
          await tap(lite ? 'پیشرفته' : 'Advanced');
        }
        await tap('Kill Switch');
        expect(s['kill'], true);
        await tap('Smart Connect');
        await tap('Smart Failover');
        expect(s['failover'], true);
        expect(s['pool'], true);
        await tap(lite ? 'پروفایل شبکه' : 'Network profiles');
        final save = find.byIcon(Icons.save_outlined).first;
        await tester.ensureVisible(save);
        await tester.pumpAndSettle();
        await tester.tap(save);
        await tester.pumpAndSettle();
        expect(s['presets']['wifi']['smart'], true);
        await tap('Smart DNS');
        expect(s['doh'], true);
        await tap('Iran Direct');
        await tap(lite ? 'اتصال مستقیم به فهرست' : 'Use direct list');
        expect(find.textContaining('shaparak.ir'), findsOneWidget);
        await tester.tap(find.text(lite ? 'لغو' : 'Cancel'));
        await tester.pumpAndSettle();
        expect(s['iranList'], isNot(true));
        expect((await vault.load())['smartDns'], true);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
