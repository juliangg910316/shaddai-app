import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/busy_slot_model.dart';
import 'package:shaddai/data/models/calendar_settings_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/data/repositories/agenda_functions.dart';
import 'package:shaddai/features/auth/providers/auth_provider.dart';
import 'package:shaddai/features/booking/logic/bookable_catalog.dart';
import 'package:shaddai/features/booking/logic/booking_selection.dart';
import 'package:shaddai/features/booking/logic/free_slots.dart';
import 'package:shaddai/features/booking/logic/salon_time.dart';
import 'package:shaddai/features/booking/providers/agenda_functions_provider.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';
import 'package:shaddai/features/services/logic/price_list_view_logic.dart';
import 'package:shaddai/features/services/providers/price_list_provider.dart';
import 'package:shaddai/core/errors/error_reporting.dart';

import '../../helpers/fake_agenda.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/selection_refs.dart';
import '../../helpers/fake_error_reporter.dart';

// Horas de pared del salón. "Ahora" es el martes 10/11/2026 a las 7:00
// (bookingTestNow); el calendario por defecto abre de 9:00 a 18:00.
DateTime at(int day, int hour, [int minute = 0]) =>
    DateTime.utc(2026, 11, day, hour, minute);
DateTime dayOf(int day) => DateTime.utc(2026, 11, day);

BilingualText text(String es) => BilingualText(es: es, pt: '$es (pt)');

/// s1 (45 min, R$ 30) con el adicional a1 (R$ 10); c1 (90 min, R$ 70).
PriceListModel priceList({bool s1Visible = true}) => PriceListModel(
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
          visible: s1Visible,
        ),
        PriceItemModel(
          id: 'a1',
          kind: PriceItemKind.addon,
          name: text('Decoración'),
          priceCents: 1000,
        ),
        PriceItemModel(
          id: 's2',
          kind: PriceItemKind.service,
          name: text('Esmaltado'),
          priceCents: 2000,
          durationMinutes: 30,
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

BusySlot busy(String id, DateTime start, DateTime end) =>
    BusySlot(id: id, start: fromSalon(start), end: fromSalon(end));

/// La lista de precios que ve la app; el test la cambia.
final _priceState = StateProvider<PriceListState>(
  (ref) => PriceListReady(priceList()),
);

Future<void> settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late FakeBookingRepository bookings;
  late StreamController<CalendarSettingsModel> calendar;
  late StreamController<DateTime> now;
  late ProviderContainer c;
  late FakeErrorReporter reporter;

  setUp(() async {
    bookings = FakeBookingRepository();
    calendar = StreamController<CalendarSettingsModel>.broadcast();
    now = StreamController<DateTime>.broadcast();
    c = ProviderContainer(
      overrides: [
        errorReporterProvider.overrideWithValue(reporter = FakeErrorReporter()),
        bookingRepositoryProvider.overrideWithValue(bookings),
        configRepositoryProvider.overrideWithValue(FakeConfigRepository()),
        currentUserProvider.overrideWith((ref) => Stream.value(testClient)),
        calendarSettingsProvider.overrideWith((ref) => calendar.stream),
        clockProvider.overrideWithValue(() => bookingTestNow),
        salonNowProvider.overrideWith((ref) => now.stream),
        currentPriceListProvider.overrideWith((ref) => ref.watch(_priceState)),
        agendaFunctionsProvider.overrideWith(FakeAgendaFunctions.linked),
      ],
    );
    c.listen(bookingSelectionProvider, (_, _) {});
    // La pantalla de reserva escucha la ficha (bookingScreenProvider).
    c.listen(currentUserProvider, (_, _) {});
    calendar.add(CalendarSettingsModel.defaultSettings());
    now.add(toSalon(bookingTestNow));
    await settle();
  });

  tearDown(() async {
    c.dispose();
    await calendar.close();
    await now.close();
  });

  BookingSelection selection() => c.read(bookingSelectionProvider).selection;
  FakeAgendaFunctions agenda() =>
      c.read(agendaFunctionsProvider) as FakeAgendaFunctions;
  List<BookingNotice> notices() => c.read(bookingSelectionProvider).notices;
  BookingSelectionController controller() =>
      c.read(bookingSelectionProvider.notifier);

  /// La hora libre de [start] de hoy.
  FreeSlot slot(DateTime start) => freeSlots(
    day: salonDay(start),
    settings: CalendarSettingsModel.defaultSettings(),
    busy: const [],
    nowSalon: toSalon(bookingTestNow),
  ).firstWhere((s) => s.start == start);

  group('BookingSelectionController', () {
    test('empieza con el día de initialDay (RF-1)', () {
      expect(selection().day, dayOf(10));
      expect(notices(), isEmpty);
    });

    test('elige día, hora, servicio y adicionales', () {
      controller().selectSlot(slot(at(10, 9)));
      controller().toggleItem(s1);
      controller().toggleAddon(s1, 'a1');
      expect(
        selection(),
        BookingSelection(
          day: dayOf(10),
          start: at(10, 9),
          items: [
            SelectedItem(s1, const {'a1'}),
          ],
        ),
      );

      controller().selectDay(dayOf(11));
      expect(selection().start, isNull);
      expect(selection().refs, [s1]);
    });

    test('guarda los avisos de una acción rechazada (RF-13)', () {
      controller().selectSlot(slot(at(10, 17, 30))); // 30 min hasta el cierre
      controller().toggleItem(c1);
      expect(selection().refs, isEmpty);
      expect(notices(), [
        const BookingNotice(BookingNoticeKind.needsLongerSlot, minutes: 90),
      ]);
    });

    test('consumeNotices los vacía', () {
      controller().selectSlot(slot(at(10, 17, 30)));
      controller().toggleItem(c1);
      controller().consumeNotices();
      expect(notices(), isEmpty);
    });

    test(
      'al ocuparse la hora elegida, la quita y avisa (RF-6, RF-9)',
      () async {
        controller().selectSlot(slot(at(10, 9)));
        bookings.emitBusy([busy('x', at(10, 9), at(10, 10))]);
        await settle();
        expect(selection().start, isNull);
        expect(notices(), [const BookingNotice(BookingNoticeKind.slotGone)]);
      },
    );

    test('al pasar la hora elegida, la quita y avisa (RF-9)', () async {
      controller().selectSlot(slot(at(10, 9)));
      now.add(at(10, 9));
      await settle();
      expect(selection().start, isNull);
      expect(notices(), [const BookingNotice(BookingNoticeKind.slotGone)]);
    });

    test('al ocultarse el servicio elegido, lo quita y avisa con el nombre que '
        'tenía en la lista (RF-17; spec 014, RF-7)', () async {
      controller().toggleItem(s1);
      controller().toggleAddon(s1, 'a1');
      c.read(_priceState.notifier).state = PriceListReady(
        priceList(s1Visible: false),
      );
      await settle();
      expect(selection().items, isEmpty);
      expect(notices(), [
        BookingNotice(
          BookingNoticeKind.itemUnavailable,
          name: text('Manicura'),
        ),
      ]);
    });

    test('al bloquearse la fecha elegida, pasa a otra y avisa', () async {
      controller().selectDay(dayOf(12));
      calendar.add(
        CalendarSettingsModel(
          openingHours: CalendarSettingsModel.defaultSettings().openingHours,
          globalSlotDurationMinutes: 60,
          blockedDates: const ['2026-11-12'],
        ),
      );
      await settle();
      expect(selection().day, dayOf(10));
      expect(notices(), [const BookingNotice(BookingNoticeKind.dateMoved)]);
    });

    test('con la lista cargando, requestItem espera y se aplica al llegar '
        '(RF-43)', () async {
      c.read(_priceState.notifier).state = const PriceListLoading();
      await settle();
      controller().requestItem(s1);
      expect(selection().refs, [s1]);

      c.read(_priceState.notifier).state = PriceListReady(priceList());
      await settle();
      expect(selection().refs, [s1]);
      expect(notices(), isEmpty);
    });

    test('un servicio pedido que no existe se quita y avisa (RF-44)', () async {
      c.read(_priceState.notifier).state = const PriceListLoading();
      await settle();
      controller().requestItem(const BookableRef(BookedKind.service, 'x'));

      c.read(_priceState.notifier).state = PriceListReady(priceList());
      await settle();
      expect(selection().refs, isEmpty);
      expect(notices(), [
        const BookingNotice(BookingNoticeKind.itemUnavailable),
      ]);
    });

    test(
      'lo elegido se conserva al volver a leer el provider (RF-45)',
      () async {
        controller().toggleItem(s1);
        final sub = c.listen(bookingSelectionProvider, (_, _) {});
        sub.close();
        await settle();
        expect(selection().refs, [s1]);
      },
    );
  });

  group('pausa y reanudación (spec 016)', () {
    testWidgets(
      'al reanudar en build tras cambios de calendario, catálogo, ocupados y '
      'hora, no muta el estado síncronamente y reconcilia después',
      (tester) async {
        final show = ValueNotifier(true);
        addTearDown(show.dispose);
        final localBookings = FakeBookingRepository();
        final localConfig = FakeConfigRepository();
        final localCalendar =
            StreamController<CalendarSettingsModel>.broadcast();
        final localNow = StreamController<DateTime>.broadcast();
        final localPrice = StateProvider<PriceListState>(
          (ref) => PriceListReady(priceList()),
        );
        addTearDown(() async {
          await localCalendar.close();
          await localNow.close();
        });

        final builtStarts = <DateTime?>[];
        final builtCounts = <int>[];
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              errorReporterProvider.overrideWithValue(FakeErrorReporter()),
              bookingRepositoryProvider.overrideWithValue(localBookings),
              configRepositoryProvider.overrideWithValue(localConfig),
              currentUserProvider.overrideWith(
                (ref) => Stream.value(testClient),
              ),
              calendarSettingsProvider.overrideWith(
                (ref) => localCalendar.stream,
              ),
              clockProvider.overrideWithValue(() => bookingTestNow),
              salonNowProvider.overrideWith((ref) => localNow.stream),
              currentPriceListProvider.overrideWith(
                (ref) => ref.watch(localPrice),
              ),
              agendaFunctionsProvider.overrideWith(FakeAgendaFunctions.linked),
            ],
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Consumer(
                builder: (context, ref, _) {
                  // Mantiene escuchadas las fuentes upstream (como el resto de
                  // la app), nunca los providers derivados ni el controlador.
                  ref.watch(calendarSettingsProvider);
                  ref.watch(salonNowProvider);
                  ref.watch(currentUserProvider);
                  ref.watch(currentPriceListProvider);
                  ref.watch(busySlotsProvider);
                  ref.watch(closuresProvider);
                  return ValueListenableBuilder<bool>(
                    valueListenable: show,
                    builder: (_, visible, _) {
                      if (!visible) return const SizedBox.shrink();
                      return Consumer(
                        builder: (context, ref, _) {
                          ref.listen(
                            bookingSelectionProvider.select((s) => s.notices),
                            (_, _) {},
                          );
                          final state = ref.watch(bookingSelectionProvider);
                          builtStarts.add(state.selection.start);
                          builtCounts.add(state.selection.items.length);
                          return Text('${state.selection.day}');
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ),
        );

        localCalendar.add(CalendarSettingsModel.defaultSettings());
        localNow.add(toSalon(bookingTestNow));
        await tester.pump();

        final scopeElement = tester.element(find.byType(Directionality));
        final container = ProviderScope.containerOf(scopeElement);
        final initialSlot = freeSlots(
          day: dayOf(10),
          settings: CalendarSettingsModel.defaultSettings(),
          busy: const [],
          nowSalon: toSalon(bookingTestNow),
        ).firstWhere((s) => s.start == at(10, 9));
        container
            .read(bookingSelectionProvider.notifier)
            .selectSlot(initialSlot);
        container.read(bookingSelectionProvider.notifier).toggleItem(s1);
        await tester.pump();

        // Pausa el controlador desmontando el widget que lo observa.
        show.value = false;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Cambian catálogo y ocupados (fuentes de providers derivados) mientras
        // está pausado.
        localBookings.emitBusy([busy('x', at(10, 9), at(10, 10))]);
        container.read(localPrice.notifier).state = PriceListReady(
          priceList(s1Visible: false),
        );
        await tester.pump();

        // Reanuda el controlador dentro de Widget.build(): no muta en build.
        builtStarts.clear();
        builtCounts.clear();
        show.value = true;
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(builtStarts.first, at(10, 9));
        expect(builtCounts.first, 1);

        // Tras vaciar la microtarea, la selección está reconciliada.
        await tester.pump();
        final reconciled = container.read(bookingSelectionProvider);
        expect(reconciled.selection.start, isNull);
        expect(reconciled.selection.items, isEmpty);
        expect(
          reconciled.notices.map((n) => n.kind),
          containsAll([
            BookingNoticeKind.slotGone,
            BookingNoticeKind.itemUnavailable,
          ]),
        );

        // Reconciliación en vivo posterior tras reanudarse (calendario y hora).
        container.read(bookingSelectionProvider.notifier).consumeNotices();
        localCalendar.add(
          CalendarSettingsModel(
            openingHours: CalendarSettingsModel.defaultSettings().openingHours,
            globalSlotDurationMinutes: 60,
            blockedDates: const ['2026-11-10'],
          ),
        );
        localNow.add(at(10, 10));
        await tester.pump();
        expect(
          container.read(bookingSelectionProvider).selection.day,
          dayOf(11),
        );
        expect(container.read(bookingSelectionProvider).notices, [
          const BookingNotice(BookingNoticeKind.dateMoved),
        ]);
      },
    );

    testWidgets(
      'al reanudar en build durante una edición cuando el turno deja de ser '
      'activo, no muta síncronamente y cierra la edición después',
      (tester) async {
        final show = ValueNotifier(true);
        addTearDown(show.dispose);
        final activeAppointment = AppointmentModel(
          id: 'a1',
          clientId: testClient.uid,
          clientName: testClient.displayName,
          clientPhone: testClient.phoneNumber!,
          startTime: fromSalon(at(12, 10)),
          endTime: fromSalon(at(12, 11)),
          status: 'confirmed',
          createdAt: bookingTestNow,
          bookedItems: [
            BookedServiceModel(
              kind: BookedKind.service,
              id: 's1',
              name: text('Manicura'),
              priceCents: 3000,
              durationMinutes: 45,
            ),
          ],
        );
        final localBookings = FakeBookingRepository(mine: [activeAppointment]);
        final localNow = StreamController<DateTime>.broadcast();
        addTearDown(localNow.close);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              errorReporterProvider.overrideWithValue(FakeErrorReporter()),
              bookingRepositoryProvider.overrideWithValue(localBookings),
              configRepositoryProvider.overrideWithValue(
                FakeConfigRepository(),
              ),
              currentUserProvider.overrideWith(
                (ref) => Stream.value(testClient),
              ),
              calendarSettingsProvider.overrideWith(
                (ref) => Stream.value(CalendarSettingsModel.defaultSettings()),
              ),
              clockProvider.overrideWithValue(() => bookingTestNow),
              salonNowProvider.overrideWith((ref) => localNow.stream),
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
                  ref.watch(myAppointmentsProvider);
                  ref.watch(salonNowProvider);
                  return ValueListenableBuilder<bool>(
                    valueListenable: show,
                    builder: (_, visible, _) {
                      if (!visible) return const SizedBox.shrink();
                      return Consumer(
                        builder: (context, ref, _) {
                          ref.listen(
                            bookingSelectionProvider.select((s) => s.notices),
                            (_, _) {},
                          );
                          final state = ref.watch(bookingSelectionProvider);
                          return Text('${state.notices.length}');
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ),
        );

        localNow.add(toSalon(bookingTestNow));
        await tester.pump();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(Directionality)),
        );
        container.read(editTargetProvider.notifier).start(activeAppointment);
        await tester.pump();
        expect(container.read(editTargetProvider), isNotNull);

        // Pausa y cancela el turno activo mientras está pausado.
        show.value = false;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        localBookings.emitMine(const []);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Reanuda dentro de Widget.build(): no lanza error y cierra la edición.
        show.value = true;
        await tester.pump();
        expect(tester.takeException(), isNull);

        // Tras vaciar la microtarea, la edición se cerró y dejó el aviso.
        await tester.pump();
        expect(container.read(editTargetProvider), isNull);
        expect(
          container.read(bookingSelectionProvider).notices,
          contains(const BookingNotice(BookingNoticeKind.editNotActive)),
        );
      },
    );

    test('en ProviderContainer difiere en microtarea coalescida y omite '
        'escrituras no-op', () async {
      final localBookings = FakeBookingRepository();
      final localCalendar = StreamController<CalendarSettingsModel>.broadcast();
      final localNow = StreamController<DateTime>.broadcast();
      final localPrice = StateProvider<PriceListState>(
        (ref) => PriceListReady(priceList()),
      );
      final local = ProviderContainer(
        overrides: [
          errorReporterProvider.overrideWithValue(FakeErrorReporter()),
          bookingRepositoryProvider.overrideWithValue(localBookings),
          configRepositoryProvider.overrideWithValue(FakeConfigRepository()),
          currentUserProvider.overrideWith((ref) => Stream.value(testClient)),
          calendarSettingsProvider.overrideWith((ref) => localCalendar.stream),
          clockProvider.overrideWithValue(() => bookingTestNow),
          salonNowProvider.overrideWith((ref) => localNow.stream),
          currentPriceListProvider.overrideWith((ref) => ref.watch(localPrice)),
          agendaFunctionsProvider.overrideWith(FakeAgendaFunctions.linked),
        ],
      );
      addTearDown(() async {
        local.dispose();
        await localCalendar.close();
        await localNow.close();
      });

      var emissions = 0;
      final sub = local.listen(bookingSelectionProvider, (_, _) => emissions++);
      addTearDown(sub.close);
      localCalendar.add(CalendarSettingsModel.defaultSettings());
      localNow.add(toSalon(bookingTestNow));
      await settle();
      emissions = 0;

      // Emite varios cambios seguidos: se coalescan en una única escritura.
      localBookings.emitBusy([busy('x', at(10, 9), at(10, 10))]);
      localCalendar.add(
        CalendarSettingsModel(
          openingHours: CalendarSettingsModel.defaultSettings().openingHours,
          globalSlotDurationMinutes: 60,
          blockedDates: const ['2026-11-10'],
        ),
      );
      expect(emissions, 0);

      await settle();
      expect(emissions, 1);
      expect(local.read(bookingSelectionProvider).selection.day, dayOf(11));

      // Un cambio que no altera selección ni avisos no vuelve a emitir.
      localBookings.emitBusy([busy('y', at(10, 9), at(10, 10))]);
      await settle();
      expect(emissions, 1);
    });
  });

  group('bookingSubmitProvider', () {
    void choose() {
      controller().selectSlot(slot(at(10, 9)));
      controller().toggleItem(s1);
      controller().toggleAddon(s1, 'a1');
    }

    group('con dos servicios (spec 014, RF-12)', () {
      void chooseTwo() => controller().restore(
        BookingSelection(
          day: dayOf(10),
          start: at(10, 9),
          items: const [
            SelectedItem(s1, {'a1'}),
            SelectedItem(c1),
          ],
        ),
      );

      test('guarda los dos en su orden con la duración total', () async {
        chooseTwo();
        expect(selection().items, hasLength(2));
        final result = (await c.read(bookingSubmitProvider).confirm()).result;

        expect(result, BookingSubmitResult.ok);
        final saved = bookings.created.single;
        expect([for (final item in saved.bookedItems) item.id], ['s1', 'c1']);
        expect(saved.bookedItems.first.addons.single.id, 'a1');
        // 45 + 90 min desde las 9:00.
        expect(
          saved.endTime.isAtSameMomentAs(fromSalon(at(10, 11, 15))),
          isTrue,
        );
        expect(agenda().books.single.items, saved.bookedItems);
      });

      test('la comprobación previa usa la duración total', () async {
        chooseTwo();
        // A las 10:30 hay otro turno: s1 solo cabría; los dos, no.
        bookings.checkData = (
          busy: [busy('x', at(10, 10, 30), at(10, 11))],
          mine: const <AppointmentModel>[],
        );
        final result = (await c.read(bookingSubmitProvider).confirm()).result;
        expect(result, BookingSubmitResult.doesNotFit);
        expect(agenda().books, isEmpty);
      });
    });

    test(
      'con ok, guarda el turno con la copia de lo reservado (RF-27)',
      () async {
        choose();
        final result = (await c.read(bookingSubmitProvider).confirm()).result;

        expect(result, BookingSubmitResult.ok);
        final saved = bookings.created.single;
        expect(saved.clientId, testClient.uid);
        expect(saved.clientName, testClient.displayName);
        expect(saved.clientPhone, testClient.phoneNumber);
        expect(saved.status, 'waiting_confirmation');
        expect(saved.startTime.isAtSameMomentAs(fromSalon(at(10, 9))), isTrue);
        expect(
          saved.endTime.isAtSameMomentAs(fromSalon(at(10, 9, 45))),
          isTrue,
        );
        expect(saved.createdAt.isAtSameMomentAs(bookingTestNow), isTrue);
        expect(saved.bookedItems.single.toMap(), {
          'kind': 'service',
          'id': 's1',
          'name': {'es': 'Manicura', 'pt': 'Manicura (pt)'},
          'priceCents': 3000,
          'priceFrom': false,
          'durationMinutes': 45,
          'addons': [
            {
              'id': 'a1',
              'name': {'es': 'Decoración', 'pt': 'Decoración (pt)'},
              'priceCents': 1000,
            },
          ],
        });
        expect(saved.id, hasLength(36)); // UUID v4
      },
    );

    test(
      'comprueba en el servidor el día de la hora elegida (RF-26)',
      () async {
        choose();
        (await c.read(bookingSubmitProvider).confirm()).result;
        expect(bookings.checkRequests.single.clientId, testClient.uid);
        expect(
          bookings.checkRequests.single.from.isAtSameMomentAs(
            fromSalon(dayOf(10)),
          ),
          isTrue,
        );
        expect(
          bookings.checkRequests.single.to.isAtSameMomentAs(
            fromSalon(dayOf(11)),
          ),
          isTrue,
        );
      },
    );

    test('tras guardar, vacía la hora y lo reservado', () async {
      choose();
      (await c.read(bookingSubmitProvider).confirm()).result;
      expect(selection().start, isNull);
      expect(selection().refs, isEmpty);
      expect(selection().day, dayOf(10));
    });

    test('hora ocupada: slotTaken, sin guardar, sin la hora y con lo '
        'reservado (RF-29)', () async {
      choose();
      bookings.checkData = (
        busy: [busy('x', at(10, 9), at(10, 10))],
        mine: const <AppointmentModel>[],
      );
      final result = (await c.read(bookingSubmitProvider).confirm()).result;
      expect(result, BookingSubmitResult.slotTaken);
      expect(bookings.created, isEmpty);
      expect(selection().start, isNull);
      expect(selection().refs, [s1]);
      expect(selection().allAddonIds, {'a1'});
      expect(selection().day, dayOf(10));
    });

    test('ya no cabe: doesNotFit, sin guardar y sin la hora (RF-30)', () async {
      choose();
      bookings.checkData = (
        busy: [busy('x', at(10, 9, 30), at(10, 10))],
        mine: const <AppointmentModel>[],
      );
      final result = (await c.read(bookingSubmitProvider).confirm()).result;
      expect(result, BookingSubmitResult.doesNotFit);
      expect(bookings.created, isEmpty);
      expect(selection().start, isNull);
      expect(selection().refs, [s1]);
    });

    test(
      'ya tiene un turno activo: alreadyActive, sin guardar (RF-36)',
      () async {
        choose();
        bookings.checkData = (
          busy: const <BusySlot>[],
          mine: [
            AppointmentModel(
              id: 'otro',
              clientId: testClient.uid,
              clientName: testClient.displayName,
              clientPhone: '',
              startTime: fromSalon(at(20, 9)),
              endTime: fromSalon(at(20, 10)),
              status: 'waiting_confirmation',
              createdAt: bookingTestNow,
            ),
          ],
        );
        final result = (await c.read(bookingSubmitProvider).confirm()).result;
        expect(result, BookingSubmitResult.alreadyActive);
        expect(bookings.created, isEmpty);
      },
    );

    final failures = <String, void Function(FakeBookingRepository)>{
      'la comprobación previa falla (sin conexión)': (b) =>
          b.checkError = Exception('unavailable'),
      'el guardado falla': (b) => b.saveError = Exception('permission-denied'),
      'se agota el tiempo al guardar': (b) =>
          b.saveError = TimeoutException('15 s'),
    };
    failures.forEach((name, fail) {
      test('$name: failed y conserva lo elegido (RF-31)', () async {
        choose();
        fail(bookings);
        final before = selection();
        final result = (await c.read(bookingSubmitProvider).confirm()).result;
        expect(result, BookingSubmitResult.failed);
        expect(bookings.created, isEmpty);
        expect(selection(), before);
        // El fallo va al informe de errores (spec 015, RF-3).
        expect(reporter.reasons, ['No se pudo agendar el turno']);
      });
    });

    test(
      'tras la comprobación, guarda llamando a la función (spec 012)',
      () async {
        choose();
        (await c.read(bookingSubmitProvider).confirm()).result;
        final call = agenda().books.single;
        expect(call.id, bookings.created.single.id);
        expect(call.start.isAtSameMomentAs(fromSalon(at(10, 9))), isTrue);
        expect(call.items, bookings.created.single.bookedItems);
        expect(call.recipient, isNull);
      },
    );

    test('si la comprobación previa rechaza, no llama a la función', () async {
      choose();
      bookings.checkData = (
        busy: [busy('x', at(10, 9), at(10, 10))],
        mine: const <AppointmentModel>[],
      );
      (await c.read(bookingSubmitProvider).confirm()).result;
      expect(agenda().books, isEmpty);
    });

    // Lo que responde el servidor, y si quita la hora (spec 012, plan § 6).
    const rejections = <AgendaRejection, (BookingSubmitResult, bool)>{
      AgendaRejection.slotTaken: (BookingSubmitResult.slotTaken, true),
      AgendaRejection.closed: (BookingSubmitResult.slotTaken, true),
      AgendaRejection.outsideHours: (BookingSubmitResult.slotTaken, true),
      AgendaRejection.outsideWindow: (BookingSubmitResult.slotTaken, true),
      AgendaRejection.past: (BookingSubmitResult.slotTaken, true),
      AgendaRejection.doesNotFit: (BookingSubmitResult.doesNotFit, true),
      AgendaRejection.alreadyActive: (BookingSubmitResult.alreadyActive, false),
      AgendaRejection.itemUnavailable: (
        BookingSubmitResult.itemUnavailable,
        false,
      ),
      AgendaRejection.itemChanged: (BookingSubmitResult.itemChanged, false),
      AgendaRejection.blocked: (BookingSubmitResult.failed, false),
      AgendaRejection.invalid: (BookingSubmitResult.failed, false),
      AgendaRejection.notAllowed: (BookingSubmitResult.failed, false),
      AgendaRejection.failed: (BookingSubmitResult.failed, false),
    };
    rejections.forEach((rejection, expected) {
      final (outcome, dropsSlot) = expected;
      test('el servidor responde ${rejection.name} → ${outcome.name}'
          '${dropsSlot ? ', sin la hora' : ', con lo elegido'}', () async {
        choose();
        agenda().rejection = rejection;
        final before = selection();
        final result = (await c.read(bookingSubmitProvider).confirm()).result;
        expect(result, outcome);
        expect(bookings.created, isEmpty);
        if (dropsSlot) {
          expect(selection().start, isNull);
          expect(selection().refs, [s1]);
          expect(selection().allAddonIds, {'a1'});
        } else {
          expect(selection(), before);
        }
      });
    });

    test(
      'la función no responde a tiempo: failed y conserva lo elegido',
      () async {
        choose();
        agenda().error = TimeoutException('15 s');
        final before = selection();
        expect(
          (await c.read(bookingSubmitProvider).confirm()).result,
          BookingSubmitResult.failed,
        );
        expect(selection(), before);
      },
    );

    test('sin hora o sin servicio no guarda: failed (RF-24)', () async {
      controller().toggleItem(s1);
      final result = (await c.read(bookingSubmitProvider).confirm()).result;
      expect(result, BookingSubmitResult.failed);
      expect(bookings.checkRequests, isEmpty);
    });
  });
}
