import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shaddai/l10n/app_localizations.dart';

import '../../helpers/fake_booking.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_web_app.dart';

// Spec 009, cambio del 2026-12-28: el aviso de «Eliminar mi cuenta» nombra
// también las compras de la tienda registradas a nombre de la clienta. Las
// frases literales son las del plan, § 13.

const _keptData = <String, String>{
  'es':
      'El salón conservará tus turnos y las compras de la tienda registradas '
      'a tu nombre, con tu nombre y tu WhatsApp.',
  'pt':
      'O salão manterá seus horários e as compras da loja registradas em seu '
      'nome, com seu nome e WhatsApp.',
};

/// Abre el perfil de una clienta con sesión, en Web o en Android, con el
/// idioma [language] guardado.
Future<void> _openProfile(
  WidgetTester tester, {
  required bool isWeb,
  required String language,
}) async {
  final pump = isWeb ? pumpWebApp : pumpMobileApp;
  await pump(
    tester,
    location: '/profile',
    user: testClient,
    stored: {'language': language},
    overrides: bookingScheduleOverrides(bookings: FakeBookingRepository()),
  );
  expect(webLocation(tester).path, '/profile');
}

void main() {
  for (final isWeb in [true, false]) {
    final platform = isWeb ? 'Web' : 'Android';

    for (final MapEntry(key: language, value: keptData) in _keptData.entries) {
      testWidgets('CA-1 (RF-32): el aviso de eliminar la cuenta dice que el '
          'salón conserva los turnos y las compras de la tienda '
          '($platform, ${language.toUpperCase()})', (tester) async {
        await _openProfile(tester, isWeb: isWeb, language: language);

        final l10n = lookupAppLocalizations(Locale(language));
        final action = find.text(l10n.deleteAccountAction.toUpperCase());
        expect(action, findsOneWidget);
        await tester.ensureVisible(action);
        await tester.pump();
        await tester.tap(action);
        await settleWeb(tester);

        final notice = find.byType(AlertDialog);
        expect(notice, findsOneWidget, reason: 'se abre el aviso');
        expect(
          find.descendant(of: notice, matching: find.textContaining(keptData)),
          findsOneWidget,
        );
      });
    }
  }
}
