import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// El nombre de la app bajo su icono, en Android y en iOS (spec 013, RF-6,
/// plan § 2). Los iconos se generan con `flutter_launcher_icons` (D-7) y se
/// comprueban a mano en el emulador y en el simulador.
String read(String path) => File(path).readAsStringSync();

void main() {
  const name = 'Studio Shaddai';

  test('Android: la etiqueta de la app sale de @string/app_name', () {
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    expect(manifest, contains('android:label="@string/app_name"'));
  });

  for (final values in ['values', 'values-pt']) {
    test('Android: app_name es «$name» en $values', () {
      final strings = read('android/app/src/main/res/$values/strings.xml');
      expect(strings, contains('<string name="app_name">$name</string>'));
    });
  }

  test('iOS: CFBundleDisplayName es «$name»', () {
    final plist = read('ios/Runner/Info.plist');
    expect(
      plist,
      matches(
        RegExp(
          r'<key>CFBundleDisplayName</key>\s*<string>Studio Shaddai</string>',
        ),
      ),
    );
  });

  test('los iconos se generan del sello (D-7)', () {
    final config = read('flutter_launcher_icons.yaml');
    expect(config, contains('assets/icon/'));
    expect(File('assets/icon/app_icon.png').existsSync(), isTrue);
  });

  // Chrome guarda los favicons aparte y no los vuelve a pedir para la misma
  // dirección: la versión en la dirección le obliga a pedir el del sello. El
  // de 192 px es para pantallas de alta densidad (el de 16 px se ve borroso).
  test('Web: la pestaña usa el icono del sello, con versión', () {
    final html = read('web/index.html');
    expect(
      html,
      contains(
        '<link rel="icon" type="image/png" sizes="16x16" '
        'href="favicon.png?v=3"',
      ),
    );
    expect(
      html,
      contains(
        '<link rel="icon" type="image/png" sizes="192x192" '
        'href="icons/Icon-192.png?v=3"',
      ),
    );
    expect(
      html,
      contains('<link rel="apple-touch-icon" href="icons/Icon-192.png?v=3"'),
    );
  });
}
