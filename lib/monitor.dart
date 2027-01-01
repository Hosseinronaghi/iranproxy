import 'dart:async';
import 'engine.dart';
import 'vault.dart';

const checkUrls = [
  'https://www.gstatic.com/generate_204',
  'https://cp.cloudflare.com/generate_204',
];
typedef Probe = Future<int> Function(int node, Uri url);

class SmartMonitor {
  final List<J> rows;
  final bool failover;
  final bool Function() current;
  final Probe probe;
  final Future<void> Function(int) select;
  SmartMonitor(this.rows, this.failover, this.current, this.probe, this.select);
  int index = 0, misses = 0, switches = 0, healthy = 0;
  bool running = false, scanned = false, selectionFailed = false;
  DateTime? next;
  int? ms;
  final samples = <int, J>{};
  Future<List<int>> measure(int node) async {
    return Future.wait(
      checkUrls.map((url) async {
        if (!current()) return -1;
        try {
          return await probe(node, Uri.parse(url));
        } catch (_) {
          return -1;
        }
      }),
    );
  }

  Future<void> run(DateTime now) async {
    if (running ||
        !current() ||
        next != null && now.isBefore(next!) ||
        scanned && !failover)
      return;
    running = true;
    try {
      if (scanned) {
        final latest = await measure(index);
        if (!current()) return;
        if (latest.any((v) => v > 0)) {
          misses = 0;
          ms = latest.firstWhere((v) => v > 0);
          return;
        }
        ms = null;
        if (++misses < 2) return;
      }
      var cursor = 0;
      final results = <int, J>{};
      Future<void> worker() async {
        while (current() && cursor < rows.length) {
          final node = cursor++;
          final delays = await measure(node);
          if (!current()) return;
          final record = <String, dynamic>{'score': samples[node]?['score']};
          recordProbes(record, delays);
          results[node] = record;
        }
      }

      await Future.wait(List.generate(4, (_) => worker()));
      if (!current()) return;
      samples.addAll(results);
      final ranked = results.keys.where((k) => results[k]!['ms'] > 0).toList()
        ..sort((a, b) {
          final d = (results[a]!['score'] as int).compareTo(
            results[b]!['score'],
          );
          return d == 0 ? a.compareTo(b) : d;
        });
      healthy = ranked.length;
      selectionFailed = false;
      if (ranked.isNotEmpty) {
        final winner = ranked.first;
        if (winner != index) {
          await select(winner);
          if (!current()) return;
          if (scanned) switches++;
          index = winner;
        }
        misses = 0;
        ms = results[index]!['ms'];
      } else {
        ms = null;
        misses = 2;
      }
      scanned = true;
    } catch (_) {
      if (current()) selectionFailed = true;
    } finally {
      running = false;
      next = now.add(Duration(seconds: misses == 1 ? 10 : 45));
    }
  }
}
