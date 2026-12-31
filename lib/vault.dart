import 'dart:convert';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

typedef J = Map<String, dynamic>;

class Vault {
  final Database db;
  final SecretKey key;
  final cipher = AesGcm.with256bits();
  Vault(this.db, this.key) {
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
    if (rows.isEmpty)
      return {
        'profiles': [],
        'feeds': [],
        'lang': 'fa',
        'mode': 'local',
        'theme': 0,
        'history': {},
      };
    final box = SecretBox.fromConcatenation(
      rows.first['box'],
      nonceLength: 12,
      macLength: 16,
    );
    return jsonDecode(utf8.decode(await cipher.decrypt(box, secretKey: key)));
  }

  Future<void> save(J data) async {
    final box = await cipher.encrypt(
      utf8.encode(jsonEncode(data)),
      secretKey: key,
    );
    db.execute('INSERT OR REPLACE INTO state VALUES(1,?)', [
      box.concatenation(),
    ]);
  }
}
