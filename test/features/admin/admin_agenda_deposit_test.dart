import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/data/models/deposit_model.dart';
import 'package:shaddai/features/admin/logic/admin_agenda.dart';
import 'package:shaddai/features/admin/presentation/admin_dashboard_view.dart';
import 'package:shaddai/features/admin/providers/admin_provider.dart';
import 'package:shaddai/features/auth/providers/auth_provider.dart';
import 'package:shaddai/features/booking/logic/salon_time.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';

/// La seña en las tarjetas de la agenda (spec 014, RF-34 a RF-36). Los
/// estados siguen siendo tres: la marca sale de la seña y del estado.
const deposit = DepositModel(percent: 30, cents: 1650, dueCents: 1650);

/// Un turno del viernes 20 a las 9:00 en [status], con [withDeposit].
AppointmentModel appointment({
  String status = 'waiting_confirmation',
  DepositModel? withDeposit = deposit,
}) => AppointmentModel(
  id: 't1',
  clientId: 'u1',
  clientName: 'Ana Herrera',
  clientPhone: '+55 41 99999-0000',
  startTime: fromSalon(DateTime.utc(2026, 11, 20, 9)),
  endTime: fromSalon(DateTime.utc(2026, 11, 20, 10)),
  status: status,
  createdAt: DateTime.utc(2026, 11, 10),
  deposit: withDeposit,
);

void main() {
  group('agendaDepositMark', () {
    test('pendiente mientras espera confirmación (RF-34)', () {
      expect(agendaDepositMark(appointment()), (cents: 1650, pending: true));
    });

    test('sin pendiente si está confirmado o cancelado (RF-35)', () {
      for (final status in ['confirmed', 'cancelled']) {
        expect(agendaDepositMark(appointment(status: status)), (
          cents: 1650,
          pending: false,
        ), reason: status);
      }
    });

    test('sin seña, sin marca', () {
      expect(agendaDepositMark(appointment(withDeposit: null)), isNull);
    });
  });

  Future<void> pump(
    WidgetTester tester,
    AppointmentModel shown, {
    String language = 'es',
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1600);
    addTearDown(tester.view.reset);
    await pumpApp(
      tester,
      stored: {'language': language},
      router: GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => const AdminDashboardView(),
          ),
        ],
      ),
      overrides: [
        bookingRepositoryProvider.overrideWithValue(FakeBookingRepository()),
        userRepositoryProvider.overrideWithValue(FakeUserRepository()),
        configRepositoryProvider.overrideWithValue(FakeConfigRepository()),
        clockProvider.overrideWithValue(() => bookingTestNow),
        salonNowProvider.overrideWith(
          (ref) => Stream.value(toSalon(bookingTestNow)),
        ),
        adminSelectedDateProvider.overrideWith((ref) => DateTime(2026, 11, 20)),
        adminAppointmentsProvider.overrideWith((ref) => Stream.value([shown])),
      ],
    );
    await tester.pumpAndSettle();
  }

  Finder inCard(Finder finder) => find.descendant(
    of: find.byKey(const ValueKey('agenda-appointment-t1')),
    matching: finder,
  );

  testWidgets('esperando confirmación: «Seña pendiente · R\$ 16,50» '
      '(RF-34)', (tester) async {
    await pump(tester, appointment());
    expect(inCard(find.text('Seña pendiente · R\$ 16,50')), findsOneWidget);
  });

  testWidgets('confirmado: «Seña R\$ 16,50», sin pendiente (RF-35)', (
    tester,
  ) async {
    await pump(tester, appointment(status: 'confirmed'));
    expect(inCard(find.text('Seña R\$ 16,50')), findsOneWidget);
    expect(inCard(find.textContaining('pendiente')), findsNothing);
  });

  testWidgets('cancelado: «Seña R\$ 16,50» (RF-35)', (tester) async {
    await pump(tester, appointment(status: 'cancelled'));
    expect(inCard(find.text('Seña R\$ 16,50')), findsOneWidget);
  });

  testWidgets('sin seña, sin marca', (tester) async {
    await pump(tester, appointment(withDeposit: null));
    expect(inCard(find.textContaining('Seña')), findsNothing);
  });

  testWidgets('en portugués', (tester) async {
    await pump(tester, appointment(), language: 'pt');
    expect(inCard(find.text('Sinal pendente · R\$ 16,50')), findsOneWidget);
  });

  for (final theme in ['light', 'dark']) {
    testWidgets('contraste en tema $theme (RNF-2)', (tester) async {
      final semantics = tester.ensureSemantics();
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1600);
      addTearDown(tester.view.reset);
      await pumpApp(
        tester,
        stored: {'language': 'es', 'theme': theme},
        router: GoRouter(
          routes: [
            GoRoute(
              path: '/',
              builder: (context, state) => const AdminDashboardView(),
            ),
          ],
        ),
        overrides: [
          bookingRepositoryProvider.overrideWithValue(FakeBookingRepository()),
          userRepositoryProvider.overrideWithValue(FakeUserRepository()),
          configRepositoryProvider.overrideWithValue(FakeConfigRepository()),
          clockProvider.overrideWithValue(() => bookingTestNow),
          salonNowProvider.overrideWith(
            (ref) => Stream.value(toSalon(bookingTestNow)),
          ),
          adminSelectedDateProvider.overrideWith(
            (ref) => DateTime(2026, 11, 20),
          ),
          adminAppointmentsProvider.overrideWith(
            (ref) => Stream.value([appointment()]),
          ),
        ],
      );
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      semantics.dispose();
    });
  }
}
