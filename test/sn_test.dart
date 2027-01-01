import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/profiles.dart';
import 'package:iranproxy/sn.dart';

// Written by Java ByteBufferOutput 5.2.1, independently of the Dart codec.
const fixture =
    'sn://ssh?eNpjYGBgKEktLtHLzCtLzMl8MoODgQFIJz9lBEr0KdxYdGPTzdYby2_33Nhi5ejkrKjQCJLoBItsvLH8ZpvC2wV7327tamwEACcuISg';
void main() {
  test('NekoBox Java interchange with Persian name and emoji', () {
    final p = parse(fixture).$1.single;
    expect(p['name'], 'ایران 🕊');
    expect(p['out'], {
      'type': 'ssh',
      'server': 'test.invalid',
      'server_port': 2200,
      'user': 'alice',
      'password': ' آزمایش:ABC! ',
    });
    expect(readSn(writeSn(p['out'], p['name'])).$1, p['out']);
  });
  test('copied message with markup, duplicates and plain profiles', () {
    final parsed = parse(
      'سرور من\n**$fixture**\n$fixture\nhttp://localhost:8888',
    );
    expect(parsed.$1.length, 2);
  });
  test('oversized expansion and incomplete links are rejected', () {
    for (final s in [
      'sn://ssh? enjoying MD html',
      'sn://ssh?',
      'sn://ssh?aaaa',
      fixture.substring(0, 36),
      'sn://ssh?${base64Url.encode(zlib.encode(List.filled(70000, 65)))}',
    ]) {
      expect(() => parse(s), throwsFormatException);
    }
  });
  test('long fields, one-character fields and encrypted key metadata', () {
    final out = {
      'type': 'ssh',
      'server': 'a',
      'server_port': 22,
      'user': 'u',
      'private_key': 'K' * 5000,
      'private_key_passphrase': r'$%^ 456',
    };
    expect(readSn(writeSn(out, 'پرنده')).$1, out);
  });
}
