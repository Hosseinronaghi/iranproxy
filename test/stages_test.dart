import 'package:iranproxy/engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/add.dart';
import 'package:iranproxy/profiles.dart';

void main() {
  test('TCP estimates count failures and avoid ranking UDP', () {
    final p = <String, dynamic>{};
    recordProbes(p, [20, -1, 30]);
    expect(p['jitter'], 10);
    expect(p['failure'], 33);
    final before = p['score'];
    recordProbes(p, [20, 20, 20]);
    expect(p['score'], lessThan(before));
    recordProbes(p, []);
    expect(p['ms'], -1);
  });
  test('speed check refuses offline and plaintext', () async {
    await expectLater(
      downloadTest(Engine(), Uri.parse('http://invalid.test')),
      throwsFormatException,
    );
  });

  test('android allow list fails closed when empty and removes self', () {
    expect(appList('a.test, a.test,org.iranproxy.iranproxy', true), 'a.test');
    expect(
      () => appList('org.iranproxy.iranproxy', true),
      throwsFormatException,
    );
    expect(() => appList('not a package', false), throwsFormatException);
  });
  test('schedule skips disabled and deferred feeds', () {
    final rows = <Map<String, dynamic>>[
      {'hours': 0, 'last': 0},
      {'hours': 1, 'last': 0, 'retry': 4000000},
      {'hours': 1, 'last': 1},
    ];
    expect(nextFeed(rows, 3600001), same(rows.last));
    expect(nextFeed(rows, 3500000), isNull);
  });
  test('Clash grpc service', () {
    expect(
      clash({
        'name': 'x',
        'type': 'vless',
        'server': 'host',
        'port': 443,
        'network': 'grpc',
        'grpc-opts': {'grpc-service-name': 'abc'},
      })['out']['transport']['service_name'],
      'abc',
    );
  });

  test('manual profiles round trip through importer', () {
    for (final type in [
      'socks',
      'http',
      'vless',
      'vmess',
      'trojan',
      'shadowsocks',
      'hysteria2',
      'tuic',
      'anytls',
    ]) {
      final item = parse(
        compose(type, {
          'host': 'test.example',
          'port': '443',
          'uuid': 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
          'cipher': 'aes-256-gcm',
          'password': 'abc',
        }, false),
      ).$1.single;
      expect(item['out']['type'], type);
    }
    expect(
      () => compose('vless', {'host': 'a', 'port': '80000'}, true),
      throwsFormatException,
    );
  });
  test(
    'TCP results sort last for unsupported or unreachable servers and cancellation is bounded',
    () async {
      final items = <Map<String, dynamic>>[
        {'ms': -1, 'name': 'B'},
        {'name': 'A'},
        {'ms': 120, 'name': 'C', 'score': 130},
        {'ms': 100, 'name': 'D', 'score': 170},
      ];
      items.sort((a, b) => compareServers(a, b, 'ms'));
      expect(items.first['name'], 'D');
      items.sort((a, b) => compareServers(a, b, 'score'));
      expect(items.first['name'], 'C');
      expect(items.last['name'], 'B');
      var count = 0;
      await probe(
        List.generate(
          120,
          (_) => <String, dynamic>{
            'out': {'type': 'tuic'},
          },
        ),
        cancelled: () => count >= 5,
        progress: (value) => count = value,
      );
      expect(count, 5);
    },
  );
}
