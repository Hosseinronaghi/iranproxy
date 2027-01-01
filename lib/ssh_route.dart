import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

// A separate authenticated listener inside the selected core. Only the SSH
// transport uses it. Its rule precedes DNS, LAN and per-application bypasses.
class SshRoute {
  final int port;
  final String password;
  final String outbound;
  SshRoute(this.port, this.password, this.outbound);

  static Future<SshRoute> allocate(String password, String outbound) async {
    final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = s.port;
    await s.close();
    return SshRoute(port, password, outbound);
  }

  Map<String, dynamic> get inbound => {
    'type': 'socks',
    'tag': 'ssh-socket-$outbound',
    'listen': '127.0.0.1',
    'listen_port': port,
    'users': [
      {'username': 'iran', 'password': password},
    ],
  };
  Map<String, dynamic> get rule => {
    'inbound': ['ssh-socket-$outbound'],
    'action': 'route',
    'outbound': outbound,
  };

  // TLS and WebSocket both need a fresh, unlistened Socket. Pair the two
  // ends locally and only accept the connection from our own source port.
  Future<Socket> connect(String host, int targetPort) async {
    final local = InternetAddress.loopbackIPv4;
    final listener = await ServerSocket.bind(local, 0);
    const limit = Duration(seconds: 3);
    Socket? client;
    try {
      final self = client = await Socket.connect(
        local,
        listener.port,
        timeout: limit,
      );
      final peer = await listener
          .firstWhere((s) {
            if (s.remotePort == self.port &&
                s.remoteAddress.address == local.address)
              return true;
            s.destroy();
            return false;
          })
          .timeout(limit);
      unawaited(_forward(peer, host, targetPort));
      return self;
    } catch (_) {
      client?.destroy();
      rethrow;
    } finally {
      await listener.close();
    }
  }

  Future<void> _forward(Socket peer, String host, int targetPort) async {
    Socket? remote;
    try {
      final socket = remote = await Socket.connect(
        InternetAddress.loopbackIPv4,
        port,
        timeout: const Duration(seconds: 2),
      );
      final chunks = StreamIterator<Uint8List>(socket);
      final buffer = <int>[];
      Future<List<int>> read(int n) async {
        while (buffer.length < n) {
          if (!await chunks.moveNext())
            throw const SocketException('No SSH route');
          buffer.addAll(chunks.current);
        }
        final data = buffer.sublist(0, n);
        buffer.removeRange(0, n);
        return data;
      }

      Future<void> handshake() async {
        socket.add([5, 1, 2]);
        final method = await read(2);
        if (method[0] != 5 || method[1] != 2)
          throw const FormatException('SSH route authentication required');
        final pass = ascii.encode(password);
        socket.add([1, 4, ...ascii.encode('iran'), pass.length, ...pass]);
        final ok = await read(2);
        if (ok[0] != 1 || ok[1] != 0)
          throw const SocketException('SSH route rejected');
        final ip = InternetAddress.tryParse(host);
        final address = ip?.rawAddress ?? ascii.encode(host);
        if (address.isEmpty || address.length > 255)
          throw const FormatException('Host');
        socket.add([
          5,
          1,
          0,
          if (ip == null) ...[
            3,
            address.length,
          ] else if (address.length == 4)
            1
          else
            4,
          ...address,
          targetPort >> 8,
          targetPort & 255,
        ]);
        final reply = await read(4);
        if (reply[0] != 5 || reply[1] != 0 || reply[2] != 0)
          throw const SocketException('SSH route failed');
        final n = switch (reply[3]) {
          1 => 4,
          4 => 16,
          3 => (await read(1)).single,
          _ => throw const FormatException('SOCKS address'),
        };
        await read(n + 2);
      }

      await handshake().timeout(const Duration(seconds: 9));
      // The server banner can arrive with the last SOCKS response.
      if (buffer.isNotEmpty) peer.add(buffer);
      await Future.any([
        socket.addStream(peer),
        () async {
          while (await chunks.moveNext()) {
            peer.add(chunks.current);
            await peer.flush();
          }
        }(),
      ]);
    } catch (_) {
      // Surface a closed connection, never retry outside the chosen route.
    } finally {
      peer.destroy();
      remote?.destroy();
    }
  }
}
