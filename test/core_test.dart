import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/engine.dart';
import 'package:iranproxy/profiles.dart';

void main() {
  for (final x in [false, true]) {
    test(
      'real ${x ? "Xray" : "sing-box"} stdin and two-hop HTTP',
      () async {
        final upstream = await ServerSocket.bind('127.0.0.1', 0);
        addTearDown(upstream.close);
        upstream.listen((client) {
          var buffer = '';
          client.listen((data) {
            buffer += ascii.decode(data);
            if (!buffer.contains('\r\n\r\n')) return;
            if (buffer.startsWith('CONNECT ')) {
              client.write('HTTP/1.1 200 Connection established\r\n\r\n');
              buffer = buffer.substring(buffer.indexOf('\r\n\r\n') + 4);
            }
            if (buffer.startsWith('GET ') && buffer.contains('\r\n\r\n')) {
              client.write(
                'HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Length: 12\r\n\r\niranproxy-ok',
              );
              client.close();
            }
          }, onDone: client.destroy);
        });
        final free = await ServerSocket.bind('127.0.0.1', 0);
        final port = free.port;
        await free.close();
        final out = link('http://127.0.0.1:${upstream.port}')['out'];
        final core = await Process.start(
          Platform.environment[x ? 'XR' : 'SB']!,
          x
              ? ['run', '-c', 'stdin:', '-format', 'json']
              : ['run', '-c', 'stdin'],
        );
        addTearDown(() {
          core.kill();
        });
        core.stderr.transform(utf8.decoder).listen(print);
        core.stdout.transform(utf8.decoder).listen(print);
        core.stdin.write(
          jsonEncode(
            x
                ? xconfig(out, port, null)
                : config(out, port: port, api: 'test', iran: true, doh: true),
          ),
        );
        await core.stdin.close();
        for (int i = 0; i < 40 && !await listening(port); i++) {
          await Future.delayed(const Duration(milliseconds: 100));
        }
        final curl = await Process.run('curl', [
          '--max-time',
          '6',
          '--noproxy',
          '',
          '-sS',
          '--proxy',
          'socks5h://127.0.0.1:$port',
          'http://example.invalid/',
        ]);
        expect(curl.stdout, 'iranproxy-ok', reason: curl.stderr);
      },
      skip:
          Platform.environment[x ? 'XR' : 'SB'] == null ||
          (!x && Platform.environment['NO_NETLINK'] == '1'),
    );
  }
}
