import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/add.dart';
import 'package:iranproxy/profiles.dart';

void main() {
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
}
