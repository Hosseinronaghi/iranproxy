import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// Probe through the same authenticated SOCKS listener used by Android's VPN.
// No direct fallback, destination lookup, redirects or user-provided headers.
Future<int> verifyProxy204(
  int port,
  String? password,
  String host, {
  SecurityContext? context,
  int httpsPort = 443,
}) async {
  final clock = Stopwatch()..start();
  final socket = await Socket.connect(
    InternetAddress.loopbackIPv4,
    port,
    timeout: const Duration(seconds: 2),
  );
  SecureSocket? tls;
  Future<int> check() async {
    final chunks = StreamIterator<Uint8List>(socket);
    final bytes = <int>[];
    Future<List<int>> read(int n) async {
      while (bytes.length < n) {
        if (!await chunks.moveNext())
          throw const SocketException('Short SOCKS reply');
        bytes.addAll(chunks.current);
        if (bytes.length > 1024)
          throw const FormatException('Oversized SOCKS reply');
      }
      final data = bytes.sublist(0, n);
      bytes.removeRange(0, n);
      return data;
    }

    final auth = password == null ? 0 : 2;
    socket.add([5, 1, auth]);
    final choice = await read(2);
    if (choice[0] != 5 || choice[1] != auth)
      throw const FormatException('SOCKS auth method');
    if (password != null) {
      final pass = utf8.encode(password);
      if (pass.isEmpty || pass.length > 255)
        throw const FormatException('SOCKS auth length');
      socket.add([1, 4, ...ascii.encode('iran'), pass.length, ...pass]);
      final result = await read(2);
      if (result[0] != 1 || result[1] != 0)
        throw const FormatException('SOCKS auth failed');
    }
    if (!RegExp(r'^[a-zA-Z0-9.-]{1,253}$').hasMatch(host))
      throw const FormatException('Host');
    socket.add([
      5,
      1,
      0,
      3,
      host.length,
      ...ascii.encode(host),
      httpsPort >> 8,
      httpsPort & 255,
    ]);
    final reply = await read(4);
    if (reply[0] != 5 || reply[1] != 0 || reply[2] != 0)
      throw const SocketException('Proxy route failed');
    final length = switch (reply[3]) {
      1 => 4,
      4 => 16,
      3 => (await read(1)).single,
      _ => throw const FormatException('SOCKS address'),
    };
    await read(length + 2);
    if (bytes.isNotEmpty) throw const FormatException('Unexpected SOCKS data');
    final secure = await SecureSocket.secure(
      socket,
      host: host,
      context: context,
      supportedProtocols: ['http/1.1'],
    );
    tls = secure;
    secure.write(
      'GET /generate_204 HTTP/1.1\r\nHost: $host\r\nConnection: close\r\n\r\n',
    );
    await secure.flush();
    final line = <int>[];
    await for (final data in secure) {
      for (final b in data) {
        if (b == 10) {
          if (!RegExp(
            r'^HTTP/1\.[01] 204(?: |\r|$)',
          ).hasMatch(ascii.decode(line))) {
            throw const HttpException('Expected HTTP 204');
          }
          return clock.elapsedMilliseconds.clamp(1, 60000);
        }
        if (line.length >= 512)
          throw const FormatException('Long HTTP status line');
        line.add(b);
      }
    }
    throw const HttpException('Missing HTTP status');
  }

  try {
    return await check().timeout(const Duration(seconds: 10));
  } finally {
    tls?.destroy();
    socket.destroy();
  }
}
