import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/repositories/agenda_functions.dart';
import 'package:shaddai/features/booking/providers/agenda_functions_provider.dart';
import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/busy_slot_model.dart';
import 'package:shaddai/data/models/calendar_settings_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/data/models/user_model.dart';
import 'package:shaddai/features/admin/providers/admin_provider.dart';
import 'package:shaddai/features/auth/providers/auth_provider.dart';
import 'package:shaddai/features/booking/logic/bookable_catalog.dart';
import 'package:shaddai/features/booking/logic/booking_selection.dart';
import 'package:shaddai/features/booking/logic/free_slots.dart';
import 'package:shaddai/features/booking/logic/recipient.dart';
import 'package:shaddai/features/booking/logic/salon_time.dart';
import 'package:shaddai/features/booking/providers/admin_booking_provider.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';
import 'package:shaddai/features/services/logic/price_list_view_logic.dart';
import 'package:shaddai/features/services/providers/price_list_provider.dart';
import 'package:shaddai/core/errors/error_reporting.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/fake_agenda.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/selection_refs.dart';
import '../../helpers/fake_error_reporter.dart';

/// Providers de la reserva de la admin (spec 007, RF-6, RF-12, RF-14,
/// RF-15, RF-18 a RF-20, RF-27; plan § 5).
///
/// "Ahora" es el martes 10/11/2026 a las 7:00 del salón (bookingTestNow); el
/// calendario por defecto abre de 9:00 a 18:00.
DateTime at(int day, int hour, [int minute = 0]) =>
    DateTime.utc(2026, 11, day, hour, minute);
DateTime dayOf(int day) => DateTime.utc(2026, 11, day);

BilingualText text(String es) => BilingualText(es: es, pt: '$es (pt)');

/// s1: manicura de 45 minutos, R$ 30; c1: combo de 90 minutos, R$ 70.
PriceListModel priceList() => PriceListModel(
  categories: [
    PriceCategoryModel(
      id: 'manos',
      name: text('Manos'),
      items: [
        PriceItemModel(
          id: 's1',
          kind: PriceItemKind.service,
          name: text('Manicura'),
          priceCents: 3000,
          durationMinutes: 45,
        ),
      ],
    ),
  ],
  combos: [
    ComboModel(
      id: 'c1',
      name: text('Pies y manos'),
      priceCents: 7000,
      durationMinutes: 90,
    ),
  ],
);

const s1 = BookableRef(BookedKind.service, 's1');
const c1 = BookableRef(BookedKind.combo, 'c1');

UserModel client(
  String uid,
  String name, {
  String phone = '41 99999-0000',
  bool blocked = false,
  String? photoUrl,
}) => UserModel(
  uid: uid,
  email: '$uid@example.com',
  displayName: name,
  phoneNumber: phone,
  isBlocked: blocked,
  photoUrl: photoUrl,
);

/// La admin de prueba, con su propia cuenta.
final admin = UserModel(
  uid: 'admin1',
  email: 'beidis@example.com',
  displayName: 'Beidis Viera',
  phoneNumber: '+55 41 98000-0000',
  role: 'admin',
);

final ana = client(
  'ana',
  'Ana Souza',
  phone: '+55 41 99111-0000',
  photoUrl: 'https://example.com/ana.png',
);
final bea = client('bea', 'Beatriz', phone: '41 99222-0000');
final carla = client('carla', 'Carla Bloqueada', blocked: true);

const rosa = GuestRecipient(
  name: '  Rosa Lima  ',
  phone: ' (41) 99333-0000 ',
  consent: true,
);

/// Un turno con horas de pared del salón.
AppointmentModel appt(
  String id, {
  String? clientId,
  String phone = '41 90000-0000',
  required DateTime start,
  required DateTime end,
}) => AppointmentModel(
  id: id,
  clientId: clientId,
  clientName: id,
  clientPhone: phone,
  startTime: fromSalon(start),
  endTime: fromSalon(end),
  status: 'confirmed',
  createdAt: DateTime.utc(2026, 11, 1),
);

Future<void> settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late FakeBookingRepository bookings;
  late FakeUserRepository users;
  StreamController<UserModel?>? session;
  ProviderContainer? container;
  late ProviderContainer c;
  late FakeErrorReporter reporter;

  Future<void> start({UserModel? user}) async {
    final stream = StreamController<UserModel?>.broadcast();
    session = stream;
    c = container = ProviderContainer(
      overrides: [
        errorReporterProvider.overrideWithValue(reporter = FakeErrorReporter()),
        bookingRepositoryProvider.overrideWithValue(bookings),
        configRepositoryProvider.overrideWithValue(FakeConfigRepository()),
        userRepositoryProvider.overrideWithValue(users),
        currentUserProvider.overrideWith((ref) => stream.stream),
        calendarSettingsProvider.overrideWith(
          (ref) => Stream.value(CalendarSettingsModel.defaultSettings()),
        ),
        clockProvider.overrideWithValue(() => bookingTestNow),
        salonNowProvider.overrideWith(
          (ref) => Stream.value(toSalon(bookingTestNow)),
        ),
        currentPriceListProvider.overrideWithValue(PriceListReady(priceList())),
        agendaFunctionsProvider.overrideWith(FakeAgendaFunctions.linked),
      ],
    );
    c.listen(currentUserProvider, (_, _) {});
    c.listen(bookingSelectionProvider, (_, _) {});
    stream.add(user ?? admin);
    await settle();
  }

  setUp(() {
    bookings = FakeBookingRepository();
    users = FakeUserRepository(users: [ana, bea, carla, admin]);
  });

  tearDown(() async {
    container?.dispose();
    container = null;
    await session?.close();
    session = null;
  });

  BookingSelectionController selector() =>
      c.read(bookingSelectionProvider.notifier);
  BookingSelection selection() => c.read(bookingSelectionProvider).selection;
  RecipientController recipients() => c.read(bookingRecipientProvider.notifier);
  RecipientState recipientState() => c.read(bookingRecipientProvider);

  FreeSlot slot(DateTime start) => c
      .read(freeSlotsOfDayProvider(salonDay(start)))!
      .firstWhere((s) => s.start == start);

  void chooseSlotAndService() {
    selector().selectSlot(slot(at(10, 9)));
    selector().toggleItem(s1);
  }

  group('ventana (RF-12)', () {
    test('la admin tiene 365 días y la clienta, 60', () async {
      await start();
      expect(c.read(isAdminSessionProvider), isTrue);
      expect(c.read(bookingWindowDaysProvider), 365);

      session!.add(testClient);
      await settle();
      expect(c.read(isAdminSessionProvider), isFalse);
      expect(c.read(bookingWindowDaysProvider), 60);
    });

    test('con la admin, los turnos ocupados se piden para 365 días', () async {
      await start();
      c.listen(busySlotsProvider, (_, _) {});
      await settle();
      expect(
        bookings.busyWindows.last.to.isAtSameMomentAs(
          fromSalon(DateTime.utc(2027, 11, 11)),
        ),
        isTrue,
      );
    });

    test('con la admin, un día a 200 días se conserva', () async {
      await start();
      // 2027-05-28 es viernes, a 199 días.
      final far = DateTime.utc(2027, 5, 28);
      selector().selectDay(far);
      // Llegan otra vez los turnos ocupados: se reconcilia.
      bookings.emitBusy(const []);
      await settle();
      expect(selection().day, far);
    });
  });

  group('bookingRecipientProvider (RF-3 a RF-6, RF-15, RF-27)', () {
    test('empieza sin nada elegido', () async {
      await start();
      expect(recipientState().recipient, isNull);
      expect(recipientState().query, '');
    });

    test('busca entre las fichas que puede agendar', () async {
      await start();
      c.listen(recipientSearchProvider, (_, _) {});
      recipients().setQuery('a');
      await settle();
      expect(c.read(recipientSearchProvider).value, isEmpty);

      recipients().setQuery('ana');
      await settle();
      expect(c.read(recipientSearchProvider).value, [ana]);

      // Ni bloqueadas ni admins.
      recipients().setQuery('bloq');
      await settle();
      expect(c.read(recipientSearchProvider).value, isEmpty);
      recipients().setQuery('beidis');
      await settle();
      expect(c.read(recipientSearchProvider).value, isEmpty);
    });

    test(
      'si no se pueden cargar las fichas, la búsqueda da error (RF-6)',
      () async {
        await start();
        c.listen(recipientSearchProvider, (_, _) {});
        recipients().setQuery('ana');
        await settle();
        users.failUsers(Exception('sin conexión'));
        await settle();
        expect(c.read(recipientSearchProvider).hasError, isTrue);
      },
    );

    test(
      'elegir una clienta, la persona sin cuenta y volver a buscar',
      () async {
        await start();
        recipients().setQuery('ana');
        recipients().chooseAccount(ana);
        expect(recipientState().recipient, AccountRecipient.of(ana));
        expect(recipientState().query, '');

        recipients().startGuest();
        expect(recipientState().recipient, GuestRecipient.empty);
        recipients().updateGuest(name: 'Rosa');
        recipients().updateGuest(phone: '41 99333-0000');
        recipients().updateGuest(consent: true);
        expect(
          recipientState().recipient,
          const GuestRecipient(
            name: 'Rosa',
            phone: '41 99333-0000',
            consent: true,
          ),
        );

        recipients().clear();
        expect(recipientState().recipient, isNull);
      },
    );

    test('se conserva aunque nadie lo escuche (RF-27)', () async {
      await start();
      final sub = c.listen(bookingRecipientProvider, (_, _) {});
      recipients().chooseAccount(ana);
      sub.close();
      await settle();
      expect(recipientState().recipient, AccountRecipient.of(ana));
    });

    test('si la bloquean, se quita y avisa (RF-15)', () async {
      await start();
      c.listen(bookingRecipientProvider, (_, _) {});
      recipients().chooseAccount(ana);
      await settle();
      users.emitUsers([ana.copyWith(isBlocked: true), bea]);
      await settle();
      expect(recipientState().recipient, isNull);
      expect(recipientState().notices, [RecipientNotice.blocked]);

      recipients().consumeNotices();
      expect(recipientState().notices, isEmpty);
    });

    test('la persona sin cuenta no se quita al cambiar las fichas', () async {
      await start();
      c.listen(bookingRecipientProvider, (_, _) {});
      recipients().startGuest();
      users.emitUsers([carla]);
      await settle();
      expect(recipientState().recipient, GuestRecipient.empty);
    });

    test('se vacía al cambiar de cuenta', () async {
      await start();
      c.listen(bookingRecipientProvider, (_, _) {});
      recipients().chooseAccount(ana);
      recipients().setQuery('be');
      session!.add(admin.copyWith(uid: 'admin2'));
      await settle();
      expect(recipientState().recipient, isNull);
      expect(recipientState().query, '');
    });
  });

  group('recipientActiveAppointmentProvider (RF-14)', () {
    test('el turno activo de la clienta elegida, por su cuenta', () async {
      bookings.active = [
        appt('de-ana', clientId: 'ana', start: at(12, 10), end: at(12, 11)),
      ];
      await start();
      c.listen(recipientActiveAppointmentProvider, (_, _) {});
      expect(c.read(recipientActiveAppointmentProvider), isNull);
      recipients().chooseAccount(ana);
      await settle();
      expect(c.read(recipientActiveAppointmentProvider)?.id, 'de-ana');
    });

    test('por WhatsApp, también para una persona sin cuenta', () async {
      await start();
      c.listen(recipientActiveAppointmentProvider, (_, _) {});
      recipients().startGuest();
      recipients().updateGuest(phone: '41 99111-0000');
      bookings.emitActive([
        appt(
          'sin-cuenta',
          phone: '(41) 99111-0000',
          start: at(12, 10),
          end: at(12, 11),
        ),
      ]);
      await settle();
      expect(c.read(recipientActiveAppointmentProvider)?.id, 'sin-cuenta');

      // La clienta con ese WhatsApp también lo tiene como activo.
      recipients().chooseAccount(ana);
      await settle();
      expect(c.read(recipientActiveAppointmentProvider)?.id, 'sin-cuenta');
    });

    test('pide los turnos que terminan desde "ahora"', () async {
      await start();
      c.listen(recipientActiveAppointmentProvider, (_, _) {});
      recipients().chooseAccount(ana);
      await settle();
      expect(
        bookings.activeRequests.single.isAtSameMomentAs(bookingTestNow),
        isTrue,
      );
    });
  });

  group('adminBookingSubmitProvider (RF-15, RF-18 a RF-20)', () {
    Future<AdminBookingResult> confirm() =>
        c.read(adminBookingSubmitProvider).confirm();

    test(
      'guarda el turno confirmado de una clienta con cuenta (RF-19)',
      () async {
        await start();
        c.listen(bookingRecipientProvider, (_, _) {});
        recipients().chooseAccount(ana);
        chooseSlotAndService();

        final result = await confirm();

        expect(result.outcome, AdminBookingOutcome.ok);
        expect(result.name, 'Ana Souza');
        final saved = bookings.created.single;
        expect(saved.clientId, 'ana');
        expect(saved.clientName, 'Ana Souza');
        expect(saved.clientPhone, '+55 41 99111-0000');
        expect(saved.clientPhotoUrl, 'https://example.com/ana.png');
        expect(saved.status, 'confirmed');
        expect(saved.createdByAdmin, isTrue);
        expect(saved.startTime.isAtSameMomentAs(fromSalon(at(10, 9))), isTrue);
        expect(
          saved.endTime.isAtSameMomentAs(fromSalon(at(10, 9, 45))),
          isTrue,
        );
        expect(saved.bookedItems.single.id, 's1');
        expect(saved.id, hasLength(36));
        expect(users.fetchRequests, ['ana']);
      },
    );

    test('con los datos actuales de su ficha, leídos del servidor', () async {
      users.serverUsers = [ana.copyWith(phoneNumber: '41 97777-0000')];
      await start();
      recipients().chooseAccount(ana);
      chooseSlotAndService();
      await confirm();
      expect(bookings.created.single.clientPhone, '41 97777-0000');
    });

    test('guarda una persona sin cuenta, sin cuenta ni foto (RF-19)', () async {
      await start();
      recipients().startGuest();
      recipients().updateGuest(
        name: rosa.name,
        phone: rosa.phone,
        consent: true,
      );
      chooseSlotAndService();

      final result = await confirm();

      expect(result.outcome, AdminBookingOutcome.ok);
      expect(result.name, 'Rosa Lima');
      final saved = bookings.created.single;
      expect(saved.clientId, isNull);
      expect(saved.clientName, 'Rosa Lima');
      expect(saved.clientPhone, '(41) 99333-0000');
      expect(saved.clientPhotoUrl, isNull);
      expect(saved.status, 'confirmed');
      expect(saved.createdByAdmin, isTrue);
      expect(users.fetchRequests, isEmpty);
    });

    test(
      'comprueba en el servidor el día elegido, desde "ahora" (RF-18)',
      () async {
        await start();
        recipients().chooseAccount(ana);
        chooseSlotAndService();
        await confirm();
        final request = bookings.adminCheckRequests.single;
        expect(request.from.isAtSameMomentAs(fromSalon(dayOf(10))), isTrue);
        expect(request.to.isAtSameMomentAs(fromSalon(dayOf(11))), isTrue);
        expect(request.now.isAtSameMomentAs(bookingTestNow), isTrue);
      },
    );

    test('tras guardar, vacía todo, también el día y para quién (RF-20, '
        'D-8)', () async {
      await start();
      recipients().chooseAccount(ana);
      selector().selectDay(dayOf(12));
      selector().selectSlot(slot(at(12, 10)));
      selector().toggleItem(s1);

      await confirm();

      // Vuelve al primer día con horas libres, como al abrir.
      expect(selection(), BookingSelection(day: dayOf(10)));
      expect(recipientState().recipient, isNull);
      expect(recipientState().query, '');
    });

    test('si la persona ya tiene un turno activo, no guarda (RF-14)', () async {
      final existing = appt(
        'de-ana',
        clientId: 'ana',
        start: at(20, 10),
        end: at(20, 11),
      );
      bookings.active = [existing];
      await start();
      recipients().chooseAccount(ana);
      chooseSlotAndService();

      final result = await confirm();

      expect(result.outcome, AdminBookingOutcome.personActive);
      expect(result.active?.id, 'de-ana');
      expect(bookings.created, isEmpty);
      expect(selection().start, at(10, 9));
      expect(recipientState().recipient, AccountRecipient.of(ana));
    });

    test('si la bloquearon, no guarda y la quita (RF-15)', () async {
      users.serverUsers = [ana.copyWith(isBlocked: true)];
      await start();
      recipients().chooseAccount(ana);
      chooseSlotAndService();

      final result = await confirm();

      expect(result.outcome, AdminBookingOutcome.recipientBlocked);
      expect(bookings.created, isEmpty);
      expect(recipientState().recipient, isNull);
      expect(selection().start, at(10, 9));
    });

    test('una persona sin cuenta con el WhatsApp de una bloqueada no se '
        'agenda y se conserva (RF-11)', () async {
      await start();
      c.listen(bookingRecipientProvider, (_, _) {});
      await settle();
      recipients().startGuest();
      recipients().updateGuest(
        name: 'Carla',
        phone: carla.phoneNumber,
        consent: true,
      );
      chooseSlotAndService();

      final result = await confirm();

      expect(result.outcome, AdminBookingOutcome.recipientBlocked);
      expect(bookings.created, isEmpty);
      expect(recipientState().recipient, isA<GuestRecipient>());
    });

    test('la hora ya no está libre o no cabe: quita la hora (RF-18)', () async {
      await start();
      recipients().chooseAccount(ana);
      chooseSlotAndService();
      bookings.adminCheckData = (
        busy: [
          BusySlot(
            id: 'x',
            start: fromSalon(at(10, 9)),
            end: fromSalon(at(10, 10)),
          ),
        ],
        active: const [],
      );
      expect((await confirm()).outcome, AdminBookingOutcome.slotTaken);
      expect(selection().start, isNull);
      expect(selection().refs, [s1]);

      selector().selectSlot(slot(at(10, 9)));
      bookings.adminCheckData = (
        busy: [
          BusySlot(
            id: 'y',
            start: fromSalon(at(10, 9, 30)),
            end: fromSalon(at(10, 10)),
          ),
        ],
        active: const [],
      );
      expect((await confirm()).outcome, AdminBookingOutcome.doesNotFit);
      expect(selection().start, isNull);
      expect(bookings.created, isEmpty);
    });

    test('sin conexión o con un error, no guarda y conserva todo', () async {
      await start();
      recipients().chooseAccount(ana);
      chooseSlotAndService();

      bookings.adminCheckError = Exception('sin conexión');
      expect((await confirm()).outcome, AdminBookingOutcome.failed);

      bookings.adminCheckError = null;
      users.fetchError = Exception('sin conexión');
      expect((await confirm()).outcome, AdminBookingOutcome.failed);

      users.fetchError = null;
      bookings.saveError = Exception('permission-denied');
      expect((await confirm()).outcome, AdminBookingOutcome.failed);
      // Cada fallo va al informe de errores (spec 015, RF-3).
      expect(
        reporter.reasons,
        List.filled(3, 'No se pudo agendar el turno de la admin'),
      );

      expect(bookings.created, isEmpty);
      expect(selection().start, at(10, 9));
      expect(recipientState().recipient, AccountRecipient.of(ana));
    });

    FakeAgendaFunctions agenda() =>
        c.read(agendaFunctionsProvider) as FakeAgendaFunctions;

    test('con dos servicios (spec 014, RF-12): guarda los dos con la '
        'duración total', () async {
      await start();
      recipients().chooseAccount(ana);
      selector().restore(
        BookingSelection(
          day: dayOf(10),
          start: at(10, 9),
          items: const [SelectedItem(c1), SelectedItem(s1)],
        ),
      );
      expect((await confirm()).outcome, AdminBookingOutcome.ok);
      final saved = bookings.created.single;
      expect([for (final item in saved.bookedItems) item.id], ['c1', 's1']);
      // 90 + 45 min desde las 9:00.
      expect(saved.endTime.isAtSameMomentAs(fromSalon(at(10, 11, 15))), isTrue);
      expect(agenda().books.single.items, saved.bookedItems);
    });

    test('tras la comprobación, guarda llamando a la función con la persona '
        '(spec 012)', () async {
      await start();
      recipients().chooseAccount(ana);
      chooseSlotAndService();
      await confirm();
      final call = agenda().books.single;
      expect(call.start.isAtSameMomentAs(fromSalon(at(10, 9))), isTrue);
      expect([for (final item in call.items) item.id], ['s1']);
      expect((call.recipient! as AgendaAccountRecipient).clientId, 'ana');

      recipients().startGuest();
      recipients().updateGuest(
        name: '  ${rosa.name.trim()} ',
        phone: ' ${rosa.phone.trim()} ',
        consent: true,
      );
      chooseSlotAndService();
      await confirm();
      final guest = agenda().books.last.recipient! as AgendaGuestRecipient;
      expect((guest.name, guest.phone), (rosa.name.trim(), rosa.phone.trim()));
    });

    // Lo que responde el servidor (spec 012, plan § 6) y si quita la hora.
    const rejections = <AgendaRejection, (AdminBookingOutcome, bool)>{
      AgendaRejection.slotTaken: (AdminBookingOutcome.slotTaken, true),
      AgendaRejection.closed: (AdminBookingOutcome.slotTaken, true),
      AgendaRejection.outsideHours: (AdminBookingOutcome.slotTaken, true),
      AgendaRejection.outsideWindow: (AdminBookingOutcome.slotTaken, true),
      AgendaRejection.past: (AdminBookingOutcome.slotTaken, true),
      AgendaRejection.doesNotFit: (AdminBookingOutcome.doesNotFit, true),
      AgendaRejection.itemUnavailable: (
        AdminBookingOutcome.itemUnavailable,
        false,
      ),
      AgendaRejection.itemChanged: (AdminBookingOutcome.itemChanged, false),
      AgendaRejection.notActive: (AdminBookingOutcome.failed, false),
      AgendaRejection.changed: (AdminBookingOutcome.failed, false),
      AgendaRejection.invalid: (AdminBookingOutcome.failed, false),
      AgendaRejection.notAllowed: (AdminBookingOutcome.failed, false),
      AgendaRejection.failed: (AdminBookingOutcome.failed, false),
    };
    rejections.forEach((rejection, expected) {
      final (outcome, dropsSlot) = expected;
      test(
        'el servidor responde ${rejection.name} → ${outcome.name}',
        () async {
          await start();
          recipients().chooseAccount(ana);
          chooseSlotAndService();
          agenda().rejection = rejection;

          final result = await confirm();

          expect(result.outcome, outcome);
          expect(bookings.created, isEmpty);
          expect(selection().start, dropsSlot ? isNull : at(10, 9));
          expect(selection().refs, [s1]);
          expect(recipientState().recipient, AccountRecipient.of(ana));
        },
      );
    });

    test('el servidor responde recipient_blocked: la clienta se quita, la '
        'persona sin cuenta se conserva', () async {
      await start();
      recipients().chooseAccount(ana);
      chooseSlotAndService();
      agenda().rejection = AgendaRejection.recipientBlocked;
      expect((await confirm()).outcome, AdminBookingOutcome.recipientBlocked);
      expect(recipientState().recipient, isNull);

      recipients().startGuest();
      recipients().updateGuest(
        name: rosa.name,
        phone: rosa.phone,
        consent: true,
      );
      expect((await confirm()).outcome, AdminBookingOutcome.recipientBlocked);
      expect(recipientState().recipient, isA<GuestRecipient>());
    });

    test('el servidor responde person_active: vuelve a leer los turnos '
        'activos para mostrar el suyo', () async {
      await start();
      recipients().chooseAccount(ana);
      chooseSlotAndService();
      // La comprobación de la app no lo vio; al volver a leer, ya está.
      bookings.adminCheckData = (busy: const [], active: const []);
      bookings.active = [
        appt('de-ana', clientId: 'ana', start: at(20, 10), end: at(20, 11)),
      ];
      agenda().rejection = AgendaRejection.personActive;

      final result = await confirm();

      expect(result.outcome, AdminBookingOutcome.personActive);
      expect(result.active?.id, 'de-ana');
      expect(selection().start, at(10, 9));
    });

    test(
      'person_active sin encontrar el turno al volver a leer: failed',
      () async {
        await start();
        recipients().chooseAccount(ana);
        chooseSlotAndService();
        agenda().rejection = AgendaRejection.personActive;
        expect((await confirm()).outcome, AdminBookingOutcome.failed);
      },
    );

    test(
      'sin para quién, sin hora o sin servicio: failed sin pedir nada',
      () async {
        await start();
        chooseSlotAndService();
        expect((await confirm()).outcome, AdminBookingOutcome.failed);

        recipients().startGuest();
        expect((await confirm()).outcome, AdminBookingOutcome.failed);
        expect(bookings.adminCheckRequests, isEmpty);
      },
    );
  });

  group('pausa y reanudación de bookingRecipientProvider (spec 016)', () {
    testWidgets(
      'al reanudar en build tras cambio de usuarias (bloqueo) y de cuenta, no '
      'muta el estado síncronamente y aplica después',
      (tester) async {
        final show = ValueNotifier(true);
        addTearDown(show.dispose);
        final localUsers = FakeUserRepository(users: [ana, bea, carla, admin]);
        final localSession = StreamController<UserModel?>.broadcast();
        addTearDown(localSession.close);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              errorReporterProvider.overrideWithValue(FakeErrorReporter()),
              bookingRepositoryProvider.overrideWithValue(
                FakeBookingRepository(),
              ),
              configRepositoryProvider.overrideWithValue(
                FakeConfigRepository(),
              ),
              userRepositoryProvider.overrideWithValue(localUsers),
              currentUserProvider.overrideWith((ref) => localSession.stream),
              calendarSettingsProvider.overrideWith(
                (ref) => Stream.value(CalendarSettingsModel.defaultSettings()),
              ),
              clockProvider.overrideWithValue(() => bookingTestNow),
              salonNowProvider.overrideWith(
                (ref) => Stream.value(toSalon(bookingTestNow)),
              ),
              currentPriceListProvider.overrideWithValue(
                PriceListReady(priceList()),
              ),
              agendaFunctionsProvider.overrideWith(FakeAgendaFunctions.linked),
            ],
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Consumer(
                builder: (context, ref, _) {
                  ref.watch(currentUserProvider);
                  ref.watch(adminUsersProvider);
                  return ValueListenableBuilder<bool>(
                    valueListenable: show,
                    builder: (_, visible, _) {
                      if (!visible) return const SizedBox.shrink();
                      return Consumer(
                        builder: (context, ref, _) {
                          ref.listen(
                            bookingRecipientProvider.select((s) => s.notices),
                            (_, _) {},
                          );
                          final state = ref.watch(bookingRecipientProvider);
                          return Text(state.query);
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ),
        );

        localSession.add(admin);
        await tester.pump();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(Directionality)),
        );
        container.read(bookingRecipientProvider.notifier).chooseAccount(ana);
        await tester.pump();

        // Pausa el controlador al desmontar el widget.
        show.value = false;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Bloquea a Ana mientras está pausado.
        localUsers.emitUsers([ana.copyWith(isBlocked: true), bea]);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Reanuda dentro de Widget.build(): no lanza error.
        show.value = true;
        await tester.pump();
        expect(tester.takeException(), isNull);

        // Tras vaciar la microtarea, quita a Ana y avisa.
        await tester.pump();
        expect(container.read(bookingRecipientProvider).recipient, isNull);
        expect(container.read(bookingRecipientProvider).notices, [
          RecipientNotice.blocked,
        ]);

        // Vuelve a elegir a Bea, pausa y cambia de cuenta.
        container.read(bookingRecipientProvider.notifier).consumeNotices();
        container.read(bookingRecipientProvider.notifier).chooseAccount(bea);
        container.read(bookingRecipientProvider.notifier).setQuery('be');
        await tester.pump();

        show.value = false;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        localSession.add(admin.copyWith(uid: 'admin2'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        show.value = true;
        await tester.pump();
        expect(tester.takeException(), isNull);

        await tester.pump();
        expect(container.read(bookingRecipientProvider).recipient, isNull);
        expect(container.read(bookingRecipientProvider).query, '');
        expect(container.read(bookingRecipientProvider).notices, isEmpty);
      },
    );

    test(
      'en ProviderContainer difiere en microtarea y omite reset no-op cuando '
      'el estado ya está vacío',
      () async {
        final localUsers = FakeUserRepository(users: [ana, bea, admin]);
        final localSession = StreamController<UserModel?>.broadcast();
        final local = ProviderContainer(
          overrides: [
            errorReporterProvider.overrideWithValue(FakeErrorReporter()),
            bookingRepositoryProvider.overrideWithValue(
              FakeBookingRepository(),
            ),
            configRepositoryProvider.overrideWithValue(FakeConfigRepository()),
            userRepositoryProvider.overrideWithValue(localUsers),
            currentUserProvider.overrideWith((ref) => localSession.stream),
            calendarSettingsProvider.overrideWith(
              (ref) => Stream.value(CalendarSettingsModel.defaultSettings()),
            ),
            clockProvider.overrideWithValue(() => bookingTestNow),
            salonNowProvider.overrideWith(
              (ref) => Stream.value(toSalon(bookingTestNow)),
            ),
            currentPriceListProvider.overrideWithValue(
              PriceListReady(priceList()),
            ),
            agendaFunctionsProvider.overrideWith(FakeAgendaFunctions.linked),
          ],
        );
        addTearDown(() async {
          local.dispose();
          await localSession.close();
        });

        var emissions = 0;
        final sub = local.listen(
          bookingRecipientProvider,
          (_, _) => emissions++,
        );
        addTearDown(sub.close);
        localSession.add(admin);
        await settle();
        emissions = 0;

        // Con estado ya vacío: cambiar de cuenta no emite un reset no-op.
        localSession.add(admin.copyWith(uid: 'admin2'));
        await settle();
        expect(emissions, 0);

        // Con clienta elegida: bloquear o cambiar de cuenta se difiere.
        local.read(bookingRecipientProvider.notifier).chooseAccount(ana);
        emissions = 0;
        localUsers.emitUsers([ana.copyWith(isBlocked: true), bea]);
        expect(emissions, 0);

        await settle();
        expect(emissions, 1);
        expect(local.read(bookingRecipientProvider).recipient, isNull);
        expect(local.read(bookingRecipientProvider).notices, [
          RecipientNotice.blocked,
        ]);
      },
    );
  });
}
