import 'package:flutter/material.dart';
import 'vault.dart';
Future<void> main() async {
 WidgetsFlutterBinding.ensureInitialized();
 try {
 final vault=await Vault.open();
 final state=await vault.load();
 runApp(MaterialApp(home:Scaffold(body:Center(child:Text("IranProxy · ${state['profiles'].length}")))));
 }catch(_){runApp(const MaterialApp(home:Center(child:Text('Storage locked / مخزن قفل است'))));}
}
