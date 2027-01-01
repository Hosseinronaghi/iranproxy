// NekoBox universal SSH interchange. Only the fixed SSH record is supported.
// Never deserialize classes or apply custom config supplied in a shared URL.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

const _limit = 65536;
Never _invalid() => throw const FormatException('Invalid SSH link');

class _Bounded implements Sink<List<int>> {
  final buffer = BytesBuilder();
  @override
  void add(List<int> data) {
    if (buffer.length + data.length > _limit) _invalid();
    buffer.add(data);
  }

  @override
  void close() {}
}

class _Record {
  final Uint8List data;
  int at = 0;
  _Record(this.data);
  int read() => at < data.length ? data[at++] : _invalid();
  int integer() => read() | read() << 8 | read() << 16 | read() << 24;
  int continuation() {
    final b = read();
    return b & 192 == 128 ? b & 63 : _invalid();
  }

  // Kryo's high-bit ASCII terminator and length-prefixed Java UTF-16 units.
  String string() {
    var b = read();
    final chars = <int>[];
    if (b < 128) {
      while (b < 128) {
        chars.add(b);
        b = read();
      }
      chars.add(b & 127);
    } else {
      var length = b & 63;
      if (b & 64 != 0) {
        for (var shift = 6; ; shift += 7) {
          if (shift > 20) _invalid();
          b = read();
          length |= (b & 127) << shift;
          if (b < 128) break;
        }
      }
      if (length > data.length - at + 1) _invalid();
      for (var i = 1; i < length; i++) {
        b = read();
        if (b < 128) {
          chars.add(b);
        } else if (b >= 194 && b <= 223) {
          chars.add((b & 31) << 6 | continuation());
        } else if (b >= 224 && b <= 239) {
          final c = (b & 15) << 12 | continuation() << 6 | continuation();
          if (c < 2048) _invalid();
          chars.add(c);
        } else {
          _invalid();
        }
      }
    }
    return String.fromCharCodes(chars);
  }
}

(Map<String, dynamic>, String) readSn(String raw) {
  final compressed = raw.startsWith('sn://ssh?');
  if (!compressed && !raw.startsWith('sn://ssh:') || raw.length > 100000)
    _invalid();
  final payload = Uri.decodeComponent(raw.substring(9).split('#').first);
  if (!RegExp(r'^[a-zA-Z0-9_+/\-]+={0,2}$').hasMatch(payload)) _invalid();
  final bytes = base64Url.decode(base64Url.normalize(payload));
  final bounded = _Bounded();
  if (compressed) {
    final sink = zlib.decoder.startChunkedConversion(bounded);
    sink.add(bytes);
    sink.close();
  } else {
    bounded.add(bytes);
  }
  final r = _Record(bounded.buffer.takeBytes());
  if (r.integer() != 0) _invalid();
  final host = r.string(),
      port = r.integer(),
      user = r.string(),
      auth = r.integer();
  final out = <String, dynamic>{
    'type': 'ssh',
    'server': host,
    'server_port': port,
    'user': user,
  };
  if (auth == 1) {
    out['password'] = r.string();
  } else if (auth == 2) {
    out['private_key'] = r.string();
    final phrase = r.string();
    if (phrase.isNotEmpty) out['private_key_passphrase'] = phrase;
  } else if (auth != 0) {
    _invalid();
  }
  final keys = r
      .string()
      .split(RegExp('[,\\r\\n]'))
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList();
  if (keys.isNotEmpty) out['host_key'] = keys;
  final extra = r.integer();
  if (extra != 1 && extra != 0) _invalid();
  final name = r.string();
  while (r.at < r.data.length) {
    if (r.string().trim().isNotEmpty) _invalid();
  }
  if (user.trim().isEmpty || host.contains(RegExp(r'[\s/@?#]'))) _invalid();
  return (out, name);
}

String writeSn(Map out, String name) {
  final b = BytesBuilder();
  void integer(int value) => b.add(
    (ByteData(4)..setUint32(0, value, Endian.little)).buffer.asUint8List(),
  );
  void string(String v) {
    if (v.length > _limit) _invalid();
    final units = v.codeUnits;
    if (units.length > 1 && units.length <= 32 && units.every((u) => u < 128)) {
      b.add(units.sublist(0, units.length - 1));
      b.addByte(units.last | 128);
      return;
    }
    var n = units.length + 1;
    b.addByte(128 | (n & 63) | (n >= 64 ? 64 : 0));
    n >>= 6;
    while (n > 0) {
      b.addByte((n & 127) | (n >= 128 ? 128 : 0));
      n >>= 7;
    }
    for (final u in units) {
      if (u < 128) {
        b.addByte(u);
        continue;
      }
      if (u < 2048) {
        b.addByte(192 | (u >> 6));
      } else {
        b.addByte(224 | (u >> 12));
        b.addByte(128 | ((u >> 6) & 63));
      }
      b.addByte(128 | (u & 63));
    }
  }

  integer(0);
  string(out['server']);
  integer(out['server_port']);
  string(out['user']);
  if (out['private_key'] != null) {
    integer(2);
    final key = out['private_key'];
    string(key is List ? key.join('\n') : key);
    string(out['private_key_passphrase'] ?? '');
  } else if (out['password'] != null) {
    integer(1);
    string(out['password']);
  } else {
    integer(0);
  }
  final keys = out['host_key'];
  string(keys is List ? keys.join('\n') : keys ?? '');
  integer(1);
  string(name);
  string('');
  string('');
  if (b.length > _limit) _invalid();
  return 'sn://ssh?${base64Url.encode(zlib.encode(b.takeBytes())).replaceAll('=', '')}';
}
