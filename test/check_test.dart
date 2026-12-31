import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/engine.dart';
import 'package:iranproxy/profiles.dart';

void main() {
  test('WireGuard endpoint config', () async {
    final source =
        '[Interface]\nAddress = 10.0.0.5/32\nPrivateKey = ${base64Encode(List.filled(32, 1))}\n[Peer]\nPublicKey = ${base64Encode(List.filled(32, 2))}\nAllowedIPs = 0.0.0.0/0\nEndpoint = 192.0.2.10:51820';
    final out = parse(source).$1.single['out'];
    final proc = await Process.start(Platform.environment['SB']!, [
      'check',
      '-c',
      'stdin',
    ]);
    proc.stdin.write(jsonEncode(config(out)));
    await proc.stdin.close();
    final logs = await utf8.decoder.bind(proc.stderr).join();
    expect(await proc.exitCode, 0, reason: logs);
  }, skip: Platform.environment['SB'] == null);
  test('two-hop configuration and loop rejection', () async {
    final a = link('socks5://example.test:3210')['out'],
        b = link('http://host.test:8080')['out'];
    expect(() => config(a, via: a), throwsFormatException);
    await preflight(
      Platform.environment['SB']!,
      false,
      jsonEncode(config(a, via: b)),
    );
  }, skip: Platform.environment['SB'] == null);
  for (final dns in ['tls', 'quic']) {
    test('sing-box DNS $dns', () async {
      await preflight(
        Platform.environment['SB']!,
        false,
        jsonEncode(
          config(
            link('socks://test.example:1080')['out'],
            doh: true,
            resolver: dns,
          ),
        ),
      );
    }, skip: Platform.environment['SB'] == null);
  }
  const uuid = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
  for (final x in [true, false]) {
    for (final u in [
      'http://test:pass@127.0.0.1:8080',
      'socks5://127.0.0.1:1080',
      'vless://$uuid@host.test:443?security=tls&type=ws&path=%2F',
      'trojan://token@host.test:443',
      'ss://aes-128-gcm:key@host.test:443',
      'vmess://${base64Encode(utf8.encode(jsonEncode({'id': uuid, 'add': 'host.test', 'port': 443, 'net': 'tcp'})))}',
      if (x) 'vless://$uuid@host.test:443?security=tls&type=xhttp&path=%2F',
      if (!x) 'tuic://$uuid:token@host.test:443',
      if (!x) 'anytls://token@host.test:443',
      if (!x) 'socks4://host.test:1080',
      if (!x) 'ssh://user:password@host.test:22',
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
                ? xconfig(
                    out,
                    24000,
                    'test',
                    lan: true,
                    iran: true,
                    domains: ['example.org'],
                  )
                : config(
                    out,
                    mode: 'tun',
                    pool: [out, link('http://127.0.0.1:9999')['out']],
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
