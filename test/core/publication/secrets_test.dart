import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Ninguna clave privada entra en el repositorio: firma de Android, claves
/// de Apple (.p8) y certificados (.p12) (spec 013, RNF-4, plan § 2).
void main() {
  const patterns = ['key.properties', '*.jks', '*.p8', '*.p12'];

  test('.gitignore cubre las claves privadas', () {
    final lines = File('.gitignore')
        .readAsLinesSync()
        .map((line) => line.trim())
        .toSet();
    for (final pattern in patterns) {
      expect(
        lines.any((line) => line == pattern || line.endsWith('/$pattern')),
        isTrue,
        reason: '.gitignore no cubre $pattern',
      );
    }
  });

  test('el repositorio no tiene archivos de claves', () async {
    final result = await Process.run('git', ['ls-files']);
    expect(result.exitCode, 0);
    final tracked = (result.stdout as String)
        .split('\n')
        .where(
          (path) =>
              path.endsWith('key.properties') ||
              path.endsWith('.jks') ||
              path.endsWith('.keystore') ||
              path.endsWith('.p8') ||
              path.endsWith('.p12'),
        )
        .toList();
    expect(tracked, isEmpty);
  });

  // Las claves de Maps son del proyecto de la app (shaddai-68df1), una por
  // plataforma y restringidas. La de las primeras pruebas era de un proyecto
  // ajeno y quedó publicada: no debe volver (solo se guarda su comienzo).
  test('las apps no usan la clave de Maps antigua', () async {
    final result = await Process.run('git', [
      'grep',
      '-l',
      'AIzaSyArQ',
      '--',
      '.',
      ':!test',
    ]);
    expect(result.stdout, isEmpty);
  });
}
