import 'dart:convert';
import 'dart:async' show StreamIterator;
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/add.dart';
import 'package:iranproxy/engine.dart';
import 'package:iranproxy/profiles.dart';
import 'package:iranproxy/ssh.dart';
import 'package:iranproxy/ssh_identity.dart';
import 'package:iranproxy/route_check.dart';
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
  test(
    'SSH VPN uses TCP-compatible DNS and explicit route verification',
    () async {
      final out = link('ssh://alice:p@test.invalid')['out'];
      final cfg = config(out, mode: 'tun', doh: true, resolver: 'quic');
      expect(cfg['dns']['servers'].last['type'], 'https');
      expect(cfg['route']['rules'].last['action'], 'hijack-dns');
      await preflight(Platform.environment['SB']!, false, jsonEncode(cfg));
      await expectLater(
        tunnelDelay(Engine(), Uri.parse('http://example.invalid')),
        throwsFormatException,
      );
    },
    skip: Platform.environment['SB'] == null,
  );
  test('ordinary SSH password profile needs no hand-entered host key', () {
    final row = parse(
      compose('ssh', {
        'host': 'example.test',
        'port': '22',
        'user': 'alice',
        'password': '  secret  ',
      }, false),
    ).$1.single;
    expect(row['out']['password'], '  secret  ');
    expect(row['out']['host_key'], isNull);
    expect(() => pinnedSsh(row['out'], {}), throwsFormatException);
  });
  test(
    'discover OpenSSH identity before login and pin exactly this server key',
    () async {
      final key = await readSshHostKey('127.0.0.1', 31482);
      expect(key, hostKeys(read('host.pub')).single);
      final src = link('ssh://alice:p@127.0.0.1:31482')['out'];
      final pinned = pinnedSsh(src, {
        sshId(src): [key],
      });
      expect(pinned['host_key'], [key]);
      expect(pinned['password'], 'p');
    },
    skip: lab == null || Platform.environment['NO_NETLINK'] == '1',
  );

  test('HTTP CONNECT on Android does not depend on upstream UDP DNS', () {
    final settings = config({
      'type': 'http',
      'server': 'proxy.test',
      'server_port': 80,
    }, password: 'test');
    expect(settings['route']['rules'].first['action'], 'hijack-dns');
    expect(settings['dns']['servers'].last['detour'], 'proxy');
    expect(settings['dns']['servers'].last['type'], 'https');
  });
  test('smart route change preserves open connections', () {
    final settings = config(
      {},
      pool: [
        {'type': 'direct'},
        {'type': 'direct'},
      ],
      smart: true,
    );
    expect(settings['outbounds'].first['interrupt_exist_connections'], isFalse);
  });
  test(
    'a listening proxy without a working route cannot verify connectivity',
    () async {
      final server = await ServerSocket.bind('127.0.0.1', 0);
      addTearDown(server.close);
      server.listen((peer) async {
        await peer.first;
        peer.add([5, 0]);
        await peer.close();
      });
      await expectLater(
        verifyProxy204(server.port, 'secret', 'localhost'),
        throwsA(anything),
      );
    },
  );

  test(
    'Password SSH through authenticated SOCKS carries HTTPS 204 and rejects 200',
    () async {
      final serverContext = SecurityContext()
        ..useCertificateChain('$lab/cert.pem')
        ..usePrivateKey('$lab/key.pem');
      final trusted = SecurityContext()
        ..setTrustedCertificates('$lab/cert.pem');
      final server = await HttpServer.bindSecure(
        '127.0.0.1',
        31486,
        serverContext,
      );
      addTearDown(() => server.close(force: true));
      var code = 204;
      server.listen((r) async {
        r.response.statusCode = code;
        await r.response.close();
      });
      final identity = await readSshHostKey('127.0.0.1', 31485);
      expect(
        identity,
        hostKeys(File('build/test-public-key').readAsStringSync()).single,
      );
      final src = parse(
        compose('ssh', {
          'host': '127.0.0.1',
          'port': '31485',
          'user': 'app-test',
          'password': 'fixture @ test',
        }, false),
      ).$1.single['out'];
      final route = pinnedSsh(src, {
        sshId(src): [identity],
      });
      final proc = await Process.start(Platform.environment['SB']!, [
        'run',
        '-c',
        'stdin',
      ]);
      addTearDown(() async {
        proc.kill();
        await proc.exitCode;
      });
      proc.stdout.drain<void>();
      proc.stderr.drain<void>();
      proc.stdin.write(
        jsonEncode(config(route, port: 31488, password: 'fixture')),
      );
      await proc.stdin.close();
      for (int i = 0; i < 60 && !await listening(31488); i++) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
      Future<int> check() => verifyProxy204(
        31488,
        'fixture',
        '127.0.0.1',
        context: trusted,
        httpsPort: server.port,
      );
      expect(await check(), greaterThan(0));
      code = 200;
      await expectLater(check(), throwsA(isA<HttpException>()));
    },
    skip: lab == null || Platform.environment['SB'] == null,
  );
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
  for (final variant in [
    'client',
    'rsa',
    'chain',
    'http',
    'tls',
    'ws',
    'wss',
    'wrong host',
  ]) {
    test('OpenSSH loopback SOCKS5 $variant', () async {
      final http = await HttpServer.bind('127.0.0.1', 31483);
      addTearDown(() => http.close(force: true));
      http.listen((req) {
        req.response.write('verified');
        req.response.close();
      });
      var src = account(variant == 'rsa' ? 'rsa' : 'client');
      if (variant == 'wrong host')
        src['host_key'] = hostKeys(read('client.pub'));
      J? hop = variant == 'chain' ? account('rsa') : null;
      if (['tls', 'ws', 'wss', 'http'].contains(variant)) {
        final ctx = SecurityContext()
          ..useCertificateChain('$lab/cert.pem')
          ..usePrivateKey('$lab/key.pem');
        final trust = SecurityContext()
          ..setTrustedCertificates('$lab/cert.pem');
        final bridge = SshBridges();
        addTearDown(bridge.close);
        final addr = InternetAddress.loopbackIPv4;
        late int transportPort;
        Future<void> forward(Socket peer) async {
          final ssh = await Socket.connect(addr, 31482);
          try {
            await Future.any([peer.addStream(ssh), ssh.addStream(peer)]);
          } catch (_) {
          } finally {
            ssh.destroy();
            peer.destroy();
          }
        }

        if (variant == 'tls') {
          final tls = await SecureServerSocket.bind(addr, 0, ctx);
          transportPort = tls.port;
          addTearDown(tls.close);
          tls.listen(forward);
        } else if (variant == 'http') {
          final proxy = await ServerSocket.bind(addr, 0);
          addTearDown(proxy.close);
          transportPort = proxy.port;
          proxy.listen((peer) async {
            final packets = StreamIterator<List<int>>(peer);
            final header = <int>[];
            int split = -1;
            while (split < 0 &&
                header.length < 8192 &&
                await packets.moveNext()) {
              header.addAll(packets.current);
              split = latin1.decode(header).indexOf('\r\n\r\n');
            }
            expect(split, greaterThan(0));
            expect(
              latin1.decode(header),
              startsWith('CONNECT 127.0.0.1:31482 '),
            );
            final ssh = await Socket.connect(addr, 31482);
            try {
              peer.write('HTTP/1.1 200 Connection Established\r\n\r\n');
              await peer.flush();
              if (header.length > split + 4) ssh.add(header.sublist(split + 4));
              await Future.any([
                peer.addStream(ssh),
                () async {
                  while (await packets.moveNext()) {
                    ssh.add(packets.current);
                  }
                }(),
              ]);
            } finally {
              ssh.destroy();
              peer.destroy();
              await packets.cancel();
            }
          });
        } else {
          final srv = variant == 'wss'
              ? await HttpServer.bindSecure(addr, 0, ctx)
              : await HttpServer.bind(addr, 0);
          transportPort = srv.port;
          addTearDown(() => srv.close(force: true));
          srv.listen((request) async {
            final web = await WebSocketTransformer.upgrade(request);
            final ssh = await Socket.connect(addr, 31482);
            try {
              await Future.any([
                ssh.forEach(web.add),
                ssh.addStream(web.cast<List<int>>()),
              ]);
            } catch (_) {
            } finally {
              ssh.destroy();
              web.close();
            }
          });
        }
        if (variant == 'http') {
          hop = link('http://127.0.0.1:$transportPort')['out'];
        } else {
          src = await bridge.wrap(
            {...src, 'server_port': transportPort, 'ip_transport': variant},
            token(),
            context: trust,
          );
        }
      }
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
