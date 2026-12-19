// Spec 016 — Reacciones en vivo tras volver a Reservas y regresiones de
// redirección en Web y en móvil (CA-10 a CA-13).
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/busy_slot_model.dart';
import 'package:shaddai/data/models/calendar_settings_model.dart';
import 'package:shaddai/data/models/closure_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/features/booking/logic/bookable_catalog.dart';
import 'package:shaddai/features/booking/logic/salon_time.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';
import 'package:shaddai/features/services/providers/price_list_provider.dart';
import 'package:shaddai/l10n/app_localizations.dart';

import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_error_reporter.dart';
import '../../helpers/fake_price_list.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/pump_web_app.dart';
import '../../helpers/selection_refs.dart';

final _l10nEs = lookupAppLocalizations(const Locale('es'));

const _nameFieldKey = ValueKey('capture-name');
const _validWhatsApp = '+55 41 99999-1234';

Finder _byTypeName(String typeName) =>
    find.byWidgetPredicate((w) => w.runtimeType.toString() == typeName);

/// Reloj falso del salón que emite cambios en vivo sin dejar streams abiertos.
class _FakeSalonClock {
  _FakeSalonClock(this.current);

  DateTime current;
  final _listeners = <StreamController<DateTime>>[];

  Stream<DateTime> stream() {
    late final StreamController<DateTime> controller;
    controller = StreamController<DateTime>(
      onListen: () => controller.add(current),
      onCancel: () => _listeners.remove(controller),
    );
    _listeners.add(controller);
    return controller.stream;
  }

  void emit(DateTime value) {
    current = value;
    for (final listener in List.of(_listeners)) {
      listener.add(value);
    }
  }
}

/// Busca el campo de WhatsApp en la pantalla de captura de perfil.
Finder _findPhoneField(WidgetTester tester) {
  final fields = tester.elementList(find.byType(EditableText)).where((el) {
    if (el.widget.key == _nameFieldKey) return false;
    var insideName = false;
    el.visitAncestorElements((ancestor) {
      if (ancestor.widget.key == _nameFieldKey) {
        insideName = true;
        return false;
      }
      return true;
    });
    return !insideName;
  }).toList();
  expect(
    fields,
    hasLength(1),
    reason: 'Debe existir exactamente un campo de WhatsApp en captura',
  );
  return find.byWidget(fields.single.widget);
}

/// Introduce el WhatsApp en la captura de perfil y pulsa Guardar.
Future<void> _submitPhoneCapture(WidgetTester tester) async {
  expect(_byTypeName('PhoneCaptureView'), findsOneWidget);
  final phoneField = _findPhoneField(tester);
  await tester.enterText(phoneField, _validWhatsApp);
  await tester.pump();

  final saveButton = find.text(_l10nEs.saveAndContinueAction);
  expect(saveButton, findsOneWidget);
  await tester.ensureVisible(saveButton);
  await tester.pump();
  await tester.tap(saveButton);
  await settleWeb(tester);
}

void _expectNoErrors(WidgetTester tester, FakeErrorReporter reporter) {
  expect(tester.takeException(), isNull);
  expect(reporter.records, isEmpty, reason: reporter.reasons.join(' | '));
  expect(reporter.flutterErrors, isEmpty);
}

PriceListModel _priceListWithoutSpa() {
  final base = testPriceList();
  return PriceListModel(
    categories: [
      for (final cat in base.categories)
        PriceCategoryModel(
          id: cat.id,
          name: cat.name,
          subtitle: cat.subtitle,
          note: cat.note,
          visible: cat.visible,
          items: [
            for (final item in cat.items)
              if (item.id != 'spa') item,
          ],
        ),
    ],
    combos: base.combos,
  );
}

PriceListModel _updatedCatalogKeepingSpa() {
  final base = testPriceList();
  return PriceListModel(
    categories: [
      for (final cat in base.categories)
        PriceCategoryModel(
          id: cat.id,
          name: cat.name,
          subtitle: cat.subtitle,
          note: cat.note,
          visible: cat.visible,
          items: [
            for (final item in cat.items)
              item.id == 'gel-short'
                  ? PriceItemModel(
                      id: item.id,
                      kind: item.kind,
                      name: item.name,
                      group: item.group,
                      priceCents: item.priceCents + 500,
                      durationMinutes: item.durationMinutes,
                    )
                  : item,
          ],
        ),
    ],
    combos: base.combos,
  );
}

void main() {
  group('Spec 016 — Reacciones en vivo y regresiones de redirección (CA-10 a CA-13)', () {
    testWidgets(
      'CA-10 (RF-5, RF-7): tras volver de captura a Reservas en móvil, cambios en vivo de catálogo, calendario, turnos ocupados, cierres y hora actualizan disponibilidad y avisos sin errores',
      (tester) async {
        final bookings = FakeBookingRepository();
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();
        final salonClock = _FakeSalonClock(toSalon(bookingTestNow));

        final session = await pumpMobileApp(
          tester,
          location: '/services/service/spa',
          user: null,
          appointments: null,
          priceListRepository: priceList,
          errorReporter: reporter,
          overrides: bookingScheduleOverrides(
            bookings: bookings,
            config: config,
            settingsStream: config.getCalendarSettings,
            nowStream: salonClock.stream,
          ),
        );

        final reserveButton = find.textContaining(
          RegExp(_l10nEs.landingHeroCtaReserve, caseSensitive: false),
        );
        expect(reserveButton, findsOneWidget);
        await tester.ensureVisible(reserveButton);
        await tester.pump();
        await tester.tap(reserveButton);
        await settleWeb(tester);
        expect(webLocation(tester).toString(), '/booking?service=spa');

        // Mantiene escuchadas solo las fuentes upstream mientras pasa por captura.
        final container = appContainer(tester);
        final priceSub = container.listen(currentPriceListProvider, (_, _) {});
        final busySub = container.listen(busySlotsProvider, (_, _) {});
        final closuresSub = container.listen(closuresProvider, (_, _) {});
        addTearDown(() {
          priceSub.close();
          busySub.close();
          closuresSub.close();
        });

        session.signIn(testClientWithoutPhone);
        await settleWeb(tester);
        expect(webLocation(tester).path, '/capture_phone');

        priceList.change(_updatedCatalogKeepingSpa());
        bookings.emitBusy([
          BusySlot(
            id: 'other-busy',
            start: fromSalon(DateTime(2026, 11, 12, 16)),
            end: fromSalon(DateTime(2026, 11, 12, 17)),
          ),
        ]);
        await tester.pump();

        await _submitPhoneCapture(tester);
        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(
          container.read(bookingSelectionProvider).selection.refs,
          contains(const BookableRef(BookedKind.service, 'spa')),
        );

        Future<DateTime> pickFirstAvailableSlot() async {
          final slotFinder = find.textContaining(RegExp(r'^\d{1,2}:\d{2}$'));
          expect(slotFinder, findsWidgets);
          await tester.ensureVisible(slotFinder.first);
          await tester.pump();
          await tester.tap(slotFinder.first);
          await settleWeb(tester);
          final start = container
              .read(bookingSelectionProvider)
              .selection
              .start;
          expect(start, isNotNull);
          return start!;
        }

        // 1. Cambio en vivo de turnos ocupados: ocupa la hora elegida.
        final firstStart = await pickFirstAvailableSlot();
        final firstStartUtc = fromSalon(firstStart);
        bookings.emitBusy([
          BusySlot(
            id: 'live-busy',
            start: firstStartUtc,
            end: firstStartUtc.add(const Duration(hours: 1)),
          ),
        ]);
        await settleWeb(tester);
        _expectNoErrors(tester, reporter);
        expect(
          container.read(bookingSelectionProvider).selection.start,
          isNull,
        );
        expect(find.text(_l10nEs.bookingSlotGone), findsAtLeastNWidgets(1));
        await tester.pump(const Duration(seconds: 5));

        // 2. Cambio en vivo de cierres: cierra la nueva hora elegida.
        final secondStart = await pickFirstAvailableSlot();
        final secondStartUtc = fromSalon(secondStart);
        config.emitClosures([
          ClosureModel(
            id: 'live-closure',
            start: secondStartUtc,
            end: secondStartUtc.add(const Duration(hours: 1)),
          ),
        ]);
        await settleWeb(tester);
        _expectNoErrors(tester, reporter);
        expect(
          container.read(bookingSelectionProvider).selection.start,
          isNull,
        );
        expect(find.text(_l10nEs.bookingSlotGone), findsAtLeastNWidgets(1));
        await tester.pump(const Duration(seconds: 5));

        // 3. Cambio en vivo de la hora del salón: el reloj supera la hora elegida.
        final thirdStart = await pickFirstAvailableSlot();
        salonClock.emit(thirdStart.add(const Duration(minutes: 5)));
        await settleWeb(tester);
        _expectNoErrors(tester, reporter);
        expect(
          container.read(bookingSelectionProvider).selection.start,
          isNull,
        );
        expect(find.text(_l10nEs.bookingSlotGone), findsAtLeastNWidgets(1));
        await tester.pump(const Duration(seconds: 5));

        // 4. Cambio en vivo del calendario: bloquea el día actualmente elegido.
        final currentDay = container
            .read(bookingSelectionProvider)
            .selection
            .day!;
        final dayKey =
            '${currentDay.year}-${currentDay.month.toString().padLeft(2, '0')}-${currentDay.day.toString().padLeft(2, '0')}';
        final baseSettings = config.settings;
        config.emitSettings(
          CalendarSettingsModel(
            openingHours: baseSettings.openingHours,
            globalSlotDurationMinutes: baseSettings.globalSlotDurationMinutes,
            blockedDates: [...baseSettings.blockedDates, dayKey],
            editMarginMinutes: baseSettings.editMarginMinutes,
          ),
        );
        await settleWeb(tester);
        _expectNoErrors(tester, reporter);
        expect(
          container.read(bookingSelectionProvider).selection.day,
          isNot(currentDay),
        );
        await tester.pump(const Duration(seconds: 5));

        // 5. Cambio en vivo del catálogo: se quita el servicio seleccionado ('spa').
        priceList.change(_priceListWithoutSpa());
        await settleWeb(tester);
        _expectNoErrors(tester, reporter);
        expect(
          container.read(bookingSelectionProvider).selection.refs,
          isNot(contains(const BookableRef(BookedKind.service, 'spa'))),
        );
        expect(
          find.text(_l10nEs.bookingItemRemoved('Spa de manos')),
          findsOneWidget,
        );
      },
    );

    for (final width in const [800.0, 1280.0]) {
      testWidgets(
        'CA-11 (RF-6): clienta con perfil incompleto accede directo a Reservas en Web (ancho ${width.toInt()} px) y vuelve sin errores',
        (tester) async {
          final bookings = FakeBookingRepository();
          final config = FakeConfigRepository();
          final priceList = FakePriceListRepository(stored: testPriceList());
          final reporter = FakeErrorReporter();

          final session = await pumpWebApp(
            tester,
            location: '/booking',
            width: width,
            user: null,
            appointments: null,
            priceListRepository: priceList,
            errorReporter: reporter,
            overrides: bookingScheduleOverrides(
              bookings: bookings,
              config: config,
            ),
          );

          final container = appContainer(tester);
          final priceSub = container.listen(
            currentPriceListProvider,
            (_, _) {},
          );
          final busySub = container.listen(busySlotsProvider, (_, _) {});
          addTearDown(() {
            priceSub.close();
            busySub.close();
          });

          session.signIn(testClientWithoutPhone);
          await settleWeb(tester);
          expect(webLocation(tester).path, '/capture_phone');

          priceList.change(_updatedCatalogKeepingSpa());
          await tester.pump();

          await _submitPhoneCapture(tester);

          _expectNoErrors(tester, reporter);
          expect(webLocation(tester).path, '/booking');
          expect(_byTypeName('BookingForm'), findsOneWidget);
          expect(
            container.read(bookingSelectionProvider).selection.day,
            isNotNull,
          );
        },
      );
    }

    testWidgets(
      'CA-11 (RF-6): clienta con perfil incompleto accede a Reservas con servicio pedido en Web (ancho 1280 px) y vuelve conservando el servicio sin errores',
      (tester) async {
        final bookings = FakeBookingRepository();
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();

        await pumpWebApp(
          tester,
          location: '/booking?service=spa',
          width: 1280,
          user: testClientWithoutPhone,
          appointments: null,
          priceListRepository: priceList,
          errorReporter: reporter,
          overrides: bookingScheduleOverrides(
            bookings: bookings,
            config: config,
          ),
        );

        expect(webLocation(tester).path, '/capture_phone');
        expect(
          webLocation(tester).queryParameters['next'],
          '/booking?service=spa',
        );

        await _submitPhoneCapture(tester);

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(_byTypeName('BookingForm'), findsOneWidget);
        expect(
          appContainer(tester).read(bookingSelectionProvider).selection.refs,
          contains(const BookableRef(BookedKind.service, 'spa')),
        );
      },
    );

    testWidgets(
      'CA-11 (RF-6): clienta con perfil incompleto accede a Reservas con combo pedido en Web (ancho 800 px) y vuelve conservando el combo sin errores',
      (tester) async {
        final bookings = FakeBookingRepository();
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();

        await pumpWebApp(
          tester,
          location: '/booking?combo=full-gel',
          width: 800,
          user: testClientWithoutPhone,
          appointments: null,
          priceListRepository: priceList,
          errorReporter: reporter,
          overrides: bookingScheduleOverrides(
            bookings: bookings,
            config: config,
          ),
        );

        expect(webLocation(tester).path, '/capture_phone');
        expect(
          webLocation(tester).queryParameters['next'],
          '/booking?combo=full-gel',
        );

        await _submitPhoneCapture(tester);

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(_byTypeName('BookingForm'), findsOneWidget);
        expect(
          appContainer(tester).read(bookingSelectionProvider).selection.refs,
          contains(const BookableRef(BookedKind.combo, 'full-gel')),
        );
      },
    );

    for (final originTab in const ['/home', '/services', '/profile']) {
      testWidgets(
        'CA-12 (RF-6): clienta con perfil incompleto que viene de $originTab en móvil vuelve a $originTab al guardar sin errores',
        (tester) async {
          final bookings = FakeBookingRepository();
          final config = FakeConfigRepository();
          final priceList = FakePriceListRepository(stored: testPriceList());
          final reporter = FakeErrorReporter();

          await pumpMobileApp(
            tester,
            location: originTab,
            user: testClientWithoutPhone,
            appointments: null,
            priceListRepository: priceList,
            errorReporter: reporter,
            overrides: bookingScheduleOverrides(
              bookings: bookings,
              config: config,
            ),
          );

          expect(webLocation(tester).path, '/capture_phone');
          expect(webLocation(tester).queryParameters['next'], originTab);

          await _submitPhoneCapture(tester);

          _expectNoErrors(tester, reporter);
          expect(webLocation(tester).path, originTab);
        },
      );
    }

    testWidgets(
      'CA-13 (RF-6): clienta con perfil ya completo inicia sesión desde Reservas en móvil y pasa directo a Reservas sin pasar por captura ni errores',
      (tester) async {
        final bookings = FakeBookingRepository();
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();

        final session = await pumpMobileApp(
          tester,
          location: '/booking',
          user: null,
          appointments: null,
          priceListRepository: priceList,
          errorReporter: reporter,
          overrides: bookingScheduleOverrides(
            bookings: bookings,
            config: config,
          ),
        );
        expect(_byTypeName('BookingSignInPrompt'), findsOneWidget);

        final visitedPaths = <String>[webLocation(tester).path];
        final router = webRouter(tester);
        void recordPath() => visitedPaths.add(webLocation(tester).path);
        router.routerDelegate.addListener(recordPath);
        addTearDown(() => router.routerDelegate.removeListener(recordPath));

        session.signIn(testClient);
        await settleWeb(tester);

        _expectNoErrors(tester, reporter);
        expect(visitedPaths, isNot(contains('/capture_phone')));
        expect(webLocation(tester).path, '/booking');
        expect(_byTypeName('BookingForm'), findsOneWidget);
        expect(
          appContainer(tester).read(bookingSelectionProvider).selection.day,
          isNotNull,
        );
      },
    );
  });
}
