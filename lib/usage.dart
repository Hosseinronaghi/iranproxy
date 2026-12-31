import 'vault.dart';

String dateKey(DateTime date) => date.toIso8601String().substring(0, 10);

int totalFor(Map history, DateTime end, int days) {
  var total = 0;
  for (int i = 0; i < days; i++) {
    final key = dateKey(DateTime(end.year, end.month, end.day - i));
    total += (history[key] ?? 0) as int;
  }
  return total;
}

class Usage {
  final samples = List.filled(45, 0, growable: true);
  DateTime? previous;
  int? last;
  void reset() {
    previous = null;
    last = null;
    samples.fillRange(0, samples.length, 0);
  }

  int track(J s, String owner, DateTime time, int current) {
    final delta = last == null || last! > current ? 0 : current - last!;
    final elapsed = previous == null
        ? 0
        : time.difference(previous!).inMilliseconds;
    previous = time;
    last = current;
    final speed = elapsed <= 0 ? 0 : (delta * 1000 / elapsed).round();
    samples.removeAt(0);
    samples.add(speed);
    if (delta > 0) {
      final key = dateKey(time);
      final h = s['history'];
      h[key] = (h[key] ?? 0) + delta;
      final profileDays = s.putIfAbsent(
        'profileDays',
        () => <String, dynamic>{},
      );
      final days = profileDays.putIfAbsent(owner, () => <String, int>{});
      days[key] = (days[key] ?? 0) + delta;
      final servers = s.putIfAbsent('totals', () => <String, dynamic>{});
      servers[owner] = (servers[owner] ?? 0) + delta;
    }
    return speed;
  }
}

List<int> seriesFor(J state, String key, DateTime end) {
  final values = state['profileDays']?[key] ?? {};
  return [
    for (int i = 29; i >= 0; i--)
      values[dateKey(DateTime(end.year, end.month, end.day - i))] ?? 0,
  ];
}
