import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/session.dart';

void main() {
  test('Stop ignores stale counters until a new user connection', () {
    final s = Session()..connected();
    final previous = s.generation;
    s.stop();
    expect(s.accept(previous, android: true, active: true), isFalse);
    expect(s.accept(s.generation, android: true, active: false), isFalse);
    s.connected();
    expect(s.accept(previous, android: true, active: true), isFalse);
    expect(s.accept(s.generation, android: true, active: true), isTrue);
  });
  test('Only initial attach may restore an Android service', () {
    final s = Session();
    expect(s.accept(0, android: true, active: false), isTrue);
    expect(s.accept(0, android: true, active: false), isFalse);
    s.stop();
    expect(s.accept(s.generation, android: true, active: false), isFalse);
  });
  test('A late desktop response cannot restore an exited process', () {
    final s = Session()..connected();
    expect(s.accept(s.generation, android: false, active: false), isFalse);
  });
}
