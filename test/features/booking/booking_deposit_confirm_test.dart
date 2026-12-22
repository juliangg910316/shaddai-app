import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/platform/platform_provider.dart';
import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/busy_slot_model.dart';
import 'package:shaddai/data/models/deposit_model.dart';
import 'package:shaddai/data/models/payment_settings_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/data/models/user_model.dart';
import 'package:shaddai/features/booking/logic/bookable_catalog.dart';
import 'package:shaddai/features/booking/logic/salon_time.dart';
import 'package:shaddai/features/booking/presentation/booking_view.dart';
import 'package:shaddai/features/booking/presentation/deposit_payment_dialog.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';

import '../../helpers/booking_steps.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_price_list.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

/// La seña en la confirmación y los datos de pago tras guardar (spec 014,
/// RF-14 a RF-17, RF-21 a RF-23, RF-25). "Ahora" es el martes 10/11/2026 a
/// las 7:00; la reserva elige las 10:00 y el primer servicio de la lista de
/// los tests, el spa de manos de R$ 55 (seña del 30 %: R$ 16,50).
const ready = PaymentSettingsModel(
  depositPercent: 30,
  pixKeyType: PixKeyType.cnpj,
  pixKey: '12345678000195',
  pixName: 'Studio Shaddai',
  pixCity: 'Curitiba',
);

const depositNote =
    'Para asegurar el horario se cobra una seña del 30 % del total: '
    'R\$ 16,50. Después de agendar verás el QR de Pix.';
const pendingNote = 'El turno quedará esperando la confirmación de Beidis.';

DateTime at(int hour, [int minute = 0]) =>
    DateTime.utc(2026, 11, 10, hour, minute);

const spa = BookedServiceModel(
  kind: BookedKind.service,
  id: 'spa',
  name: BilingualText(es: 'Spa de manos', pt: 'Spa das mãos'),
  priceCents: 5500,
  durationMinutes: 45,
);

/// Su turno de las 9:00 con el spa y una seña de R$ 16,50 [deposit].
AppointmentModel withDeposit({DepositModel? deposit}) => AppointmentModel(
  id: 't1',
  clientId: testClient.uid,
  clientName: testClient.displayName,
  clientPhone: testClient.phoneNumber!,
  startTime: fromSalon(at(9)),
  endTime: fromSalon(at(9, 45)),
  status: 'waiting_confirmation',
  createdAt: bookingTestNow,
  bookedItems: const [spa],
  deposit: deposit,
);

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump();
  }
}

Future<void> animate(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await settle(tester);
}

Finder inDialog(Finder finder) =>
    find.descendant(of: find.byType(AlertDialog), matching: finder);

void main() {
  late FakeBookingRepository bookings;
  late FakeConfigRepository config;

  Future<void> pump(
    WidgetTester tester, {
    PaymentSettingsModel payment = ready,
    UserModel? user,
    bool web = false,
    List<AppointmentModel> mine = const [],
    List<BusySlot> busy = const [],
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 2400);
    addTearDown(tester.view.reset);
    bookings = FakeBookingRepository(mine: mine, busy: busy);
    config = FakeConfigRepository(payment: payment);
    await pumpApp(
      tester,
      stored: {'language': 'es'},
      home: const BookingView(),
      priceListRepository: FakePriceListRepository(stored: testPriceList()),
      overrides: [
        ...bookingDataOverrides(bookings: bookings, config: config, user: user),
        isWebProvider.overrideWithValue(web),
      ],
    );
    await settle(tester);
  }

  Future<void> confirm(WidgetTester tester) async {
    await tester.tap(inDialog(find.byType(ElevatedButton)));
    await animate(tester);
  }

  group('la confirmación (RF-14, RF-15)', () {
    testWidgets('con la seña activada, el importe y para qué se cobra, en '
        'lugar del aviso de hoy', (tester) async {
      await pump(tester);
      await openBookingConfirmation(tester, settle: () => animate(tester));
      expect(inDialog(find.text(depositNote)), findsOneWidget);
      expect(inDialog(find.text(pendingNote)), findsNothing);
    });

    testWidgets('con la seña desactivada en la clienta, la de hoy', (
      tester,
    ) async {
      await pump(tester, user: testClient.copyWith(depositRequired: false));
      await openBookingConfirmation(tester, settle: () => animate(tester));
      expect(inDialog(find.text(pendingNote)), findsOneWidget);
      expect(inDialog(find.textContaining('seña')), findsNothing);
    });

    testWidgets('con el porcentaje en 0, la de hoy', (tester) async {
      await pump(
        tester,
        payment: const PaymentSettingsModel(depositPercent: 0),
      );
      await openBookingConfirmation(tester, settle: () => animate(tester));
      expect(inDialog(find.text(pendingNote)), findsOneWidget);
      expect(inDialog(find.textContaining('seña')), findsNothing);
    });

    testWidgets('sin los datos de Pix, la de hoy (RF-28)', (tester) async {
      await pump(tester, payment: const PaymentSettingsModel());
      await openBookingConfirmation(tester, settle: () => animate(tester));
      expect(inDialog(find.text(pendingNote)), findsOneWidget);
    });

    testWidgets('la admin no ve la seña (RF-21)', (tester) async {
      await pump(
        tester,
        user: testClient.copyWith(role: 'admin', uid: 'admin1'),
      );
      expect(appContainer(tester).read(selectionDepositProvider), isNull);
    });
  });

  group('tras guardar (RF-16)', () {
    testWidgets('abre los datos de pago con el importe que guardó el '
        'servidor', (tester) async {
      await pump(tester);
      await openBookingConfirmation(tester, settle: () => animate(tester));
      // La admin sube el porcentaje mientras la clienta confirma: el
      // servidor guarda el 50 % (R$ 27,50), y eso es lo que se ve.
      config.payment = const PaymentSettingsModel(
        depositPercent: 50,
        pixKeyType: PixKeyType.cnpj,
        pixKey: '12345678000195',
        pixName: 'Studio Shaddai',
        pixCity: 'Curitiba',
      );
      await confirm(tester);

      expect(bookings.created.single.deposit?.cents, 2750);
      expect(find.byType(DepositPaymentDialog), findsOneWidget);
      expect(inDialog(find.text('Seña: R\$ 27,50')), findsOneWidget);
    });

    testWidgets('sin seña, no abre nada', (tester) async {
      await pump(tester, user: testClient.copyWith(depositRequired: false));
      await openBookingConfirmation(tester, settle: () => animate(tester));
      await confirm(tester);

      expect(bookings.created, hasLength(1));
      expect(find.byType(DepositPaymentDialog), findsNothing);
    });

    testWidgets('en Web, los datos de pago con "Volver al inicio"', (
      tester,
    ) async {
      await pump(tester, web: true);
      await openBookingConfirmation(tester, settle: () => animate(tester));
      await confirm(tester);

      expect(find.byType(DepositPaymentDialog), findsOneWidget);
      expect(inDialog(find.text('Seña: R\$ 16,50')), findsOneWidget);
      expect(inDialog(find.text('Volver al inicio')), findsOneWidget);
    });
  });

  group('al editar (RF-22, RF-23, RF-25)', () {
    final own = BusySlot(
      id: 't1',
      start: fromSalon(at(9)),
      end: fromSalon(at(9, 45)),
    );

    /// Abre la edición, cambia lo que hace [change], guarda y cierra
    /// «Cambios guardados».
    Future<void> editAndSave(
      WidgetTester tester, {
      required DepositModel? deposit,
      required Future<void> Function() change,
    }) async {
      await pump(
        tester,
        mine: [withDeposit(deposit: deposit)],
        busy: [own],
      );
      await tester.tap(find.text('EDITAR TURNO'));
      await settle(tester);
      await change();
      await settle(tester);
      final save = find.text('GUARDAR CAMBIOS');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await animate(tester);
      await confirm(tester);
      expect(inDialog(find.text('Cambios guardados')), findsOneWidget);
      await tester.tap(inDialog(find.byType(ElevatedButton)));
      await animate(tester);
    }

    void addGel(WidgetTester tester) =>
        appContainer(tester)
            .read(bookingSelectionProvider.notifier)
            .toggleItem(const BookableRef(BookedKind.service, 'gel-short'));

    testWidgets('si la seña sube, los datos de pago con solo la diferencia', (
      tester,
    ) async {
      await editAndSave(
        tester,
        deposit: const DepositModel(percent: 30, cents: 1650, dueCents: 1650),
        change: () async => addGel(tester),
      );
      // R$ 55 + R$ 150 = R$ 205; el 30 % es R$ 61,50: faltan R$ 45.
      expect(find.byType(DepositPaymentDialog), findsOneWidget);
      expect(
        inDialog(find.text('Diferencia de la seña: R\$ 45')),
        findsOneWidget,
      );
    });

    testWidgets('si no sube, no pide nada', (tester) async {
      await editAndSave(
        tester,
        deposit: const DepositModel(percent: 30, cents: 1650, dueCents: 1650),
        change: () async {
          final slot = find.text('10:00');
          await tester.ensureVisible(slot);
          await tester.tap(slot);
        },
      );
      expect(bookings.edited, hasLength(1));
      expect(find.byType(DepositPaymentDialog), findsNothing);
    });

    testWidgets('un turno sin seña no pide nada', (tester) async {
      await editAndSave(
        tester,
        deposit: null,
        change: () async => addGel(tester),
      );
      expect(bookings.edited, hasLength(1));
      expect(find.byType(DepositPaymentDialog), findsNothing);
    });
  });
}
