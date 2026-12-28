// Spec 020 — Volver a la agenda en pantalla pequeña (CA-30, RF-21).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/pump_web_app.dart';
import 'layout_and_menu_test.dart'
    show
        PanelData,
        Section,
        byKey,
        expectClean,
        menu,
        pumpPanel,
        resize,
        sectionOf,
        sections,
        tapSection;

final _toAgenda = byKey('admin-back-to-agenda');
final _backButton = find.byType(BackButton);

/// Cualquier flecha de volver, sea o no de un [BackButton]: así se detecta
/// también un segundo botón hecho a mano.
final _backArrow = find.byWidgetPredicate(
  (w) =>
      w is Icon &&
      const [
        Icons.arrow_back,
        Icons.arrow_back_rounded,
        Icons.arrow_back_ios,
        Icons.arrow_back_ios_rounded,
        Icons.arrow_back_ios_new,
        Icons.arrow_back_ios_new_rounded,
      ].contains(w.icon),
);

void _expectSingleBack() {
  expect(_backButton, findsOneWidget);
  expect(_backArrow, findsOneWidget);
}

void _expectNoBack() {
  expect(_toAgenda, findsNothing);
  expect(_backButton, findsNothing);
  expect(_backArrow, findsNothing);
}

/// Toca el botón de volver y comprueba que se llega a la agenda.
Future<void> _backToAgenda(WidgetTester tester, Section from) async {
  await tester.tap(_backButton);
  await settleWeb(tester);
  expect(byKey('agenda-header'), findsOneWidget);
  expect(byKey(from.marker), findsNothing);
  expect(webLocation(tester).path, '/admin');
}

void main() {
  for (final id in ['clients', 'services', 'schedule']) {
    final section = sectionOf(id);

    /// Abre la sección desde el menú con 1280 px y estrecha la ventana.
    Future<PanelData> openAndNarrow(WidgetTester tester) async {
      final data = PanelData();
      await pumpPanel(tester, web: true, data: data);
      await tapSection(tester, id);
      expect(byKey(section.marker), findsOneWidget);
      _expectNoBack();

      await resize(tester, 700, 800);
      expect(menu, findsNothing);
      expect(webLocation(tester).path, section.path);
      expect(byKey(section.marker), findsOneWidget);
      expect(_toAgenda, findsOneWidget);
      _expectSingleBack();
      return data;
    }

    testWidgets('CA-30 (RF-21): en Web, ${section.label} abierta desde el menú '
        'muestra al pasar a 700 px un botón que vuelve a la agenda', (
      tester,
    ) async {
      final data = await openAndNarrow(tester);
      await _backToAgenda(tester, section);
      expectClean(tester, data);
    });

    testWidgets(
      'CA-30 (RF-21): en Web, en ${section.label} el botón desaparece '
      'y vuelve el menú al pasar de 700 a 1280 px',
      (tester) async {
        final data = await openAndNarrow(tester);
        await resize(tester, 1280, 800);
        expect(menu, findsOneWidget);
        expect(webLocation(tester).path, section.path);
        expect(byKey(section.marker), findsOneWidget);
        _expectNoBack();
        expectClean(tester, data);
      },
    );
  }

  for (final section in sections.where((s) => s.id != 'agenda')) {
    testWidgets('CA-30 (RF-21): en Web, abrir ${section.path} con 700 px deja '
        'un solo botón de volver, que lleva a la agenda', (tester) async {
      final data = PanelData();
      await pumpPanel(
        tester,
        web: true,
        location: section.path,
        width: 700,
        data: data,
      );
      expect(menu, findsNothing);
      expect(webLocation(tester).path, section.path);
      expect(byKey(section.marker), findsOneWidget);
      _expectSingleBack();

      await _backToAgenda(tester, section);
      expectClean(tester, data);
    });
  }

  testWidgets('CA-30 (RF-21): en Web, la agenda abierta con 700 px no lleva '
      'botón de volver', (tester) async {
    await pumpPanel(tester, web: true, width: 700);
    expect(byKey('agenda-header'), findsOneWidget);
    _expectNoBack();
  });
}
