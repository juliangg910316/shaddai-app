import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shaddai/data/models/appointment_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shaddai/features/admin/providers/admin_provider.dart';

import '../../helpers/fake_booking.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_web_app.dart';

// Spec 020, T3: la agenda en pantalla grande.

Finder _byKey(String key) => find.byKey(ValueKey(key));

/// Con [slow], los turnos de un día no llegan.
class _SlowDays extends FakeBookingRepository {
  bool slow = false;

  @override
  Stream<List<AppointmentModel>> watchAppointmentsBetween(
    DateTime from,
    DateTime to,
  ) => slow
      ? StreamController<List<AppointmentModel>>().stream
      : super.watchAppointmentsBetween(from, to);
}

/// Monta la agenda a 1280 px (zona de contenido de 1040).
Future<void> _pumpAgenda(
  WidgetTester tester,
  List<AppointmentModel> day,
) async {
  final bookings = FakeBookingRepository(active: day)..day = day;
  await pumpWebApp(
    tester,
    location: '/admin',
    user: testAdmin,
    width: 1280,
    height: 1600,
    overrides: bookingScheduleOverrides(bookings: bookings),
  );
}

void main() {
  testWidgets('las tarjetas van por hora, en filas de izquierda a derecha '
      '(RF-11)', (tester) async {
    await _pumpAgenda(tester, [
      for (final (id, hour) in [('a3', 15), ('a1', 9), ('a4', 17), ('a2', 12)])
        testAppointment(DateTime.utc(2026, 11, 10, hour), id: id),
    ]);

    final rects = [
      for (var i = 1; i <= 4; i++)
        tester.getRect(_byKey('agenda-appointment-a$i')),
    ];
    expect(rects[1].top, rects[0].top);
    expect(rects[2].top, rects[0].top);
    expect(rects[1].left, greaterThan(rects[0].right));
    expect(rects[2].left, greaterThan(rects[1].right));
    expect(rects[3].top, greaterThan(rects[0].bottom));
    expect(rects[3].left, rects[0].left);
  });

  // Con el menú, tarjetas desde 280 px: a 720 px miden 286 y, a 1144, 280.
  for (final width in [720.0, 1024.0, 1144.0, 1440.0]) {
    testWidgets('con ${width.toInt()} px, los botones de la tarjeta no parten '
        'sus palabras (RF-11)', (tester) async {
      final day = [
        testAppointment(
          DateTime.utc(2026, 11, 10, 15),
          id: 'a1',
          status: 'waiting_confirmation',
        ),
      ];
      await pumpWebApp(
        tester,
        location: '/admin',
        user: testAdmin,
        width: width,
        overrides: bookingScheduleOverrides(
          bookings: FakeBookingRepository(active: day)..day = day,
        ),
      );

      for (final label in ['EDITAR', 'CANCELAR', 'Confirmar']) {
        final text = find.descendant(
          of: _byKey('agenda-appointment-a1'),
          matching: find.textContaining(
            RegExp('^$label\$', caseSensitive: false),
          ),
        );
        // Una sola línea.
        expect(tester.getSize(text).height, lessThan(24), reason: label);
      }
    });
  }

  void expectCentered(WidgetTester tester, Finder finder) {
    expect(_byKey('admin-menu'), findsOneWidget);
    expect(
      tester.getCenter(finder).dx,
      closeTo(tester.getCenter(_byKey('admin-content')).dx, 1),
    );
  }

  testWidgets('vacía y cargando, el aviso sale centrado en la zona de '
      'contenido, con el menú (RF-11)', (tester) async {
    final bookings = _SlowDays();
    await pumpWebApp(
      tester,
      location: '/admin',
      user: testAdmin,
      overrides: bookingScheduleOverrides(bookings: bookings),
    );
    expectCentered(tester, find.text('No hay reservas para este día.'));

    bookings.slow = true;
    await tester.tap(_byKey('agenda-next-day'));
    await tester.pump();
    expectCentered(tester, find.byType(CircularProgressIndicator));
  });

  testWidgets('con error, el aviso sale centrado en la zona de contenido, con '
      'el menú (RF-11)', (tester) async {
    await pumpWebApp(
      tester,
      location: '/admin',
      user: testAdmin,
      overrides: [
        ...bookingScheduleOverrides(bookings: FakeBookingRepository()),
        adminAppointmentsProvider.overrideWithValue(
          AsyncValue.error('sin red', StackTrace.empty),
        ),
      ],
    );
    expectCentered(
      tester,
      find.text('No pudimos cargar la agenda. Inténtalo de nuevo.'),
    );
  });
}
