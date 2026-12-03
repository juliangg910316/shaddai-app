import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/payment_settings_model.dart';
import 'package:shaddai/features/booking/presentation/deposit_payment_dialog.dart';
import 'package:shaddai/features/profile/presentation/profile_cards.dart';

import '../../helpers/deposit_fixtures.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_web_app.dart';

/// «Ver datos de pago» en el turno activo del Perfil (spec 014, RF-19,
/// RF-20).
void main() {
  late FakeBookingRepository bookings;

  Future<void> pump(
    WidgetTester tester, {
    String status = 'waiting_confirmation',
    PaymentSettingsModel payment = ready,
  }) async {
    bookings = FakeBookingRepository(mine: [active(status: status)]);
    await pumpMobileApp(
      tester,
      location: '/profile',
      user: testClient,
      stored: {'language': 'es'},
      appointments: null,
      overrides: bookingScheduleOverrides(
        bookings: bookings,
        config: FakeConfigRepository(payment: payment),
      ),
    );
  }

  Finder inCard(Finder finder) =>
      find.descendant(of: find.byType(ProfileActiveCard), matching: finder);

  testWidgets('mientras espera confirmación, abre los datos de pago', (
    tester,
  ) async {
    await pump(tester);
    final button = inCard(find.text(viewPayment));
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await settleWeb(tester);
    expect(find.byType(DepositPaymentDialog), findsOneWidget);
    expect(find.text('Seña: R\$ 16,50'), findsOneWidget);
  });

  testWidgets('confirmado, no lo ofrece (RF-20)', (tester) async {
    await pump(tester, status: 'confirmed');
    expect(inCard(find.text(viewPayment)), findsNothing);
  });

  testWidgets('sin datos de Pix, no lo ofrece', (tester) async {
    await pump(tester, payment: const PaymentSettingsModel());
    expect(inCard(find.text(viewPayment)), findsNothing);
  });
}
