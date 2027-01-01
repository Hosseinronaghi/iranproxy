import 'dart:convert';
import 'dart:io';
import 'package:image/image.dart' as im;

void main(List<String> args) {
  final source = im.decodePng(
    base64Decode(
      File(
        'tool/dove.png.b64',
      ).readAsStringSync().replaceAll(RegExp(r'\s+'), ''),
    ),
  )!;
  if (source.width != 1024 || source.height != 1024)
    throw StateError('Bad logo');
  im.Image resize(int size) => im.copyResize(
    source.convert(numChannels: 4),
    width: size,
    height: size,
    interpolation: im.Interpolation.average,
  );
  void save(String path, int size) {
    final file = File(path);
    file.parent.createSync(recursive: true);
    file.writeAsBytesSync(im.encodePng(resize(size), level: 9));
    if (im.decodePng(file.readAsBytesSync())!.width != size)
      throw StateError(path);
  }

  save('assets/dove.png', 128);
  for (final target in args) {
    switch (target) {
      case 'android':
        for (final e in {
          'mdpi': 48,
          'hdpi': 72,
          'xhdpi': 96,
          'xxhdpi': 144,
          'xxxhdpi': 192,
        }.entries) {
          save(
            'android/app/src/main/res/mipmap-${e.key}/ic_launcher.png',
            e.value,
          );
        }
      case 'windows':
        final data = im.IcoEncoder().encodeImages([
          for (final n in [16, 24, 32, 48, 64, 128, 256]) resize(n),
        ]);
        final file = File('windows/runner/resources/app_icon.ico');
        file.parent.createSync(recursive: true);
        file.writeAsBytesSync(data);
      case 'macos':
        for (final n in [16, 32, 64, 128, 256, 512, 1024]) {
          save(
            'macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_$n.png',
            n,
          );
        }
    }
  }
}
