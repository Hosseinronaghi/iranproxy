import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dartssh2/dartssh2.dart' show SSHClient, SSHSocket;
import 'ssh.dart';

// This separate handshake never receives account credentials. Reject the
// connection at key exchange, then require explicit fingerprint approval.
// The actual SSH session still checks the exact pinned key in sing-box.
Future<String> readSshHostKey(String host, int port, {String? gate}) async {
  const limit = Duration(seconds: 9);
  final socket = await SSHSocket.connect(host, port, timeout: limit);
  SSHClient? client;
  String? candidate;
  try {
    if (gate != null) socket.sink.add(ascii.encode('$gate\r\n'));
    client = SSHClient(
      socket,
      username: '',
      keepAliveInterval: null,
      handshakeTimeout: limit,
      onVerifyHostKeyBlob: (_, _, blob) {
        if (blob.length < 8 || blob.length > 16384) return false;
        final n = ByteData.sublistView(blob).getUint32(0);
        if (n < 1 || n > 64 || n > blob.length - 4) return false;
        final type = ascii.decode(blob.sublist(4, n + 4), allowInvalid: true);
        candidate = '$type ${base64Encode(blob)}';
        return false;
      },
    );
    client.done.ignore();
    try {
      await client.authenticated.timeout(limit);
    } catch (_) {
      if (candidate == null) rethrow;
    }
    if (candidate == null) throw StateError('SSH identity unavailable');
    return hostKeys(candidate).single;
  } finally {
    client?.close();
    socket.destroy();
  }
}
