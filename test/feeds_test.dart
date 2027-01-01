import 'dart:io';
import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:iranproxy/profiles.dart';

void main() {
  test('installation URLs, credentials, limited expiry and metadata', () {
    for (final app in ['v2rayng', 'v2box']) {
      expect(
        feedAddress(
          '$app://install-sub?url=https%3A%2F%2Fexample.test%2Fx%3Fa%3D1%26b%3D2#Test',
        ),
        ('https://example.test/x?a=1&b=2', 'Test'),
      );
    }
    for (final invalid in [
      'http://test.example',
      'https://me:pass@example.test',
      'v2box://install-sub?url=ssh%3A%2F%2Ftest',
    ]) {
      expect(() => feedAddress(invalid), throwsFormatException);
    }
    expect(parseUsage('total=500;expire=999999999999;upload=-5;download=12'), {
      'total': 500,
      'download': 12,
    });
    expect(cleanTitle('base64:${base64Encode(utf8.encode("پرنده"))}'), 'پرنده');
    expect(
      nextFeed([
        <String, dynamic>{'enabled': false, 'last': 0},
      ], 100000000),
      isNull,
    );
  });
  final lab = Platform.environment['SSH_LAB'];
  test(
    'HTTPS redirect, ETag, dedup, protected metadata and rollback',
    () async {
      final ctx = SecurityContext()
        ..useCertificateChain('$lab/cert.pem')
        ..usePrivateKey('$lab/key.pem');
      final trust = SecurityContext()..setTrustedCertificates('$lab/cert.pem');
      final srv = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        ctx,
      );
      addTearDown(() => srv.close(force: true));
      final url = 'https://127.0.0.1:${srv.port}/sub';
      var phase = 0;
      srv.listen((req) async {
        final res = req.response;
        if (req.uri.path == '/sub') {
          await res.redirect(Uri.parse('$url/list'));
          return;
        }
        expect(req.headers.value('user-agent'), 'IPClient');
        if (phase == 0) {
          res.headers.set('profile-title', 'Test');
          res.headers.set('profile-update-interval', '8');
          res.headers.set('subscription-userinfo', 'total=400;download=100');
          res.headers.set('etag', '"set1"');
          res.write(
            base64.encode(
              utf8.encode(
                'socks5://test.invalid:1080#Blue\nhttp://x.invalid:9000#Red',
              ),
            ),
          );
        } else if (phase == 1) {
          expect(req.headers.value('if-none-match'), '"set1"');
          res.statusCode = 304;
        } else if (phase == 2) {
          res.write('http://example.test:80\ninvalid');
        } else {
          res.write('http://x.invalid:9000#Red');
        }
        await res.close();
      });
      final state = <String, dynamic>{'profiles': [], 'feeds': []};
      await refresh(
        state,
        url,
        context: trust,
        settings: {'agent': 'IPClient', 'filter': 'blue'},
      );
      final rows = state['profiles'] as List;
      expect(rows.length, 2);
      final feeds = state['feeds'] as List;
      expect(feedName(feeds.single), 'Test');
      expect(feeds.single['hours'], 8);
      expect(rows.where((p) => belongsTo(p, hash(url), feeds)).length, 1);
      phase = 1;
      await refresh(state, url, context: trust);
      expect(feeds.length, 1);
      expect(feeds.single['usage']['download'], 100);
      phase = 2;
      expect(await scheduled(state, feeds.single, context: trust), false);
      expect(rows.length, 2);
      expect(feeds.single['failures'], 1);
      phase = 3;
      expect(await scheduled(state, feeds.single, context: trust), true);
      expect(rows.single['name'], 'Red');
      expect(feeds.single['removed'], 1);
      expect(feeds.single['retry'], null);
    },
    skip: lab == null,
  );
  test(
    'trusted mirror keeps one owner and endpoint-specific validators',
    () async {
      final tls = SecurityContext()
        ..useCertificateChain('$lab/cert.pem')
        ..usePrivateKey('$lab/key.pem');
      final trust = SecurityContext()..setTrustedCertificates('$lab/cert.pem');
      final srv = await HttpServer.bindSecure(
        InternetAddress.loopbackIPv4,
        0,
        tls,
      );
      addTearDown(() => srv.close(force: true));
      final origin = 'https://127.0.0.1:${srv.port}';
      final state = <String, dynamic>{'profiles': [], 'feeds': []};
      var phase = 0;
      srv.listen((q) async {
        final r = q.response;
        if (q.uri.path == '/primary') {
          expect(q.headers.value('if-none-match'), isNull);
          if (phase == 0) {
            r.statusCode = 503;
          } else {
            r.write('socks5://fresh.test:8443');
          }
        } else {
          r.headers.set('etag', '"private"');
          r.write('socks5://backup.test:443');
        }
        await r.close();
      });
      await refresh(
        state,
        '$origin/primary',
        settings: {'mirrors': '$origin/mirror'},
        context: trust,
      );
      final id = hash('$origin/primary');
      expect(state['feeds'].single['usedMirror'], true);
      expect(state['profiles'].single['owners'], [id]);
      phase = 1;
      await refresh(state, '$origin/primary', context: trust);
      expect(state['feeds'].single['usedMirror'], false);
      expect(state['profiles'].single['out']['server'], 'fresh.test');
      expect(
        () => mirrorLinks(origin, 'http://other.test'),
        throwsFormatException,
      );
    },
    skip: lab == null,
  );
}
