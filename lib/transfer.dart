import 'dart:convert';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'profiles.dart';
import 'vault.dart';

Future<SecretKey> _derive(String password, List<int> salt) async {
  if (password.length < 12) bad();
  return Argon2id(
    parallelism: 1,
    memory: 19456,
    iterations: 2,
    hashLength: 32,
  ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
}

Future<String> exportProfiles(List profiles, String password) async {
  final rng = Random.secure();
  final salt = List.generate(16, (_) => rng.nextInt(256));
  final data = utf8.encode(
    jsonEncode([
      for (final p in profiles)
        {
          'name': p['name'],
          'star': p['star'],
          'group': p['group'],
          'source': p['source'],
        },
    ]),
  );
  if (data.length > 4194304 || profiles.isEmpty) bad();
  final box = await AesGcm.with256bits().encrypt(
    data,
    secretKey: await _derive(password, salt),
  );
  return 'IPX1.' + base64Encode([...salt, ...box.concatenation()]);
}

Future<List<J>> importProfiles(String input, String password) async {
  if (!input.startsWith('IPX1.') || input.length > 5700000) bad();
  final data = base64Decode(input.substring(5));
  final box = SecretBox.fromConcatenation(
    data.sublist(16),
    nonceLength: 12,
    macLength: 16,
  );
  final bytes = await AesGcm.with256bits().decrypt(
    box,
    secretKey: await _derive(password, data.sublist(0, 16)),
  );
  final list = jsonDecode(utf8.decode(bytes)) as List;
  if (list.length > 10000) bad();
  return [
    for (final p in list)
      {
        ...parse(p['source']).$1.single,
        'name': p['name'] as String,
        'group': p['group'] as String?,
        'star': p['star'] as bool,
      },
  ];
}
