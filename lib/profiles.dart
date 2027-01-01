import 'ssh.dart';
import 'sn.dart';
import 'dart:convert';
import 'dart:io';
import 'package:crypto/crypto.dart';
import 'package:yaml/yaml.dart';
import 'vault.dart';

String hash(String text) => sha256.convert(utf8.encode(text)).toString();
String decode64(String s) =>
    utf8.decode(base64Url.decode(base64Url.normalize(s)));
Never bad() => throw const FormatException('Invalid or unsupported profile');
String text(dynamic v) => v?.toString() ?? '';
const supported = {
  'http',
  'socks',
  'shadowsocks',
  'vmess',
  'vless',
  'trojan',
  'hysteria2',
  'tuic',
  'anytls',
  'ssh',
  'hysteria',
  'shadowtls',
  'naive',
};
J profile(J out, String name, String source) {
  final type = out['type'];
  if (type == 'wireguard') {
    if (out['system'] == true ||
        out['listen_port'] != null ||
        out['peers'] is! List ||
        out['peers'].isEmpty ||
        out['private_key'] is! String)
      bad();
    for (final peer in out['peers']) {
      if (peer['address'] is! String ||
          peer['port'] is! int ||
          peer['public_key'] is! String)
        bad();
    }
  } else if (!supported.contains(type) ||
      out['server'] is! String ||
      text(out['server']).trim().isEmpty ||
      out['server_port'] is! int ||
      out['server_port'] < 1 ||
      out['server_port'] > 65535)
    bad();
  void check(dynamic map) {
    if (map is List) map.forEach(check);
    if (map is Map)
      for (final e in map.entries) {
        if (e.key.toString().endsWith('_path') ||
            [
              'plugin',
              'detour',
              'bind_interface',
              'routing_mark',
              'domain_resolver',
              'network_strategy',
              'private_key_path',
              'plugin_opts',
            ].contains(e.key) ||
            e.key == 'insecure' && e.value != false)
          bad();
        check(e.value);
      }
  }

  check(out);
  if (type == 'ssh') normalizeSsh(out);
  out.remove('tag');
  final id = hash(jsonEncode(out));
  return {
    'id': id,
    'name': name.trim().isEmpty ? (out['server'] ?? 'WireGuard') : name,
    'out': out,
    'source': source,
    'star': false,
  };
}

J link(String s) {
  if (s.startsWith('sn://ssh?') || s.startsWith('sn://ssh:')) {
    final (out, name) = readSn(s);
    return profile(out, name, s);
  }
  if (s.startsWith('vmess://')) {
    final m = jsonDecode(decode64(s.substring(8)));
    return profile(
      {
        'type': 'vmess',
        'server': m['add'],
        'server_port': int.parse(text(m['port'])),
        'uuid': m['id'],
        'security': m['scy'] ?? 'auto',
        'alter_id': int.tryParse(text(m['aid'])) ?? 0,
        if (m['tls'] == 'tls')
          'tls': {
            'enabled': true,
            'server_name': m['sni'] ?? m['host'] ?? m['add'],
          },
        if (m['net'] == 'ws')
          'transport': {
            'type': 'ws',
            'path': m['path'] ?? '/',
            'headers': {'Host': m['host'] ?? m['add']},
          }
        else if (m['net'] != 'tcp' && m['net'] != null)
          'transport': bad(),
      },
      text(m['ps']),
      s,
    );
  }
  var raw = s;
  if (s.startsWith('ss://') && !s.contains('@')) {
    final p = s.substring(5).split('#');
    raw = 'ss://${decode64(p.first)}${p.length > 1 ? '#${p.last}' : ''}';
  }
  final u = Uri.parse(raw), q = u.queryParameters;
  if (u.scheme == 'ssh')
    return profile(sshUri(u), Uri.decodeComponent(u.fragment), s);
  final type =
      const {
        'ss': 'shadowsocks',
        'socks5': 'socks',
        'socks4': 'socks',
        'https': 'http',
        'hy2': 'hysteria2',
      }[u.scheme] ??
      u.scheme;
  if (!supported.contains(type) ||
      q.containsKey('plugin') ||
      q['insecure'] == '1' ||
      q['allowInsecure'] == '1')
    bad();
  var auth = u.userInfo;
  if (type == 'shadowsocks' && !auth.contains(':'))
    auth = decode64(Uri.decodeComponent(auth));
  final parts = auth.split(':'),
      user = Uri.decodeComponent(parts.first),
      pass = Uri.decodeComponent(parts.skip(1).join(':'));
  final tls =
      [
        'trojan',
        'tuic',
        'hysteria2',
        'hy2',
        'anytls',
        'https',
      ].contains(u.scheme) ||
      ['tls', 'reality'].contains(q['security']);
  if (q['security'] != null &&
      !['none', 'tls', 'reality'].contains(q['security']))
    bad();
  final net = q['type'] ?? 'tcp';
  if (!['tcp', 'ws', 'grpc', 'http', 'httpupgrade', 'xhttp'].contains(net))
    bad();
  final out = <String, dynamic>{
    'type': type,
    'server': u.host,
    'server_port': u.port,
    if (type == 'vless' || type == 'tuic') 'uuid': user,
    if (type == 'vless' && q['flow'] != null) 'flow': q['flow'],
    if (type == 'shadowsocks') 'method': user,

    if (['socks', 'http'].contains(type) && user.isNotEmpty) 'username': user,
    if (u.scheme == 'socks4') 'version': '4',
    if (['trojan', 'hysteria2', 'anytls'].contains(type))
      'password': Uri.decodeComponent(auth)
    else if (pass.isNotEmpty)
      'password': pass,
    if (tls)
      'tls': {
        'enabled': true,
        'server_name': q['sni'] ?? q['peer'] ?? u.host,
        if (q.containsKey('alpn')) 'alpn': q['alpn']!.split(','),
        if (q.containsKey('fp') || q['security'] == 'reality')
          'utls': {'enabled': true, 'fingerprint': q['fp'] ?? 'chrome'},
        if (q['security'] == 'reality')
          'reality': {
            'enabled': true,
            'public_key': q['pbk'] ?? bad(),
            'short_id': q['sid'] ?? '',
          },
      },
    if (net != 'tcp')
      'transport': {
        'type': net,
        if (net == 'xhttp') ...{
          'mode': q['mode'] ?? 'auto',
          'host': q['host'] ?? u.host,
        },
        if (net == 'grpc')
          'service_name': q['serviceName'] ?? ''
        else
          'path': q['path'] ?? '/',
        if (q.containsKey('host') && net == 'ws')
          'headers': {'Host': q['host']},
      },
  };
  if (['vless', 'tuic'].contains(type) && user.isEmpty ||
      ['trojan', 'hysteria2', 'anytls', 'shadowsocks', 'tuic'].contains(type) &&
          text(out['password']).isEmpty)
    bad();
  return profile(out, Uri.decodeComponent(u.fragment), s);
}

J clash(Map m) {
  final kind =
      const {'ss': 'shadowsocks', 'socks5': 'socks'}[m['type']] ?? m['type'];
  if (m['skip-cert-verify'] == true ||
      m['plugin'] != null ||
      ![
        'vless',
        'vmess',
        'socks',
        'http',
        'shadowsocks',
        'trojan',
        'hysteria2',
        'tuic',
        'anytls',
      ].contains(kind) ||
      !['tcp', null, 'ws', 'grpc', 'httpupgrade'].contains(m['network']))
    bad();
  return profile(
    {
      'type': kind,
      'server': m['server'],
      'server_port': m['port'],
      for (final k in ['uuid', 'password', 'username', 'flow'])
        if (m.containsKey(k)) k: m[k],
      if (kind == 'shadowsocks') 'method': m['cipher'],
      if (kind == 'vmess') 'security': m['cipher'] ?? 'auto',
      if (m['network'] == 'grpc')
        'transport': {
          'type': 'grpc',
          'service_name': m['grpc-opts']?['grpc-service-name'] ?? '',
        },
      if (m['network'] == 'httpupgrade')
        'transport': {
          'type': 'httpupgrade',
          'path': m['http-upgrade-opts']?['path'] ?? '/',
        },
      if (m['network'] == 'ws')
        'transport': {
          'type': 'ws',
          'path': m['ws-opts']?['path'] ?? '/',
          'headers': m['ws-opts']?['headers'] ?? {},
        },
      if (m['tls'] == true ||
          ['hysteria2', 'trojan', 'tuic', 'anytls'].contains(kind))
        'tls': {
          'enabled': true,
          if (m['alpn'] is List) 'alpn': m['alpn'],
          if (m['client-fingerprint'] != null || m['reality-opts'] != null)
            'utls': {
              'enabled': true,
              'fingerprint': m['client-fingerprint'] ?? 'chrome',
            },
          if (m['reality-opts'] != null)
            'reality': {
              'enabled': true,
              'public_key': m['reality-opts']['public-key'] ?? bad(),
              'short_id': m['reality-opts']['short-id'] ?? '',
            },
          'server_name': m['servername'] ?? m['sni'] ?? m['server'],
        },
    },
    text(m['name']),
    jsonEncode({
      'proxies': [m],
    }),
  );
}

(List<J>, int) parse(String input) {
  var s = input.trim();
  if (s.contains(RegExp(r'^remote[ \t]+', multiLine: true)))
    return ([openVpnProfile(s)], 0);
  if (s.length > 4194304 || s.isEmpty) bad();
  if (!s.contains('://') && !s.contains(':') && !s.startsWith('['))
    s = decode64(s.replaceAll(RegExp(r'\s+'), '')).trim();
  final result = <String, J>{};
  var failed = 0;
  void add(J Function() f) {
    try {
      final p = f();
      result[p['id']] = p;
    } catch (_) {
      failed++;
    }
  }

  if (s.startsWith('[Interface]')) {
    final fields = <String, String>{};
    for (final line in const LineSplitter().convert(s)) {
      final cleaned = line.split('#').first.trim();
      if (cleaned.isEmpty || cleaned.startsWith('[')) continue;
      final i = cleaned.indexOf('=');
      if (i < 1) bad();
      final key = cleaned.substring(0, i).trim().toLowerCase();
      if (fields.containsKey(key) ||
          ![
            'privatekey',
            'publickey',
            'address',
            'endpoint',
            'presharedkey',
            'persistentkeepalive',
            'allowedips',
            'mtu',
          ].contains(key))
        bad();
      fields[key] = cleaned.substring(i + 1).trim();
    }
    final peer = Uri.parse('udp://${fields['endpoint'] ?? bad()}');
    if (!peer.hasPort || peer.host.isEmpty) bad();
    final out = <String, dynamic>{
      'type': 'wireguard',
      'private_key': fields['privatekey'] ?? bad(),
      'address': (fields['address'] ?? bad())
          .split(',')
          .map((k) => k.trim())
          .toList(),
      if (fields['mtu'] != null) 'mtu': int.parse(fields['mtu']!),
      'peers': [
        {
          'address': peer.host,
          'port': peer.port,
          'public_key': fields['publickey'] ?? bad(),
          'allowed_ips': (fields['allowedips'] ?? bad())
              .split(',')
              .map((k) => k.trim())
              .toList(),
          if (fields['presharedkey'] != null)
            'pre_shared_key': fields['presharedkey'],
          if (fields['persistentkeepalive'] != null)
            'persistent_keepalive_interval': int.parse(
              fields['persistentkeepalive']!,
            ),
        },
      ],
    };
    return ([profile(out, peer.host, s)], 0);
  }
  if (s.startsWith('{') ||
      s.startsWith('[') ||
      s.contains(RegExp(r'^proxies:', multiLine: true))) {
    final obj = jsonDecode(jsonEncode(loadYaml(s)));
    final isClash = obj is Map && obj['proxies'] != null;
    for (final m
        in obj is List
            ? obj
            : obj['outbounds'] ?? obj['endpoints'] ?? obj['proxies'] ?? [obj]) {
      add(
        () => isClash
            ? clash(m)
            : profile(
                Map<String, dynamic>.from(m),
                text(m['tag']),
                jsonEncode(m),
              ),
      );
    }
  } else {
    for (final line in const LineSplitter().convert(s)) {
      final sn = RegExp(r'sn://ssh[?:][a-zA-Z0-9_%+/=-]+').allMatches(line);
      if (sn.isNotEmpty) {
        for (final match in sn) {
          add(() => link(match.group(0)!));
        }
      } else if (line.trim().isNotEmpty && !line.startsWith('#')) {
        add(() => link(line.trim()));
      }
    }
  }
  if (result.isEmpty || result.length > 10000) bad();
  return (result.values.toList(), failed);
}

void merge(J state, List<J> fresh, {String? feed}) {
  final list = state['profiles'] as List;
  final index = {for (final p in list) p['id']: p};
  final seen = <String>{};
  for (final p in fresh) {
    final id = p['id'] as String;
    seen.add(id);
    final old = index[id];
    if (old == null) {
      list.add({
        ...p,
        'owners': [feed ?? 'local'],
      });
      continue;
    }
    final owners = old['owners'] as List;
    if (!owners.contains(feed ?? 'local')) owners.add(feed ?? 'local');
  }
  if (feed != null) {
    for (final p in list) {
      if (!seen.contains(p['id'])) p['owners'].remove(feed);
    }
    list.removeWhere((p) => p['owners'].isEmpty && !p['star']);
  }
  if (!list.any((p) => p['id'] == state['selected']))
    state['selected'] = list.isEmpty ? null : list.first['id'];
}

Future<void> refresh(J state, String url) async {
  final uri = Uri.parse(url);
  if (uri.scheme != 'https' || uri.host.isEmpty || uri.userInfo.isNotEmpty)
    bad();
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
  try {
    await (() async {
      final req = await client.getUrl(uri);
      req.followRedirects = false;
      final response = await req.close();
      if (response.statusCode != 200) bad();
      final data = <int>[];
      await for (final chunk in response) {
        if (data.length + chunk.length > 4194304) bad();
        data.addAll(chunk);
      }
      final (items, skipped) = parse(utf8.decode(data));
      if (skipped != 0) bad();
      final id = hash(url);

      final feeds = state['feeds'] as List;
      final old = feeds.where((f) => f['id'] == id).firstOrNull;
      final usage = <String, int>{};
      for (final pair
          in (response.headers.value('subscription-userinfo') ?? '').split(
            ';',
          )) {
        final kv = pair.trim().split('=');
        if (kv.length == 2 && int.tryParse(kv.last) != null)
          usage[kv.first] = int.parse(kv.last);
      }
      merge(state, items, feed: id);
      if (old != null) feeds.remove(old);
      feeds.add({
        'hours': old?['hours'] ?? 6,
        'url': url,
        'id': id,
        'usage': usage,
        'last': DateTime.now().millisecondsSinceEpoch,
      });
    })().timeout(const Duration(seconds: 24));
  } finally {
    client.close(force: true);
  }
}

void bulk(J s, List rows, String op, {String? folder}) {
  final ids = rows.map((p) => p['id']).toSet();
  final profiles = s['profiles'] as List;
  if (op == 'remove') {
    profiles.removeWhere((p) => ids.contains(p['id']));
    merge(s, []);
    return;
  }
  for (final p in profiles.where((p) => ids.contains(p['id']))) {
    switch (op) {
      case 'folder':
        p['group'] = folder;
      case 'star':
        p['star'] = true;
      case 'unstar':
        p['star'] = false;
      default:
        bad();
    }
  }
}

J? nextFeed(List feeds, int now) {
  final due =
      feeds
          .cast<J>()
          .where(
            (f) =>
                (f['hours'] ?? 6) > 0 &&
                now >= (f['retry'] ?? 0) &&
                now - f['last'] >= (f['hours'] ?? 6) * 3600000,
          )
          .toList()
        ..sort((a, b) => a['last'].compareTo(b['last']));
  return due.firstOrNull;
}

Future<void> scheduled(J state, J f) async {
  try {
    await refresh(state, f['url']);
  } catch (_) {
    final count = ((f['failures'] ?? 0) as int).clamp(0, 5);
    f['failures'] = count + 1;
    f['retry'] = DateTime.now().millisecondsSinceEpoch + 60000 * (1 << count);
  }
}

J openVpnProfile(String raw) {
  if (raw.length > 350000 || raw.contains('\u0000')) bad();
  String? block, host, remoteProtocol;
  var protocol = 'udp', port = 1194;
  bool auth = false, hasCa = false;
  const blocks = {
    'ca',
    'cert',
    'key',
    'tls-auth',
    'tls-crypt',
    'tls-crypt-v2',
    'extra-certs',
    'pkcs12',
  };
  const options = {
    'client',
    'dev',
    'dev-type',
    'nobind',
    'persist-key',
    'persist-tun',
    'remote-cert-tls',
    'remote-random',
    'remote-random-hostname',
    'tls-client',
    'tls-version-min',
    'tls-version-max',
    'tls-cipher',
    'tls-ciphersuites',
    'key-direction',
    'auth',
    'cipher',
    'data-ciphers',
    'data-ciphers-fallback',
    'auth-nocache',
    'auth-retry',
    'pull',
    'route',
    'route-ipv6',
    'route-nopull',
    'redirect-gateway',
    'dhcp-option',
    'verb',
    'resolv-retry',
    'connect-retry',
    'connect-timeout',
    'ping',
    'ping-restart',
    'keepalive',
    'explicit-exit-notify',
    'reneg-sec',
    'mssfix',
    'tun-mtu',
    'verify-x509-name',
    'float',
    'fast-io',
    'sndbuf',
    'rcvbuf',
    'pull-filter',
    'peer-fingerprint',
    'allow-compression',
    'comp-lzo',
    'compress',
    'mute',
    'mute-replay-warnings',
    'server-poll-timeout',
  };
  const allowed = {
    'tcp',
    'tcp4',
    'tcp6',
    'tcp-client',
    'tcp4-client',
    'tcp6-client',
    'udp',
    'udp4',
    'udp6',
  };
  for (final line in const LineSplitter().convert(raw)) {
    final l = line.trim();
    if (block != null) {
      if (l == '</$block>')
        block = null;
      else if (l.contains('<'))
        bad();
      continue;
    }
    if (l.isEmpty || l.startsWith('#') || l.startsWith(';')) continue;
    if (l.startsWith('<') && l.endsWith('>')) {
      block = l.substring(1, l.length - 1);
      if (!blocks.contains(block)) bad();
      if (block == 'ca' || block == 'pkcs12') hasCa = true;
      continue;
    }
    if (l.contains('\\') || l.contains('\r')) bad();
    final a = l.split(RegExp(r'\s+'));
    switch (a.first) {
      case 'remote':
        if (a.length < 2 ||
            a.length > 4 ||
            !RegExp(r'^[\w.:-]+$').hasMatch(a[1]))
          bad();
        final n = a.length >= 3 ? int.parse(a[2]) : port;
        if (n < 1 || n > 65535 || a.length == 4 && !allowed.contains(a[3]))
          bad();
        if (host == null) {
          host = a[1];
          port = n;
          if (a.length == 4) remoteProtocol = a[3];
        }
      case 'proto':
        protocol = a[1];
        if (!allowed.contains(protocol)) bad();
      case 'port':
        port = int.parse(a[1]);
        if (port < 1 || port > 65535) bad();
      case 'auth-user-pass':
        if (a.length != 1) bad();
        auth = true;
      case 'peer-fingerprint':
        hasCa = true;
      default:
        if (!options.contains(a.first)) bad();
    }
  }
  if (host == null || block != null || !hasCa) bad();
  return {
    'name': host,
    'star': false,
    'id': hash(raw),
    'source': raw,
    'out': {
      'type': 'openvpn',
      'server': host,
      'server_port': port,
      'protocol': (remoteProtocol ?? protocol).startsWith('tcp')
          ? 'TCP'
          : 'UDP',
      'auth': auth,
    },
  };
}
