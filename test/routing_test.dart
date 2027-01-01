import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/engine.dart';
import 'package:iranproxy/profiles.dart';

void main() {
  test('previous package settings migrate, disabled lists stay inactive', () {
    final state = <String, dynamic>{
      'exclude': 'io.one.A, io.two.B،io.one.A',
      'allow': true,
    };
    AppRoutes read() =>
        AppRoutes.fromState(state, android: true, windows: false);
    expect(read().names, ['io.one.A', 'io.two.B']);
    expect(read().mode, AppMode.only);
    state['allow'] = false;
    expect(read().mode, AppMode.bypass);
    state['appMode'] = 'all';
    expect(read().names, isEmpty);
    state['appMode'] = 'only';
    state['exclude'] = 'org.iranproxy.iranproxy';
    expect(read, throwsFormatException);
    state['appMode'] = 'bypass';
    expect(read, throwsFormatException);
  });
  test(
    'network and suffix boundaries include IPv6, prevent blanket bypass',
    () {
      expect(directDomains('one.test، two.test\nONE.TEST'), [
        'one.test',
        'two.test',
      ]);
      expect(
        directNetworks('192.0.2.0/24،192.0.2.45\n::1,2001:db8::/32,::1/128'),
        ['192.0.2.0/24', '192.0.2.45/32', '::1/128', '2001:db8::/32'],
      );
      for (final n in [
        '0.0.0.0/0',
        '::/0',
        '1.2.3.4/33',
        '1.2.3.4/24',
        '2001:db8::1/64',
        '::/129',
        '::/64/9',
        'fe80::1%12',
        'example.test',
        '127.0.0.1:99',
      ]) {
        expect(() => directNetworks(n), throwsFormatException, reason: n);
      }
      expect(() => directDomains('192.0.2.1'), throwsFormatException);
    },
  );
  test(
    'rules use executable base names, deduplicate case and reject paths and globs',
    () {
      expect(
        processList('browser.EXE,BrOwSeR.exe, Mail Helper.exe', windows: true),
        ['BrOwSeR.exe', 'Mail Helper.exe'],
      );
      expect(processList('Safari,Google Chrome', windows: false), [
        'Safari',
        'Google Chrome',
      ]);
      for (final name in [
        'a',
        '/b/a.exe',
        r'C:\a.exe',
        '*.exe',
        'A?.exe',
        '\u202etest.exe',
      ]) {
        expect(() => processList(name, windows: true), throwsFormatException);
      }
      expect(
        () => processList('Mail.app', windows: false),
        throwsFormatException,
      );
    },
  );
  final out = link('socks5://host.test:1080')['out'];
  test(
    'explicit destinations win, unknown processes never default to bypass',
    () {
      final routes = config(
        out,
        mode: 'tun',
        doh: true,
        domains: ['example.test'],
        networks: ['192.0.2.0/24'],
        apps: const AppRoutes(AppMode.only, ['vpn.exe']),
      )['route'];
      final list = routes['rules'] as List;
      expect(list.first['action'], 'hijack-dns');
      expect(list[1]['action'], 'sniff');
      expect(list[3]['ip_cidr'], ['192.0.2.0/24']);
      expect(list[4], {
        'process_name': ['vpn.exe'],
        'outbound': 'proxy',
      });
      expect(list[5]['outbound'], 'direct');
      expect(list.last, {'action': 'reject'});
      expect(
        config(
          out,
          apps: const AppRoutes(AppMode.bypass, ['Mail']),
        )['route']['rules'].single,
        {
          'process_name': ['Mail'],
          'outbound': 'direct',
        },
      );
      expect(
        () => config(out, apps: const AppRoutes(AppMode.only, [])),
        throwsFormatException,
      );
      expect(config(out)['route']['final'], 'proxy');
    },
  );
  for (final mode in ['tun', 'system', 'local', 'xray']) {
    test('actual core validates $mode direct and application rules', () async {
      final x = mode == 'xray';
      final cfg = x
          ? xconfig(
              out,
              2080,
              null,
              domains: ['example.test'],
              lan: true,
              networks: ['2001:db8::/32'],
            )
          : config(
              out,
              mode: mode,
              networks: ['192.0.2.0/24'],
              apps: const AppRoutes(AppMode.only, ['Browser.exe', 'Safari']),
            );
      await preflight(
        Platform.environment[x ? 'XR' : 'SB']!,
        x,
        jsonEncode(cfg),
      );
    }, skip: Platform.environment[mode == 'xray' ? 'XR' : 'SB'] == null);
  }

  test(
    'local clients are supported without feeding IranProxy back to its own ports',
    () {
      for (final host in [
        'localhost',
        'localhost.',
        '127.0.0.1',
        '::1',
        '0.0.0.0',
      ]) {
        expect(
          pointsAtListener({'server': host, 'server_port': 2080}, 2080),
          isTrue,
        );
        expect(
          pointsAtListener({'server': host, 'server_port': 2091}, 2080),
          isTrue,
        );
        expect(
          pointsAtListener({'server': host, 'server_port': 8181}, 2080),
          isFalse,
        );
      }
      expect(
        pointsAtListener({'server': 'remote.test', 'server_port': 2080}, 2080),
        isFalse,
      );
      expect(
        pointsAtListener({
          'type': 'wireguard',
          'peers': [
            {'address': 'localhost', 'port': 2080},
          ],
        }, 2080),
        isTrue,
      );
    },
  );
}
