import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'profiles.dart';

Future<String?> scan(BuildContext context) async {
  bool done = false;
  return Navigator.of(context).push<String>(
    MaterialPageRoute(
      builder: (c) => Scaffold(
        appBar: AppBar(title: const Text('QR')),
        body: MobileScanner(
          onDetect: (event) {
            final v = event.barcodes.firstOrNull?.rawValue;
            if (done || v == null || v.isEmpty || !c.mounted) return;
            done = true;
            Navigator.pop(c, v);
          },
        ),
      ),
    ),
  );
}

String compose(String type, Map<String, String> fields, bool tls) {
  String val(String key) => fields[key]?.trim() ?? '';
  String must(String k) => val(k).isEmpty ? bad() : val(k);
  final host = must('host'), port = int.parse(must('port'));
  if (host.contains(RegExp(r'[\s/@?#]')) || port < 1 || port > 65535) bad();
  final uuid = ['vless', 'vmess', 'tuic'].contains(type);
  final user = ['http', 'socks'].contains(type);
  final secure =
      tls || ['anytls', 'tuic', 'hysteria2', 'trojan'].contains(type);
  final obj = {
    'type': type,
    'server': host,
    'server_port': port,
    'tag': val('name'),
    if (uuid) 'uuid': must('uuid'),
    if (user && val('user').isNotEmpty) 'username': val('user'),
    if (!uuid && !user || type == 'tuic')
      'password': must('password')
    else if (user && val('password').isNotEmpty)
      'password': val('password'),
    if (type == 'shadowsocks') 'method': must('cipher'),
    if (type == 'vmess') 'security': 'auto',
    if (secure)
      'tls': {
        'enabled': true,
        'server_name': val('sni').isEmpty ? host : val('sni'),
      },
  };
  return jsonEncode(obj);
}

Future<String?> newProfile(BuildContext context, bool fa) {
  String t(String f, String e) => fa ? f : e;
  String protocol = 'vless';
  bool tls = true;
  String? error;
  final values = <String, String>{'port': '443', 'cipher': 'aes-256-gcm'};
  return showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, update) {
        final user = ['socks', 'http'].contains(protocol),
            uuid = ['vless', 'vmess', 'tuic'].contains(protocol);
        final optional = ['vless', 'vmess', 'http'].contains(protocol);
        return AlertDialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 18,
          ),
          title: Text(t('سرور جدید', 'New server')),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: protocol,
                    items: [
                      for (final k in [
                        'vless',
                        'vmess',
                        'trojan',
                        'shadowsocks',
                        'hysteria2',
                        'tuic',
                        'anytls',
                        'socks',
                        'http',
                      ])
                        DropdownMenuItem(
                          value: k,
                          child: Text(k.toUpperCase()),
                        ),
                    ],
                    onChanged: (v) => update(() {
                      protocol = v!;
                      error = null;
                    }),
                  ),
                  for (final e in {
                    'name': t('نام', 'Name'),
                    'host': t('آدرس', 'Server'),
                    'port': t('درگاه', 'Port'),
                    if (user) 'user': t('نام کاربری', 'Username'),
                    if (uuid) 'uuid': 'UUID',
                    if (!uuid || protocol == 'tuic')
                      'password': t('رمز', 'Password'),
                    if (protocol == 'shadowsocks') 'cipher': 'Cipher',
                    if (optional && tls ||
                        !optional && !user && protocol != 'shadowsocks')
                      'sni': 'SNI',
                  }.entries)
                    TextFormField(
                      key: ValueKey(e.key),
                      initialValue: values[e.key],
                      onChanged: (v) => values[e.key] = v,
                      decoration: InputDecoration(labelText: e.value),
                      textDirection: TextDirection.ltr,
                      autocorrect: false,
                      enableSuggestions: false,
                      obscureText: e.key == 'password',
                    ),
                  if (optional)
                    SwitchListTile(
                      title: const Text('TLS'),
                      value: tls,
                      onChanged: (v) => update(() => tls = v),
                    ),
                  if (error != null) Text(error!),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(t('لغو', 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                try {
                  Navigator.pop(c, compose(protocol, values, optional && tls));
                } catch (_) {
                  update(
                    () => error = t(
                      'اطلاعات را بررسی کنید',
                      'Check required fields',
                    ),
                  );
                }
              },
              child: Text(t('ذخیره', 'Save')),
            ),
          ],
        );
      },
    ),
  );
}
