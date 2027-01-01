import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/engine.dart';
import 'package:iranproxy/route_check.dart';

void main() {
  final lab = Platform.environment['SSH_LAB'];
  const uuid = 'cccccccc-cccc-4ccc-8ccc-cccccccccccc';
  for (final core in ['SB', 'XR']) {
    for (final type in ['socks', 'http', 'vless', 'vmess', 'shadowsocks']) {
      test(
        'HTTPS through $type via $core stays active for three transfers',
        () async {
          final trusted = SecurityContext()
            ..setTrustedCertificates('$lab/cert.pem');
          final cert = SecurityContext()
            ..useCertificateChain('$lab/cert.pem')
            ..usePrivateKey('$lab/key.pem');
          final target = await HttpServer.bindSecure('127.0.0.1', 0, cert);
          addTearDown(() => target.close(force: true));
          int served = 0;
          target.listen((r) async {
            served++;
            r.response.statusCode = 204;
            await r.response.close();
          });
          final server = {
            'type': type,
            'listen': '127.0.0.1',
            'listen_port': 31511,
            if (type == 'shadowsocks') ...{
              'method': 'aes-128-gcm',
              'password': 'test-only',
            } else
              'users': [
                if (type == 'vmess' || type == 'vless')
                  {'uuid': uuid}
                else
                  {'username': 'fixture', 'password': 'test-only'},
              ],
          };
          final out = {
            'type': type,
            'server': '127.0.0.1',
            'server_port': 31511,
            if (type == 'shadowsocks') ...{
              'method': 'aes-128-gcm',
              'password': 'test-only',
            } else if (type == 'vmess' || type == 'vless')
              'uuid': uuid
            else ...{
              'username': 'fixture',
              'password': 'test-only',
            },
          };
          Future<void> start(String id, Map settings, int port) async {
            final p = await Process.start(
              Platform.environment[id]!,
              id == 'XR'
                  ? ['run', '-c', 'stdin:', '-format', 'json']
                  : ['run', '-c', 'stdin'],
            );
            p.stdout.drain<void>();
            p.stderr.transform(utf8.decoder).listen(print);
            addTearDown(() async {
              p.kill();
              await p.exitCode;
            });
            p.stdin.write(jsonEncode(settings));
            await p.stdin.close();
            for (int i = 0; i < 60; i++) {
              if (await listening(port)) return;
              await Future.delayed(const Duration(milliseconds: 80));
            }
            fail('local listener unavailable $id $port');
          }

          await start('SB', {
            'inbounds': [server],
            'outbounds': [
              {'type': 'direct', 'tag': 'loopback'},
            ],
            'route': {
              'rules': [
                {
                  'ip_cidr': ['127.0.0.1/32'],
                  'port': target.port,
                  'outbound': 'loopback',
                },
                {'action': 'reject'},
              ],
            },
          }, 31511);
          await start(
            core,
            core == 'XR'
                ? xconfig(out, 31512, 'sample')
                : config(out, port: 31512, password: 'sample'),
            31512,
          );
          for (int i = 0; i < 3; i++) {
            expect(
              await verifyProxy204(
                31512,
                'sample',
                '127.0.0.1',
                context: trusted,
                httpsPort: target.port,
              ),
              greaterThan(0),
            );
          }
          expect(served, 3);
        },
        skip: lab == null || Platform.environment[core] == null,
      );
    }
  }
}
