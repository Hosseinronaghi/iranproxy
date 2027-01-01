import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/smart.dart';
import 'package:iranproxy/engine.dart';

void main() {
  test(
    'network selections are independent, missing or unsupported profiles do not fall back',
    () {
      final s = <String, dynamic>{
        'profiles': [
          {'id': 'a'},
          {'id': 'b'},
        ],
        'selected': 'a',
        'doh': true,
      };
      saveNetwork(s, 'wifi');
      s.addAll({'selected': 'b', 'doh': false, 'xray': true});
      saveNetwork(s, 'mobile');
      expect(networkState(s, 'wifi', lite: true)['doh'], true);
      expect(networkState(s, 'mobile', lite: false)['selected'], 'b');
      expect(() => networkState(s, 'mobile', lite: true), throwsStateError);
      expect(() => networkState(s, 'other', lite: true), throwsStateError);
      s['profiles'].removeAt(0);
      expect(() => networkState(s, 'wifi', lite: true), throwsStateError);
      expect(
        macNetwork('interface: en1', 'Hardware Port: Wi-Fi\nDevice: en1\n'),
        'wifi',
      );
    },
  );
  test('domestic list bounded, explicit, merged and validated', () async {
    final s = <String, dynamic>{
      'domains': 'a.test',
      'domestic': '# list\nB.test\n192.0.2.0/24\nB.test',
    };
    expect(routesFor(s).domains, ['a.test']);
    s['iranList'] = true;
    expect(routesFor(s).domains, ['a.test', 'b.test']);
    expect(routesFor(s).networks, ['192.0.2.0/24']);
    for (final item in [
      '',
      '.ir',
      '1.2.3.800',
      '127.0.0.0/1',
      '0.0.0.0/0',
      'a.ir\n' * 513,
      '*',
      'https://invalid.org',
      '2001:db8::1/32',
    ]) {
      expect(() => DomesticList.parse(item), throwsFormatException);
    }
    for (final uri in [
      'http://example.org',
      'https://u:p@example.org',
      'file:///x',
    ]) {
      await expectLater(fetchDomestic(uri), throwsFormatException);
    }
  });
  test(
    'DoH validates question and response, selects a healthy fastest resolver, no plaintext fallback',
    () async {
      final reply =
          [
              ...exampleQuery,
              192,
              12,
              0,
              1,
              0,
              1,
              0,
              0,
              0,
              60,
              0,
              4,
              192,
              0,
              2,
              1,
            ]
            ..[2] = 129
            ..[7] = 1;
      expect(healthyAnswer(reply), true);
      expect(healthyAnswer(reply..[3] = 3), false);
      expect(healthyAnswer(exampleQuery), false);
      expect(
        (await chooseDns((h) async => h == '8.8.8.8' ? 23 : 65)).$1,
        '8.8.8.8',
      );
      expect(
        (await chooseDns(
          (h) async => h == '1.1.1.1' ? 42 : throw FormatException(),
        )).$2,
        42,
      );
      await expectLater(
        chooseDns((_) async => throw FormatException()),
        throwsStateError,
      );
      final out = config({'type': 'direct'}, doh: true, dnsHost: '8.8.8.8');
      expect(out['dns']['servers'].last['detour'], 'proxy');
      expect(out['dns']['servers'].last['server'], '8.8.8.8');
    },
  );
}
