import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/add.dart';
import 'package:iranproxy/engine.dart';
import 'package:iranproxy/profiles.dart';
import 'package:iranproxy/route_check.dart';
import 'package:iranproxy/ssh.dart';
import 'package:iranproxy/ssh_route.dart';
import 'package:iranproxy/vault.dart';

void main() {
  test(
    'Android mapped DNS avoids UDP dependence and preserves explicit settings',
    () {
      for (final type in [
        'ssh',
        'http',
        'socks',
        'vless',
        'vmess',
        'trojan',
        'shadowsocks',
      ]) {
        final out = <String, dynamic>{'type': type};
        expect(useMappedDns({}, out), isFalse);
        expect(useMappedDns({'classicAndroid': false}, out), isTrue);
        for (final state in <J>[
          {'doh': true},
          {'smartDns': true},
          {'mappedDns': false},
          {'iranList': true},
          {'networks': '10.0.0.0/8'},
        ]) {
          expect(useMappedDns({'classicAndroid': false, ...state}, out), isFalse);
        }
      }
      for (final type in ['openvpn', 'wireguard']) {
        expect(useMappedDns({'classicAndroid': false}, {'type': type}), isFalse);
      }
    },
  );
  test('Classic skips automation without dropping saved policy or pins', () {
    final s = <String, dynamic>{
      'classicAndroid': true, 'selected': 'one', 'perNetwork': true,
      'smartDns': true, 'smart': true, 'failover': true, 'pool': true,
      'mappedDns': true, 'kill': true, 'doh': true, 'via': 'hop',
      'sshPins': {'host:22': ['pin']},
    };
    final plan = androidPlan(s);
    for(final key in ['perNetwork','smartDns','smart','pool','failover','mappedDns']) {
      expect(plan[key], isFalse);
      expect(s[key], isTrue);
    }
    for(final key in ['selected','kill','doh','via','sshPins']) {
      expect(plan[key], s[key]);
    }
    expect(androidPlan(plan), plan);
    expect(androidPlan({...s,'classicAndroid':false})['perNetwork'], isTrue);
    expect(androidPlan({'appMode':'only','exclude':'org.example.app'})['appMode'], 'only');
  });
  test('Android upgrade keeps opted-in automation and explicit DNS settings', () {
    expect(classicAndroid({}), isTrue);
    for(final key in ['perNetwork','smartDns','smart','pool','mappedDns']) {
      expect(classicAndroid({key:true}), isFalse);
    }
    expect(androidPlan({'doh':true, 'resolver':'tls'})['resolver'], 'tls');
  });
  const local = '127.0.0.1';
  const ports = {'direct': 31485, 'tls': 31490, 'ws': 31491, 'wss': 31492};
  final lab = Platform.environment['SSH_LAB'];
  final core = Platform.environment['SB'];
  final enabled =
      lab != null && core != null && File('build/test-public-key').existsSync();
  J profileFor(String mode, {int? port, String? key}) => parse(
    compose('ssh', {
      'host': local,
      'port': '${port ?? ports[mode]}',
      'user': 'app-test',
      'password': 'fixture @ test',
      'transport': mode,
      if (mode != 'direct') 'sni': 'localhost',
      if (mode.contains('ws')) 'path': '/bridge?route=ssh',
      if (key != null) 'pins': key,
    }, false),
  ).$1.single;
  for (final mode in ports.keys) {
    test('optional OpenSSH field and password round trip for $mode', () {
      final out = profileFor(mode)['out'] as J;
      expect(out['password'], 'fixture @ test');
      expect(out.containsKey('host_key'), isFalse);
      if (mode.contains('ws')) expect(out['ip_path'], '/bridge?route=ssh');
      expect(() => pinnedSsh(out, {}), throwsFormatException);
      if (lab != null) {
        final key = hostKeys(File('$lab/host.pub').readAsStringSync()).single;
        final pinned = profileFor(mode, key: key)['out'] as J;
        expect(pinned['host_key'], [key]);
        expect(
          pinnedSsh(pinned, {
            sshId(out): [key],
          })['host_key'],
          [key],
        );
      }
    });
  }
  test('path is only allowed for a validated SSH transport field', () {
    expect(
      () => parse('ssh://u:p@localhost?type=ws&path=bad'),
      throwsFormatException,
    );
    expect(
      () => parse(
        '{"type":"http","server":"127.0.0.1","server_port":80,"ip_path":"/tmp/key"}',
      ),
      throwsFormatException,
    );
  });
  group('SSH password transport matrix', () {
    late String expected;
    late SecurityContext server;
    setUpAll(() async {
      expected = hostKeys(
        File('build/test-public-key').readAsStringSync(),
      ).single;
      server = SecurityContext()
        ..useCertificateChain('$lab/cert.pem')
        ..usePrivateKey('$lab/key.pem');
      SecurityContext.defaultContext.setTrustedCertificates('$lab/cert.pem');
      final https = await HttpServer.bindSecure(local, 31486, server);
      addTearDown(() => https.close(force: true));
      https.listen((req) async {
        req.response.statusCode = 204;
        await req.response.close();
      });
      final tls = await SecureServerSocket.bind(local, 31490, server);
      addTearDown(tls.close);
      tls.listen((peer) async {
        final dest = await Socket.connect(local, 31485);
        try {
          await Future.any([peer.addStream(dest), dest.addStream(peer)]);
        } catch (_) {
        } finally {
          peer.destroy();
          dest.destroy();
        }
      }, onError: (_) {});
      for (final secure in [false, true]) {
        final web = secure
            ? await HttpServer.bindSecure(local, 31492, server)
            : await HttpServer.bind(local, 31491);
        addTearDown(() => web.close(force: true));
        web.listen((req) async {
          expect(req.uri.path, '/bridge');
          expect(req.uri.query, 'route=ssh');
          final ws = await WebSocketTransformer.upgrade(req);
          final dest = await Socket.connect(local, 31485);
          try {
            await Future.any([
              dest.forEach(ws.add),
              dest.addStream(ws.cast<List<int>>()),
            ]);
          } catch (_) {
          } finally {
            dest.destroy();
            await ws.close();
          }
        }, onError: (_) {});
      }
      final proxy = await Process.start(core!, ['run', '-c', 'stdin']);
      addTearDown(() async {
        proxy.kill();
        await proxy.exitCode;
      });
      proxy.stdout.drain<void>();
      proxy.stderr.drain<void>();
      proxy.stdin.write(
        jsonEncode(
          config({'type': 'direct'}, port: 31489, password: 'fixture'),
        ),
      );
      await proxy.stdin.close();
      for (int i = 0; i < 60 && !await listening(31489); i++) {
        await Future.delayed(const Duration(milliseconds: 80));
      }
    });
    for (final kind in ['none', 'http', 'socks', 'ssh']) {
      for (final mode in ports.keys) {
        test('$mode through $kind authenticates and transfers HTTPS', () async {
          final engine = Engine(testCore: core);
          final target = profileFor(mode);
          final hop = kind == 'none'
              ? null
              : kind == 'ssh'
              ? profileFor('direct', port: 31487)
              : profile(
                  {
                    'type': kind,
                    'server': local,
                    'server_port': 31489,
                    'username': 'iran',
                    'password': 'fixture',
                  },
                  kind,
                  'fixture',
                );
          final pins = <String, dynamic>{};
          if (kind == 'ssh') {
            final key = await engine.discoverSsh(hop!['out']);
            expect(
              key,
              hostKeys(File('build/test-hop-key').readAsStringSync()).single,
            );
            expect(key, isNot(expected));
            pins[sshId(hop['out'])] = [key];
          }
          final key = await engine.discoverSsh(
            target['out'],
            via: hop?['out'],
            pins: pins,
          );
          expect(key, expected);
          pins[sshId(target['out'])] = [key];
          try {
            await engine.start(target, {
              'mode': 'local',
              'sshPins': pins,
              'profiles': [target, ?hop],
              if (hop != null) 'via': hop['id'],
            });
            expect(
              await verifyProxy204(
                engine.localPort!,
                null,
                local,
                httpsPort: 31486,
              ),
              greaterThan(0),
            );
          } finally {
            await engine.stop();
          }
        });
      }
    }
    test(
      'first hop failure cannot fall back to reachable direct destination',
      () async {
        final e = Engine(testCore: core);
        await expectLater(
          e.discoverSsh(
            profileFor('wss')['out'],
            via: {
              'type': 'socks',
              'server': local,
              'server_port': 31489,
              'username': 'iran',
              'password': 'wrong',
            },
          ),
          throwsA(anything),
        );
        await expectLater(
          e.discoverSsh(
            profileFor('direct')['out'],
            via: profileFor('direct', port: 31487)['out'],
          ),
          throwsFormatException,
        );
      },
    );
    test(
      'TUN bridge route is authenticated and precedes bypass rules',
      () async {
        final route = await SshRoute.allocate(token(), 'direct');
        final settings = config(
          {'type': 'direct'},
          mode: 'tun',
          lan: true,
          sshRoutes: [route],
        );
        expect(settings['route']['rules'].first, route.rule);
        expect(settings['route']['auto_detect_interface'], true);
        expect(route.inbound['users'].single['password'], isNotEmpty);
        await preflight(core!, false, jsonEncode(settings));
      },
    );
  }, skip: !enabled);
}
