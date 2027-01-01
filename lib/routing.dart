import 'dart:io';
import 'profiles.dart';
import 'vault.dart';

List<String> directDomains(String input) {
  final domains = input
      .split(separators)
      .map((d) => d.trim().toLowerCase())
      .where((d) => d.isNotEmpty)
      .toSet()
      .toList();
  for (final name in domains) {
    if (name.length > 253 ||
        InternetAddress.tryParse(name) != null ||
        !name.contains('.') ||
        name
            .split('.')
            .any(
              (label) => !RegExp(
                r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$',
              ).hasMatch(label),
            ))
      bad();
  }
  return domains;
}

String appList(String raw, bool only) {
  final apps = raw
      .split(separators)
      .map((a) => a.trim())
      .where((a) => a.isNotEmpty && a != 'org.iranproxy.iranproxy')
      .toSet();
  if ((only && apps.isEmpty) ||
      apps.any(
        (a) => !RegExp(
          r'^[A-Za-z][A-Za-z0-9_]*(?:\.[A-Za-z][A-Za-z0-9_]*)+$',
        ).hasMatch(a),
      ))
    bad();
  return apps.join(',');
}

final separators = RegExp(r'[,،;؛\r\n]+');

/// Accept only literal addresses and canonical network prefixes. Silently
/// expanding an address with host bits set can bypass the wrong network.
List<String> directNetworks(String value) {
  final networks = <String>{};
  for (final entry
      in value
          .split(separators)
          .map((v) => v.trim())
          .where((v) => v.isNotEmpty)) {
    final parts = entry.split('/');
    if (parts.length > 2 ||
        parts.first.contains('%') ||
        parts.first.contains('['))
      bad();
    final ip = InternetAddress.tryParse(parts.first);
    if (ip == null) bad();
    final max = ip.rawAddress.length * 8;
    final n = parts.length == 1 ? max : int.tryParse(parts.last);
    if (n == null ||
        n < 1 ||
        n > max ||
        (parts.length == 2 && '$n' != parts.last))
      bad();
    for (var bit = n; bit < max; bit++) {
      if (ip.rawAddress[bit ~/ 8] & (128 >> (bit % 8)) != 0) bad();
    }
    networks.add('${ip.address}/$n');
  }
  if (networks.length > 512) bad();
  return networks.toList();
}

List<String> processList(String raw, {required bool windows}) {
  final names = <String, String>{};
  for (final name
      in raw
          .split(separators)
          .map((n) => n.trim())
          .where((n) => n.isNotEmpty)) {
    final key = name.toLowerCase();
    if (name.length > 255 ||
        RegExp(
          r'[\x00-\x1f/\\:*?"<>|\u202a-\u202e\u2066-\u2069]',
        ).hasMatch(name) ||
        name == '.' ||
        name == '..' ||
        (windows && (!key.endsWith('.exe') || key.length <= 4)) ||
        !windows && key.endsWith('.app'))
      bad();
    names[key] = name;
  }
  if (names.length > 512) bad();
  return names.values.toList();
}

enum AppMode { all, bypass, only }

class AppRoutes {
  final AppMode mode;
  final List<String> names;
  const AppRoutes(this.mode, this.names);
  bool get only => mode == AppMode.only;
  bool get enabled => mode != AppMode.all;

  static AppMode readMode(J state, {required bool android}) {
    final mode = state[android ? 'appMode' : 'processMode'];
    if (mode != null) return AppMode.values.byName(mode);
    if (!android) return AppMode.all;
    if (state['allow'] == true) return AppMode.only;
    return (state['exclude'] ?? '').trim().isEmpty
        ? AppMode.all
        : AppMode.bypass;
  }

  factory AppRoutes.fromState(
    J state, {
    required bool android,
    required bool windows,
  }) {
    final mode = readMode(state, android: android);
    if (mode == AppMode.all) return const AppRoutes(AppMode.all, []);
    final names = android
        ? appList(
            state['exclude'] ?? '',
            mode == AppMode.only,
          ).split(',').where((a) => a.isNotEmpty).toList()
        : processList(state['processes'] ?? '', windows: windows);
    if (names.isEmpty) bad();
    return AppRoutes(mode, names);
  }

  List<J> desktopRules() {
    if (!enabled) return [];
    if (names.isEmpty) bad();
    return [
      {'process_name': names, 'outbound': only ? 'proxy' : 'direct'},
      if (only) ...[
        // No process identity means we cannot safely bypass this connection.
        {
          'process_path_regex': ['.+'],
          'outbound': 'direct',
        },
        {'action': 'reject'},
      ],
    ];
  }
}

bool hasDirectRules(J s) =>
    s['lan'] == true ||
    s['iran'] == true ||
    s['iranList'] == true ||
    (s['domains'] ?? '').isNotEmpty ||
    (s['networks'] ?? '').isNotEmpty;
