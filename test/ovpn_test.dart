import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/profiles.dart';

void main() {
  for (final protocol in ['tcp-client', 'udp', 'udp6']) {
    test('OpenVPN $protocol', () {
      final f = parse(
        'client\ndev tun\nproto $protocol\nremote test.example 443\nauth-user-pass\n<ca>\ntest\n</ca>',
      ).$1.single;
      expect(f['out']['protocol'], protocol.startsWith('tcp') ? 'TCP' : 'UDP');
      expect(f['out']['auth'], true);
    });
  }
  test('reject external hooks, filesystem references and malformed blocks', () {
    for (final item in [
      'script-security 2',
      'up program',
      'auth-user-pass secret',
      'config file',
      '<cert>',
      'plugin path',
    ]) {
      expect(
        () => parse('remote test.example 443\n<ca>\nexample\n</ca>\n$item'),
        throwsFormatException,
      );
    }
  });
}
