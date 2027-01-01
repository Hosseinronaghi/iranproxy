import 'dart:io';
import 'package:iranproxy/ovpn.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/profiles.dart';

void main() {
  test(
    'stale OpenVPN transfers are cleaned without deleting live or unrelated files',
    () async {
      final root = await Directory.systemTemp.createTemp('handoff-test');
      addTearDown(() => root.delete(recursive: true));
      for (final name in ['transfer-old', 'transfer-active', 'unrelated']) {
        final dir = await Directory('${root.path}/$name').create();
        final f = await File(
          '${dir.path}/IranProxy.ovpn',
        ).writeAsString('test');
        if (name != 'transfer-active')
          await f.setLastModified(
            DateTime.now().subtract(const Duration(minutes: 3)),
          );
      }
      await cleanImports(folder: root);
      expect(await Directory('${root.path}/transfer-old').exists(), false);
      for (final entry in ['transfer-active', 'unrelated']) {
        expect(await File('${root.path}/$entry/IranProxy.ovpn').exists(), true);
      }
    },
  );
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
