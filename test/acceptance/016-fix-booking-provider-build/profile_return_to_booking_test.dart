// Spec 016 — Vuelta desde la captura de perfil a Reservas (CA-1 a CA-9).
//
// Monta la app real (router de Android/iOS o de Web) sin Firebase y mantiene
// escuchadas únicamente las fuentes upstream (nunca los providers derivados ni
// bookingSelectionProvider) mientras la persona está en `/capture_phone`, para
// reproducir el recálculo al volver a Reservas.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/busy_slot_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/data/models/user_model.dart';
import 'package:shaddai/features/booking/logic/bookable_catalog.dart';
import 'package:shaddai/features/booking/logic/salon_time.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';
import 'package:shaddai/features/services/providers/price_list_provider.dart';
import 'package:shaddai/l10n/app_localizations.dart';

import '../../helpers/fake_auth.dart';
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

/// Busca el campo de WhatsApp en la pantalla de captura de perfil, excluyendo
/// el campo de nombre ([_nameFieldKey]) cuando ambos están visibles.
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

/// Rellena los campos pedidos en la captura de perfil y pulsa Guardar.
Future<void> _submitProfileCapture(
  WidgetTester tester, {
  String? phone,
  String? name,
}) async {
  expect(_byTypeName('PhoneCaptureView'), findsOneWidget);
  if (name != null) {
    final nameField = find.byKey(_nameFieldKey);
    expect(nameField, findsOneWidget);
    await tester.enterText(nameField, name);
    await tester.pump();
  }
  if (phone != null) {
    final phoneField = _findPhoneField(tester);
    await tester.enterText(phoneField, phone);
    await tester.pump();
  }
  final saveButton = find.text(_l10nEs.saveAndContinueAction);
  expect(saveButton, findsOneWidget);
  await tester.ensureVisible(saveButton);
  await tester.pump();
  await tester.tap(saveButton);
  await settleWeb(tester);
}

/// Comprueba que no hubo excepciones no controladas ni informes de error.
void _expectNoErrors(WidgetTester tester, FakeErrorReporter reporter) {
  expect(tester.takeException(), isNull);
  expect(reporter.records, isEmpty, reason: reporter.reasons.join(' | '));
  expect(reporter.flutterErrors, isEmpty);
}

/// Lista de precios derivada de [testPriceList] sin el servicio `spa`.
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

/// Lista de precios derivada de [testPriceList] con un cambio menor en otro
/// servicio (mantiene `spa` y `full-gel`) para emitir una actualización en vivo
/// real de [currentPriceListProvider].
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

/// Repositorio de usuarias falso para CA-9: emite la ficha actualizada en vivo
/// a través de [FakeWebSession] antes de que finalice `completeProfile`.
class _LiveBeforeFinishUserRepository extends FakeUserRepository {
  _LiveBeforeFinishUserRepository(this.session, this.finishGate);

  final FakeWebSession session;
  final Completer<void> finishGate;

  @override
  Future<void> completeProfile(
    String uid, {
    required String phone,
    String? name,
  }) async {
    await super.completeProfile(uid, phone: phone, name: name);
    final updated = session.user?.copyWith(
      phoneNumber: phone,
      displayName: name,
    );
    if (updated != null) {
      session.signIn(updated);
    }
    await finishGate.future;
  }
}

/// Mantiene escuchadas únicamente las fuentes upstream (como otras vistas de la
/// app real), nunca los providers derivados ni [bookingSelectionProvider].
void _listenOnlyUpstreamSources(WidgetTester tester) {
  final container = appContainer(tester);
  final priceSub = container.listen(currentPriceListProvider, (_, _) {});
  final busySub = container.listen(busySlotsProvider, (_, _) {});
  final closuresSub = container.listen(closuresProvider, (_, _) {});
  addTearDown(() {
    priceSub.close();
    busySub.close();
    closuresSub.close();
  });
}

/// Emite cambios en vivo en las fuentes upstream mientras la usuaria está en
/// `/capture_phone`.
Future<void> _emitUpstreamChangesDuringCapture(
  WidgetTester tester, {
  required FakePriceListRepository priceList,
  required FakeBookingRepository bookings,
  PriceListModel? nextCatalog,
}) async {
  priceList.change(nextCatalog ?? _updatedCatalogKeepingSpa());
  bookings.emitBusy([
    BusySlot(
      id: 'other-busy',
      start: fromSalon(DateTime(2026, 11, 12, 16)),
      end: fromSalon(DateTime(2026, 11, 12, 17)),
    ),
  ]);
  await tester.pump();
}

/// Inicia sesión con perfil incompleto desde Reservas (redirigiendo a captura)
/// y dispara cambios en vivo en las fuentes upstream mientras captura está en
/// pantalla.
Future<void> _enterCaptureFromBookingWithUpstreamChange(
  WidgetTester tester, {
  required FakeWebSession session,
  required UserModel incompleteUser,
  required FakePriceListRepository priceList,
  required FakeBookingRepository bookings,
  PriceListModel? nextCatalog,
}) async {
  _listenOnlyUpstreamSources(tester);

  session.signIn(incompleteUser);
  await settleWeb(tester);
  expect(webLocation(tester).path, '/capture_phone');

  await _emitUpstreamChangesDuringCapture(
    tester,
    priceList: priceList,
    bookings: bookings,
    nextCatalog: nextCatalog,
  );
}

/// Pulsa «Reservar cita» desde la vista de detalle de un servicio o combo.
Future<void> _tapReserveFromDetail(WidgetTester tester) async {
  final reserveButton = find.textContaining(
    RegExp(_l10nEs.landingHeroCtaReserve, caseSensitive: false),
  );
  expect(reserveButton, findsOneWidget);
  await tester.ensureVisible(reserveButton);
  await tester.pump();
  await tester.tap(reserveButton);
  await settleWeb(tester);
}

void main() {
  group('Spec 016 — Vuelta desde captura de perfil a Reservas (CA-1 a CA-9)', () {
    testWidgets(
      'CA-1 (RF-1, RF-3, RF-7): clienta sin WhatsApp y sin turno vuelve a Reservas en móvil con el primer día disponible seleccionado y sin errores',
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

        await _enterCaptureFromBookingWithUpstreamChange(
          tester,
          session: session,
          incompleteUser: testClientWithoutPhone,
          priceList: priceList,
          bookings: bookings,
        );

        expect(find.byKey(_nameFieldKey), findsNothing);
        await _submitProfileCapture(tester, phone: _validWhatsApp);

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(_byTypeName('BookingForm'), findsOneWidget);
        expect(find.text(_l10nEs.bookAppointment), findsWidgets);
        final selection = appContainer(tester)
            .read(bookingSelectionProvider)
            .selection;
        expect(selection.day, isNotNull);
      },
    );

    testWidgets(
      'CA-2 (RF-1, RF-3, RF-7): clienta con WhatsApp pero sin nombre completa su nombre y vuelve a Reservas en móvil sin errores',
      (tester) async {
        final bookings = FakeBookingRepository();
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();
        final userWithoutName = testClient.copyWith(displayName: '');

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

        await _enterCaptureFromBookingWithUpstreamChange(
          tester,
          session: session,
          incompleteUser: userWithoutName,
          priceList: priceList,
          bookings: bookings,
        );

        await _submitProfileCapture(tester, name: 'Ana Herrera');

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(_byTypeName('BookingForm'), findsOneWidget);
        expect(find.text(_l10nEs.bookAppointment), findsWidgets);
        final selection = appContainer(tester)
            .read(bookingSelectionProvider)
            .selection;
        expect(selection.day, isNotNull);
      },
    );

    testWidgets(
      'CA-3 (RF-1, RF-3, RF-7): clienta sin nombre ni WhatsApp introduce ambos datos y vuelve a Reservas en móvil sin errores',
      (tester) async {
        final bookings = FakeBookingRepository();
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();
        final userWithoutBoth = UserModel(
          uid: 'u3',
          email: 'clara@example.com',
          displayName: '',
        );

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

        await _enterCaptureFromBookingWithUpstreamChange(
          tester,
          session: session,
          incompleteUser: userWithoutBoth,
          priceList: priceList,
          bookings: bookings,
        );

        await _submitProfileCapture(
          tester,
          name: 'Clara Lima',
          phone: _validWhatsApp,
        );

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(_byTypeName('BookingForm'), findsOneWidget);
        expect(find.text(_l10nEs.bookAppointment), findsWidgets);
        final selection = appContainer(tester)
            .read(bookingSelectionProvider)
            .selection;
        expect(selection.day, isNotNull);
      },
    );

    testWidgets(
      'CA-4 (RF-2, RF-7): clienta con perfil incompleto pulsa Reservar cita desde el detalle de un servicio en móvil y vuelve con el servicio seleccionado sin errores',
      (tester) async {
        final bookings = FakeBookingRepository();
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();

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
          ),
        );

        expect(webLocation(tester).path, '/services/service/spa');
        await _tapReserveFromDetail(tester);
        expect(webLocation(tester).toString(), '/booking?service=spa');

        await _enterCaptureFromBookingWithUpstreamChange(
          tester,
          session: session,
          incompleteUser: testClientWithoutPhone,
          priceList: priceList,
          bookings: bookings,
        );
        expect(
          webLocation(tester).queryParameters['next'],
          '/booking?service=spa',
        );

        await _submitProfileCapture(tester, phone: _validWhatsApp);

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(_byTypeName('BookingForm'), findsOneWidget);
        final selection = appContainer(tester)
            .read(bookingSelectionProvider)
            .selection;
        expect(
          selection.refs,
          contains(const BookableRef(BookedKind.service, 'spa')),
        );
      },
    );

    testWidgets(
      'CA-4 (RF-2, RF-7): clienta con perfil incompleto pulsa Reservar cita desde el detalle de un combo en móvil y vuelve con el combo seleccionado sin errores',
      (tester) async {
        final bookings = FakeBookingRepository();
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();

        final session = await pumpMobileApp(
          tester,
          location: '/services/combo/full-gel',
          user: null,
          appointments: null,
          priceListRepository: priceList,
          errorReporter: reporter,
          overrides: bookingScheduleOverrides(
            bookings: bookings,
            config: config,
          ),
        );

        expect(webLocation(tester).path, '/services/combo/full-gel');
        await _tapReserveFromDetail(tester);
        expect(webLocation(tester).toString(), '/booking?combo=full-gel');

        await _enterCaptureFromBookingWithUpstreamChange(
          tester,
          session: session,
          incompleteUser: testClientWithoutPhone,
          priceList: priceList,
          bookings: bookings,
        );
        expect(
          webLocation(tester).queryParameters['next'],
          '/booking?combo=full-gel',
        );

        await _submitProfileCapture(tester, phone: _validWhatsApp);

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(_byTypeName('BookingForm'), findsOneWidget);
        final selection = appContainer(tester)
            .read(bookingSelectionProvider)
            .selection;
        expect(
          selection.refs,
          contains(const BookableRef(BookedKind.combo, 'full-gel')),
        );
      },
    );

    testWidgets(
      'CA-5 (RF-2): servicio pedido deja de estar disponible antes de volver a Reservas en móvil y muestra el aviso habitual sin errores',
      (tester) async {
        final bookings = FakeBookingRepository();
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();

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
          ),
        );

        await _tapReserveFromDetail(tester);
        expect(webLocation(tester).toString(), '/booking?service=spa');

        // El servicio 'spa' desaparece del catálogo antes de volver a Reservas.
        await _enterCaptureFromBookingWithUpstreamChange(
          tester,
          session: session,
          incompleteUser: testClientWithoutPhone,
          priceList: priceList,
          bookings: bookings,
          nextCatalog: _priceListWithoutSpa(),
        );

        await _submitProfileCapture(tester, phone: _validWhatsApp);

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        final hasUnavailableNotice =
            find.text(_l10nEs.bookingItemUnavailable).evaluate().isNotEmpty ||
            find
                .text(_l10nEs.bookingItemRemoved('Spa de manos'))
                .evaluate()
                .isNotEmpty;
        expect(
          hasUnavailableNotice,
          isTrue,
          reason: 'Debe mostrarse el aviso de elemento no disponible o quitado del catálogo',
        );
        final selection = appContainer(tester)
            .read(bookingSelectionProvider)
            .selection;
        expect(
          selection.refs,
          isNot(contains(const BookableRef(BookedKind.service, 'spa'))),
        );
      },
    );

    testWidgets(
      'CA-6 (RF-3, RF-7): clienta con perfil incompleto y turno activo vuelve a Reservas en móvil viendo su turno activo sin errores',
      (tester) async {
        final activeAppointment = testAppointment(
          fromSalon(DateTime(2026, 11, 11, 10)),
        );
        final bookings = FakeBookingRepository(mine: [activeAppointment]);
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();
        final clientWithActiveNoPhone = UserModel(
          uid: testClient.uid,
          email: testClient.email,
          displayName: testClient.displayName,
        );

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

        await _enterCaptureFromBookingWithUpstreamChange(
          tester,
          session: session,
          incompleteUser: clientWithActiveNoPhone,
          priceList: priceList,
          bookings: bookings,
        );

        await _submitProfileCapture(tester, phone: _validWhatsApp);

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(_byTypeName('ActiveAppointmentView'), findsOneWidget);
        expect(find.text(_l10nEs.bookingActiveTitle), findsOneWidget);
      },
    );

    testWidgets(
      'CA-6 (RF-3, RF-7): clienta con perfil incompleto y turno activo llega desde el detalle de un servicio en móvil y ve su turno activo sin errores',
      (tester) async {
        final activeAppointment = testAppointment(
          fromSalon(DateTime(2026, 11, 11, 10)),
        );
        final bookings = FakeBookingRepository(mine: [activeAppointment]);
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();
        final clientWithActiveNoPhone = UserModel(
          uid: testClient.uid,
          email: testClient.email,
          displayName: testClient.displayName,
        );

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
          ),
        );

        await _tapReserveFromDetail(tester);

        await _enterCaptureFromBookingWithUpstreamChange(
          tester,
          session: session,
          incompleteUser: clientWithActiveNoPhone,
          priceList: priceList,
          bookings: bookings,
        );

        await _submitProfileCapture(tester, phone: _validWhatsApp);

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(_byTypeName('ActiveAppointmentView'), findsOneWidget);
        expect(find.text(_l10nEs.bookingActiveTitle), findsOneWidget);
      },
    );

    testWidgets(
      'CA-7 (RF-3, RF-7): clienta bloqueada sin turno activo y con perfil incompleto vuelve a Reservas en móvil viendo el aviso de cuenta bloqueada sin errores',
      (tester) async {
        final bookings = FakeBookingRepository();
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();
        final blockedIncomplete = testClientWithoutPhone.copyWith(
          isBlocked: true,
        );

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

        await _enterCaptureFromBookingWithUpstreamChange(
          tester,
          session: session,
          incompleteUser: blockedIncomplete,
          priceList: priceList,
          bookings: bookings,
        );

        await _submitProfileCapture(tester, phone: _validWhatsApp);

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(find.text(_l10nEs.bookingBlocked), findsOneWidget);
      },
    );

    testWidgets(
      'CA-7 (RF-3, RF-7): clienta bloqueada sin turno activo llega desde el detalle de un servicio en móvil y ve el aviso de cuenta bloqueada sin errores',
      (tester) async {
        final bookings = FakeBookingRepository();
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();
        final blockedIncomplete = testClientWithoutPhone.copyWith(
          isBlocked: true,
        );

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
          ),
        );

        await _tapReserveFromDetail(tester);

        await _enterCaptureFromBookingWithUpstreamChange(
          tester,
          session: session,
          incompleteUser: blockedIncomplete,
          priceList: priceList,
          bookings: bookings,
        );

        await _submitProfileCapture(tester, phone: _validWhatsApp);

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(find.text(_l10nEs.bookingBlocked), findsOneWidget);
      },
    );

    testWidgets(
      'CA-8 (RF-3, RF-7): administradora con perfil incompleto vuelve a Reservas en móvil viendo el formulario para otra persona sin errores',
      (tester) async {
        final bookings = FakeBookingRepository();
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();
        final adminIncomplete = testClientWithoutPhone.copyWith(role: 'admin');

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

        await _enterCaptureFromBookingWithUpstreamChange(
          tester,
          session: session,
          incompleteUser: adminIncomplete,
          priceList: priceList,
          bookings: bookings,
        );

        await _submitProfileCapture(tester, phone: _validWhatsApp);

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(find.text(_l10nEs.bookingAdminTitle), findsOneWidget);
      },
    );

    testWidgets(
      'CA-9 (RF-4, RF-7): en móvil, si el perfil actualizado llega antes de terminar el guardado en captura, la vuelta a Reservas termina sin errores ni bloqueo',
      (tester) async {
        final bookings = FakeBookingRepository();
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();
        final session = FakeWebSession(null);
        final finishGate = Completer<void>();
        final userRepo = _LiveBeforeFinishUserRepository(session, finishGate);

        await pumpMobileApp(
          tester,
          location: '/booking',
          session: session,
          appointments: null,
          userRepository: userRepo,
          priceListRepository: priceList,
          errorReporter: reporter,
          overrides: bookingScheduleOverrides(
            bookings: bookings,
            config: config,
          ),
        );

        await _enterCaptureFromBookingWithUpstreamChange(
          tester,
          session: session,
          incompleteUser: testClientWithoutPhone,
          priceList: priceList,
          bookings: bookings,
        );

        await _submitProfileCapture(tester, phone: _validWhatsApp);

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(_byTypeName('BookingForm'), findsOneWidget);

        finishGate.complete();
        await settleWeb(tester);

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(_byTypeName('BookingForm'), findsOneWidget);
      },
    );

    testWidgets(
      'CA-9 (RF-4, RF-7): en Web, si el perfil actualizado llega antes de terminar el guardado en captura, la vuelta a Reservas termina sin errores ni bloqueo',
      (tester) async {
        final bookings = FakeBookingRepository();
        final config = FakeConfigRepository();
        final priceList = FakePriceListRepository(stored: testPriceList());
        final reporter = FakeErrorReporter();
        final session = FakeWebSession(null);
        final finishGate = Completer<void>();
        final userRepo = _LiveBeforeFinishUserRepository(session, finishGate);

        await pumpWebApp(
          tester,
          location: '/booking',
          session: session,
          appointments: null,
          userRepository: userRepo,
          priceListRepository: priceList,
          errorReporter: reporter,
          overrides: bookingScheduleOverrides(
            bookings: bookings,
            config: config,
          ),
        );

        await _enterCaptureFromBookingWithUpstreamChange(
          tester,
          session: session,
          incompleteUser: testClientWithoutPhone,
          priceList: priceList,
          bookings: bookings,
        );

        await _submitProfileCapture(tester, phone: _validWhatsApp);

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(_byTypeName('BookingForm'), findsOneWidget);

        finishGate.complete();
        await settleWeb(tester);

        _expectNoErrors(tester, reporter);
        expect(webLocation(tester).path, '/booking');
        expect(_byTypeName('BookingForm'), findsOneWidget);
      },
    );
  });
}
