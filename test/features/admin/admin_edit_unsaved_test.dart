import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/busy_slot_model.dart';
import 'package:shaddai/data/models/calendar_settings_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/data/models/user_model.dart';
import 'package:shaddai/features/admin/presentation/admin_edit_view.dart';
import 'package:shaddai/features/booking/logic/salon_time.dart';
import 'package:shaddai/features/booking/presentation/booking_form.dart';
import 'package:table_calendar/table_calendar.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_price_list.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_web_app.dart';

// Spec 020, T8: dos columnas (RF-15) y aviso de cambios sin guardar (RF-16 a
// RF-20) en la edición de un turno.
//
// "Ahora" es el martes 10/11/2026 a las 7:00 del salón; el turno de Ana es
// hoy de 9:30 a 10:15.

Finder _byKey(String key) => find.byKey(ValueKey(key));

final _dialog = _byKey('admin-unsaved-dialog');
final _first = _byKey('admin-column-first');
final _second = _byKey('admin-column-second');

DateTime _at(int hour, [int minute = 0]) =>
    DateTime.utc(2026, 11, 10, hour, minute);

final _ana = UserModel(
  uid: 'ana',
  email: 'ana@example.com',
  displayName: 'Ana Souza',
  phoneNumber: '+55 41 99111-0000',
);

const _spa = BookedServiceModel(
  kind: BookedKind.service,
  id: 'spa',
  name: BilingualText(es: 'Spa de manos', pt: 'Spa das mãos'),
  priceCents: 5500,
  durationMinutes: 45,
);

/// Un segundo servicio, para que el orden de lo elegido pueda cambiar.
const _maintenance = BookedServiceModel(
  kind: BookedKind.service,
  id: 'gel-maintenance',
  name: BilingualText(es: 'Mantenimiento', pt: 'Manutenção'),
  priceCents: 11000,
  durationMinutes: 90,
);

AppointmentModel _appointment({
  String? clientId = 'ana',
  List<BookedServiceModel> items = const [_spa],
}) => AppointmentModel(
  id: 'a1',
  clientId: clientId,
  clientName: 'Ana Souza',
  clientPhone: '+55 41 99111-0000',
  startTime: fromSalon(_at(9, 30)),
  endTime: fromSalon(
    _at(9, 30 + items.fold(0, (total, item) => total + item.durationMinutes)),
  ),
  status: 'confirmed',
  createdAt: DateTime.utc(2026, 11, 1),
  bookedItems: items,
);

Future<void> _open(
  WidgetTester tester, {
  bool web = false,
  double width = 1280,
  double height = 2400,
  String location = '/admin/appointments/a1/edit',
  String? clientId = 'ana',
  FakePriceListRepository? prices,
  List<BookedServiceModel> items = const [_spa],
}) async {
  final appointment = _appointment(clientId: clientId, items: items);
  final pump = web ? pumpWebApp : pumpMobileApp;
  await pump(
    tester,
    location: location,
    user: testAdmin,
    width: width,
    height: height,
    userRepository: FakeUserRepository(users: [_ana, testAdmin]),
    priceListRepository:
        prices ?? FakePriceListRepository(stored: testPriceList()),
    overrides: bookingScheduleOverrides(
      // [day]: los turnos de la agenda.
      bookings: FakeBookingRepository(
        active: [appointment],
        busy: [
          BusySlot(
            id: 'a1',
            start: appointment.startTime,
            end: appointment.endTime,
          ),
        ],
      )..day = [appointment],
      config: FakeConfigRepository(
        settings: CalendarSettingsModel.defaultSettings(),
      ),
    ),
  );
  await settleWeb(tester);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settleWeb(tester);
}

Future<void> _menu(WidgetTester tester) =>
    _tap(tester, _byKey('admin-menu-clients'));

Future<void> _resize(WidgetTester tester, double width, double height) async {
  tester.view.physicalSize = Size(width, height);
  await settleWeb(tester);
}

final _changes = <String, Future<void> Function(WidgetTester)>{
  'la hora': (tester) => _tap(tester, find.text('11:30')),
  'el día': (tester) => _tap(
    tester,
    find
        .descendant(
          of: find.byType(TableCalendar<dynamic>),
          matching: find.text('12'),
        )
        .first,
  ),
  'un servicio': (tester) => _tap(tester, find.text('Mantenimiento')),
  'un adicional': (tester) => _tap(tester, find.text('Cromado')),
  'la persona': (tester) => _tap(tester, find.text('CAMBIAR')),
};

void main() {
  for (final web in [true, false]) {
    final platform = web ? 'Web' : 'Android';

    testWidgets('sin cambios, ni el menú ni "Cancelar" avisan ($platform)', (
      tester,
    ) async {
      await _open(tester, web: web);
      expect(find.byType(BookingForm), findsOneWidget);
      await _tap(tester, find.text('CANCELAR'));
      expect(_dialog, findsNothing);
      expect(find.byType(AdminAppointmentEditView), findsNothing);
    });

    for (final entry in _changes.entries) {
      testWidgets('cambiar ${entry.key} avisa al salir ($platform)', (
        tester,
      ) async {
        await _open(tester, web: web);
        await entry.value(tester);
        await _menu(tester);
        expect(_dialog, findsOneWidget);
      });
    }

    testWidgets('quitar un servicio y volver a marcarlo no avisa ($platform)', (
      tester,
    ) async {
      await _open(tester, web: web, items: const [_spa, _maintenance]);
      await _tap(tester, find.text('Spa de manos').first);
      await _tap(tester, find.text('Spa de manos').first);
      await _menu(tester);
      expect(_dialog, findsNothing);
      expect(find.byType(AdminAppointmentEditView), findsNothing);
    });

    testWidgets('quitar un servicio avisa ($platform)', (tester) async {
      await _open(tester, web: web, items: const [_spa, _maintenance]);
      await _tap(tester, find.text('Spa de manos').first);
      await _menu(tester);
      expect(_dialog, findsOneWidget);
    });

    testWidgets('el nombre de una persona sin cuenta avisa ($platform)', (
      tester,
    ) async {
      await _open(tester, web: web, clientId: null);
      await tester.enterText(find.byType(TextField).first, 'Rosa');
      await settleWeb(tester);
      await _menu(tester);
      expect(_dialog, findsOneWidget);
    });

    testWidgets('"Cancelar" con cambios avisa; "Seguir editando" conserva y '
        '"Salir sin guardar" sale ($platform)', (tester) async {
      await _open(tester, web: web, location: '/admin');
      await _tap(tester, find.text('EDITAR'));
      await _tap(tester, find.text('11:30'));
      await _tap(tester, find.text('CANCELAR'));
      expect(_dialog, findsOneWidget);
      await _tap(tester, _byKey('admin-unsaved-keep'));
      expect(find.byType(AdminAppointmentEditView), findsOneWidget);

      await _tap(tester, find.text('CANCELAR'));
      await _tap(tester, _byKey('admin-unsaved-discard'));
      expect(find.byType(AdminAppointmentEditView), findsNothing);
      expect(_byKey('agenda-header'), findsOneWidget);
    });

    testWidgets('desde un cierre: "Salir sin guardar" vuelve a él con lo '
        'elegido, y el menú pregunta una vez por los dos ($platform)', (
      tester,
    ) async {
      await _open(tester, web: web, location: '/admin/closures/new');
      await _tap(tester, find.text('Días enteros'));
      await _tap(tester, find.text('GUARDAR'));
      await _tap(
        tester,
        find.descendant(
          of: _byKey('closure-conflict-a1'),
          matching: find.text('EDITAR'),
        ),
      );
      expect(_dialog, findsNothing);

      // La edición sin cambios y el cierre con cambios: avisa.
      await _menu(tester);
      expect(_dialog, findsOneWidget);
      await _tap(tester, _byKey('admin-unsaved-keep'));
      expect(_dialog, findsNothing);

      await _tap(tester, find.text('11:30'));
      await _tap(tester, find.text('CANCELAR'));
      await _tap(tester, _byKey('admin-unsaved-discard'));
      expect(find.byType(AdminAppointmentEditView), findsNothing);
      expect(_byKey('closure-field-last'), findsOneWidget);
      expect(_byKey('closure-conflict-a1'), findsOneWidget);
    });

    testWidgets('con 1440 px, dos columnas; con 800 px, una; y se conserva lo '
        'elegido ($platform)', (tester) async {
      await _open(tester, web: web, width: 1440);
      expect(tester.getTopLeft(_second).dy, tester.getTopLeft(_first).dy);
      expect(
        tester.getTopLeft(_second).dx,
        greaterThan(tester.getTopRight(_first).dx),
      );
      for (final column in [_first, _second]) {
        expect(tester.getSize(column).width, lessThanOrEqualTo(600));
      }
      await _tap(tester, find.text('11:30'));

      await _resize(tester, 800, 3000);
      expect(
        tester.getTopLeft(_second).dy,
        greaterThanOrEqualTo(tester.getBottomLeft(_first).dy),
      );
      await _resize(tester, 400, 3000);
      await _resize(tester, 1440, 2400);
      expect(tester.takeException(), isNull);
      await _menu(tester);
      expect(_dialog, findsOneWidget);
    });
  }

  testWidgets('el botón de volver y "atrás" avisan', (tester) async {
    await _open(tester, location: '/admin');
    await _tap(tester, find.text('EDITAR'));
    await _tap(tester, find.text('11:30'));
    await _tap(tester, find.byTooltip('Atrás'));
    expect(_dialog, findsOneWidget);
    await _tap(tester, _byKey('admin-unsaved-keep'));
    await tester.binding.handlePopRoute();
    await settleWeb(tester);
    expect(_dialog, findsOneWidget);
  });

  testWidgets(
    'lo que llega tarde (la lista de precios) no cuenta como cambio',
    (tester) async {
      final prices = FakePriceListRepository(
        stored: testPriceList(),
        autoEmit: false,
      );
      await _open(tester, prices: prices);
      prices.change(testPriceList());
      await settleWeb(tester);
      await _menu(tester);
      expect(_dialog, findsNothing);
      expect(_byKey('admin-menu-clients'), findsOneWidget);
      expect(find.byType(AdminAppointmentEditView), findsNothing);
    },
  );

  testWidgets('Reservas de la admin sigue igual, en una columna', (
    tester,
  ) async {
    await _open(tester, location: '/booking');
    expect(find.byType(BookingForm), findsOneWidget);
    expect(_first, findsNothing);
    expect(_second, findsNothing);
  });
}
