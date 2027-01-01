import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'profiles.dart';
import 'vault.dart';
import 'routing.dart';

const networkKinds = ['wifi', 'mobile', 'ethernet', 'other'];
const networkKeys = [
  'selected',
  'pool',
  'smart',
  'failover',
  'via',
  'doh',
  'resolver',
  'smartDns',
  'xray',
];
void saveNetwork(J state, String kind) {
  if (!networkKinds.contains(kind) || state['selected'] == null) bad();
  (state['presets'] ??= <String, dynamic>{})[kind] = {
    for (final k in networkKeys) k: state[k],
  };
}

J networkState(J state, String kind, {required bool lite}) {
  final preset = state['presets']?[kind];
  if (preset == null) throw StateError('Unmapped network');
  final ids = (state['profiles'] as List).map((p) => p['id']).toSet();
  if (!ids.contains(preset['selected']) ||
      preset['via'] != null && !ids.contains(preset['via']))
    throw StateError('Missing server');
  if (lite && preset['xray'] == true) throw StateError('Requires full');
  return {...state, for (final k in networkKeys) k: preset[k]};
}

String macNetwork(String route, String ports) {
  final dev = RegExp(r'interface:\s*(\w+)').firstMatch(route)?.group(1);
  if (dev == null) return 'other';
  for (final row in ports.split('Hardware Port: ')) {
    if (!row.split('\n').contains('Device: $dev')) continue;
    final name = row.split('\n').first.toLowerCase();
    if (name.contains('wi-fi') || name.contains('airport')) return 'wifi';
    if (name.contains('iphone') || name.contains('wwan')) return 'mobile';
    if (name.contains('ethernet') || name.contains('lan')) return 'ethernet';
  }
  return 'other';
}

Future<String> detectNetwork() async {
  try {
    if (Platform.isAndroid) {
      return await const MethodChannel(
            'org.iranproxy/tunnel',
          ).invokeMethod<String>('network') ??
          'other';
    }
    if (Platform.isMacOS) {
      final route = await Process.run('/sbin/route', ['-n', 'get', 'default']);
      final ports = await Process.run('/usr/sbin/networksetup', [
        '-listallhardwareports',
      ]);
      return macNetwork(route.stdout, ports.stdout);
    }
    if (Platform.isWindows) {
      final root = Platform.environment['SystemRoot']!;
      final ps = await Process.run(
        '$root/System32/WindowsPowerShell/v1.0/powershell.exe',
        [
          '-NoProfile',
          '-NonInteractive',
          '-Command',
          r'''
$r = Get-NetRoute -DestinationPrefix '0.0.0.0/0' | Sort-Object { $_.RouteMetric + $_.InterfaceMetric } | Select-Object -First 1
if ($r) { [int](Get-NetAdapter -InterfaceIndex $r.InterfaceIndex).NdisPhysicalMedium }
''',
        ],
      );
      return switch (int.tryParse(ps.stdout.toString().trim())) {
        1 || 9 => 'wifi',
        8 => 'mobile',
        14 => 'ethernet',
        _ => 'other',
      };
    }
  } catch (_) {}
  return 'other';
}

const sampleIran = 'post.ir\nmci.ir\nirancell.ir\nshaparak.ir';

class DomesticList {
  final List<String> domains, networks;
  DomesticList(this.domains, this.networks);
  String get text => [...domains, ...networks].join('\n');
  factory DomesticList.parse(String input) {
    if (utf8.encode(input).length > 65536) bad();
    final hosts = <String>[], ips = <String>[];
    for (final item in input.split(separators)) {
      final row = item.trim();
      if (row.isEmpty || row.startsWith('#')) continue;
      if (row.contains('/') || InternetAddress.tryParse(row) != null) {
        final cidr = directNetworks(row).single;
        if (int.parse(cidr.split('/').last) < (cidr.contains(':') ? 32 : 8))
          bad();
        ips.add(cidr);
      } else {
        if (RegExp(r'^[0-9.]+$').hasMatch(row)) bad();
        hosts.add(row);
      }
    }
    if (hosts.length + ips.length > 512 || hosts.isEmpty && ips.isEmpty) bad();
    return DomesticList(directDomains(hosts.join(',')), ips.toSet().toList());
  }
}

DomesticList routesFor(J s) {
  final extra = s['iranList'] == true
      ? DomesticList.parse(s['domestic'] ?? sampleIran)
      : null;
  return DomesticList(
    {...directDomains(s['domains'] ?? ''), ...?extra?.domains}.toList(),
    {...directNetworks(s['networks'] ?? ''), ...?extra?.networks}.toList(),
  );
}

Future<List<int>> limited(HttpClientResponse response, int limit) async {
  if (response.statusCode != 200 || response.contentLength > limit) bad();
  final data = <int>[];
  await for (final block in response) {
    if (data.length + block.length > limit) bad();
    data.addAll(block);
  }
  return data;
}

Future<DomesticList> fetchDomestic(String address) async {
  final uri = Uri.parse(address);
  if (uri.scheme != 'https' ||
      uri.host.isEmpty ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment)
    bad();
  final client = HttpClient();
  try {
    return await (() async {
      final req = await client.getUrl(uri);
      req.followRedirects = false;
      return DomesticList.parse(
        utf8.decode(await limited(await req.close(), 65536)),
      );
    })().timeout(const Duration(seconds: 12));
  } finally {
    client.close(force: true);
  }
}

const dnsHosts = ['1.1.1.1', '8.8.8.8'];
// A single fixed public A question, no browsing data.
const exampleQuery = [
  0,
  0,
  1,
  0,
  0,
  1,
  0,
  0,
  0,
  0,
  0,
  0,
  7,
  101,
  120,
  97,
  109,
  112,
  108,
  101,
  3,
  111,
  114,
  103,
  0,
  0,
  1,
  0,
  1,
];
bool healthyAnswer(List<int> data) {
  final n = exampleQuery.length;
  if (data.length < n + 16 ||
      data[0] != 0 ||
      data[1] != 0 ||
      data[2] & 0xfa != 0x80 ||
      data[3] & 15 != 0 ||
      data[4] != 0 ||
      data[5] != 1 ||
      data[6] + data[7] == 0)
    return false;
  for (var i = 12; i < n; i++) {
    if (data[i] != exampleQuery[i]) return false;
  }
  return data[n] == 192 &&
      data[n + 1] == 12 &&
      data[n + 2] == 0 &&
      data[n + 3] == 1 &&
      data[n + 4] == 0 &&
      data[n + 5] == 1 &&
      data[n + 10] == 0 &&
      data[n + 11] == 4;
}

Future<int> probeDns(String host) async {
  if (!dnsHosts.contains(host)) bad();
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  final watch = Stopwatch()..start();
  try {
    return await (() async {
      final req = await client.postUrl(Uri.https(host, '/dns-query'));
      req.followRedirects = false;
      req.headers.set('Accept', 'application/dns-message');
      req.headers.set('Content-Type', 'application/dns-message');
      req.contentLength = exampleQuery.length;
      req.add(exampleQuery);
      final resp = await req.close();
      if (resp.headers.contentType?.mimeType != 'application/dns-message' ||
          !healthyAnswer(await limited(resp, 4096)))
        bad();
      return watch.elapsedMilliseconds;
    })().timeout(const Duration(seconds: 4));
  } finally {
    client.close(force: true);
  }
}

Future<(String, int)> chooseDns(Future<int> Function(String) probe) async {
  final samples = await Future.wait(
    dnsHosts.map((h) async {
      try {
        return (h, await probe(h));
      } catch (_) {
        return (h, -1);
      }
    }),
  );
  final good = samples.where((v) => v.$2 >= 0).toList()
    ..sort((a, b) => a.$2.compareTo(b.$2));
  if (good.isEmpty) throw StateError('DNS unavailable');
  return good.first;
}
