import 'dart:io';
import 'package:flutter/material.dart';
import 'engine.dart';
import 'profiles.dart';
import 'ssh.dart';
import 'vault.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(home: Text('Disposable loopback test')));
  try {
    final engine = Engine();
    if (File('/data/data/org.iranproxy.iranproxy/use-http').existsSync()) {
      final proxy=profile({'type':'http','server':'127.0.0.1','server_port':31488},'http','test');
      await engine.start(proxy,{'profiles':[proxy],'mode':'local'});
      print('QA: VPN started HTTP');
      return;
    }
    final target = link('ssh://app-test:fixture%20%40%20test@127.0.0.1:31485');
    final via = link('ssh://app-test:fixture%20%40%20test@127.0.0.1:31487');
    final pins = <String, dynamic>{};
    final hop = await engine.discoverSsh(via['out']);
    pins[sshId(via['out'])] = [hop];
    print('QA: hop key');
    final key = await engine.discoverSsh(
      target['out'],
      via: via['out'],
      pins: pins,
    );
    if (key == hop || key != await engine.discoverSsh(target['out']))
      throw Exception('identities');
    print('QA: routed key');
    pins[sshId(target['out'])] = [key];
    final J state = {
      'profiles': [target, via],
      'mode': 'local',
      'sshPins': pins,
      'via': via['id'],
    };
    await engine.start(target, state);
    print('QA: VPN started');
    for (int n = 0; n < 40; n++) {
      await Future.delayed(const Duration(seconds: 3));
      print("QA stats: ${await Engine.channel.invokeMethod('stats')}");
    }
  } catch (e, st) {
    print('QA FAILURE $e $st');
  }
}
