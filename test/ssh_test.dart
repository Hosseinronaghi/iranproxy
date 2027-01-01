import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/add.dart';
import 'package:iranproxy/engine.dart';
import 'package:iranproxy/profiles.dart';
import 'package:iranproxy/ssh.dart';
import 'package:iranproxy/vault.dart';

void main() {
  final lab = Platform.environment['SSH_LAB'];
  String read(String f) => File('$lab/$f').readAsStringSync();
  J account(String file) => parse(
    compose('ssh', {
      'host': '127.0.0.1',
      'port': '31482',
      'user': Platform.environment['LAB_USER'] ?? 'fixture',
      'auth': 'key',
      'key': read(file),
      'phrase': 'fixture only',
      'pins': read('host.pub'),
    }, false),
  ).$1.single['out'];
  test('SSH link defaults, reserved characters and missing users', () {
    final out = link('ssh://me:p%40a%3Ass@localhost')['out'];
    expect(out['password'], 'p@a:ss');
    expect(out['server_port'], 22);
    expect(() => parse('ssh://localhost:22'), throwsFormatException);
    expect(
      () => parse('ssh://me:p@host?security=none&insecure=1'),
      throwsFormatException,
    );
    expect(() => pinnedSsh(out, {}), throwsFormatException);
    expect(
      () => parse('ssh://me:p@host?type=wss&path=oops'),
      throwsFormatException,
    );
  });
  for (final key in ['client', 'rsa']) {
    test('encrypted $key, local trust and HTTP or SSH first hop', () async {
      final src = account(key);
      final approved = {sshId(src): src['host_key']};
      final ready = pinnedSsh(src, approved);
      expect(fingerprint(ready['host_key'].first), startsWith('SHA256:'));
      expect(
        () => pinnedSsh(src, {sshId(src): read('client.pub')}),
        throwsFormatException,
      );
      for (final via in [
        null,
        link('http://127.0.0.1:8000')['out'],
        {...ready, 'server_port': 32000},
      ]) {
        await preflight(
          Platform.environment['SB']!,
          false,
          jsonEncode(config(ready, via: via)),
        );
      }
    }, skip: lab == null);
  }
  for (final mode in ['tls', 'ws', 'wss']) {
    test(
      'binary SSH relay $mode, reject unknown local client and verify payload',
      () async {
        final serverContext = SecurityContext()
          ..useCertificateChain('$lab/cert.pem')
          ..usePrivateKey('$lab/key.pem');
        final ctx = SecurityContext(withTrustedRoots: false)
          ..setTrustedCertificates('$lab/cert.pem');
        final addr = InternetAddress.loopbackIPv4;
        late int port;
        if (mode == 'tls') {
          final srv = await SecureServerSocket.bind(addr, 0, serverContext);
          port = srv.port;
          addTearDown(srv.close);
          srv.listen((socket) {
            socket.listen(
              socket.add,
              onDone: socket.destroy,
              onError: (_) => socket.destroy(),
            );
          });
        } else {
          final srv = mode == 'ws'
              ? await HttpServer.bind(addr, 0)
              : await HttpServer.bindSecure(addr, 0, serverContext);
          port = srv.port;
          addTearDown(() => srv.close(force: true));
          srv.listen((req) async {
            expect(req.uri.path, '/bridge');
            final ws = await WebSocketTransformer.upgrade(req);
            ws.listen(ws.add, onDone: ws.close);
          });
        }
        final bridge = SshBridges();
        addTearDown(bridge.close);
        final out = await bridge.wrap(
          {
            'server': '127.0.0.1',
            'server_port': port,
            'ip_transport': mode,
            'ip_path': '/bridge',
          },
          token(),
          context: ctx,
        );
        final other = await Socket.connect(addr, out['server_port']);
        other.add(List.filled(128, 1));
        expect(await other.isEmpty.timeout(const Duration(seconds: 4)), true);
        other.destroy();
        final client = await Socket.connect(addr, out['server_port']);
        addTearDown(client.destroy);
        final bytes = [
          ...ascii.encode("${out['client_version']}\r\n"),
          0,
          128,
          255,
          44,
        ];
        client.add(bytes.sublist(0, 4));
        await client.flush();
        client.add(bytes.sublist(4));
        expect(
          await client
              .expand((x) => x)
              .take(bytes.length)
              .toList()
              .timeout(const Duration(seconds: 6)),
          bytes,
        );
      },
      skip: lab == null,
    );
  }
  for (final variant in ['client', 'rsa', 'chain', 'wrong host']) {
    test('OpenSSH loopback SOCKS5 $variant', () async {
      final http = await HttpServer.bind('127.0.0.1', 31483);
      addTearDown(() => http.close(force: true));
      http.listen((req) {
        req.response.write('verified');
        req.response.close();
      });
      final src = account(variant == 'rsa' ? 'rsa' : 'client');
      if (variant == 'wrong host')
        src['host_key'] = hostKeys(read('client.pub'));
      final hop = variant == 'chain' ? account('rsa') : null;
      final proc = await Process.start(Platform.environment['SB']!, [
        'run',
        '-c',
        'stdin',
      ]);
      proc.stdout.drain<void>();
      proc.stderr.transform(utf8.decoder).listen(print);
      addTearDown(() async {
        proc.kill();
        await proc.exitCode;
      });
      proc.stdin.write(jsonEncode(config(src, via: hop, port: 31484)));
      await proc.stdin.close();
      for (int i = 0; i < 60 && !await listening(31484); i++) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
      expect(await socksReady(31484), true);
      final response = await Process.run('curl', [
        '--noproxy',
        '',
        '-sS',
        '--max-time',
        '8',
        '--proxy',
        'socks5h://127.0.0.1:31484',
        'http://127.0.0.1:31483/',
      ]);
      if (variant == 'wrong host') {
        expect(response.exitCode, isNot(0));
      } else {
        expect(response.stdout, 'verified', reason: response.stderr);
      }
    }, skip: lab == null || Platform.environment['NO_NETLINK'] == '1');
  }
}
