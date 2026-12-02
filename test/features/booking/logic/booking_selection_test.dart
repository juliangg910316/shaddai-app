import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/calendar_settings_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/features/booking/logic/bookable_catalog.dart';
import 'package:shaddai/features/booking/logic/booking_edit.dart';
import 'package:shaddai/features/booking/logic/booking_selection.dart';
import 'package:shaddai/features/booking/logic/booking_window.dart';
import 'package:shaddai/features/booking/logic/free_slots.dart';
import 'package:shaddai/features/booking/logic/recipient.dart';

// Horas de pared del salón. 2026-11-10 es martes.
DateTime at(int day, int hour, [int minute = 0]) =>
    DateTime.utc(2026, 11, day, hour, minute);
DateTime dayOf(int day) => DateTime.utc(2026, 11, day);

/// Martes a sábado de 8:00 a 12:00; domingo y lunes cerrados.
CalendarSettingsModel settings({List<String> blockedDates = const []}) {
  DaySchedule open() =>
      DaySchedule(open: '08:00', close: '12:00', isClosed: false);
  DaySchedule closed() =>
      DaySchedule(open: '08:00', close: '12:00', isClosed: true);
  return CalendarSettingsModel(
    openingHours: {
      'monday': closed(),
      'tuesday': open(),
      'wednesday': open(),
      'thursday': open(),
      'friday': open(),
      'saturday': open(),
      'sunday': closed(),
    },
    globalSlotDurationMinutes: 60,
    blockedDates: blockedDates,
  );
}

BilingualText text(String es) => BilingualText(es: es, pt: es);

PriceItemModel service(String id, int duration, {bool visible = true}) =>
    PriceItemModel(
      id: id,
      kind: PriceItemKind.service,
      name: text(id),
      priceCents: 3000,
      durationMinutes: duration,
      visible: visible,
    );

PriceItemModel addon(String id, {bool visible = true}) => PriceItemModel(
  id: id,
  kind: PriceItemKind.addon,
  name: text(id),
  priceCents: 1000,
  visible: visible,
);

/// s1 (45 min) con los adicionales a1 y a2; s2 (2 h); combo c1 (90 min).
PriceListModel priceList({
  bool s1Visible = true,
  bool a2Visible = true,
  int s1Duration = 45,
}) => PriceListModel(
  categories: [
    PriceCategoryModel(
      id: 'manos',
      name: text('Manos'),
      items: [
        service('s1', s1Duration, visible: s1Visible),
        addon('a1'),
        addon('a2', visible: a2Visible),
        service('s2', 120),
      ],
    ),
  ],
  combos: [
    ComboModel(
      id: 'c1',
      name: text('c1'),
      priceCents: 7000,
      durationMinutes: 90,
    ),
  ],
);

const s1 = BookableRef(BookedKind.service, 's1');
const s2 = BookableRef(BookedKind.service, 's2');
const c1 = BookableRef(BookedKind.combo, 'c1');

/// "Ahora": martes 10 a las 7:00, antes de abrir.
final now = at(10, 7);

BookingContext context({
  PriceListModel? list,
  bool catalogKnown = true,
  CalendarSettingsModel? calendar,
  List<BusyRange> busy = const [],
  bool scheduleKnown = true,
  DateTime? nowSalon,
  EditOriginal? original,
  int? windowDays,
  Map<BookableRef, BilingualText> names = const {},
}) => BookingContext(
  catalog: catalogKnown ? bookableCatalog(list ?? priceList()) : null,
  settings: scheduleKnown ? (calendar ?? settings()) : null,
  busy: scheduleKnown ? busy : null,
  nowSalon: nowSalon ?? now,
  original: original,
  windowDays: windowDays ?? bookingWindowDays,
  knownNames: names,
);

BusyRange busy(DateTime start, DateTime end) => (start: start, end: end);

/// La hora libre de [start] en el contexto [ctx], o una inventada si no hay.
FreeSlot slotAt(BookingContext ctx, DateTime start) => ctx
    .freeSlotsOf(start)
    .firstWhere(
      (slot) => slot.start == start,
      orElse: () => FreeSlot(start: start, coverageMinutes: 0),
    );

void main() {
  final tuesday = dayOf(10);

  group('selectDay (RF-8)', () {
    test('quita la hora y conserva lo reservado', () {
      final selection = BookingSelection(
        day: tuesday,
        start: at(10, 9),
        items: [
          SelectedItem(s1, const {'a1'}),
        ],
      );
      final next = selectDay(selection, dayOf(11));
      expect(next.day, dayOf(11));
      expect(next.start, isNull);
      expect(next.items, [
        const SelectedItem(s1, {'a1'}),
      ]);
    });

    test('guarda solo el día, sin la hora', () {
      expect(selectDay(BookingSelection.empty, at(11, 15)).day, dayOf(11));
    });
  });

  group('selectSlot (RF-15)', () {
    test('sin servicio elegido, elige la hora', () {
      final ctx = context();
      final result = selectSlot(
        BookingSelection(day: tuesday),
        ctx,
        slotAt(ctx, at(10, 11)),
      );
      expect(result.selection.start, at(10, 11));
      expect(result.notices, isEmpty);
    });

    test('con un servicio que cabe, la elige', () {
      final ctx = context();
      final result = selectSlot(
        BookingSelection(day: tuesday, items: [SelectedItem(s1)]),
        ctx,
        slotAt(ctx, at(10, 11)), // 60 min hasta el cierre
      );
      expect(result.selection.start, at(10, 11));
      expect(result.notices, isEmpty);
    });

    test('tocar la hora elegida la quita y conserva el día, el servicio y '
        'los adicionales (RF-59)', () {
      final ctx = context();
      final result = selectSlot(
        BookingSelection(
          day: tuesday,
          start: at(10, 11),
          items: [
            SelectedItem(s1, const {'a1'}),
          ],
        ),
        ctx,
        slotAt(ctx, at(10, 11)),
      );
      expect(
        result.selection,
        BookingSelection(
          day: tuesday,
          items: [
            SelectedItem(s1, const {'a1'}),
          ],
        ),
      );
      expect(result.notices, isEmpty);
    });

    test('con un servicio que no cabe, la rechaza y avisa', () {
      final ctx = context();
      final selection = BookingSelection(
        day: tuesday,
        items: [SelectedItem(s2)],
      );
      final result = selectSlot(selection, ctx, slotAt(ctx, at(10, 11)));
      expect(result.selection, selection);
      expect(result.notices, [
        const BookingNotice(BookingNoticeKind.slotTooShortFor, minutes: 120),
      ]);
    });
  });

  group('toggleItem (spec 014, RF-1 a RF-3, RF-6)', () {
    test('sin hora elegida, añade cualquier servicio o combo al final, sin '
        'adicionales', () {
      final ctx = context();
      final one = toggleItem(BookingSelection(day: tuesday), ctx, s2);
      expect(one.selection.items, [const SelectedItem(s2)]);
      expect(one.notices, isEmpty);
      final two = toggleItem(one.selection, ctx, c1);
      expect(two.selection.items, [
        const SelectedItem(s2),
        const SelectedItem(c1),
      ]);
    });

    test('quita el elemento tocado con sus adicionales y conserva los demás, '
        'el día y la hora (RF-3)', () {
      final result = toggleItem(
        BookingSelection(
          day: tuesday,
          start: at(10, 8),
          items: const [
            SelectedItem(s1, {'a1'}),
            SelectedItem(c1),
          ],
        ),
        context(),
        s1,
      );
      expect(
        result.selection,
        BookingSelection(
          day: tuesday,
          start: at(10, 8),
          items: const [SelectedItem(c1)],
        ),
      );
      expect(result.notices, isEmpty);
    });

    test('añade uno que cabe con lo elegido en la hora elegida', () {
      // A las 8:00 quedan 240 min: s1 (45) + c1 (90) = 135.
      final result = toggleItem(
        BookingSelection(
          day: tuesday,
          start: at(10, 8),
          items: const [SelectedItem(s1)],
        ),
        context(),
        c1,
      );
      expect(result.selection.items, [
        const SelectedItem(s1),
        const SelectedItem(c1),
      ]);
      expect(result.notices, isEmpty);
    });

    test('no añade uno con el que la duración total ya no cabe, y avisa con '
        'la duración total (RF-6)', () {
      // A las 10:00 quedan 120 min: s1 (45) + c1 (90) = 135.
      final selection = BookingSelection(
        day: tuesday,
        start: at(10, 10),
        items: const [
          SelectedItem(s1, {'a1'}),
        ],
      );
      final result = toggleItem(selection, context(), c1);
      expect(result.selection, selection);
      expect(result.notices, [
        const BookingNotice(BookingNoticeKind.needsLongerSlot, minutes: 135),
      ]);
    });

    test('durationOfSelection suma servicios y combos; los adicionales no '
        'suman minutos (D-6)', () {
      final ctx = context();
      expect(
        ctx.durationOfSelection(const [
          SelectedItem(s1, {'a1', 'a2'}),
        ]),
        45,
      );
      expect(
        ctx.durationOfSelection(const [
          SelectedItem(s1, {'a1'}),
          SelectedItem(c1),
        ]),
        135,
      );
      expect(
        context(catalogKnown: false)
            .durationOfSelection(const [SelectedItem(s1)]),
        isNull,
      );
      expect(ctx.durationOfSelection(const []), isNull);
    });
  });

  group('toggleAddon por elemento (spec 014, RF-2)', () {
    test('marca y desmarca un adicional del servicio indicado, sin tocar los '
        'demás elementos', () {
      final ctx = context();
      final selection = BookingSelection(
        day: tuesday,
        items: const [SelectedItem(c1), SelectedItem(s1)],
      );
      final marked = toggleAddon(selection, ctx, s1, 'a1');
      expect(marked.items, [
        const SelectedItem(c1),
        const SelectedItem(s1, {'a1'}),
      ]);
      expect(toggleAddon(marked, ctx, s1, 'a1').items, selection.items);
    });

    test('no marca un adicional que no está disponible, ni en un combo, ni '
        'en un elemento que no está elegido', () {
      final ctx = context(list: priceList(a2Visible: false));
      final selection = BookingSelection(
        items: const [SelectedItem(s1), SelectedItem(c1)],
      );
      expect(toggleAddon(selection, ctx, s1, 'a2'), selection);
      expect(toggleAddon(selection, ctx, c1, 'a1'), selection);
      expect(toggleAddon(selection, ctx, s2, 'a1'), selection);
    });
  });

  group('requestItem (spec 014, D-5; spec 005, RF-40)', () {
    test('añade el servicio al final, conserva lo elegido, la fecha y la '
        'hora si cabe', () {
      final result = requestItem(
        BookingSelection(
          day: tuesday,
          start: at(10, 8),
          items: const [
            SelectedItem(s1, {'a1'}),
          ],
        ),
        context(),
        c1,
      );
      expect(
        result.selection,
        BookingSelection(
          day: tuesday,
          start: at(10, 8),
          items: const [
            SelectedItem(s1, {'a1'}),
            SelectedItem(c1),
          ],
        ),
      );
      expect(result.notices, isEmpty);
    });

    test('si ya estaba elegido, no cambia nada', () {
      final selection = BookingSelection(
        day: tuesday,
        start: at(10, 9),
        items: const [
          SelectedItem(s1, {'a1'}),
        ],
      );
      final result = requestItem(selection, context(), s1);
      expect(result.selection, selection);
      expect(result.notices, isEmpty);
    });

    test('quita la hora si la duración total no cabe, y avisa (D-10)', () {
      final result = requestItem(
        BookingSelection(
          day: tuesday,
          start: at(10, 10),
          items: const [SelectedItem(s1)],
        ),
        context(),
        c1,
      );
      expect(result.selection.items, [
        const SelectedItem(s1),
        const SelectedItem(c1),
      ]);
      expect(result.selection.start, isNull);
      expect(result.notices, [
        const BookingNotice(BookingNoticeKind.slotNoLongerFits),
      ]);
    });

    test('con la lista de precios cargando, guarda la petición sin más', () {
      final result = requestItem(
        BookingSelection(day: tuesday, start: at(10, 11)),
        context(catalogKnown: false),
        s2,
      );
      expect(result.selection.items, [const SelectedItem(s2)]);
      expect(result.selection.start, at(10, 11));
      expect(result.notices, isEmpty);
    });
  });

  group('selectSlot con varios servicios (spec 014, RF-5)', () {
    test('rechaza una hora en la que no cabe la duración total', () {
      final ctx = context();
      // A las 10:00 quedan 120 min: s1 (45) + c1 (90) = 135.
      final selection = BookingSelection(
        day: tuesday,
        items: const [SelectedItem(s1), SelectedItem(c1)],
      );
      final result = selectSlot(selection, ctx, slotAt(ctx, at(10, 10)));
      expect(result.selection, selection);
      expect(result.notices, [
        const BookingNotice(BookingNoticeKind.slotTooShortFor, minutes: 135),
      ]);
      expect(
        selectSlot(selection, ctx, slotAt(ctx, at(10, 9))).selection.start,
        at(10, 9),
      );
    });
  });

  group('reconcile con varios servicios (spec 014, RF-7, RF-8)', () {
    test('quita el elemento que ya no está disponible con sus adicionales, '
        'avisa con su nombre y conserva los demás', () {
      final result = reconcile(
        BookingSelection(
          day: tuesday,
          start: at(10, 8),
          items: const [
            SelectedItem(s1, {'a1'}),
            SelectedItem(c1),
          ],
        ),
        context(list: priceList(s1Visible: false), names: {s1: text('s1')}),
      );
      expect(
        result.selection,
        BookingSelection(
          day: tuesday,
          start: at(10, 8),
          items: const [SelectedItem(c1)],
        ),
      );
      expect(result.notices, [
        BookingNotice(BookingNoticeKind.itemUnavailable, name: text('s1')),
      ]);
    });

    test('quita la hora si la duración total ya no cabe (RF-8)', () {
      // s1 pasa a 60 min: a las 10:00 quedan 120 y s1 + c1 = 150.
      final result = reconcile(
        BookingSelection(
          day: tuesday,
          start: at(10, 10),
          items: const [SelectedItem(s1), SelectedItem(c1)],
        ),
        context(list: priceList(s1Duration: 60)),
      );
      expect(result.selection.start, isNull);
      expect(result.selection.items, [
        const SelectedItem(s1),
        const SelectedItem(c1),
      ]);
      expect(result.notices, [
        const BookingNotice(BookingNoticeKind.slotNoLongerFits),
      ]);
    });

    test('quita los adicionales no disponibles de cada servicio', () {
      final result = reconcile(
        BookingSelection(
          day: tuesday,
          items: const [
            SelectedItem(s1, {'a1', 'a2'}),
            SelectedItem(c1),
          ],
        ),
        context(list: priceList(a2Visible: false)),
      );
      expect(result.selection.items, [
        const SelectedItem(s1, {'a1'}),
        const SelectedItem(c1),
      ]);
      expect(result.notices, isEmpty);
    });
  });

  group('reconcile', () {
    final cases =
        <
          String,
          ({
            BookingSelection selection,
            BookingContext ctx,
            BookingSelection expected,
            List<BookingNotice> notices,
          })
        >{
          'sin cambios, nada que avisar': (
            selection: BookingSelection(
              day: tuesday,
              start: at(10, 9),
              items: [
                SelectedItem(s1, const {'a1'}),
              ],
            ),
            ctx: context(),
            expected: BookingSelection(
              day: tuesday,
              start: at(10, 9),
              items: [
                SelectedItem(s1, const {'a1'}),
              ],
            ),
            notices: const [],
          ),
          'sin día, elige el de RF-1 sin avisar': (
            selection: BookingSelection.empty,
            ctx: context(),
            expected: BookingSelection(day: tuesday),
            notices: const [],
          ),
          'sin día y hoy sin horas libres: mañana (RF-1)': (
            selection: BookingSelection.empty,
            ctx: context(nowSalon: at(10, 11, 30)),
            expected: BookingSelection(day: dayOf(11)),
            notices: const [],
          ),
          'una hora que pasó se quita (RF-9)': (
            selection: BookingSelection(day: tuesday, start: at(10, 9)),
            ctx: context(nowSalon: at(10, 9)),
            expected: BookingSelection(day: tuesday),
            notices: const [BookingNotice(BookingNoticeKind.slotGone)],
          ),
          'una hora que otro turno ocupa se quita (RF-9)': (
            selection: BookingSelection(day: tuesday, start: at(10, 9)),
            ctx: context(busy: [busy(at(10, 8, 30), at(10, 9, 30))]),
            expected: BookingSelection(day: tuesday),
            notices: const [BookingNotice(BookingNoticeKind.slotGone)],
          ),
          'una hora en la que el servicio ya no cabe se quita (RF-16)': (
            selection: BookingSelection(
              day: tuesday,
              start: at(10, 9),
              items: [SelectedItem(s1)],
            ),
            ctx: context(busy: [busy(at(10, 9, 30), at(10, 10))]),
            expected: BookingSelection(day: tuesday, items: [SelectedItem(s1)]),
            notices: const [BookingNotice(BookingNoticeKind.slotNoLongerFits)],
          ),
          'el servicio pasa a durar más y ya no cabe (RF-16)': (
            selection: BookingSelection(
              day: tuesday,
              start: at(10, 11),
              items: [SelectedItem(s1)],
            ),
            ctx: context(list: priceList(s1Duration: 90)),
            expected: BookingSelection(day: tuesday, items: [SelectedItem(s1)]),
            notices: const [BookingNotice(BookingNoticeKind.slotNoLongerFits)],
          ),
          'un servicio que se oculta se quita con sus adicionales (RF-17)': (
            selection: BookingSelection(
              day: tuesday,
              start: at(10, 9),
              items: [
                SelectedItem(s1, const {'a1'}),
              ],
            ),
            ctx: context(list: priceList(s1Visible: false)),
            expected: BookingSelection(day: tuesday, start: at(10, 9)),
            // Sin su nombre conocido, el aviso no lo cita.
            notices: const [BookingNotice(BookingNoticeKind.itemUnavailable)],
          ),
          'un adicional que se oculta se desmarca sin avisar (RF-21)': (
            selection: BookingSelection(
              day: tuesday,
              items: [
                SelectedItem(s1, const {'a1', 'a2'}),
              ],
            ),
            ctx: context(list: priceList(a2Visible: false)),
            expected: BookingSelection(
              day: tuesday,
              items: [
                SelectedItem(s1, const {'a1'}),
              ],
            ),
            notices: const [],
          ),
          'la fecha elegida se bloquea: pasa a la de RF-1 y avisa': (
            selection: BookingSelection(
              day: dayOf(12),
              start: at(12, 9),
              items: [SelectedItem(s1)],
            ),
            ctx: context(calendar: settings(blockedDates: ['2026-11-12'])),
            expected: BookingSelection(day: tuesday, items: [SelectedItem(s1)]),
            notices: const [BookingNotice(BookingNoticeKind.dateMoved)],
          ),
          'a medianoche, ayer queda fuera de la ventana': (
            selection: BookingSelection(
              day: dayOf(10),
              items: [SelectedItem(s1)],
            ),
            ctx: context(nowSalon: at(11, 0, 1)),
            expected: BookingSelection(
              day: dayOf(11),
              items: [SelectedItem(s1)],
            ),
            notices: const [BookingNotice(BookingNoticeKind.dateMoved)],
          ),
          'con la lista de precios cargando, no toca lo reservado': (
            selection: BookingSelection(
              day: tuesday,
              start: at(10, 11),
              items: [
                SelectedItem(s2, const {'x'}),
              ],
            ),
            ctx: context(catalogKnown: false),
            expected: BookingSelection(
              day: tuesday,
              start: at(10, 11),
              items: [
                SelectedItem(s2, const {'x'}),
              ],
            ),
            notices: const [],
          ),
          'con el calendario cargando, no toca la fecha ni la hora': (
            selection: BookingSelection(
              day: dayOf(12),
              start: at(12, 9),
              items: [SelectedItem(s1)],
            ),
            ctx: context(scheduleKnown: false),
            expected: BookingSelection(
              day: dayOf(12),
              start: at(12, 9),
              items: [SelectedItem(s1)],
            ),
            notices: const [],
          ),
          'ningún día se puede elegir: sin día ni hora (RF-2)': (
            selection: BookingSelection(day: tuesday, start: at(10, 9)),
            ctx: context(
              calendar: CalendarSettingsModel(
                openingHours: const {},
                globalSlotDurationMinutes: 60,
                blockedDates: const [],
              ),
            ),
            expected: BookingSelection.empty,
            notices: const [BookingNotice(BookingNoticeKind.dateMoved)],
          ),
        };

    cases.forEach((name, c) {
      test(name, () {
        final result = reconcile(c.selection, c.ctx);
        expect(result.selection, c.expected);
        expect(result.notices, c.notices);
      });
    });
  });

  group('missingParts (RF-24)', () {
    test('sin nada elegido faltan la hora y el servicio', () {
      expect(missingParts(BookingSelection(day: tuesday)), {
        BookingPart.slot,
        BookingPart.item,
      });
    });

    test('solo con la hora falta el servicio', () {
      expect(missingParts(BookingSelection(day: tuesday, start: at(10, 9))), {
        BookingPart.item,
      });
    });

    test('con todo elegido no falta nada', () {
      expect(
        missingParts(
          BookingSelection(
            day: tuesday,
            start: at(10, 9),
            items: [SelectedItem(s1)],
          ),
        ),
        isEmpty,
      );
    });
  });

  group('ventana de la admin (spec 007, RF-12, RF-13)', () {
    // 2027-05-25 es martes, a 196 días.
    final far = DateTime.utc(2027, 5, 25);

    test('con 365 días, reconcile conserva un día lejano', () {
      final selection = BookingSelection(day: far);
      expect(
        reconcile(selection, context(windowDays: 365)).selection,
        selection,
      );
    });

    test('con 60 días, ese día se cambia por el primero con horas', () {
      final result = reconcile(BookingSelection(day: far), context());
      expect(result.selection, BookingSelection(day: tuesday));
      expect(result.notices, [
        const BookingNotice(BookingNoticeKind.dateMoved),
      ]);
    });

    test('con 365 días, un día cerrado o bloqueado se sigue cambiando', () {
      // 2027-05-24 es lunes (cerrado).
      final closed = reconcile(
        BookingSelection(day: DateTime.utc(2027, 5, 24)),
        context(windowDays: 365),
      );
      expect(closed.selection.day, tuesday);
      final blocked = reconcile(
        BookingSelection(day: far),
        context(
          windowDays: 365,
          calendar: settings(blockedDates: ['2027-05-25']),
        ),
      );
      expect(blocked.selection.day, tuesday);
    });
  });

  group('missingParts de la admin (spec 007, RF-9, RF-17)', () {
    final complete = BookingSelection(
      day: tuesday,
      start: at(10, 9),
      items: [SelectedItem(s1)],
    );
    const ana = AccountRecipient(
      uid: 'u1',
      name: 'Ana',
      phone: '41 99999-0000',
    );
    const rosa = GuestRecipient(
      name: 'Rosa',
      phone: '41 99999-0000',
      consent: true,
    );

    test('sin para quién falta, con lo demás', () {
      expect(missingParts(complete, admin: true), {BookingPart.recipient});
      expect(missingParts(BookingSelection(day: tuesday), admin: true), {
        BookingPart.recipient,
        BookingPart.slot,
        BookingPart.item,
      });
    });

    test('con una clienta o una persona sin cuenta completa, no falta', () {
      expect(missingParts(complete, admin: true, recipient: ana), isEmpty);
      expect(missingParts(complete, admin: true, recipient: rosa), isEmpty);
    });

    test('una persona sin cuenta con errores cuenta como que falta', () {
      for (final guest in [
        rosa.copyWith(name: ''),
        rosa.copyWith(phone: '123'),
        rosa.copyWith(consent: false),
        GuestRecipient.empty,
      ]) {
        expect(missingParts(complete, admin: true, recipient: guest), {
          BookingPart.recipient,
        }, reason: '$guest');
      }
    });

    test('fuera del modo admin, para quién no cuenta', () {
      expect(missingParts(complete), isEmpty);
      expect(missingParts(complete, recipient: GuestRecipient.empty), isEmpty);
    });
  });

  test('BookingSelection con varios: el orden cuenta (spec 014)', () {
    expect(
      BookingSelection(items: const [SelectedItem(s1), SelectedItem(c1)]),
      BookingSelection(items: const [SelectedItem(s1), SelectedItem(c1)]),
    );
    expect(
      BookingSelection(items: const [SelectedItem(s1), SelectedItem(c1)]),
      isNot(
        BookingSelection(items: const [SelectedItem(c1), SelectedItem(s1)]),
      ),
    );
  });

  test('missingParts: con varios elementos no falta el servicio; con la '
      'lista vacía, sí (spec 014)', () {
    expect(
      missingParts(
        BookingSelection(
          day: tuesday,
          start: at(10, 9),
          items: const [SelectedItem(s1), SelectedItem(c1)],
        ),
      ),
      isEmpty,
    );
    expect(missingParts(BookingSelection(day: tuesday, start: at(10, 9))), {
      BookingPart.item,
    });
  });

  test('BookingSelection se compara por valor', () {
    expect(
      BookingSelection(
        day: tuesday,
        items: [
          SelectedItem(s1, const {'a1'}),
        ],
      ),
      BookingSelection(
        day: tuesday,
        items: [
          SelectedItem(s1, const {'a1'}),
        ],
      ),
    );
    expect(
      BookingSelection(day: tuesday),
      isNot(BookingSelection(day: dayOf(11))),
    );
  });

  group('edición (spec 006)', () {
    BookedAddonModel bookedAddon(String id) =>
        BookedAddonModel(id: id, name: text(id), priceCents: 1000);

    /// El turno original: s1 (45 min) de 9:00 a 9:45 del día [day], con los
    /// adicionales [addons].
    EditOriginal original({
      int day = 10,
      int hour = 9,
      int minute = 0,
      List<String> addons = const ['a1'],
    }) => EditOriginal(
      id: 't1',
      start: at(day, hour, minute),
      end: at(day, hour, minute).add(const Duration(minutes: 45)),
      status: 'confirmed',
      bookedItems: [
        BookedServiceModel(
          kind: BookedKind.service,
          id: 's1',
          name: text('s1'),
          priceCents: 3000,
          durationMinutes: 45,
          addons: [for (final id in addons) bookedAddon(id)],
        ),
      ],
    );

    group('selectionOf (RF-4 a RF-6)', () {
      test('con el catálogo listo: el día, la hora, el servicio y los '
          'adicionales del turno', () {
        final o = original();
        final update = selectionOf(o, context(original: o));
        expect(
          update.selection,
          BookingSelection(
            day: tuesday,
            start: at(10, 9),
            items: [
              SelectedItem(s1, const {'a1'}),
            ],
          ),
        );
        expect(update.notices, isEmpty);
      });

      test('servicio no disponible: sin servicio ni adicionales, y avisa', () {
        final o = original();
        final update = selectionOf(
          o,
          context(list: priceList(s1Visible: false), original: o),
        );
        expect(update.selection.items, isEmpty);
        expect(update.selection.start, at(10, 9));
        // El nombre sale de la copia del turno.
        expect(update.notices, [
          BookingNotice(BookingNoticeKind.itemUnavailable, name: text('s1')),
        ]);
      });

      test('adicional no disponible: sin él, y avisa', () {
        final o = original(addons: ['a1', 'a2']);
        final update = selectionOf(
          o,
          context(list: priceList(a2Visible: false), original: o),
        );
        expect(update.selection.items, [
          const SelectedItem(s1, {'a1'}),
        ]);
        expect(update.notices, [
          const BookingNotice(BookingNoticeKind.editAddonsUnavailable),
        ]);
      });

      test('con el catálogo cargando lo deja todo; reconcile comprueba al '
          'llegar', () {
        final o = original(addons: ['a1', 'a2']);
        final loading = selectionOf(
          o,
          context(catalogKnown: false, original: o),
        );
        expect(loading.selection.items, [
          const SelectedItem(s1, {'a1', 'a2'}),
        ]);
        expect(loading.notices, isEmpty);

        final arrived = reconcile(
          loading.selection,
          context(list: priceList(a2Visible: false), original: o),
        );
        expect(arrived.selection.items, [
          const SelectedItem(s1, {'a1'}),
        ]);
        expect(arrived.notices, [
          const BookingNotice(BookingNoticeKind.editAddonsUnavailable),
        ]);
      });

      test('con varios servicios: todos, en su orden y con sus adicionales '
          '(spec 014)', () {
        final o = EditOriginal(
          id: 't1',
          start: at(10, 9),
          end: at(10, 11, 15),
          status: 'confirmed',
          bookedItems: [
            BookedServiceModel(
              kind: BookedKind.combo,
              id: 'c1',
              name: text('c1'),
              priceCents: 7000,
              durationMinutes: 90,
            ),
            BookedServiceModel(
              kind: BookedKind.service,
              id: 's1',
              name: text('s1'),
              priceCents: 3000,
              durationMinutes: 45,
              addons: [bookedAddon('a2')],
            ),
          ],
        );
        final update = selectionOf(o, context(original: o));
        expect(update.selection.items, [
          const SelectedItem(c1),
          const SelectedItem(s1, {'a2'}),
        ]);
        expect(update.notices, isEmpty);
      });

      test('el día original cerrado (lunes) y su hora se conservan (RF-5)', () {
        final o = original(day: 16);
        final update = selectionOf(o, context(original: o));
        expect(update.selection.day, dayOf(16));
        expect(update.selection.start, at(16, 9));
        expect(update.notices, isEmpty);
      });
    });

    group('reconcile con el turno original (RF-7 a RF-9)', () {
      test('no salta del día original cerrado', () {
        final o = original(day: 16);
        final selection = BookingSelection(
          day: dayOf(16),
          start: at(16, 9),
          items: [SelectedItem(s1)],
        );
        final update = reconcile(selection, context(original: o));
        expect(update.selection, selection);
        expect(update.notices, isEmpty);
      });

      test('mantiene su hora fuera de la rejilla', () {
        final o = original(minute: 15);
        final selection = BookingSelection(
          day: tuesday,
          start: at(10, 9, 15),
          items: [SelectedItem(s1)],
        );
        expect(reconcile(selection, context(original: o)).selection, selection);
      });

      test('su hora no sale ocupada sin el propio turno, y las demás horas '
          'respetan a las demás', () {
        final o = original();
        final ctx = context(original: o, busy: [busy(at(10, 11), at(10, 12))]);
        final starts = ctx.freeSlotsOf(tuesday).map((s) => s.start);
        expect(starts, contains(at(10, 9)));
        expect(starts, isNot(contains(at(10, 11))));
      });

      test('otro día cerrado: se aplican las reglas de la 005', () {
        final o = original();
        final update = reconcile(
          BookingSelection(day: dayOf(15), items: [SelectedItem(s1)]),
          context(original: o),
        );
        expect(update.selection.day, isNot(dayOf(15)));
        expect(update.notices, [
          const BookingNotice(BookingNoticeKind.dateMoved),
        ]);
      });

      test('un adicional añadido en la edición que deja de estar disponible '
          'se quita sin avisar, como en la 005', () {
        final o = original(addons: const []);
        final update = reconcile(
          BookingSelection(
            day: tuesday,
            start: at(10, 9),
            items: [
              SelectedItem(s1, const {'a2'}),
            ],
          ),
          context(list: priceList(a2Visible: false), original: o),
        );
        expect(update.selection.items, [const SelectedItem(s1)]);
        expect(update.notices, isEmpty);
      });
    });

    group('requestItemInEdit (RF-27 a RF-30)', () {
      // s1 (45 min) con a1; short (30 min); same (45 min); long (90 min).
      final list = PriceListModel(
        categories: [
          PriceCategoryModel(
            id: 'manos',
            name: text('Manos'),
            items: [
              service('s1', 45),
              addon('a1'),
              service('short', 30),
              service('same', 45),
              service('long', 90),
            ],
          ),
        ],
      );
      const short = BookableRef(BookedKind.service, 'short');
      const same = BookableRef(BookedKind.service, 'same');
      const long = BookableRef(BookedKind.service, 'long');
      final o = original();
      final editing = BookingSelection(
        day: tuesday,
        start: at(10, 9),
        items: [
          SelectedItem(s1, const {'a1'}),
        ],
      );

      BookingUpdate? request(
        BookableRef ref, {
        BookingSelection? from,
        List<BusyRange> others = const [],
        bool catalogKnown = true,
        bool scheduleKnown = true,
      }) => requestItemInEdit(
        from ?? editing,
        context(
          list: list,
          catalogKnown: catalogKnown,
          scheduleKnown: scheduleKnown,
          busy: others,
          original: o,
        ),
        ref,
      );

      test('añade el servicio (D-5) y avisa con el antes y el después', () {
        final update = request(short)!;
        expect(
          update.selection,
          BookingSelection(
            day: tuesday,
            start: at(10, 9),
            items: const [
              SelectedItem(s1, {'a1'}),
              SelectedItem(short),
            ],
          ),
        );
        final notice = update.notices.single;
        expect(notice.kind, BookingNoticeKind.editItemChanged);
        expect(notice.before!.items.single.name.es, 's1');
        expect(notice.before!.end, at(10, 9, 45));
        expect(notice.before!.totalCents, 4000);
        expect(
          [for (final item in notice.after!.items) item.name.es],
          ['s1', 'short'],
        );
        expect(notice.after!.end, at(10, 10, 15));
        expect(notice.after!.durationMinutes, 75);
        expect(notice.after!.totalCents, 7000);
      });

      test('con el tiempo de después libre, añade uno largo', () {
        expect(request(long)!.selection.items.last, const SelectedItem(long));
        expect(request(same)!.selection.items.last, const SelectedItem(same));
      });

      test('si la duración total no cabe: no lo añade y avisa con su nombre, '
          'la duración total y los minutos libres', () {
        final update = request(long, others: [busy(at(10, 10), at(10, 11))])!;
        expect(update.selection, editing);
        final notice = update.notices.single;
        expect(notice.kind, BookingNoticeKind.editItemDoesNotFit);
        expect(notice.name!.es, 'long');
        expect(notice.minutes, 135);
        expect(notice.freeMinutes, 60);
      });

      test('que pasa del cierre: no lo añade', () {
        final at11 = BookingSelection(
          day: tuesday,
          start: at(10, 11),
          items: [SelectedItem(s1)],
        );
        final update = request(long, from: at11)!;
        expect(update.selection, at11);
        expect(update.notices.single.freeMinutes, 60);
      });

      test('sin hora: lo añade, y el aviso no tiene fin', () {
        final noStart = BookingSelection(
          day: tuesday,
          items: [SelectedItem(s1)],
        );
        final update = request(long, from: noStart)!;
        expect(update.selection.items, [
          const SelectedItem(s1),
          const SelectedItem(long),
        ]);
        expect(update.notices.single.after!.end, isNull);
      });

      test('uno ya elegido: sin cambios ni aviso, con sus adicionales', () {
        final update = request(s1)!;
        expect(update.selection, editing);
        expect(update.notices, isEmpty);
      });

      test('no disponible: sin cambios, y avisa', () {
        final update = request(const BookableRef(BookedKind.service, 'x'))!;
        expect(update.selection, editing);
        expect(update.notices, [
          const BookingNotice(BookingNoticeKind.itemUnavailable),
        ]);
      });

      test('con el catálogo cargando, o sin los turnos ocupados si hay hora, '
          'aún no decide (null)', () {
        expect(request(short, catalogKnown: false), isNull);
        expect(request(short, scheduleKnown: false), isNull);
        expect(
          request(
            short,
            from: BookingSelection(day: tuesday, items: [SelectedItem(s1)]),
            scheduleKnown: false,
          ),
          isNotNull,
        );
      });
    });
  });

  group('cierres (spec 008, RF-12 a RF-16)', () {
    BookingContext withClosures(
      List<BusyRange>? closures, {
      EditOriginal? original,
    }) => BookingContext(
      catalog: bookableCatalog(priceList()),
      settings: settings(),
      busy: const [],
      closures: closures,
      nowSalon: now,
      original: original,
    );

    test('las horas de un cierre no son libres, y la cobertura termina donde '
        'empieza', () {
      final ctx = withClosures([busy(at(10, 10), at(10, 11))]);
      final slots = ctx.freeSlotsOf(tuesday);
      expect(slots.map((s) => s.start), [
        at(10, 8),
        at(10, 8, 30),
        at(10, 9),
        at(10, 9, 30),
        at(10, 11),
        at(10, 11, 30),
      ]);
      expect(slots.first.coverageMinutes, 120);
    });

    test('un cierre nuevo quita la hora elegida y avisa (RF-16)', () {
      final selection = BookingSelection(
        day: tuesday,
        start: at(10, 9),
        items: [SelectedItem(s1)],
      );
      final update = reconcile(
        selection,
        withClosures([busy(at(10, 9), at(10, 10))]),
      );
      expect(update.selection.start, isNull);
      expect(update.selection.items, [const SelectedItem(s1)]);
      expect(update.notices, const [BookingNotice(BookingNoticeKind.slotGone)]);
    });

    test(
      'el servicio que ya no cabe antes del cierre quita la hora (RF-14)',
      () {
        final selection = BookingSelection(
          day: tuesday,
          start: at(10, 9),
          items: [SelectedItem(s1)],
        );
        final update = reconcile(
          selection,
          withClosures([busy(at(10, 9, 30), at(10, 10))]),
        );
        expect(update.selection.start, isNull);
        expect(update.notices, const [
          BookingNotice(BookingNoticeKind.slotNoLongerFits),
        ]);
      },
    );

    test('un día cerrado entero por un cierre se cambia por el siguiente '
        '(RF-13)', () {
      final selection = BookingSelection(day: tuesday);
      final update = reconcile(
        selection,
        withClosures([busy(tuesday, dayOf(11))]),
      );
      expect(update.selection.day, dayOf(11));
      expect(update.notices, const [
        BookingNotice(BookingNoticeKind.dateMoved),
      ]);
    });

    test('mientras los cierres no se conocen, no se toca la hora', () {
      final selection = BookingSelection(
        day: tuesday,
        start: at(10, 9),
        items: [SelectedItem(s1)],
      );
      final update = reconcile(selection, withClosures(null));
      expect(update.selection, selection);
      expect(update.notices, isEmpty);
    });
  });
}
