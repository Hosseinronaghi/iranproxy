import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/engine.dart';
import 'package:iranproxy/monitor.dart';
import 'package:iranproxy/session.dart';

void main() {
  final time = DateTime(2026);
  test(
    'selector ranks success and stability before unreliable fast nodes',
    () async {
      final picks = <int>[];
      final monitor = SmartMonitor(
        [{}, {}, {}],
        false,
        () => true,
        (i, url) async => i == 0
            ? (url.host.startsWith('www') ? 10 : -1)
            : i == 1
            ? 65
            : 130,
        (i) async {
          picks.add(i);
        },
      );
      await monitor.run(time);
      await monitor.run(time.add(const Duration(hours: 1)));
      expect(picks, [1]);
      expect(monitor.healthy, 3);
      expect(monitor.samples[0]!['failure'], 50);
    },
  );
  test(
    'two consecutive dual-endpoint failures required, recover without restarting',
    () async {
      var failed = false;
      final picks = <int>[];
      final monitor = SmartMonitor(
        [{}, {}],
        true,
        () => true,
        (i, url) async => i == 0 ? (failed ? -1 : 30) : 40,
        (i) async {
          picks.add(i);
        },
      );
      await monitor.run(time);
      failed = true;
      await monitor.run(time.add(const Duration(seconds: 46)));
      expect(picks, isEmpty);
      await monitor.run(time.add(const Duration(seconds: 54)));
      expect(picks, isEmpty);
      await monitor.run(time.add(const Duration(seconds: 58)));
      expect(picks, [1]);
      expect(monitor.switches, 1);
    },
  );
  test(
    'late probes after manual stop and re-connect cannot select a server',
    () async {
      final session = Session()..connected();
      final initial = session.generation;
      final gate = Completer<int>();
      final picks = <int>[];
      final monitor = SmartMonitor(
        [{}, {}],
        true,
        () => session.current(initial),
        (i, url) async => i == 0 ? -1 : gate.future,
        (i) async {
          picks.add(i);
        },
      );
      final pending = monitor.run(time);
      session.stop();
      session.connected();
      gate.complete(32);
      await pending;
      expect(picks, isEmpty);
      expect(monitor.scanned, isFalse);
    },
  );
  test('no good node, no switch and no fallback to direct', () async {
    final monitor = SmartMonitor(
      [{}, {}],
      true,
      () => true,
      (i, url) async => throw TimeoutException('lab'),
      (i) async {
        fail('selected dead node');
      },
    );
    await monitor.run(time);
    expect(monitor.ms, isNull);
    expect(monitor.misses, 2);
  });
  test(
    'real sing-box selector config accepts 2 proxy nodes and detoured DNS',
    () async {
      final cfg = config(
        {},
        pool: [
          for (final n in [1234, 1235])
            {'type': 'socks', 'server': '127.0.0.1', 'server_port': n},
        ],
        smart: true,
        api: 'fixture',
        doh: true,
      );
      expect(cfg['outbounds'].first['type'], 'selector');
      await preflight(Platform.environment['SB']!, false, jsonEncode(cfg));
    },
    skip: Platform.environment['SB'] == null,
  );
}
