import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/usage.dart';

void main() {
  test('sample intervals, reset and rolling windows across year boundary', () {
    final state = <String, dynamic>{'history': <String, int>{}};
    final u = Usage();
    final t = DateTime(2026, 12, 31, 23, 59, 57);
    expect(u.track(state, 'a', t, 100), 0);
    expect(u.track(state, 'a', t.add(const Duration(seconds: 2)), 300), 100);
    expect(u.track(state, 'b', t.add(const Duration(seconds: 4)), 30), 0);
    expect(u.track(state, 'b', t.add(const Duration(seconds: 5)), 100), 70);
    expect(state['totals'], {'a': 200, 'b': 70});
    expect(totalFor(state['history'], DateTime(2027, 1, 1), 7), 270);
    expect(totalFor(state['history'], DateTime(2027, 1, 1), 1), 70);
    expect(seriesFor(state, 'b', DateTime(2027, 1, 1)).last, 70);
    expect(seriesFor(state, 'a', DateTime(2027, 1, 1))[28], 200);
    u.reset();
    expect(u.samples.every((s) => s == 0), true);
  });
}
