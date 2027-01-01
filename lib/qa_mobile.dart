import 'dart:io';
import 'package:flutter/material.dart';
import 'engine.dart';
import 'profiles.dart';
import 'ssh.dart';
import 'vault.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(home: Text('Disposable test client')));
  try {
    final engine = Engine();
    final kind = File('/data/data/org.iranproxy.iranproxy/scenario').readAsStringSync().trim();
    final http = kind == 'http';
    final advanced = kind == 'advanced';
    final target = http ? profile({'type':'http','server':'127.0.0.1','server_port':31488},'http','test') : link('ssh://apptest:labpass@127.0.0.1:31485');
    final via = link('ssh://apptest:labpass@127.0.0.1:31487');
    final pins = <String, dynamic>{};
    if (!http) {
      if (advanced) pins[sshId(via['out'])] = [await engine.discoverSsh(via['out'])];
      final key = await engine.discoverSsh(target['out'], via: advanced?via['out']:null, pins:pins);
      if (advanced && key != await engine.discoverSsh(target['out'])) throw Exception('identities');
      pins[sshId(target['out'])]=[key];
    }
    final J state = {'profiles':[target,via],'mode':'local','sshPins':pins,
      if (advanced) 'via':via['id'], if(advanced) 'classicAndroid':false};
    final command=File('/data/data/org.iranproxy.iranproxy/reconnect');
    for (int n=1;n<=2;n++) {
      final clock=Stopwatch()..start();
      await engine.start(target,state);
      print('QA: VPN started $kind $n in ${clock.elapsedMilliseconds}ms');
      for(int i=0;i<800 && !command.existsSync();i++) {
        await Future.delayed(const Duration(milliseconds: 200));
      }
      if (!command.existsSync()) return;
      command.deleteSync();
      clock.reset();
      await engine.stop();
      print('QA: stopped $n in ${clock.elapsedMilliseconds}ms');
    }
  } catch(e,st){print('QA FAILURE $e $st');}
}
