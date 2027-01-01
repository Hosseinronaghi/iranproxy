import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/engine.dart';

void main() {
  test('guard rejects exclusions, direct routing and external VPN', () {
    const all = AppRoutes(AppMode.all, []);
    const bypass = AppRoutes(AppMode.bypass, ['browser.exe']);
    const on = {'kill': true};
    expect(() => verifyGuard(on, bypass, ov: false), throwsStateError);
    expect(() => verifyGuard(on, all, ov: true), throwsStateError);
    for (final key in ['iran', 'iranList', 'lan']) {
      expect(
        () => verifyGuard({...on, key: true}, all, ov: false),
        throwsStateError,
      );
    }
    verifyGuard(on, all, ov: false);
  });
  test(
    'all guard configurations have an authenticated single hop, no direct route',
    () async {
      for (final mode in ['tun', 'system', 'local']) {
        final cfg = guardConfig(33888, 'fixture', mode, {'doh': true});
        expect(cfg['outbounds'].single['type'], 'socks');
        expect(cfg['outbounds'].single['server'], '127.0.0.1');
        expect(cfg['outbounds'].single['password'], 'fixture');
        expect(cfg['route']['final'], 'proxy');
        expect(cfg['dns']['servers'].last['detour'], 'proxy');
        if (Platform.environment['SB'] != null)
          await preflight(Platform.environment['SB']!, false, jsonEncode(cfg));
      }
    },
  );
  test(
    'real guard keeps the public listener after core loss and releases it on stop',
    () async {
      final e = Engine(testCore: Platform.environment['SB']);
      final origin = await HttpServer.bind('127.0.0.1', 0);
      var hits = 0;
      origin.listen((req) async {
        hits++;
        req.response.write('ok');
        await req.response.close();
      });
      Future<bool> fetch() async {
        final client = HttpClient()..findProxy = (_) => 'PROXY 127.0.0.1:2080';
        try {
          final req = await client.getUrl(
            Uri.parse('http://127.0.0.1:${origin.port}/'),
          );
          final response = await req.close().timeout(
            const Duration(seconds: 3),
          );
          return response.statusCode == 200 &&
              await utf8.decoder.bind(response).join() == 'ok';
        } catch (_) {
          return false;
        } finally {
          client.close(force: true);
        }
      }

      try {
        final profile = <String, dynamic>{
          'id': 'one',
          'star': true,
          'out': {'type': 'direct'},
        };
        await e.start(profile, {
          'profiles': [
            profile,
            {...profile, 'id': 'two'},
          ],
          'mode': 'local',
          'smart': true,
          'pool': true,
          'kill': true,
        });
        await switchNode(e, 1, () => true);
        expect(await fetch(), isTrue);
        final backend = e.process!;
        backend.kill(ProcessSignal.sigkill);
        await backend.exitCode;
        await Future.delayed(const Duration(milliseconds: 200));
        expect(e.blocked, isTrue);
        expect(e.active, 'one');
        expect(await socksReady(2080), isTrue);
        expect(await fetch(), isFalse);
        expect(hits, 1);
      } finally {
        await e.stop();
        await origin.close(force: true);
      }
      expect(await listening(2080), isFalse);
      expect(e.active, isNull);
      expect(e.blocked, isFalse);
    },
    skip:
        Platform.environment['SB'] == null ||
        Platform.environment['NO_NETLINK'] == '1',
  );
}
