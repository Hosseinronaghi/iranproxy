import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'vault.dart';
import 'ssh_route.dart';

Never _bad() => throw const FormatException('Invalid SSH configuration');
String sshId(J out) => "${out['server'].toLowerCase()}:${out['server_port']}";
List<String> hostKeys(dynamic raw) {
  final values = raw is List ? raw : [if (raw != null) raw];
  final keys = <String>{};
  for (final value in values) {
    for (final line in (value as String).split(RegExp(r'[,\r\n]'))) {
      final p = line.trim().split(RegExp(r'\s+'));
      if (p.first.isEmpty) continue;
      if (p.length < 2 ||
          !RegExp(
            r'^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521))$',
          ).hasMatch(p.first))
        _bad();
      final binary = base64.decode(p[1]);
      if (binary.length < 4 + p.first.length + 4 ||
          ByteData.sublistView(binary).getUint32(0) != p.first.length ||
          ascii.decode(binary.sublist(4, 4 + p.first.length)) != p.first)
        _bad();
      keys.add('${p.first} ${base64Encode(binary)}');
    }
  }
  if (keys.length > 16) _bad();
  return keys.toList();
}

String fingerprint(String key) =>
    'SHA256:${base64Encode(sha256.convert(base64.decode(key.split(" ")[1])).bytes).replaceAll("=", "")}';

J normalizeSsh(J o) {
  final host = o['server'], user = o['user'];
  if (host is! String ||
      host.isEmpty ||
      host.contains(RegExp(r'[\s/@?#\x00]')) ||
      user is! String ||
      user.trim().isEmpty ||
      user.contains(RegExp(r'[\r\n\x00]')))
    _bad();
  final key = o['private_key'];
  if (key is List) o['private_key'] = key.cast<String>().join('\n');
  if (key != null &&
      ((o['private_key'] as String).length > 49152 ||
          !o['private_key'].toString().trim().startsWith('-----BEGIN ')))
    _bad();
  if (o['password'] != null && o['password'] is! String ||
      key == null && o['private_key_passphrase'] != null)
    _bad();
  final pins = hostKeys(o['host_key']);
  if (pins.isNotEmpty) {
    o['host_key'] = pins;
  } else {
    o.remove('host_key');
  }
  if (![null, 'direct', 'ws', 'tls', 'wss'].contains(o['ip_transport'])) _bad();
  if (o['ip_path'] != null &&
      (!o['ip_path'].toString().startsWith('/') ||
          o['ip_path'].toString().contains(RegExp(r'[\s#]'))))
    _bad();
  if (o['ip_sni'] != null &&
      !RegExp(r'^[a-zA-Z0-9.:-]+$').hasMatch(o['ip_sni']))
    _bad();
  if (o.containsKey('tls') ||
      o.containsKey('transport') ||
      o.containsKey('private_key_path'))
    _bad();
  return o;
}

J sshUri(Uri u) {
  final q = u.queryParameters;
  final auth = u.userInfo.split(':');
  final mode = q['transport'] ?? q['type'] ?? 'direct';
  if (!['direct', 'tcp', 'ws', 'tls', 'wss'].contains(mode) ||
      ![null, 'none', 'tls'].contains(q['security']))
    _bad();
  if (q.keys.any(
    (k) => ![
      'transport',
      'type',
      'security',
      'host_key',
      'sni',
      'path',
    ].contains(k),
  ))
    _bad();
  final secure = q['security'] == 'tls';
  return normalizeSsh({
    'type': 'ssh',
    'server': u.host,
    'server_port': u.hasPort ? u.port : 22,
    'user': Uri.decodeComponent(auth.first),
    if (auth.length > 1)
      'password': Uri.decodeComponent(auth.skip(1).join(':')),
    if (q['host_key'] != null) 'host_key': q['host_key'],
    if (!['tcp', 'direct'].contains(mode) || secure)
      'ip_transport': secure
          ? (mode == 'ws' || mode == 'wss' ? 'wss' : 'tls')
          : mode,
    if (q['sni'] != null) 'ip_sni': q['sni'],
    if (q['path'] != null) 'ip_path': q['path'],
  });
}

// Keys approved locally are independent of imported/subscription-controlled data.
J pinnedSsh(J input, Map approved) {
  final out = normalizeSsh({...input});
  final keys = hostKeys(approved[sshId(out)]);
  if (keys.isEmpty) _bad();
  final supplied = hostKeys(out['host_key']);
  if (supplied.isNotEmpty &&
      (supplied.length != keys.length || !supplied.every(keys.contains)))
    _bad();
  out['host_key'] = keys;
  out['tcp_keep_alive'] = '30s';
  out['tcp_keep_alive_interval'] = '10s';
  return out;
}

class SshBridges {
  final _listeners = <ServerSocket>[];
  final _sockets = <Socket>{};
  final _web = <WebSocket>{};
  final _http = <HttpClient>{};
  bool _closed = false;
  Future<J> wrap(
    J input,
    String token, {
    SecurityContext? context,
    SshRoute? route,
    bool discovery = false,
  }) async {
    final out = {...input};
    final mode = out.remove('ip_transport') ?? 'direct';
    final String server = out['server'];
    final String name = out.remove('ip_sni') ?? server;
    final String path = out.remove('ip_path') ?? '/';
    if (mode == 'direct' && !discovery) return out;
    if (!['direct', 'tls', 'ws', 'wss'].contains(mode) || _closed) _bad();
    final int port = out['server_port'];
    final listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    if (_closed) {
      await listener.close();
      _bad();
    }
    _listeners.add(listener);
    // A random client identification line gates this short-lived loopback adapter.
    final banner = 'SSH-2.0-IranProxy_$token';
    listener.listen((socket) async {
      if (_closed || _sockets.length >= 12) {
        socket.destroy();
        return;
      }
      _sockets.add(socket);
      final stream = StreamIterator<Uint8List>(socket);
      Socket? tls;
      HttpClient? client;
      WebSocket? ws;
      const timeout = Duration(seconds: 10);
      try {
        final expected = ascii.encode('$banner\r\n');
        final head = <int>[];
        while (head.length < expected.length) {
          if (!await stream.moveNext().timeout(const Duration(seconds: 3)))
            return;
          head.addAll(stream.current);
        }
        for (int i = 0; i < expected.length; i++) {
          if (head[i] != expected[i]) return;
        }
        if (_closed) return;
        // The discovery adapter strips its private gate and passes the
        // library's own SSH identification through without rewriting it.
        if (discovery) head.removeRange(0, expected.length);
        if (mode == 'tls' || mode == 'direct') {
          final raw =
              await (route?.connect(server, port) ??
                  Socket.connect(server, port, timeout: timeout));
          tls = raw;
          if (mode == 'tls')
            tls = await SecureSocket.secure(
              raw,
              host: name,
              context: context,
            ).timeout(timeout);
          if (_closed) return;
          _sockets.add(tls);
          tls.add(head);
          final sink = tls;
          await Future.any([
            socket.addStream(tls),
            () async {
              while (await stream.moveNext()) {
                sink.add(stream.current);
                await sink.flush();
              }
            }(),
          ]);
        } else {
          client = HttpClient(context: context)
            ..connectionTimeout = timeout
            ..findProxy = (_) => 'DIRECT';
          _http.add(client);
          client.connectionFactory = (uri, proxy, proxyPort) async {
            if (uri.scheme != (mode == 'wss' ? 'https' : 'http') ||
                uri.host.toLowerCase() != name.toLowerCase() ||
                uri.port != port)
              _bad();
            if (route != null) {
              Socket? opened;
              var cancelled = false;
              final future = () async {
                final raw = opened = await route.connect(server, port);
                try {
                  if (_closed || cancelled) _bad();
                  if (mode == 'ws') return raw;
                  return await SecureSocket.secure(
                    raw,
                    host: name,
                    context: context,
                  ).timeout(timeout);
                } catch (_) {
                  raw.destroy();
                  rethrow;
                }
              }();
              return ConnectionTask.fromSocket(future, () {
                cancelled = true;
                opened?.destroy();
              });
            }
            if (mode == 'ws') return Socket.startConnect(server, port);
            final task = await Socket.startConnect(server, port);
            Socket? connected;
            final secure = task.socket.then((socket) {
              connected = socket;
              return SecureSocket.secure(socket, host: name, context: context);
            });
            return ConnectionTask.fromSocket(secure, () {
              task.cancel();
              connected?.destroy();
            });
          };
          final uri = Uri(
            scheme: mode,
            host: name,
            port: port,
          ).replace(path: '/').resolve(path);
          if (uri.scheme != mode ||
              uri.host.toLowerCase() != name.toLowerCase() ||
              uri.port != port ||
              uri.userInfo.isNotEmpty)
            _bad();
          ws = await WebSocket.connect(
            uri.toString(),
            customClient: client,
            compression: CompressionOptions.compressionOff,
          ).timeout(timeout);
          if (_closed) return;
          _web.add(ws);
          ws.pingInterval = const Duration(seconds: 30);
          ws.add(Uint8List.fromList(head));
          final sink = ws;
          await Future.any([
            socket.addStream(ws.cast<List<int>>()),
            () async {
              while (await stream.moveNext()) {
                sink.add(stream.current);
              }
            }(),
          ]);
        }
      } catch (_) {
        // Tear down both ends. Never log payloads or credentials.
      } finally {
        socket.destroy();
        _sockets.remove(socket);
        tls?.destroy();
        _sockets.remove(tls);
        client?.close(force: true);
        _http.remove(client);
        _web.remove(ws);
        unawaited(
          ws?.close().catchError((_) {
            return null;
          }),
        );
        await stream.cancel();
      }
    }, onError: (_) {});
    return {
      ...out,
      'client_version': banner,
      'server': '127.0.0.1',
      'server_port': listener.port,
    };
  }

  void close() {
    _closed = true;
    for (final s in _listeners.toList()) {
      s.close();
    }
    for (final s in _sockets.toList()) {
      s.destroy();
    }
    for (final c in _http.toList()) {
      c.close(force: true);
    }
    for (final w in _web.toList()) {
      w.close();
    }
  }
}
