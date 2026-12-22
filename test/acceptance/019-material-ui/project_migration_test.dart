// Spec 019 — Comprobaciones sobre los archivos del proyecto: imports, análisis
// estático, localizaciones generadas, CI, tests de aceptación anteriores y
// constitución (CA-1, CA-2, CA-3, CA-7, CA-8 y CA-9). Las rutas son relativas
// a la raíz del repositorio, donde corre `flutter test`.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Único archivo que puede usar el Material antiguo (plan, sección 8).
const _bridge = 'lib/core/widgets/legacy_material_bridge.dart';

const _projectFolders = ['lib', 'test', 'tool'];

/// Import o export de la biblioteca Material del SDK.
final _oldMaterial = RegExp(
  r'''^\s*(?:import|export)\s+['"]package:flutter/material\.dart['"]''',
  multiLine: true,
);

/// Import de `material_ui` sin alias, `show` ni `hide`.
final _newMaterial = RegExp(
  r'''^import 'package:material_ui/material_ui\.dart';$''',
  multiLine: true,
);

String _path(FileSystemEntity file) => file.path.replaceAll(r'\', '/');

List<File> _dartFiles(String folder) => [
  for (final entity in Directory(folder).listSync(recursive: true))
    if (entity is File && entity.path.endsWith('.dart')) entity,
];

/// Ejecutable [name] (`dart` o `flutter`) del SDK con el que se resolvió el
/// proyecto.
String _sdkTool(String name) {
  final config = File('.dart_tool/package_config.json').absolute;
  final packages =
      (jsonDecode(config.readAsStringSync()) as Map)['packages'] as List;
  final flutter = packages.cast<Map>().singleWhere(
    (package) => package['name'] == 'flutter',
  );
  final package = Directory.fromUri(
    config.uri.resolve(flutter['rootUri'] as String),
  );
  final sdk = package.parent.parent.path;
  return '$sdk/bin/$name${Platform.isWindows ? '.bat' : ''}';
}

String _output(ProcessResult result) => '${result.stdout}\n${result.stderr}';

void main() {
  test('CA-1 (RF-1): el Material del SDK solo se importa una vez, en el puente '
      'aislado', () {
    final imports = <String, int>{};
    for (final folder in _projectFolders) {
      for (final file in _dartFiles(folder)) {
        final count = _oldMaterial.allMatches(file.readAsStringSync()).length;
        if (count > 0) imports[_path(file)] = count;
      }
    }
    expect(imports, {_bridge: 1});
  });

  test('CA-1 (RF-1): solo un archivo de la app (el calendario de Reservas) usa '
      'el puente', () {
    final users = [
      for (final file in _dartFiles('lib'))
        if (RegExp(
          r'''^\s*(?:import|export)\s+['"][^'"]*legacy_material_bridge\.dart['"]''',
          multiLine: true,
        ).hasMatch(file.readAsStringSync()))
          _path(file),
    ];
    expect(users, hasLength(1), reason: 'Archivos que usan el puente: $users');
  });

  test('CA-2 (RF-2, RF-4): el análisis estático no informa de nada', () async {
    final result = await Process.run(_sdkTool('dart'), [
      'analyze',
      '--fatal-infos',
      '.',
    ]);
    expect(result.exitCode, 0, reason: _output(result));
    expect(result.stdout, contains('No issues found'));
  }, timeout: const Timeout(Duration(minutes: 5)));

  test(
    'CA-2 (RF-2): los avisos de obsoletos solo se silencian en el puente',
    () {
      final ignore = RegExp(
        r'//\s*ignore(?:_for_file)?:.*deprecated_member_use',
      );
      final silenced = [
        for (final folder in _projectFolders)
          for (final file in _dartFiles(folder))
            if (_path(file) != _bridge &&
                ignore.hasMatch(file.readAsStringSync()))
              _path(file),
      ];
      expect(silenced, isEmpty);

      final options = File('analysis_options.yaml').readAsStringSync();
      expect(
        options,
        isNot(
          matches(RegExp(r'deprecated_member_use\w*\s*:\s*(ignore|false)')),
        ),
      );
      expect(
        options,
        isNot(
          matches(
            RegExp(r'''^\s*-\s*['"]?(lib|test|tool)/''', multiLine: true),
          ),
        ),
        reason: 'El análisis no puede excluir carpetas del proyecto',
      );
    },
  );

  test(
    'CA-3 (RF-2): regenerar las localizaciones da los mismos archivos, que el '
    'análisis (CA-2) ya comprueba, sin las clases obsoletas del SDK',
    () async {
      // Se regeneran en una copia, para no tocar el repositorio.
      final copy = Directory.systemTemp.createTempSync('spec019_l10n');
      addTearDown(() => copy.deleteSync(recursive: true));
      Directory('${copy.path}/.dart_tool').createSync();
      for (final name in [
        'pubspec.yaml',
        'l10n.yaml',
        '.dart_tool/package_config.json',
      ]) {
        File(name).copySync('${copy.path}/$name');
      }
      final l10n = Directory('${copy.path}/lib/l10n')
        ..createSync(recursive: true);
      final generated = <String>[];
      for (final file in Directory('lib/l10n').listSync().whereType<File>()) {
        final name = _path(file).split('/').last;
        if (name.startsWith('app_localizations') && name.endsWith('.dart')) {
          generated.add(name);
        } else {
          file.copySync('${l10n.path}/$name');
        }
      }
      expect(generated, isNotEmpty);

      final result = await Process.run(_sdkTool('flutter'), [
        'gen-l10n',
      ], workingDirectory: copy.path);
      expect(result.exitCode, 0, reason: _output(result));

      for (final name in generated) {
        final regenerated = File('${l10n.path}/$name').readAsStringSync();
        expect(
          regenerated == File('lib/l10n/$name').readAsStringSync(),
          isTrue,
          reason: 'lib/l10n/$name no coincide con lo que genera Flutter',
        );
        final usesOldClasses =
            regenerated.contains('package:flutter_localizations/') &&
            RegExp(r'\bGlobal(Material|Cupertino)Localizations\b')
                .hasMatch(regenerated) &&
            !regenerated.contains('package:material_ui/');
        expect(
          usesOldClasses,
          isFalse,
          reason: '$name usa las localizaciones obsoletas del SDK',
        );
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );

  test('CA-7 (RF-5): el paso de análisis del CI no tolera los "info"', () {
    final commands = [
      for (final line in File('.github/workflows/ci.yml').readAsLinesSync())
        if (!line.trimLeft().startsWith('#')) line,
    ];
    final analyze = commands.where((line) => line.contains('flutter analyze'));
    // El nombre del paso también puede citar el comando.
    expect(
      analyze.where((line) => !line.contains('name:')),
      isNotEmpty,
      reason: 'El CI debe ejecutar flutter analyze',
    );
    for (final line in analyze) {
      expect(line, isNot(contains('no-fatal')));
      expect(line, isNot(contains('||')));
    }
    expect(
      commands.where((line) => line.contains('continue-on-error')),
      isEmpty,
    );
  });

  // El resto del CA-8 (que nada más cambie) se comprueba con el diff de git.
  for (final path in [
    '017-shop-admin/shop_access_and_listing_test.dart',
    '017-shop-admin/shop_detail_and_lifecycle_test.dart',
    '017-shop-admin/shop_form_and_images_test.dart',
    '017-shop-admin/shop_i18n_theme_a11y_test.dart',
    '018-shop-invoices/shop_invoice_detail_void_and_product_protection_test.dart',
    '018-shop-invoices/shop_invoice_form_test.dart',
    '018-shop-invoices/shop_invoices_access_and_history_test.dart',
    '018-shop-invoices/shop_invoices_i18n_theme_a11y_test.dart',
  ]) {
    test('CA-8 (RF-6): $path importa Material de material_ui', () {
      final source = File('test/acceptance/$path').readAsStringSync();
      expect(_oldMaterial.allMatches(source), isEmpty);
      expect(_newMaterial.allMatches(source), hasLength(1));
    });
  }

  test('CA-9 (RF-7): el principio 1 de la constitución nombra los paquetes de '
      'UI de Flutter', () {
    final principle = File('docs/constitution.md')
        .readAsLinesSync()
        .singleWhere((line) => line.startsWith('1. **Stack mínimo.**'));
    expect(principle, contains('Flutter'));
    expect(principle, contains('material_ui'));
    expect(principle, contains('cupertino_ui'));
  });
}
