import 'dart:io';
import 'dart:async';
import 'package:openvpn_flutter/openvpn_flutter.dart';
import 'vault.dart';

class Ovpn {
  final _client = OpenVPN();
  bool attached = false;
  Future<void> initialize() async {
    if (!_client.initialized)
      await _client.initialize(
        localizedDescription: 'IranProxy',
        showTrafficInNotification: false,
      );
  }

  Future<void> connect(
    J p,
    List<String> apps,
    bool allow,
    String? user,
    String? password,
    String? key,
  ) async {
    await initialize();
    try {
      if (!await _client.connect(
        p['source'],
        'IranProxy',
        username: user,
        password: password,
        privateKeyPassword: key,
        allowedPackages: allow ? apps : null,
        bypassPackages: allow ? null : apps,
      ))
        throw StateError('VPN consent');
      for (int i = 0; i < 90; i++) {
        await Future.delayed(const Duration(milliseconds: 500));
        final stage = await _client.stage();
        if (stage.isConnected) {
          attached = true;
          return;
        }
        if (stage == VPNStage.denied ||
            stage == VPNStage.error ||
            i > 5 && stage.isDisconnected)
          break;
      }
      throw StateError('OpenVPN unavailable');
    } catch (_) {
      await _client.disconnect();
      rethrow;
    }
  }

  Future<void> stop() async {
    await _client.disconnect();
    attached = false;
  }

  Future<(int, int)?> sample() async {
    if (!_client.initialized) await initialize();
    final stage = await _client.stage();
    if (stage.isDisconnected) {
      attached = false;
      return null;
    }
    if (!stage.isConnected && !attached) return null;
    final status = await _client.status();
    attached = true;
    return (
      int.tryParse(status.byteOut ?? '0') ?? 0,
      int.tryParse(status.byteIn ?? '0') ?? 0,
    );
  }

  void dispose() => _client.dispose();
}

Future<void> desktopImport(String content) async {
  final dir = await Directory.systemTemp.createTemp('IranProxy-');
  final profile = File('${dir.path}/IranProxy.ovpn');
  try {
    await profile.writeAsString(content, flush: true);
    final path =
        '${Platform.environment["ProgramFiles"]}\\OpenVPN Connect\\OpenVPNConnect.exe';
    final result = Platform.isMacOS
        ? await Process.run('/usr/bin/open', [
            '-a',
            'OpenVPN Connect',
            profile.path,
          ])
        : await Process.run(path, [
            '--import-profile=${profile.path}',
          ]).timeout(const Duration(seconds: 30));
    if (result.exitCode != 0) throw StateError('Import failed');
  } finally {
    Timer(const Duration(seconds: 90), () async {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    });
  }
}
