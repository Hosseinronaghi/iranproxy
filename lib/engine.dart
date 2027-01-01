import 'smart.dart';
import 'routing.dart';
export 'routing.dart';
import 'ssh.dart';
import 'ssh_identity.dart';
import 'ssh_route.dart';
import 'ovpn.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/services.dart';
import 'profiles.dart';
import 'vault.dart';

String token() => List.generate(
  24,
  (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();
// Upgrade without silently changing a saved automatic route. Only suspend
// automation for this attempt. Preserve app policy, direct rules, upstream,
// explicitly configured resolvers, locked routes and SSH host verification.
const _automation = ['pool', 'smart', 'failover', 'perNetwork', 'smartDns'];

bool classicAndroid(J state) =>
    state['classicAndroid'] as bool? ??
    (state['mappedDns'] != true && !_automation.any((key) => state[key] == true));

J androidPlan(J state) {
  final classic = classicAndroid(state);
  return {
    ...state,
    'classicAndroid': classic,
    if (classic) ...{
      for (final key in _automation) key: false,
      'mappedDns': false,
    },
  };
}

// The TUN adapter can hand domain names to SOCKS directly. This avoids
// requiring UDP/53 on the upstream. Preserve explicit resolvers and IP routes.
bool useMappedDns(J state, J out) =>
    !classicAndroid(state) &&
    state['mappedDns'] != false &&
    state['doh'] != true &&
    state['smartDns'] != true &&
    state['iranList'] != true &&
    (state['networks'] ?? '').toString().trim().isEmpty &&
    !['openvpn', 'wireguard'].contains(out['type']);

J config(
  J out, {
  List<J> pool = const [],
  bool smart = false,
  bool bindPhysical = false,
  J? via,
  List<SshRoute> sshRoutes = const [],
  String mode = 'local',
  int port = 2080,
  String? password,
  bool lan = false,
  bool iran = false,
  List<String> domains = const [],
  List<String> networks = const [],
  AppRoutes apps = const AppRoutes(AppMode.all, []),
  String? api,
  bool doh = false,
  String resolver = 'https',
  String dnsHost = '1.1.1.1',
}) {
  if (via != null &&
      (pool.isNotEmpty ||
          via['type'] == 'wireguard' ||
          out['type'] == 'wireguard' ||
          jsonEncode(via) == jsonEncode(out)))
    bad();
  if (!dnsHosts.contains(dnsHost)) bad();
  if (!['https', 'tls', 'quic'].contains(resolver)) bad();
  final tun = mode == 'tun';
  final detour = via != null && !sshRoutes.any((r) => r.outbound == 'upstream');
  final tcpOnly = [if (pool.isEmpty) out, ...pool, ?via].any(
    (v) =>
        v['type'] == 'ssh' ||
        v['type'] == 'http' ||
        v['network'] == 'tcp' ||
        v['type'] == 'socks' && v['version'] == '4',
  );
  if (tcpOnly && (tun || password != null)) {
    // Android VPN hands us UDP DNS even when the upstream carries only TCP.
    if (!doh || resolver == 'quic') resolver = 'https';
    doh = true;
  }
  return {
    'log': {'level': 'warn'},
    if (api != null)
      'experimental': {
        'clash_api': {'external_controller': '127.0.0.1:2091', 'secret': api},
      },
    'inbounds': [
      for (final r in sshRoutes) r.inbound,
      {
        'type': 'mixed',
        'listen': '127.0.0.1',
        'listen_port': port,
        if (mode == 'system') 'set_system_proxy': true,
        if (password != null)
          'users': [
            {'username': 'iran', 'password': password},
          ],
      },
      if (tun)
        {
          'type': 'tun',
          'address': ['172.30.0.1/30', 'fdfe:dcba:9876::1/126'],
          'auto_route': true,
          'strict_route': true,
          'stack': 'mixed',
        },
    ],
    if (pool.isEmpty && out['type'] == 'wireguard')
      'endpoints': [
        {...out, 'tag': 'proxy', if (detour) 'detour': 'upstream'},
      ],
    'outbounds': [
      if (pool.isEmpty && out['type'] != 'wireguard')
        {...out, 'tag': 'proxy', if (detour) 'detour': 'upstream'}
      else if (pool.isNotEmpty) ...[
        {
          'type': smart ? 'selector' : 'urltest',
          // New flows use the selected route. Do not tear down established
          // sessions just because the first latency ranking has completed.
          if (smart) 'interrupt_exist_connections': false,
          if (smart) 'default': 'node-0',
          'tag': 'proxy',
          'outbounds': [for (int i = 0; i < pool.length; i++) 'node-$i'],
          if (!smart) 'url': 'https://www.gstatic.com/generate_204',
          if (!smart) 'interval': '3m',
          if (!smart) 'tolerance': 50,
        },
        for (int i = 0; i < pool.length; i++) {...pool[i], 'tag': 'node-$i'},
      ],
      if (via != null) {...via, 'tag': 'upstream'},
      {'type': 'direct', 'tag': 'direct'},
    ],
    'dns': {
      'servers': [
        {'type': 'local', 'tag': 'bootstrap'},
        if (doh)
          {
            'type': resolver,
            'tag': 'secure',
            'server': resolver == 'quic' ? '94.140.14.14' : dnsHost,
            if (resolver == 'quic')
              'tls': {'enabled': true, 'server_name': 'dns.adguard-dns.com'},
            if (resolver == 'https') 'path': '/dns-query',
            'detour': 'proxy',
          },
      ],
      'final': doh ? 'secure' : 'bootstrap',
    },
    'route': {
      'default_domain_resolver': 'bootstrap',
      'final': 'proxy',
      'auto_detect_interface': tun || bindPhysical,
      'rules': [
        for (final r in sshRoutes) r.rule,
        if (doh) {'port': 53, 'action': 'hijack-dns'},
        if (iran || domains.isNotEmpty) {'action': 'sniff'},
        if (domains.isNotEmpty)
          {'domain_suffix': domains, 'outbound': 'direct'},
        if (iran)
          {
            'domain_suffix': ['.ir'],
            'outbound': 'direct',
          },
        if (lan) {'ip_is_private': true, 'outbound': 'direct'},
        if (networks.isNotEmpty) {'ip_cidr': networks, 'outbound': 'direct'},
        ...apps.desktopRules(),
      ],
    },
  };
}

bool pointsAtListener(J out, int port) {
  if (out['type'] == 'wireguard') {
    return (out['peers'] as List).any(
      (p) => pointsAtListener({
        'server': p['address'],
        'server_port': p['port'],
      }, port),
    );
  }
  if (out['server_port'] != port && out['server_port'] != 2091) return false;
  final name = (out['server'] as String? ?? '').toLowerCase().replaceFirst(
    RegExp(r'\.$'),
    '',
  );
  return name == 'localhost' ||
      name == '0.0.0.0' ||
      name == '::' ||
      InternetAddress.tryParse(name)?.isLoopback == true;
}

J guardConfig(int port, String password, String mode, J state) {
  if (port == 2080 || port == 2091 || password.isEmpty) bad();
  final front = config(
    {
      'type': 'socks',
      'server': '127.0.0.1',
      'server_port': port,
      'version': '5',
      'username': 'iran',
      'password': password,
    },
    mode: mode,
    doh: mode == 'tun' || state['doh'] == true,
    resolver: state['resolver'] ?? 'https',
    dnsHost: state['dnsHost'] ?? '1.1.1.1',
  );
  (front['outbounds'] as List).removeWhere((v) => v['tag'] == 'direct');
  return front;
}

void verifyGuard(J state, AppRoutes apps, {required bool ov}) {
  if (state['kill'] != true) return;
  if (ov) throw StateError('External VPN');
  if (apps.enabled || hasDirectRules(state))
    throw StateError('Direct conflict');
}

class Engine {
  final String? testCore;
  Engine({this.testCore});
  Process? guard;
  bool blocked = false, guardLost = false;
  bool _ending = false;
  Future<void> _launchGuard(String input, bool system) async {
    final bin = testCore ?? binary('sing-box');
    await preflight(bin, false, input);
    final front = await Process.start(bin, ['run', '-c', 'stdin']);
    guard = front;
    front.stderr.drain<void>();
    front.stdout.drain<void>();
    front.exitCode.then((_) async {
      if (guard != front) return;
      guard = null;
      if (_ending) return;
      guardLost = true;
      blocked = false;
      active = null;
      final child = process;
      if (child != null) {
        child.kill();
      } else if (system) {
        _restoring = _restoreProxy();
        await _restoring;
      }
    });
    front.stdin.add(utf8.encode(input));
    await front.stdin.close();
    for (var i = 0; i < 80 && guard == front && process != null; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
      if (await socksReady(2080) && guard == front && process != null) return;
    }
    throw StateError('Core unavailable');
  }

  final ovpn = Ovpn();
  static const channel = MethodChannel('org.iranproxy/tunnel');
  static const systemChannel = MethodChannel('org.iranproxy/system');
  Process? process;
  bool restoreFailed = false;
  Future<void>? _restoring;
  Future<void> _restoreProxy() async {
    try {
      await systemChannel.invokeMethod<void>('restore');
      restoreFailed = false;
    } catch (_) {
      restoreFailed = true;
    }
  }

  Future<void> _release(Process proc, bool system) async {
    if (process != proc) return;
    process = null;
    closeBridges();
    if (guard != null && !_ending && active != null) {
      blocked = true;
      secret = null;
      return;
    }
    active = null;
    if (system) {
      _restoring = _restoreProxy();
      await _restoring;
    }
  }

  String? secret;
  String? active;
  DateTime? since;
  int? localPort;
  String? localPassword;
  static String binary(String name) {
    final dir = File(Platform.resolvedExecutable).parent;
    return '${dir.path}/$name${Platform.isWindows ? ".exe" : ""}';
  }

  // Only an already-approved first hop receives credentials. The target's
  // account and any user-supplied key are excluded from this discovery core.
  Future<String> discoverSsh(
    J target, {
    J? via,
    Map pins = const {},
    SecurityContext? context,
  }) async {
    final transport = SshBridges();
    Process? helper;
    try {
      SshRoute? route;
      if (via != null) {
        if (['wireguard', 'openvpn'].contains(via['type'])) bad();
        final hop = via['type'] == 'ssh'
            ? await transport.wrap(
                pinnedSsh(via, pins),
                token(),
                context: context,
              )
            : via;
        route = await SshRoute.allocate(token(), 'upstream');
        final data = jsonEncode({
          'log': {'disabled': true},
          'inbounds': [route.inbound],
          'outbounds': [
            {...hop, 'tag': 'upstream'},
          ],
          'dns': {
            'servers': [
              {'type': 'local', 'tag': 'bootstrap'},
            ],
          },
          'route': {
            'final': 'upstream',
            'default_domain_resolver': 'bootstrap',
          },
        });
        final executable =
            testCore ??
            (Platform.isAndroid
                ? (await channel.invokeMethod<String>('sshCorePath'))!
                : binary('sing-box'));
        final proc = helper = await Process.start(executable, [
          'run',
          '-c',
          'stdin',
        ]);
        proc.stdout.drain<void>();
        proc.stderr.drain<void>();
        var exited = false;
        proc.exitCode.then((_) {
          exited = true;
        });
        proc.stdin.add(utf8.encode(data));
        await proc.stdin.close().timeout(const Duration(seconds: 3));
        var ready = false;
        for (var i = 0; i < 60 && !exited; i++) {
          if (await socksReady(route.port, auth: true)) {
            ready = true;
            break;
          }
          await Future.delayed(const Duration(milliseconds: 50));
        }
        if (!ready || exited) throw StateError('First hop unavailable');
      }
      if (route == null && (target['ip_transport'] ?? 'direct') == 'direct') {
        return await readSshHostKey(target['server'], target['server_port']);
      }
      final tunnel = await transport.wrap(
        {
          for (final key in [
            'server',
            'server_port',
            'ip_transport',
            'ip_path',
            'ip_sni',
          ])
            if (target.containsKey(key)) key: target[key],
        },
        token(),
        discovery: true,
        route: route,
        context: context,
      );
      return await readSshHostKey(
        tunnel['server'],
        tunnel['server_port'],
        gate: tunnel['client_version'],
      );
    } finally {
      transport.close();
      if (helper != null) {
        final proc = helper;
        proc.kill();
        await proc.exitCode.timeout(
          const Duration(seconds: 2),
          onTimeout: () {
            proc.kill(ProcessSignal.sigkill);
            return -1;
          },
        );
      }
    }
  }

  SshBridges? bridges;
  void closeBridges() {
    bridges?.close();
    bridges = null;
  }

  Future<void> start(J p, J state) async {
    if (active != null) throw StateError('Busy');
    closeBridges();
    bridges = SshBridges();
    try {
      await _start(p, Platform.isAndroid ? androidPlan(state) : state);
    } catch (_) {
      closeBridges();
      rethrow;
    }
  }

  Future<void> _start(J p, J state) async {
    if (active != null) throw StateError('Busy');
    final android = Platform.isAndroid;
    blocked = false;
    guardLost = false;
    _ending = false;
    final guarded = !android && state['kill'] == true;
    final password = android || guarded ? token() : null;
    final x = state['xray'] == true && p['out']['type'] != 'ssh';
    final mode = android ? 'local' : state['mode'] as String;
    final apps = AppRoutes.fromState(
      state,
      android: android,
      windows: Platform.isWindows,
    );
    verifyGuard(state, apps, ov: p['out']['type'] == 'openvpn');
    if (!android && x && apps.enabled) bad();
    final system = Platform.isWindows && mode == 'system';
    if (Platform.isWindows) {
      await _restoring;
      if (restoreFailed) {
        await _restoreProxy();
        if (restoreFailed) throw PlatformException(code: 'system_proxy');
      }
    }
    final port = android || guarded
        ? 20000 + Random.secure().nextInt(25000)
        : 2080;
    localPort = guarded ? 2080 : port;
    localPassword = android ? password : null;
    secret = x ? null : token();
    final pool = <J>[
      if (state['pool'] == true)
        for (final profile in state['profiles'])
          if (profile['star']) profile['out'] as J,
    ];
    if (state['pool'] == true && (x || pool.length < 2 || pool.length > 20))
      bad();
    if (pool.any((p) => ['wireguard', 'openvpn'].contains(p['type']))) bad();
    final via = state['via'] == null
        ? null
        : (state['profiles'] as List)
              .where((v) => v['id'] == state['via'])
              .firstOrNull;
    if (state['via'] != null && (x || via == null || via['id'] == p['id']))
      bad();
    final routesByTag = <String, SshRoute>{};
    Future<J> prepare(J o, {bool second = false}) async {
      if (!android &&
          (pointsAtListener(o, port) || guarded && pointsAtListener(o, 2080)))
        throw StateError('Proxy loop');
      if (o['type'] != 'ssh') return o;
      final wrapped = (o['ip_transport'] ?? 'direct') != 'direct';
      SshRoute? route;
      if (wrapped && (mode == 'tun' || second)) {
        // A wrapped final hop must carry its TCP connection over upstream.
        // TUN sockets also originate in the core so they use the physical interface.
        final tag = second ? 'upstream' : 'direct';
        route = routesByTag[tag] ??= await SshRoute.allocate(token(), tag);
      }
      return bridges!.wrap(
        pinnedSsh(o, state['sshPins'] ?? {}),
        token(),
        route: route,
      );
    }

    final primary = pool.isEmpty
        ? await prepare(p['out'], second: via != null)
        : p['out'] as J;
    for (int n = 0; n < pool.length; n++) {
      pool[n] = await prepare(pool[n]);
    }
    final hop = via == null ? null : await prepare(via['out']);
    final routes = routesFor(state);
    final json = jsonEncode(
      x
          ? xconfig(
              p['out'],
              port,
              password,
              domains: routes.domains,
              networks: routes.networks,
              lan: state['lan'] == true,
              iran: state['iran'] == true,
            )
          : config(
              primary,
              apps: android ? const AppRoutes(AppMode.all, []) : apps,
              pool: pool,
              smart: state['smart'] == true,
              via: hop,
              sshRoutes: routesByTag.values.toList(),
              mode: system || guarded ? 'local' : mode,
              bindPhysical: guarded && mode == 'tun',
              port: port,
              password: password,
              api: secret,
              lan: state['lan'] == true,
              iran: state['iran'] == true,
              domains: routes.domains,
              networks: routes.networks,
              doh: state['doh'] == true,
              resolver: state['resolver'] ?? 'https',
              dnsHost: state['dnsHost'] ?? '1.1.1.1',
            ),
    );
    if (android) {
      await channel.invokeMethod('start', {
        'json': json,
        'port': port,
        'password': password,
        'xray': x,
        'classic': classicAndroid(state),
        'mappedDns': useMappedDns(state, p['out']),
        'exclude': apps.names.join(','),
        'allow': apps.only,
        'kill': state['kill'] == true,
      });
    } else {
      if (x && (mode != 'local' || ['doh'].any((k) => state[k] == true))) bad();
      if (await listening(port) ||
          guarded && await listening(2080) ||
          !x && await listening(2091))
        throw StateError('Port in use');
      await preflight(testCore ?? binary(x ? 'xray' : 'sing-box'), x, json);
      final proc = await Process.start(
        testCore ?? binary(x ? 'xray' : 'sing-box'),
        x ? ['run', '-c', 'stdin:', '-format', 'json'] : ['run', '-c', 'stdin'],
      );
      process = proc;
      proc.stdout.drain<void>();
      proc.stderr.drain<void>();
      proc.exitCode.then((_) => _release(proc, system));
      try {
        proc.stdin.add(utf8.encode(json));
        await proc.stdin.close();
        for (int i = 0; i < 80 && process == proc; i++) {
          await Future.delayed(const Duration(milliseconds: 100));
          if (await socksReady(port, auth: guarded) && process == proc) {
            if (guarded) {
              await _launchGuard(
                jsonEncode(
                  guardConfig(port, password!, system ? 'local' : mode, state),
                ),
                system,
              );
              if (process != proc || guard == null)
                throw StateError('Core unavailable');
            }
            if (system) {
              await systemChannel.invokeMethod<void>('enable');
              if (process != proc || guarded && guard == null) {
                await _restoreProxy();
                throw StateError('Core unavailable');
              }
            }
            active = p['id'];
            since = DateTime.now();
            return;
          }
        }
        throw StateError('Core unavailable');
      } catch (_) {
        await stop();
        rethrow;
      }
    }
    active = p['id'];
    since = DateTime.now();
  }

  Future<void> stop() async {
    closeBridges();
    if (Platform.isAndroid) {
      if (ovpn.attached) {
        await ovpn.stop();
      } else {
        await channel
            .invokeMethod<void>('stop')
            .timeout(const Duration(seconds: 12));
      }
    }
    _ending = true;
    for (final proc in [process, guard].whereType<Process>()) {
      proc.kill();
      await proc.exitCode.timeout(
        const Duration(seconds: 4),
        onTimeout: () {
          proc.kill(ProcessSignal.sigkill);
          return proc.exitCode.timeout(const Duration(seconds: 3));
        },
      );
    }
    await _restoring;
    guard = null;
    blocked = false;
    process = null;
    localPort = null;
    localPassword = null;
    secret = null;
    active = null;
    since = null;
    if (restoreFailed) {
      await _restoreProxy();
      if (restoreFailed) throw PlatformException(code: 'system_proxy');
    }
  }
}

Future<bool> listening(int port) async {
  try {
    (await Socket.connect(
      '127.0.0.1',
      port,
      timeout: const Duration(milliseconds: 200),
    )).destroy();
    return true;
  } catch (_) {
    return false;
  }
}

J xconfig(
  J out,
  int port,
  String? password, {
  List<String> domains = const [],
  List<String> networks = const [],
  bool lan = false,
  bool iran = false,
}) {
  final type = out['type'],
      tls = out['tls'],
      tr = out['transport'],
      reality = tls?['reality'];
  if (![
        'vmess',
        'vless',
        'trojan',
        'shadowsocks',
        'http',
        'socks',
      ].contains(type) ||
      ![null, 'ws', 'grpc', 'xhttp'].contains(tr?['type']))
    bad();
  final server = {'address': out['server'], 'port': out['server_port']};
  final uuid = type == 'vmess' || type == 'vless';
  return {
    'log': {'loglevel': 'warning'},
    if (lan || iran || domains.isNotEmpty || networks.isNotEmpty)
      'routing': {
        'rules': [
          if (networks.isNotEmpty)
            {'type': 'field', 'ip': networks, 'outboundTag': 'direct'},
          if (lan)
            {
              'type': 'field',
              'ip': [
                '10.0.0.0/8',
                '172.16.0.0/12',
                '192.168.0.0/16',
                'fc00::/7',
                '169.254.0.0/16',
                'fe80::/10',
                '127.0.0.0/8',
                '::1/128',
              ],
              'outboundTag': 'direct',
            },
          if (iran || domains.isNotEmpty)
            {
              'type': 'field',
              'domain': [
                if (iran) 'domain:ir',
                for (final d in domains) 'domain:$d',
              ],
              'outboundTag': 'direct',
            },
        ],
      },

    'inbounds': [
      {
        'listen': '127.0.0.1',
        'port': port,
        'protocol': 'socks',
        if (iran || domains.isNotEmpty)
          'sniffing': {
            'enabled': true,
            'destOverride': ['http', 'tls', 'quic'],
            'routeOnly': true,
          },
        'settings': {
          'udp': true,
          'auth': password == null ? 'noauth' : 'password',
          if (password != null)
            'accounts': [
              {'user': 'iran', 'pass': password},
            ],
        },
      },
    ],
    'outbounds': [
      {
        'protocol': type,
        'settings': {
          ...server,
          if (uuid) ...{
            'id': out['uuid'],
            if (type == 'vless')
              'encryption': 'none'
            else
              'security': out['security'] ?? 'auto',
            if (out['flow'] != null) 'flow': out['flow'],
          } else if (out['username'] != null) ...{
            'user': out['username'],
            'pass': out['password'] ?? '',
          } else if (out['password'] != null)
            'password': out['password'],
          if (type == 'shadowsocks') 'method': out['method'],
        },
        'streamSettings': {
          'network': tr?['type'] ?? 'tcp',
          if (tr?['type'] == 'xhttp')
            'xhttpSettings': {
              'host': tr['host'],
              'path': tr['path'],
              'mode': tr['mode'],
            },
          if (tr?['type'] == 'ws')
            'wsSettings': {'path': tr['path'], 'headers': tr['headers'] ?? {}},
          if (tr?['type'] == 'grpc')
            'grpcSettings': {'serviceName': tr['service_name']},
          if (tls?['enabled'] == true) ...{
            'security': reality == null ? 'tls' : 'reality',
            (reality == null ? 'tlsSettings' : 'realitySettings'): {
              'serverName': tls['server_name'],
              'fingerprint': tls['utls']?['fingerprint'] ?? 'chrome',
              if (reality != null) ...{
                'publicKey': reality['public_key'],
                'shortId': reality['short_id'],
              },
            },
          },
        },
      },
      {'tag': 'direct', 'protocol': 'freedom'},
    ],
  };
}

Future<int> ping(J p) async {
  final s = Stopwatch()..start();
  try {
    final out = p['out'];
    final sock = await Socket.connect(
      out['server'],
      out['server_port'],
      timeout: const Duration(seconds: 4),
    );
    sock.destroy();
    return max(1, s.elapsedMilliseconds);
  } catch (_) {
    return -1;
  }
}

int compareServers(J a, J b, String key) {
  int value(J p) =>
      (p['ms'] ?? -1) > 0 ? (p[key] ?? p['ms']) as int : 0x7fffffff;
  final byValue = key == 'name' ? 0 : value(a).compareTo(value(b));
  if (byValue != 0) return byValue;
  return (a['name'] as String).toLowerCase().compareTo(
    (b['name'] as String).toLowerCase(),
  );
}

Future<void> probe(
  List profiles, {
  bool Function()? cancelled,
  void Function(int)? progress,
}) async {
  final queue = profiles.iterator;
  int done = 0;
  Future<void> worker() async {
    while (cancelled?.call() != true && queue.moveNext()) {
      final p = queue.current;
      final samples = <int>[];
      if (![
        'hysteria',
        'hysteria2',
        'tuic',
        'wireguard',
        'openvpn',
      ].contains(p['out']['type'])) {
        for (int n = 0; n < 3; n++) {
          samples.add(await ping(p));
          if (cancelled?.call() == true) return;
        }
      }
      recordProbes(p, samples);
      progress?.call(++done);
    }
  }

  await Future.wait(List.generate(8, (_) => worker()));
}

extension Metrics on Engine {
  Future<(int, int)?> traffic() async {
    if (Platform.isAndroid) {
      final vals = await Engine.channel.invokeListMethod<int>('stats');
      if (vals == null) return ovpn.sample();
      blocked = vals[0] == -1;
      if (blocked) return (0, 0);
      return (vals[1], vals[3]);
    }
    if (secret == null || process == null) return null;
    final client = HttpClient()..findProxy = (_) => 'DIRECT';
    try {
      final req = await client.getUrl(
        Uri.parse('http://127.0.0.1:2091/connections'),
      );
      req.headers.set('Authorization', 'Bearer $secret');
      final res = await req.close();
      if (res.statusCode != 200) return null;
      final val = jsonDecode(await utf8.decoder.bind(res).join());
      return (val['uploadTotal'] as int, val['downloadTotal'] as int);
    } finally {
      client.close(force: true);
    }
  }
}

Future<void> preflight(String exe, bool x, String input) async {
  final process = await Process.start(
    exe,
    x
        ? ['run', '-test', '-c', 'stdin:', '-format', 'json']
        : ['check', '-c', 'stdin'],
  );
  process.stdout.drain<void>();
  process.stderr.drain<void>();
  try {
    process.stdin.add(utf8.encode(input));
    await process.stdin.close().timeout(const Duration(seconds: 4));
    if (await process.exitCode.timeout(const Duration(seconds: 8)) != 0) bad();
  } finally {
    process.kill();
  }
}

Future<bool> socksReady(int port, {bool auth = false}) async {
  Socket? socket;
  try {
    socket = await Socket.connect(
      '127.0.0.1',
      port,
      timeout: const Duration(milliseconds: 250),
    );
    socket.add([5, 1, auth ? 2 : 0]);
    final bytes = await socket
        .expand((e) => e)
        .take(2)
        .toList()
        .timeout(const Duration(milliseconds: 500));
    return bytes.length == 2 && bytes[0] == 5 && bytes[1] == (auth ? 2 : 0);
  } catch (_) {
    return false;
  } finally {
    socket?.destroy();
  }
}

void recordProbes(J p, List<int> samples) {
  if (samples.isEmpty) {
    p['ms'] = -1;
    p['failure'] = null;
    return;
  }
  final good = samples.where((v) => v > 0).toList();
  final failure = ((samples.length - good.length) * 100 / samples.length)
      .round();
  int variation = 0;
  for (int n = 1; n < good.length; n++) {
    variation += (good[n] - good[n - 1]).abs();
  }
  final jitter = variation ~/ max(1, good.length - 1);
  good.sort();
  final latency = good.isEmpty ? -1 : good[good.length ~/ 2];
  final cost = latency < 0 ? 5000 : latency + jitter + failure * 10;
  final score = ((p['score'] ?? cost) * 0.25 + cost * 0.75).round();
  p.addAll({
    'failure': failure,
    'ms': latency,
    'jitter': jitter,
    'score': score,
  });
}

Future<int> downloadTest(Engine engine, Uri target) async {
  if (engine.active == null ||
      engine.localPort == null ||
      target.scheme != 'https' ||
      target.userInfo.isNotEmpty ||
      target.host.isEmpty)
    bad();
  final client = HttpClient()
    ..findProxy = (_) => 'PROXY 127.0.0.1:${engine.localPort}';
  client.autoUncompress = false;
  if (engine.localPassword != null)
    client.addProxyCredentials(
      '127.0.0.1',
      engine.localPort!,
      '',
      HttpClientBasicCredentials('iran', engine.localPassword!),
    );
  try {
    return await (() async {
      final request = await client.getUrl(target);
      request.followRedirects = false;
      request.headers.set('Range', 'bytes=0-2097151');
      final response = await request.close();
      if (![200, 206].contains(response.statusCode)) bad();
      final clock = Stopwatch()..start();
      int size = 0;
      await for (final chunk in response) {
        size += chunk.length;
        if (size >= 2097152) break;
      }
      if (size < 1024) bad();
      return (size * 1000000 / max(clock.elapsedMicroseconds, 1)).round();
    })().timeout(const Duration(seconds: 15));
  } finally {
    client.close(force: true);
  }
}

Future<int> tunnelDelay(Engine engine, Uri url, {int? node}) async {
  final secret = engine.secret;
  if (engine.active == null ||
      engine.secret == null ||
      url.scheme != 'https' ||
      url.host.isEmpty ||
      url.userInfo.isNotEmpty)
    bad();
  final api = Uri.http(
    '127.0.0.1:2091',
    '/proxies/${node == null ? 'proxy' : 'node-$node'}/delay',
    {'url': url.toString(), 'timeout': '8000'},
  );
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  try {
    return await (() async {
      final request = await client.getUrl(api);
      request.followRedirects = false;
      request.headers.set('Authorization', 'Bearer $secret');
      final response = await request.close();
      if (response.statusCode != 200) throw StateError('Tunnel test failed');
      final result = jsonDecode(await response.transform(utf8.decoder).join());
      if (result['delay'] is! int || result['delay'] < 0) bad();
      return result['delay'] as int;
    })().timeout(const Duration(seconds: 10));
  } finally {
    client.close(force: true);
  }
}

Future<void> switchNode(
  Engine engine,
  int node,
  bool Function() current,
) async {
  final secret = engine.secret;
  if (secret == null || !current()) return;
  final client = HttpClient()..findProxy = (_) => 'DIRECT';
  try {
    await (() async {
      final req = await client.putUrl(
        Uri.http('127.0.0.1:2091', '/proxies/proxy'),
      );
      if (engine.secret != secret || !current()) {
        req.abort();
        return;
      }
      req.followRedirects = false;
      req.headers.set('Authorization', 'Bearer $secret');
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode({'name': 'node-$node'}));
      final result = await req.close();
      if (result.statusCode != 204) throw StateError('Selector failed');
    })().timeout(const Duration(seconds: 4));
  } finally {
    client.close(force: true);
  }
}
