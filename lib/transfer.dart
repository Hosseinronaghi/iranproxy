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

/// IPX1 is the original profiles-only backup. IPX2 additionally carries
/// subscription settings and ownership of cached profiles for offline restore.
Future<String> exportProfiles(
  List profiles,
  String password, {
  List feeds = const [],
}) async {
  final rng = Random.secure();
  final salt = List.generate(16, (_) => rng.nextInt(256));
  final records = [
    for (final p in profiles)
      {
        'name': p['name'],
        'star': p['star'],
        'group': p['group'],
        'source': p['source'],
        if (feeds.isNotEmpty) 'owners': p['owners'] ?? ['local'],
      },
  ];
  final value = feeds.isEmpty
      ? records
      : {
          'profiles': records,
          'feeds': [
            for (final f in feeds)
              {
                for (final key in [
                  'url',
                  'mirrors',
                  'name',
                  'filter',
                  'hours',
                  'agent',
                  'last',
                  'title',
                ])
                  key: f[key],
              },
          ],
        };
  final data = utf8.encode(jsonEncode(value));
  if (data.length > 4194304 ||
      profiles.length > 10000 ||
      feeds.length > 1000 ||
      (profiles.isEmpty && feeds.isEmpty))
    bad();
  final box = await AesGcm.with256bits().encrypt(
    data,
    secretKey: await _derive(password, salt),
  );
  return (feeds.isEmpty ? 'IPX1.' : 'IPX2.') +
      base64Encode([...salt, ...box.concatenation()]);
}

Future<List<J>> importProfiles(String input, String password) async =>
    (await readBackup(input, password)).profiles;

class Backup {
  final List<J> profiles, feeds;
  Backup(this.profiles, this.feeds);
  void apply(J state) {
    final existing = {for (final p in state['profiles']) p['id']: p};
    final known = {for (final f in state['feeds']) f['id']};
    for (final f in feeds) {
      if (known.add(f['id'])) state['feeds'].add(f);
    }
    for (final p in profiles) {
      final ref = existing[p['id']];
      if (ref == null) {
        state['profiles'].add(p);
        existing[p['id']] = p;
      } else {
        final owners = ref['owners'] as List;
        for (final id in p['owners']) {
          if (!owners.contains(id)) owners.add(id);
        }
      }
    }
    merge(state, []);
  }
}

Future<Backup> readBackup(String input, String password) async {
  final v2 = input.startsWith('IPX2.');
  if ((!v2 && !input.startsWith('IPX1.')) || input.length > 5700000) bad();
  final data = base64Decode(input.substring(5));
  if (data.length < 45 || data.length > 4194304 + 44) bad();
  final box = SecretBox.fromConcatenation(
    data.sublist(16),
    nonceLength: 12,
    macLength: 16,
  );
  final bytes = await AesGcm.with256bits().decrypt(
    box,
    secretKey: await _derive(password, data.sublist(0, 16)),
  );
  final value = jsonDecode(utf8.decode(bytes));
  final list = (v2 ? value['profiles'] : value) as List;
  final groups = v2 ? value['feeds'] as List : const [];
  if (list.length > 10000 || groups.length > 1000) bad();
  final feeds = <J>[];
  final keys = {'local'};
  for (final g in groups) {
    final url = feedAddress(g['url']).$1;
    final id = hash(url);
    final hours = (g['hours'] ?? 6) as int;
    final agent = text(g['agent']);
    final last = (g['last'] ?? 0) as int;
    if (!keys.add(id) ||
        hours < 0 ||
        hours > 8760 ||
        last < 0 ||
        last > 253402300799999 ||
        agent.length > 180 ||
        agent.contains(RegExp(r'[^\x20-\x7e]')))
      bad();
    feeds.add({
      'id': id,
      'url': url,
      'mirrors': mirrorLinks(url, g['mirrors'] ?? '').join('\n'),
      'name': cleanTitle(g['name']),
      'title': cleanTitle(g['title']),
      'filter': text(g['filter']),
      'hours': hours,
      'agent': agent,
      'last': last,
      'enabled': false,
    });
  }
  final records = <J>[];
  for (final p in list) {
    final owners = v2
        ? (p['owners'] as List)
              .cast<String>()
              .where(keys.contains)
              .toSet()
              .toList()
        : <String>[];
    if (owners.isEmpty) owners.add('local');
    records.add({
      ...parse(p['source']).$1.single,
      'name': p['name'] as String,
      'group': p['group'] as String?,
      'star': p['star'] as bool,
      'owners': owners,
    });
  }
  return Backup(records, feeds);
}
