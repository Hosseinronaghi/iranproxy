import 'dart:convert';
import 'dart:ffi' show DynamicLibrary;
import 'dart:io';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/vault.dart';
import 'package:sqlite3/open.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  open.overrideFor(
    OperatingSystem.linux,
    () => DynamicLibrary.open('libsqlite3.so.0'),
  );
  if (Platform.isWindows &&
      Platform.environment['PORTABLE_SQLITE_DLL'] != null) {
    open.overrideFor(
      OperatingSystem.windows,
      () => DynamicLibrary.open(Platform.environment['PORTABLE_SQLITE_DLL']!),
    );
  }
  late Directory root;
  const pass = 'demo password 17';
  const next = 'رمز جدید و طولانی برای آزمون';
  J fixture() => Vault.defaults()
    ..addAll({
      'profiles': [
        {
          'id': 'one',
          'source': 'ssh://secret-test:private@host.invalid:22',
          'star': true,
          'owners': ['feed01'],
        },
      ],
      'feeds': [
        {
          'id': 'feed01',
          'url': 'https://example.test/hidden99',
          'mirrors': 'https://example.net/private',
        },
      ],
      'lang': 'fa',
      'theme': 2,
      'selected': 'one',
      'lock': true,
      'xray': true,
      'presets': {
        'wifi': {'selected': 'one'},
      },
      'sshPins': {'key': 'pin99'},
      'processes': 'calc.exe',
      'totals': {'one': 54321},
      'auto': true,
      'iranList': true,
    });
  setUp(() async {
    root = await Directory.systemTemp.createTemp('ip-data-');
  });
  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });
  test(
    'portable flags are explicit for both editions, installers stay separate',
    () async {
      final data = await Directory('${root.path}/data').create();
      final marker = File('${data.path}/edition.txt');
      await expectLater(WindowsEdition.read(root), throwsStateError);
      for (final name in ['lite', 'full', 'portable-full', 'portable-lite']) {
        await marker.writeAsString('$name\r\n');
        final e = await WindowsEdition.read(root);
        expect(e.portable, name.startsWith('portable-'));
        expect(e.lite, name.endsWith('lite'));
      }
      await marker.writeAsString('oops');
      await expectLater(WindowsEdition.read(root), throwsStateError);
    },
  );
  test(
    'move encrypted state to a different drive path, use the other edition, wrong password never resets',
    () async {
      final original = await Directory('${root.path}/PC A').create();
      final target = await Directory('${root.path}/رایانه دوم ۲').create();
      await Directory('${original.path}/data').create();
      await File(
        '${original.path}/data/edition.txt',
      ).writeAsString('portable-full');
      expect((await WindowsEdition.read(original)).portable, true);
      final v = await PortableVault.create(original, pass, initial: fixture());
      final state = await v.load();
      final saves = <Future<void>>[];
      for (var i = 1; i <= 5; i++) {
        state['index'] = i;
        saves.add(v.save(state));
      }
      await Future.wait(saves);
      expect((await v.load())['index'], 5);
      v.db.dispose();
      final file = PortableVault.database(original);
      final bytes = await file.readAsBytes();
      for (final secret in [
        pass,
        'secret-test',
        'hidden99',
        'pin99',
        'calc.exe',
      ]) {
        expect(latin1.decode(bytes), isNot(contains(secret)));
      }
      expect(await PortableVault.location(original).list().length, 1);
      await PortableVault.location(target).create();
      await Directory('${target.path}/data').create();
      await File(
        '${target.path}/data/edition.txt',
      ).writeAsString('portable-lite');
      expect((await WindowsEdition.read(target)).lite, true);
      final copy = await file.copy(PortableVault.database(target).path);
      await original.delete(recursive: true);
      await expectLater(
        PortableVault.unlock(target, 'invalid password'),
        throwsA(PortableFailure.invalid),
      );
      await expectLater(
        PortableVault.create(target, pass),
        throwsA(PortableFailure.exists),
      );
      expect(await copy.readAsBytes(), bytes);
      final moved = await PortableVault.unlock(target, pass);
      expect(await moved.load(), state);
      moved.db.dispose();
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
  test(
    'password changes re-encrypt all data and retain queued writes',
    () async {
      final v = await PortableVault.create(root, pass, initial: fixture());
      await expectLater(
        v.changePassword('short', next),
        throwsA(PortableFailure.invalid),
      );
      final data = await v.load()
        ..['theme'] = 1;
      await Future.wait([v.changePassword(pass, next), v.save(data)]);
      v.db.dispose();
      await expectLater(
        PortableVault.unlock(root, pass),
        throwsA(PortableFailure.invalid),
      );
      final moved = await PortableVault.unlock(root, next);
      expect(await moved.load(), data);
      moved.db.dispose();
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
  test(
    'migration respects previous device lock and does not change original',
    () async {
      final legacy = Vault(
        sqlite3.openInMemory(),
        await AesGcm.with256bits().newSecretKey(),
      );
      await legacy.save(fixture());
      final before = legacy.db.select('SELECT box FROM state').single['box'];
      await expectLater(
        readPreviousProfile(legacy.db, legacy.key, () async => false),
        throwsA(PortableFailure.locked),
      );
      final data = await readPreviousProfile(
        legacy.db,
        legacy.key,
        () async => true,
      );
      expect(data, fixture());
      expect(legacy.db.select('SELECT box FROM state').single['box'], before);
      legacy.db.dispose();
    },
  );
  test(
    'concurrent unlock cannot take ownership and corrupt state is never reset',
    () async {
      final v = await PortableVault.create(root, pass, initial: fixture());
      await expectLater(PortableVault.unlock(root, pass), throwsA(anything));
      expect(await v.load(), fixture());
      v.db.execute('UPDATE state SET box = zeroblob(80) WHERE id=1');
      v.db.dispose();
      final file = PortableVault.database(root);
      final bytes = await file.readAsBytes();
      await expectLater(
        PortableVault.unlock(root, pass),
        throwsA(PortableFailure.invalid),
      );
      expect(await file.readAsBytes(), bytes);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
  test('empty, damaged or missing storage is not silently replaced', () async {
    await expectLater(
      PortableVault.unlock(root, pass),
      throwsA(PortableFailure.missing),
    );
    await expectLater(
      PortableVault.create(root, 'short'),
      throwsA(PortableFailure.password),
    );
    expect(await PortableVault.exists(root), isFalse);
    await PortableVault.location(root).create();
    final file = await PortableVault.database(root).create();
    await expectLater(
      PortableVault.unlock(root, pass),
      throwsA(PortableFailure.invalid),
    );
    await file.writeAsString('invalid file');
    await expectLater(PortableVault.unlock(root, pass), throwsA(anything));
    expect(await file.readAsString(), 'invalid file');
  });
}
