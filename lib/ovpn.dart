import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'dart:async';
import 'package:openvpn_flutter/openvpn_flutter.dart';
import 'vault.dart';

class Ovpn {
  final _client = OpenVPN();
  bool attached = false;
  int _generation = 0;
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
    _generation++;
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
    _generation++;
    await _client.disconnect();
    for (int i = 0; i < 15; i++) {
      final stage = await _client.stage();
      if (stage.isDisconnected ||
          stage == VPNStage.denied ||
          stage == VPNStage.error) {
        attached = false;
        return;
      }
      await Future.delayed(const Duration(milliseconds: 200));
    }
    throw StateError('OpenVPN stop not confirmed');
  }

  Future<(int, int)?> sample() async {
    final version = _generation;
    if (!_client.initialized) await initialize();
    final stage = await _client.stage();
    if (version != _generation) return null;
    if (stage.isDisconnected) {
      attached = false;
      return null;
    }
    if (!stage.isConnected && !attached) return null;
    final status = await _client.status();
    if (version != _generation) return null;
    attached = true;
    return (
      int.tryParse(status.byteOut ?? '0') ?? 0,
      int.tryParse(status.byteIn ?? '0') ?? 0,
    );
  }

  void dispose() => _client.dispose();
}

Directory portableHandoff() =>
    Directory('${Directory.systemTemp.path}/IranProxy-handoff');

Future<Directory> importRoot() async => Directory(
  '${(await getApplicationSupportDirectory()).path}/openvpn-handoff',
);

// Remove only stale files we created. Never follow a link or delete unrelated files.
Future<void> cleanImports({Directory? folder}) async {
  try {
    final root = folder ?? await importRoot();
    if (await FileSystemEntity.type(root.path, followLinks: false) !=
        FileSystemEntityType.directory)
      return;
    final cutoff = DateTime.now().subtract(const Duration(seconds: 90));
    await for (final entry in root.list(followLinks: false)) {
      if (entry is! Directory ||
          !entry.uri.pathSegments
              .where((s) => s.isNotEmpty)
              .last
              .startsWith('transfer-'))
        continue;
      try {
        final f = File('${entry.path}/IranProxy.ovpn');
        if (await FileSystemEntity.type(f.path, followLinks: false) ==
                FileSystemEntityType.file &&
            (await f.lastModified()).isBefore(cutoff)) {
          await f.delete();
          await entry.delete();
        }
      } on FileSystemException {
        continue;
      }
    }
  } on FileSystemException {
    return;
  }
}

Future<void> desktopImport(String content, {Directory? folder}) async {
  final root = folder ?? await importRoot();
  await root.create(recursive: true);
  if (await FileSystemEntity.type(root.path, followLinks: false) !=
      FileSystemEntityType.directory)
    throw StateError('Unavailable');
  final dir = await root.createTemp('transfer-');
  final profile = File('${dir.path}/IranProxy.ovpn');
  var accepted = false;
  Future<void> remove() async {
    try {
      await profile.delete();
      await dir.delete();
    } on FileSystemException {
      return;
    }
  }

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
    accepted = true;
  } finally {
    if (accepted) {
      Timer(const Duration(seconds: 90), remove);
    } else {
      await remove();
    }
  }
}
