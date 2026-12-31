import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/engine.dart';
import 'package:iranproxy/profiles.dart';

void main() {
  const uuid = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
  for (final x in [true, false]) {
    for (final u in [
      'http://test:pass@127.0.0.1:8080',
      'socks5://127.0.0.1:1080',
      'vless://$uuid@host.test:443?security=tls&type=ws&path=%2F',
      'trojan://token@host.test:443',
      'ss://aes-128-gcm:key@host.test:443',
      'vmess://${base64Encode(utf8.encode(jsonEncode({'id': uuid, 'add': 'host.test', 'port': 443, 'net': 'tcp'})))}',
      if (!x) 'hy2://test@host.test:443',
    ]) {
      final key = x ? 'XR' : 'SB';
      test('$key validates ${u.split(":").first}', () async {
        final out = link(u)['out'];
        final proc = await Process.start(
          Platform.environment[key]!,
          x
              ? ['run', '-test', '-c', 'stdin:', '-format', 'json']
              : ['check', '-c', 'stdin'],
        );
        proc.stdin.write(
          jsonEncode(
            x
                ? xconfig(out, 24000, 'test')
                : config(
                    out,
                    mode: 'tun',
                    password: 'test',
                    doh: true,
                    api: 'abc',
                    lan: true,
                    iran: true,
                  ),
          ),
        );
        await proc.stdin.close();
        final logs = await Future.wait(
          [proc.stdout, proc.stderr].map((s) => utf8.decoder.bind(s).join()),
        );
        expect(await proc.exitCode, 0, reason: logs.join());
      }, skip: Platform.environment[key] == null);
    }
  }
}
