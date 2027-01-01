// Asynchronous statistics may arrive after Stop. A sample belongs to exactly
// one session and can only restore a service during the initial Android attach.
class Session {
  int _generation = 0;
  bool _manual = false;
  bool _initial = true;
  int get generation => _generation;
  bool get stopped => _manual;

  void stop() {
    _generation++;
    _manual = true;
    _initial = false;
  }

  void connected() {
    _generation++;
    _manual = false;
    _initial = false;
  }

  bool current(int generation) => !_manual && generation == _generation;
  bool accept(int generation, {required bool android, required bool active}) {
    if (!current(generation)) return false;
    final reattach = android && _initial;
    _initial = false;
    return active || reattach;
  }
}
