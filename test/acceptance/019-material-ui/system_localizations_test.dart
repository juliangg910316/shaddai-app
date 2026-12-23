// Spec 019 — Los textos propios de los widgets del sistema siguen saliendo en
// el idioma elegido con `material_ui` y `cupertino_ui` (CA-4, CA-5 y CA-6), en
// Web y en Android/iOS.
import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_booking.dart';
import '../../helpers/fake_error_reporter.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_web_app.dart';

/// Monta la app real en [location], en Web o en móvil, con el idioma elegido.
Future<void> _pump(
  WidgetTester tester, {
  required bool isWeb,
  required String language,
  required String location,
  required FakeErrorReporter reporter,
}) async {
  final overrides = bookingScheduleOverrides(bookings: FakeBookingRepository());
  final stored = {'language': language};
  if (isWeb) {
    await pumpWebApp(
      tester,
      location: location,
      user: testAdmin,
      stored: stored,
      errorReporter: reporter,
      overrides: overrides,
    );
  } else {
    await pumpMobileApp(
      tester,
      location: location,
      user: testAdmin,
      stored: stored,
      errorReporter: reporter,
      overrides: overrides,
    );
  }
}

void _expectClean(WidgetTester tester, FakeErrorReporter reporter) {
  expect(tester.takeException(), isNull);
  expect(reporter.flutterErrors, isEmpty);
  expect(reporter.records, isEmpty);
}

/// Textos del selector de fecha abierto, sin los de la agenda de detrás.
List<String> _datePickerTexts(WidgetTester tester) => [
  for (final text in tester.widgetList<Text>(
    find.descendant(
      of: find.byType(DatePickerDialog),
      matching: find.byType(Text),
    ),
  ))
    text.data ?? text.textSpan?.toPlainText() ?? '',
];

void main() {
  for (final (caseId, language, help, accept, cancel, month) in [
    ('CA-4', 'es', 'Seleccionar fecha', 'aceptar', 'cancelar', 'noviembre'),
    ('CA-5', 'pt', 'Selecione a data', 'ok', 'cancelar', 'novembro'),
  ]) {
    for (final isWeb in [true, false]) {
      testWidgets('$caseId (RF-3): el selector de fecha de la agenda está en '
          '"$language" (${isWeb ? 'Web' : 'móvil'})', (tester) async {
        final reporter = FakeErrorReporter();
        await _pump(
          tester,
          isWeb: isWeb,
          language: language,
          location: '/admin',
          reporter: reporter,
        );

        await tester.tap(find.byKey(const ValueKey('agenda-date')));
        await settleWeb(tester);

        expect(find.byType(DatePickerDialog), findsOneWidget);
        final texts = _datePickerTexts(tester);
        // Encabezado y mes del calendario ("ahora" es el 10/11/2026).
        expect(texts, contains(help));
        expect(texts, contains(startsWith(month)));
        // Botones, sin fijar mayúsculas (las decide el paquete).
        final lowerCase = [for (final text in texts) text.toLowerCase()];
        expect(lowerCase, contains(accept));
        expect(lowerCase, contains(cancel));
        _expectClean(tester, reporter);
      });
    }
  }

  for (final (language, back, today) in [
    ('es', 'Atrás', 'Hoy'),
    ('pt', 'Voltar', 'Hoje'),
  ]) {
    for (final isWeb in [true, false]) {
      testWidgets(
        'CA-6 (RF-3): las localizaciones Material y Cupertino existen '
        'y están en "$language" (${isWeb ? 'Web' : 'móvil'})',
        (tester) async {
          final reporter = FakeErrorReporter();
          await _pump(
            tester,
            isWeb: isWeb,
            language: language,
            location: isWeb ? '/' : '/home',
            reporter: reporter,
          );

          final context = tester.element(find.byType(Scaffold).first);
          expect(Localizations.localeOf(context).languageCode, language);

          final material = Localizations.of<MaterialLocalizations>(
            context,
            MaterialLocalizations,
          );
          final cupertino = Localizations.of<CupertinoLocalizations>(
            context,
            CupertinoLocalizations,
          );
          expect(material, isNotNull);
          expect(cupertino, isNotNull);
          expect(material!.backButtonTooltip, back);
          expect(cupertino!.todayLabel, today);
          _expectClean(tester, reporter);
        },
      );
    }
  }
}
