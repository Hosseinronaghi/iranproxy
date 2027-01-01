part of 'vault.dart';

/// Resolved only from the executable directory. Never use the process cwd.
class WindowsEdition {
  final bool portable, lite;
  const WindowsEdition(this.portable, this.lite);
  static Future<WindowsEdition> read(Directory root) async {
    final file = File('${root.path}/data/edition.txt');
    final kind = await FileSystemEntity.type(file.path, followLinks: false);
    if (kind != FileSystemEntityType.file) throw StateError('Missing edition');
    return switch ((await file.readAsString()).trim()) {
      'full' => const WindowsEdition(false, false),
      'lite' => const WindowsEdition(false, true),
      'portable-full' => const WindowsEdition(true, false),
      'portable-lite' => const WindowsEdition(true, true),
      _ => throw StateError('Invalid edition'),
    };
  }
}

enum PortableFailure {
  missing,
  legacy,
  locked,
  invalid,
  password,
  storage,
  exists,
}

/// Read an existing profile without creating, changing or deleting anything.
Future<J> readInstalledState({
  required Future<bool> Function() authorize,
}) async {
  try {
    final path =
        '${(await getApplicationSupportDirectory()).path}/iranproxy.sqlite';
    if (!await File(path).exists()) throw PortableFailure.missing;
    final raw = await const FlutterSecureStorage().read(
      key: 'iranproxy.state.v1',
    );
    if (raw == null) throw PortableFailure.legacy;
    final source = sqlite3.open(path, mode: OpenMode.readOnly);
    try {
      return await readPreviousProfile(
        source,
        SecretKey(base64Decode(raw)),
        authorize,
      );
    } finally {
      source.dispose();
    }
  } on PortableFailure {
    rethrow;
  } catch (_) {
    throw PortableFailure.legacy;
  }
}

Future<J> readPreviousProfile(
  Database source,
  SecretKey key,
  Future<bool> Function() authorize,
) async {
  final data = await PortableVault._decode(source, key);
  if (data['lock'] == true && !await authorize()) throw PortableFailure.locked;
  return data;
}

class PortableVault extends Vault {
  final Directory directory;
  List<int> _salt;
  PortableVault._(Database db, SecretKey key, this.directory, this._salt)
    : super(db, key);
  static Directory location(Directory root) =>
      Directory('${root.path}/UserData');
  static File database(Directory root) =>
      File('${location(root).path}/iranproxy.sqlite');
  static Future<bool> exists(Directory root) async {
    final folder = await FileSystemEntity.type(
      location(root).path,
      followLinks: false,
    );
    if (folder == FileSystemEntityType.notFound) return false;
    if (folder != FileSystemEntityType.directory) throw PortableFailure.storage;
    final path = database(root).path;
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type != FileSystemEntityType.file &&
        type != FileSystemEntityType.notFound)
      throw PortableFailure.storage;
    for (final suffix in ['-journal', '-shm', '-wal']) {
      final side = await FileSystemEntity.type(
        '$path$suffix',
        followLinks: false,
      );
      if (side != FileSystemEntityType.notFound &&
          (side != FileSystemEntityType.file ||
              type != FileSystemEntityType.file))
        throw PortableFailure.storage;
    }
    return type == FileSystemEntityType.file;
  }

  static List<int> _newSalt() {
    final random = Random.secure();
    return List.generate(16, (_) => random.nextInt(256));
  }

  static Future<SecretKey> _derive(String password, List<int> salt) async {
    if (password.trim().runes.length < 12) throw PortableFailure.password;
    final material = await Isolate.run(() async {
      final k = await Argon2id(
        parallelism: 1,
        memory: 19456,
        iterations: 2,
        hashLength: 32,
      ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
      return k.extractBytes();
    });
    return SecretKey(material);
  }

  static Future<J> _decode(Database db, SecretKey key) async {
    final rows = db.select('SELECT box FROM state WHERE id=1');
    if (rows.length != 1) throw PortableFailure.invalid;
    final bytes = rows.first['box'] as List<int>;
    final data = jsonDecode(
      utf8.decode(
        await AesGcm.with256bits().decrypt(
          SecretBox.fromConcatenation(bytes, nonceLength: 12, macLength: 16),
          secretKey: key,
        ),
      ),
    );
    if (data is! J ||
        data['profiles'] is! List ||
        data['feeds'] is! List ||
        data['history'] is! Map)
      throw PortableFailure.invalid;
    return data;
  }

  // An exclusive rollback-journal connection keeps other writers out while
  // unlocked. There is only one persistent file after a clean close.
  static Database _acquire(String path) {
    final db = sqlite3.open(path, mode: OpenMode.readWrite);
    try {
      db.execute('PRAGMA trusted_schema=OFF');
      db.execute('PRAGMA temp_store=MEMORY');
      db.execute('PRAGMA synchronous=FULL');
      db.execute('PRAGMA locking_mode=EXCLUSIVE');
      db.execute('PRAGMA journal_mode=DELETE');
      db.execute('BEGIN EXCLUSIVE');
      db.execute('COMMIT');
      return db;
    } catch (_) {
      db.dispose();
      rethrow;
    }
  }

  static Future<PortableVault> create(
    Directory root,
    String password, {
    J? initial,
  }) async {
    if (await exists(root)) throw PortableFailure.exists;
    final salt = _newSalt();
    final key = await _derive(password, salt);
    final folder = location(root);
    await folder.create();
    if (await exists(root)) throw PortableFailure.exists;
    final file = database(root);
    await file.create(exclusive: true);
    Database? db;
    try {
      db = _acquire(file.path);
      final v = PortableVault._(db, key, folder, salt);
      db.execute('BEGIN IMMEDIATE');
      db.execute(
        'CREATE TABLE portable (id INTEGER PRIMARY KEY CHECK(id=1),version INTEGER NOT NULL,salt BLOB NOT NULL)',
      );
      db.execute('INSERT INTO portable VALUES (1,1,?)', [
        Uint8List.fromList(salt),
      ]);
      await v.save(initial ?? Vault.defaults());
      await _decode(db, key);
      db.execute('COMMIT');
      return v;
    } catch (_) {
      db?.dispose();
      // This call exclusively created the file. Never remove an existing vault.
      if (await file.exists() && await file.length() == 0) await file.delete();
      rethrow;
    }
  }

  static Future<PortableVault> unlock(Directory root, String password) async {
    if (!await exists(root)) throw PortableFailure.missing;
    final file = database(root);
    if (await file.length() == 0) throw PortableFailure.invalid;
    final db = _acquire(file.path);
    try {
      final meta = db
          .select('SELECT version,salt FROM portable WHERE id=1')
          .single;
      final salt = meta['salt'] as List<int>;
      if (meta['version'] != 1 || salt.length != 16)
        throw PortableFailure.invalid;
      final key = await _derive(password, salt);
      await _decode(db, key);
      return PortableVault._(db, key, location(root), salt);
    } catch (_) {
      db.dispose();
      throw PortableFailure.invalid;
    }
  }

  @override
  Future<J> load() => _decode(db, key);

  Future<bool> matches(String password) async {
    try {
      await _decode(db, await _derive(password, _salt));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> changePassword(String current, String next) => _enqueue(
    () async {
      if (!await matches(current)) throw PortableFailure.invalid;
      final salt = _newSalt();
      final newKey = await _derive(next, salt);
      final data = await load();
      final box = await cipher.encrypt(
        utf8.encode(jsonEncode(data)),
        secretKey: newKey,
      );
      db.execute('BEGIN IMMEDIATE');
      try {
        db.execute('UPDATE portable SET salt=? WHERE id=1', [
          Uint8List.fromList(salt),
        ]);
        db.execute('UPDATE state SET box=? WHERE id=1', [box.concatenation()]);
        await _decode(db, newKey);
        db.execute('COMMIT');
      } catch (_) {
        db.execute('ROLLBACK');
        rethrow;
      }
      _key = newKey;
      _salt = salt;
    },
  );
}
