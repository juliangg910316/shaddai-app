import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../helpers/fake_booking.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_web_app.dart';

/// Las flechas de mes del calendario de Reservas en la app real (spec 019,
/// plan D-5): `table_calendar` las pinta con un `InkWell` del Material
/// antiguo, que sin el puente lanza «No Material widget found».
void main() {
  for (final (platform, isWeb) in [('Android', false), ('Web', true)]) {
    testWidgets('las flechas del calendario se ven y cambian de mes, sin '
        'excepciones, en $platform', (tester) async {
      final pump = isWeb ? pumpWebApp : pumpMobileApp;
      await pump(
        tester,
        location: '/booking',
        user: testClient,
        overrides: bookingScheduleOverrides(bookings: FakeBookingRepository()),
      );
      expect(tester.takeException(), isNull);

      Finder arrow(IconData icon) => find.descendant(
        of: find.byType(TableCalendar<dynamic>),
        matching: find.byIcon(icon),
      );
      Future<void> tapArrow(IconData icon) async {
        await tester.ensureVisible(arrow(icon));
        await settleWeb(tester);
        await tester.tap(arrow(icon));
        await settleWeb(tester);
        expect(tester.takeException(), isNull);
      }

      expect(arrow(Icons.chevron_left), findsOneWidget);
      expect(arrow(Icons.chevron_right), findsOneWidget);
      expect(find.text('Noviembre de 2026'), findsOneWidget);

      await tapArrow(Icons.chevron_right);
      expect(find.text('Diciembre de 2026'), findsOneWidget);

      await tapArrow(Icons.chevron_left);
      expect(find.text('Noviembre de 2026'), findsOneWidget);
    });
  }
}
