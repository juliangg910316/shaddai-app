import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/data/models/calendar_settings_model.dart';
import 'package:shaddai/features/booking/logic/salon_time.dart';

import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_error_reporter.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_web_app.dart';

// Spec 020, T7: dos columnas (RF-15) y aviso de cambios sin guardar (RF-16 a
// RF-20) en el cierre nuevo, los horarios y la seña.
//
// "Ahora" es el martes 10/11/2026 a las 7:00 del salón; el cierre por defecto
// es hoy de 9:00 a 10:00.

final _dialog = find.byKey(const ValueKey('admin-unsaved-dialog'));

Finder _byKey(String key) => find.byKey(ValueKey(key));

final _first = _byKey('admin-column-first');
final _second = _byKey('admin-column-second');
final _opening = find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == 'Apertura (HH:MM)',
);
final _closing = find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == 'Cierre (HH:MM)',
);

AppointmentModel _appointment(String id, int hour, int minute) =>
    AppointmentModel(
      id: id,
      clientId: id,
      clientName: 'Ana $id',
      clientPhone: '+55 41 99111-0000',
      startTime: fromSalon(DateTime.utc(2026, 11, 10, hour, minute)),
      endTime: fromSalon(DateTime.utc(2026, 11, 10, hour, minute + 15)),
      status: 'confirmed',
      createdAt: DateTime.utc(2026, 11, 1),
    );

/// Los turnos se leen cuando se completa [gate]: el guardado queda en curso.
class _SlowBookings extends FakeBookingRepository {
  final gate = Completer<void>();

  @override
  Future<List<AppointmentModel>> fetchActiveAppointments(DateTime now) async {
    await gate.future;
    return super.fetchActiveAppointments(now);
  }
}

/// El horario se guarda cuando se completa [gate].
class _SlowConfig extends FakeConfigRepository {
  final gate = Completer<void>();

  @override
  Future<void> updateSettings(CalendarSettingsModel value) async {
    await gate.future;
    return super.updateSettings(value);
  }
}

/// El margen se guarda cuando se completa [gate], o falla con él.
class _SlowMarginConfig extends FakeConfigRepository {
  final gate = Completer<void>();

  @override
  Future<void> updateEditMargin(int minutes) async {
    await gate.future;
    return super.updateEditMargin(minutes);
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settleWeb(tester);
}

Future<void> _enter(WidgetTester tester, Finder finder, String text) async {
  await tester.ensureVisible(finder);
  await tester.enterText(finder, text);
  await settleWeb(tester);
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await settleWeb(tester);
}

Future<void> _leave(WidgetTester tester) =>
    _tap(tester, _byKey('admin-menu-clients'));

Future<void> _keep(WidgetTester tester) =>
    _tap(tester, _byKey('admin-unsaved-keep'));

Future<void> _resize(WidgetTester tester, double width, double height) async {
  tester.view.physicalSize = Size(width, height);
  await settleWeb(tester);
}

Future<void> _open(
  WidgetTester tester,
  String location, {
  bool web = false,
  double width = 1280,
  double height = 1600,
  FakeConfigRepository? config,
  FakeBookingRepository? bookings,
  String parent = '/admin',
  FakeErrorReporter? errorReporter,
}) async {
  final pump = web ? pumpWebApp : pumpMobileApp;
  await pump(
    tester,
    errorReporter: errorReporter,
    location: parent,
    user: testAdmin,
    width: width,
    height: height,
    overrides: bookingScheduleOverrides(
      bookings: bookings ?? FakeBookingRepository(),
      config: config ?? FakeConfigRepository(),
    ),
  );
  // Con una página debajo a la que volver.
  webRouter(tester).push(location);
  await settleWeb(tester);
}

Future<void> _openClosure(
  WidgetTester tester, {
  bool web = false,
  double width = 1280,
  double height = 1600,
  FakeConfigRepository? config,
  FakeBookingRepository? bookings,
}) => _open(
  tester,
  '/admin/closures/new',
  web: web,
  width: width,
  height: height,
  config: config,
  bookings: bookings,
  parent: '/admin/closures',
);

/// El desplegable de la hora del campo [name] del cierre.
Finder _timeField(String name) => find.descendant(
  of: _byKey('closure-field-$name'),
  matching: find.byType(DropdownButton<int>),
);

Future<void> _pickTime(WidgetTester tester, String name, String time) async {
  await _tap(tester, _timeField(name));
  await tester.tap(find.text(time).last);
  await settleWeb(tester);
}

int? _time(WidgetTester tester, String name) =>
    tester.widget<DropdownButton<int>>(_timeField(name)).value;

String _text(WidgetTester tester, Finder field) =>
    tester.widget<TextField>(field).controller!.text;

Finder _inKey(String key) =>
    find.descendant(of: _byKey(key), matching: find.byType(TextField));

void _expectTwoColumns(WidgetTester tester) {
  final first = tester.getTopLeft(_first);
  final second = tester.getTopLeft(_second);
  expect(second.dy, closeTo(first.dy, 1));
  expect(second.dx, greaterThan(first.dx));
}

void _expectStacked(WidgetTester tester) {
  expect(
    tester.getTopLeft(_second).dy,
    greaterThanOrEqualTo(tester.getBottomLeft(_first).dy - 1),
  );
}

void main() {
  group('cierre: aviso (RF-16 a RF-19)', () {
    testWidgets('sin cambios, sale sin avisar', (tester) async {
      await _openClosure(tester);
      await _leave(tester);
      expect(_dialog, findsNothing);
      expect(_byKey('closure-field-from'), findsNothing);
    });

    testWidgets('con otra hora, avisa y «Seguir editando» la conserva', (
      tester,
    ) async {
      await _openClosure(tester);
      await _pickTime(tester, 'to', '12:00');
      await _leave(tester);
      expect(_dialog, findsOneWidget);
      await _keep(tester);
      expect(_time(tester, 'to'), 12 * 60);
    });

    testWidgets('con otro tipo, «atrás» de Android avisa', (tester) async {
      await _openClosure(tester);
      await _tap(tester, find.text('Días enteros'));
      await _back(tester);
      expect(_dialog, findsOneWidget);
    });

    testWidgets('un cambio deshecho a mano no cuenta', (tester) async {
      await _openClosure(tester);
      await _pickTime(tester, 'to', '10:30');
      await _pickTime(tester, 'to', '10:00');
      await _leave(tester);
      expect(_dialog, findsNothing);
    });

    testWidgets('recién guardado, sale sin avisar', (tester) async {
      await _openClosure(tester);
      await _pickTime(tester, 'to', '12:00');
      await _tap(tester, find.text('GUARDAR'));
      expect(_dialog, findsNothing);
      expect(_byKey('closure-field-from'), findsNothing);
      await _leave(tester);
      expect(_dialog, findsNothing);
    });

    testWidgets('mientras se guarda, el menú no sale', (tester) async {
      final bookings = _SlowBookings();
      await _openClosure(tester, bookings: bookings);
      await _tap(tester, find.text('GUARDAR'));
      await _leave(tester);
      expect(_dialog, findsNothing);
      expect(_byKey('closure-field-from'), findsOneWidget);

      bookings.gate.complete();
      await settleWeb(tester);
      expect(_byKey('closure-field-from'), findsNothing);
    });

    testWidgets('en pantalla pequeña no avisa', (tester) async {
      await _openClosure(tester, width: 400);
      await _pickTime(tester, 'to', '12:00');
      await _back(tester);
      expect(_dialog, findsNothing);
      expect(_byKey('closure-field-from'), findsNothing);
    });
  });

  group('cierre: columnas (RF-15) y tamaño (RF-20)', () {
    testWidgets('dos columnas: tipo y primera fecha; horas', (tester) async {
      await _openClosure(tester, web: true, width: 1440);
      _expectTwoColumns(tester);
      for (final (column, field) in [
        (_first, 'date'),
        (_second, 'from'),
        (_second, 'to'),
      ]) {
        expect(
          find.descendant(of: column, matching: _byKey('closure-field-$field')),
          findsOneWidget,
        );
      }
    });

    testWidgets('en pantalla pequeña, todo seguido como antes', (tester) async {
      await _openClosure(tester, width: 400);
      _expectStacked(tester);
      final ys = [
        for (final finder in [
          find.text('Días enteros'),
          _byKey('closure-field-date'),
          _byKey('closure-field-from'),
          _byKey('closure-field-to'),
          find.text('GUARDAR'),
        ])
          tester.getTopLeft(finder).dy,
      ];
      expect(ys, orderedEquals([...ys]..sort()));
    });

    for (final (width, columns) in [(1440.0, 3), (720.0, 2), (400.0, 1)]) {
      testWidgets('los choques, con $width px, en $columns columnas', (
        tester,
      ) async {
        await _openClosure(
          tester,
          width: width,
          bookings: FakeBookingRepository(
            active: [
              _appointment('a1', 9, 0),
              _appointment('a2', 9, 15),
              _appointment('a3', 9, 30),
            ],
          ),
        );
        await _tap(tester, find.text('GUARDAR'));
        final lefts = {
          for (final id in ['a1', 'a2', 'a3'])
            tester.getTopLeft(_byKey('closure-conflict-$id')).dx.round(),
        };
        expect(lefts, hasLength(columns));
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('al cambiar de tamaño se conserva lo elegido', (tester) async {
      await _openClosure(tester);
      await _pickTime(tester, 'to', '12:00');
      for (final width in [800.0, 400.0, 1280.0]) {
        await _resize(tester, width, 1600);
        expect(_time(tester, 'to'), 12 * 60);
      }
      await _leave(tester);
      expect(_dialog, findsOneWidget);
    });
  });

  group('horarios y seña: aviso (RF-16 a RF-19)', () {
    Future<void> saveHours(WidgetTester tester) =>
        _tap(tester, find.byTooltip('Guardar'));

    Future<void> saveDeposit(WidgetTester tester) =>
        _tap(tester, _byKey('deposit-save'));

    Future<void> fillDeposit(WidgetTester tester) async {
      await _tap(tester, _byKey('pix-key-type'));
      await tester.tap(find.text('CNPJ').last);
      await settleWeb(tester);
      await _enter(tester, _inKey('pix-key'), '12345678000195');
      await _enter(tester, _inKey('pix-name'), 'Studio Shaddai');
      await _enter(tester, _inKey('pix-city'), 'Curitiba');
    }

    testWidgets('sin cambios, sale sin avisar', (tester) async {
      await _open(tester, '/admin/settings');
      await _leave(tester);
      expect(_dialog, findsNothing);
      expect(_opening, findsNothing);
    });

    testWidgets('cambiar una hora o cerrar un día avisa; deshacerlo, no', (
      tester,
    ) async {
      await _open(tester, '/admin/settings');
      final monday = find.byType(Switch).first;
      await _tap(tester, monday);
      await _leave(tester);
      expect(_dialog, findsOneWidget);
      await _keep(tester);
      await _tap(tester, monday);
      await _leave(tester);
      expect(_dialog, findsNothing);
    });

    testWidgets('el margen se guarda al elegirlo: no cuenta', (tester) async {
      final config = FakeConfigRepository();
      await _open(tester, '/admin/settings', config: config);
      await _tap(tester, _byKey('edit-margin'));
      await tester.tap(find.text('2 horas').last);
      await settleWeb(tester);
      expect(config.margins, hasLength(1));
      await _leave(tester);
      expect(_dialog, findsNothing);
    });

    testWidgets('apertura y cierre del mismo día se guardan los dos', (
      tester,
    ) async {
      final config = FakeConfigRepository();
      await _open(tester, '/admin/settings', config: config);
      await _enter(tester, _opening.first, '07:15');
      await _enter(tester, _closing.first, '20:00');
      await saveHours(tester);
      final monday = config.updatedSettings.single.openingHours['monday']!;
      expect((monday.open, monday.close), ('07:15', '20:00'));
    });

    testWidgets('el horario recién guardado no avisa', (tester) async {
      await _open(tester, '/admin/settings');
      await _enter(tester, _opening.first, '07:15');
      await saveHours(tester);
      await _leave(tester);
      expect(_dialog, findsNothing);
    });

    for (final (width, web) in [(1280.0, true), (400.0, false)]) {
      testWidgets('si el horario no se guarda, lo dice, lo registra, conserva '
          'lo escrito y deja reintentar ($width px)', (tester) async {
        final config = FakeConfigRepository()..saveError = Exception('sin red');
        final reporter = FakeErrorReporter();
        await _open(
          tester,
          '/admin/settings',
          web: web,
          width: width,
          config: config,
          errorReporter: reporter,
        );
        await _enter(tester, _opening.first, '07:15');
        await saveHours(tester);

        expect(tester.takeException(), isNull);
        expect(
          find.text('No pudimos guardar los cambios. Inténtalo de nuevo.'),
          findsOneWidget,
        );
        expect(reporter.reasons, ['No se pudo guardar el horario']);
        expect(find.byTooltip('Guardar'), findsOneWidget);
        expect(find.text('07:15'), findsOneWidget);
        if (width >= 720) {
          await _leave(tester);
          expect(_dialog, findsOneWidget);
          await _keep(tester);
        }

        config.saveError = null;
        await saveHours(tester);
        final monday = config.updatedSettings.single.openingHours['monday']!;
        expect(monday.open, '07:15');
        if (width >= 720) {
          await _leave(tester);
          expect(_dialog, findsNothing);
          expect(_opening, findsNothing);
        }
      });
    }

    testWidgets('mientras se guarda el horario, el menú no sale', (
      tester,
    ) async {
      final config = _SlowConfig();
      await _open(tester, '/admin/settings', config: config);
      await _enter(tester, _opening.first, '07:15');
      await tester.tap(find.byTooltip('Guardar'));
      await tester.pump();
      await _leave(tester);
      expect(_dialog, findsNothing);
      expect(_opening, findsWidgets);
      config.gate.complete();
      await settleWeb(tester);
    });

    Future<void> pickMargin(WidgetTester tester) async {
      await _tap(tester, _byKey('edit-margin'));
      await tester.tap(find.text('2 horas').last);
      await settleWeb(tester);
    }

    for (final web in [true, false]) {
      final platform = web ? 'Web' : 'Android';

      testWidgets('mientras se guarda el margen, ni el menú, ni la salida, ni '
          'volver salen ($platform)', (tester) async {
        final config = _SlowMarginConfig();
        await _open(tester, '/admin/settings', web: web, config: config);
        await pickMargin(tester);

        for (final leave in [
          () => _leave(tester),
          () => _tap(tester, _byKey('admin-menu-exit')),
          () => _back(tester),
        ]) {
          await leave();
          expect(_dialog, findsNothing);
          expect(_byKey('edit-margin'), findsOneWidget);
        }

        config.gate.complete();
        await settleWeb(tester);
        expect(config.margins, hasLength(1));
        await _leave(tester);
        expect(_dialog, findsNothing);
        expect(_byKey('edit-margin'), findsNothing);
      });
    }

    testWidgets('si el margen no se guarda, sale el aviso de error y se puede '
        'salir', (tester) async {
      final config = _SlowMarginConfig();
      await _open(tester, '/admin/settings', config: config);
      await pickMargin(tester);
      config.gate.completeError(Exception('sin red'));
      await settleWeb(tester);
      expect(find.text('No se pudo guardar el margen.'), findsOneWidget);
      await _leave(tester);
      expect(_dialog, findsNothing);
      expect(_byKey('edit-margin'), findsNothing);
    });

    testWidgets('guardar el horario no da por guardada la seña', (
      tester,
    ) async {
      await _open(tester, '/admin/settings');
      await _enter(tester, _opening.first, '07:15');
      await fillDeposit(tester);
      await saveHours(tester);
      await _leave(tester);
      expect(_dialog, findsOneWidget);
      await _keep(tester);
      await saveDeposit(tester);
      await _leave(tester);
      expect(_dialog, findsNothing);
    });

    testWidgets('guardar la seña no da por guardado el horario', (
      tester,
    ) async {
      await _open(tester, '/admin/settings');
      await _enter(tester, _opening.first, '07:15');
      await fillDeposit(tester);
      await saveDeposit(tester);
      await _leave(tester);
      expect(_dialog, findsOneWidget);
      await _keep(tester);
      await saveHours(tester);
      await _leave(tester);
      expect(_dialog, findsNothing);
    });

    testWidgets('una seña que no se guarda sigue avisando', (tester) async {
      final config = FakeConfigRepository()..saveError = Exception('sin red');
      await _open(tester, '/admin/settings', config: config);
      await fillDeposit(tester);
      await saveDeposit(tester);
      await _leave(tester);
      expect(_dialog, findsOneWidget);
    });
  });

  group('horarios: columnas (RF-15) y tamaño (RF-20)', () {
    testWidgets('margen y seña a un lado; los siete días al otro', (
      tester,
    ) async {
      await _open(tester, '/admin/settings', web: true, width: 1440);
      _expectTwoColumns(tester);
      Finder within(Finder column, Finder matching) =>
          find.descendant(of: column, matching: matching);
      expect(within(_first, _byKey('edit-margin')), findsOneWidget);
      expect(within(_first, _byKey('deposit-save')), findsOneWidget);
      expect(within(_second, find.byType(Switch)), findsNWidgets(7));
    });

    testWidgets('en pantalla pequeña: margen, seña y días, seguidos', (
      tester,
    ) async {
      await _open(tester, '/admin/settings', width: 400, height: 3000);
      _expectStacked(tester);
      final ys = [
        for (final finder in [
          _byKey('edit-margin'),
          _byKey('deposit-save'),
          find.text('Lunes'),
          find.text('Domingo'),
        ])
          tester.getTopLeft(finder).dy,
      ];
      expect(ys, orderedEquals([...ys]..sort()));
    });

    testWidgets('al cambiar de tamaño se conserva lo escrito', (tester) async {
      await _open(tester, '/admin/settings', height: 800);
      await _enter(tester, _opening.first, '07:15');
      await _enter(tester, _inKey('pix-name'), 'Beidis Viera');
      for (final (width, height) in [
        (800.0, 1280.0),
        (400.0, 800.0),
        (1280.0, 800.0),
      ]) {
        await _resize(tester, width, height);
        expect(_text(tester, _inKey('pix-name')), 'Beidis Viera');
        expect(find.text('07:15'), findsOneWidget);
      }
      await _leave(tester);
      expect(_dialog, findsOneWidget);
    });
  });
}
