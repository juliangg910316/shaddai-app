import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/app_version.dart';

/// La versión de la app y sus tiendas (spec 013, RF-9; plan D-2).
void main() {
  test('appBuild es el número de compilación de pubspec.yaml', () {
    final line = File('pubspec.yaml')
        .readAsLinesSync()
        .firstWhere((line) => line.startsWith('version:'));
    final build = int.parse(line.split('+').last.trim());
    expect(appBuild, build);
  });

  test('cada plataforma abre su tienda', () {
    expect(
      storeLinkFor(TargetPlatform.android),
      Uri.parse(
        'https://play.google.com/store/apps/details?id=com.juliangg.shaddai',
      ),
    );
    final ios = storeLinkFor(TargetPlatform.iOS);
    expect(ios.host, 'apps.apple.com');
  });
}
