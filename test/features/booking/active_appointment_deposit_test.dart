import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/data/models/deposit_model.dart';
import 'package:shaddai/data/models/payment_settings_model.dart';
import 'package:shaddai/features/booking/presentation/booking_view.dart';
import 'package:shaddai/features/booking/presentation/deposit_payment_dialog.dart';

import '../../helpers/deposit_fixtures.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

/// «Ver datos de pago» en el turno activo de Reservas (spec 014, RF-19,
/// RF-20).
void main() {
  late FakeBookingRepository bookings;

  Future<void> pump(
    WidgetTester tester,
    AppointmentModel appointment, {
    PaymentSettingsModel payment = ready,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 2400);
    addTearDown(tester.view.reset);
    bookings = FakeBookingRepository(mine: [appointment]);
    await pumpApp(
      tester,
      stored: {'language': 'es'},
      home: const BookingView(),
      overrides: bookingDataOverrides(
        bookings: bookings,
        config: FakeConfigRepository(payment: payment),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('mientras espera confirmación con seña, abre los datos de '
      'pago (RF-19)', (tester) async {
    await pump(tester, active());
    final button = find.text(viewPayment);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(find.byType(DepositPaymentDialog), findsOneWidget);
    expect(find.text('Seña: R\$ 16,50'), findsOneWidget);
  });

  testWidgets('desaparece cuando la admin lo confirma (RF-20)', (tester) async {
    await pump(tester, active());
    expect(find.text(viewPayment), findsOneWidget);
    bookings.emitMine([active(status: 'confirmed')]);
    await tester.pumpAndSettle();
    expect(find.text(viewPayment), findsNothing);
  });

  testWidgets('no sale sin seña, sin nada que pagar o sin datos de Pix', (
    tester,
  ) async {
    await pump(tester, active(deposit: null));
    expect(find.text(viewPayment), findsNothing);

    await pump(
      tester,
      active(
        deposit: const DepositModel(percent: 30, cents: 1650, dueCents: 0),
      ),
    );
    expect(find.text(viewPayment), findsNothing);

    await pump(tester, active(), payment: const PaymentSettingsModel());
    expect(find.text(viewPayment), findsNothing);
  });
}
