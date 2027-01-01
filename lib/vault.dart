import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

part 'portable.dart';

typedef J = Map<String, dynamic>;

class Vault {
  final Database db;
  SecretKey _key;
  SecretKey get key => _key;
  Future<void>? _tail;
  Future<void> _enqueue(Future<void> Function() task) {
    final result = _tail?.then((_) => task()) ?? Future<void>.sync(task);
    final queue = result.catchError((Object _) {});
    _tail = queue;
    queue.whenComplete(() {
      if (identical(_tail, queue)) _tail = null;
    });
    return result;
  }

  final cipher = AesGcm.with256bits();
  Vault(this.db, this._key) {
    db.execute(
      'CREATE TABLE IF NOT EXISTS state(id INTEGER PRIMARY KEY, box BLOB NOT NULL)',
    );
  }
  static Future<Vault> open() async {
    const store = FlutterSecureStorage();
    const id = 'iranproxy.state.v1';
    final dir = await getApplicationSupportDirectory();
    final db = sqlite3.open('${dir.path}/iranproxy.sqlite');
    try {
      var value = await store.read(key: id);
      if (value == null) {
        if (db
            .select("SELECT name FROM sqlite_master WHERE name='state'")
            .isNotEmpty)
          throw StateError('Missing key');
        value = base64Encode(
          await (await AesGcm.with256bits().newSecretKey()).extractBytes(),
        );
        await store.write(key: id, value: value);
      }
      return Vault(db, SecretKey(base64Decode(value)));
    } catch (_) {
      db.dispose();
      rethrow;
    }
  }

  Future<J> load() async {
    final rows = db.select('SELECT box FROM state WHERE id=1');
    if (rows.isEmpty) return defaults();
    final box = SecretBox.fromConcatenation(
      rows.first['box'],
      nonceLength: 12,
      macLength: 16,
    );
    return jsonDecode(utf8.decode(await cipher.decrypt(box, secretKey: key)));
  }

  static J defaults() => {
    'profiles': [],
    'feeds': [],
    'lang': 'fa',
    'mode': 'local',
    'theme': 0,
    'history': {},
  };

  Future<void> save(J data) {
    final snapshot = utf8.encode(jsonEncode(data));
    return _enqueue(() async {
      final box = await cipher.encrypt(snapshot, secretKey: key);
      try {
        db.execute('INSERT OR REPLACE INTO state VALUES(1,?)', [
          box.concatenation(),
        ]);
      } on SqliteException {
        if (this is PortableVault) throw PortableFailure.storage;
        rethrow;
      }
    });
  }
}
