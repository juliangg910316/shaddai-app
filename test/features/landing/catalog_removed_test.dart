import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/features/landing/landing_section.dart';

import '../../helpers/pump_web_app.dart';

/// El catálogo de imágenes fijas se quitó el 2026-12-09 (cambio de las
/// specs 002, 003 y 004): ni en la web ni en Servicios, ni sus textos ni sus
/// imágenes. La lista de precios y los combos siguen, en vivo de Firestore.
void main() {
  const catalogTexts = [
    'Material del estudio',
    'Catálogo de',
    'Los precios vigentes son los de la lista de precios.',
    'Más páginas del catálogo en Instagram',
  ];

  test('no hay sección de catálogo', () {
    expect(
      [for (final s in LandingSection.values) s.name],
      [
        'hero',
        'marquee',
        'prices',
        'combos',
        'info',
        'gallery',
        'about',
        'contact',
        'footer',
      ],
    );
  });

  testWidgets('la landing web, sin catálogo ni su enlace en la barra', (
    tester,
  ) async {
    await pumpWebApp(tester);
    for (final text in catalogTexts) {
      expect(find.text(text, skipOffstage: false), findsNothing, reason: text);
    }
    expect(find.text('CATÁLOGO'), findsNothing);
    expect(find.text('SERVICIOS'), findsWidgets);
    expect(find.text('SOBRE MÍ'), findsWidgets);
  });

  testWidgets('el menú lateral, sin el enlace al catálogo', (tester) async {
    await pumpWebApp(tester, width: 600);
    await tester.tap(find.byTooltip('Abrir menú'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(RegExp('cat[áa]logo', caseSensitive: false)),
      findsNothing,
    );
  });

  testWidgets('la pestaña Servicios, sin catálogo', (tester) async {
    await pumpMobileApp(tester, location: '/services');
    final scrollable = find.byType(Scrollable).first;
    // Baja hasta el final para construir toda la pestaña.
    await tester.scrollUntilVisible(
      find.text('Información importante'),
      300,
      scrollable: scrollable,
    );
    for (final text in catalogTexts) {
      expect(find.text(text, skipOffstage: false), findsNothing, reason: text);
    }
  });

  test('sin las imágenes ni los textos del catálogo', () {
    expect(Directory('assets/images/landing/catalogo').existsSync(), isFalse);
    expect(
      File('pubspec.yaml').readAsStringSync(),
      isNot(contains('catalogo')),
    );
    for (final arb in ['lib/l10n/app_es.arb', 'lib/l10n/app_pt.arb']) {
      final keys = (jsonDecode(File(arb).readAsStringSync()) as Map).keys;
      expect(
        keys.where(
          (k) =>
              k.toString().contains('Catalog') ||
              k.toString().contains('catalog'),
        ),
        isEmpty,
        reason: arb,
      );
    }
  });
}
