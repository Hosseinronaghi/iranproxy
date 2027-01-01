import 'ssh.dart';
import 'package:file_selector/file_selector.dart';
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
  if (type == 'ssh') {
    final key = val('auth') == 'key';
    final transport = val('transport').isEmpty ? 'direct' : val('transport');
    if (!key && (fields['password'] ?? '').isEmpty) bad();
    return jsonEncode(
      normalizeSsh({
        'type': 'ssh',
        'tag': val('name'),
        'server': host,
        'server_port': port,
        'user': must('user'),
        if (key) ...{
          'private_key': must('key') + '\n',
          if ((fields['phrase'] ?? '').isNotEmpty)
            'private_key_passphrase': fields['phrase'],
        } else
          'password': fields['password'],
        if (val('pins').isNotEmpty) 'host_key': val('pins'),
        if (transport != 'direct') 'ip_transport': transport,
        if (transport != 'direct' && val('sni').isNotEmpty)
          'ip_sni': val('sni'),
        if (transport.contains('ws'))
          'ip_path': val('path').isEmpty ? '/' : val('path'),
      }),
    );
  }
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
        final ssh = protocol == 'ssh', keyAuth = values['auth'] == 'key';
        final method = values['transport'] ?? 'direct';
        final user = ['ssh', 'socks', 'http'].contains(protocol),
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
                        'ssh',
                      ])
                        DropdownMenuItem(
                          value: k,
                          child: Text(k.toUpperCase()),
                        ),
                    ],
                    onChanged: (v) => update(() {
                      if (ssh || v == 'ssh') {
                        values['port'] = v == 'ssh' ? '22' : '443';
                        for (final field in [
                          'password',
                          'key',
                          'phrase',
                          'user',
                          'sni',
                        ]) {
                          values.remove(field);
                        }
                      }
                      protocol = v!;
                      error = null;
                    }),
                  ),
                  if (ssh) ...[
                    DropdownButtonFormField<String>(
                      initialValue: method,
                      isExpanded: true,
                      items: [
                        for (final mode in ['direct', 'tls', 'ws', 'wss'])
                          DropdownMenuItem(
                            value: mode,
                            child: Text('SSH · ${mode.toUpperCase()}'),
                          ),
                      ],
                      onChanged: (v) => update(() => values['transport'] = v!),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(t('کلید خصوصی', 'Private key')),
                      value: keyAuth,
                      onChanged: (v) =>
                          update(() => values['auth'] = v ? 'key' : 'password'),
                    ),
                    if (keyAuth)
                      OutlinedButton.icon(
                        icon: const Icon(Icons.key),
                        label: Text(
                          values.containsKey('key')
                              ? t('تعویض کلید', 'Replace key')
                              : t('فایل کلید خصوصی', 'Select private key'),
                        ),
                        onPressed: () async {
                          try {
                            final f = await openFile();
                            if (f == null) return;
                            if (await f.length() > 49152) bad();
                            final k = await f.readAsString();
                            if (!k.trim().startsWith('-----BEGIN ')) bad();
                            if (c.mounted)
                              update(() {
                                values['key'] = k;
                                error = null;
                              });
                          } catch (_) {
                            if (c.mounted)
                              update(
                                () => error = t('کلید نامعتبر', 'Invalid key'),
                              );
                          }
                        },
                      ),
                  ],
                  for (final e in {
                    'name': t('نام', 'Name'),
                    'host': t('آدرس', 'Server'),
                    'port': t('درگاه', 'Port'),
                    if (user) 'user': t('نام کاربری', 'Username'),
                    if (uuid) 'uuid': 'UUID',
                    if ((!uuid || protocol == 'tuic') && !(ssh && keyAuth))
                      'password': t('رمز', 'Password'),
                    if (ssh && keyAuth)
                      'phrase': t(
                        'رمز کلید (اختیاری)',
                        'Passphrase (optional)',
                      ),
                    if (ssh && (method != 'direct' || keyAuth))
                      'pins': t(
                        'کلید عمومی میزبان (اختیاری)',
                        'Host public key (optional)',
                      ),
                    if (ssh && method.contains('ws'))
                      'path': t('مسیر وب‌سوکت', 'WebSocket path'),
                    if (protocol == 'shadowsocks') 'cipher': 'Cipher',
                    if (ssh && method != 'direct' ||
                        optional && tls ||
                        !optional && !user && protocol != 'shadowsocks')
                      'sni': 'SNI',
                  }.entries)
                    TextFormField(
                      key: ValueKey('${ssh}_${e.key}'),
                      initialValue: values[e.key],
                      onChanged: (v) => values[e.key] = v,
                      decoration: InputDecoration(labelText: e.value),
                      textDirection: TextDirection.ltr,
                      autocorrect: false,
                      enableSuggestions: false,
                      obscureText: ['phrase', 'password'].contains(e.key),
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
                  final fields = {...values};
                  if (ssh && method == 'direct' && !keyAuth)
                    fields.remove('pins');
                  Navigator.pop(c, compose(protocol, fields, optional && tls));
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
