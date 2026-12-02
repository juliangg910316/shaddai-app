/// Lo elegido en la reserva y cómo se mantiene coherente cuando cambian los
/// datos, sin Flutter ni Firebase (spec 005, plan § 4.5). Todos los días y
/// horas son horas de pared del salón (`salon_time.dart`).
///
/// Cada acción devuelve la selección nueva y los avisos que hay que mostrar.
/// Los avisos son datos ([BookingNotice]): la vista los traduce al pintarlos
/// (plan, D-7).
library;

import '../../../data/models/calendar_settings_model.dart';
import '../../../data/models/price_list_model.dart';
import 'bookable_catalog.dart';
import 'booking_edit.dart';
import 'booking_window.dart';
import 'free_slots.dart';
import 'recipient.dart';
import 'salon_time.dart';

/// Día, hora de inicio y los servicios y combos elegidos, cada uno con sus
/// adicionales (spec 014, RF-1).
class BookingSelection {
  const BookingSelection({this.day, this.start, this.items = const []});

  static const empty = BookingSelection();

  /// Día del salón, a las 0:00.
  final DateTime? day;
  final DateTime? start;

  /// Lo elegido, en el orden en que se marcó; cada elemento, una sola vez.
  final List<SelectedItem> items;

  /// El primer elemento y sus adicionales. Provisional: las pantallas y el
  /// envío aún trabajan con uno solo (spec 014, hasta T4 y T5).
  BookableRef? get item => items.firstOrNull?.ref;
  Set<String> get addonIds => items.firstOrNull?.addonIds ?? const {};

  /// Si [ref] está elegido.
  bool contains(BookableRef ref) => items.any((item) => item.ref == ref);

  /// La misma selección con otra hora (`null` la quita) u otros elementos.
  BookingSelection _with({
    required DateTime? start,
    List<SelectedItem>? items,
  }) => BookingSelection(day: day, start: start, items: items ?? this.items);

  @override
  bool operator ==(Object other) =>
      other is BookingSelection &&
      other.day == day &&
      other.start == start &&
      _sameItems(other.items, items);

  @override
  int get hashCode => Object.hash(day, start, Object.hashAll(items));

  @override
  String toString() =>
      'BookingSelection(day: $day, start: $start, items: $items)';
}

bool _sameItems(List<SelectedItem> a, List<SelectedItem> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Qué aviso hay que mostrar.
enum BookingNoticeKind {
  /// Se tocó un servicio con el que lo elegido ya no cabe en la hora
  /// elegida (RF-13; spec 014, RF-6). Con [BookingNotice.minutes], la
  /// duración total que tendría.
  needsLongerSlot,

  /// Se tocó una hora en la que no cabe lo elegido (RF-15; spec 014, RF-5).
  /// Con [BookingNotice.minutes], la duración total.
  slotTooShortFor,

  /// La hora elegida dejó de ser libre (RF-9).
  slotGone,

  /// El servicio elegido ya no cabe en la hora elegida (RF-16, D-10).
  slotNoLongerFits,

  /// Un servicio o combo elegido ya no está disponible y se quitó (RF-17,
  /// RF-44; spec 014, RF-7). Con [BookingNotice.name], cuál, si se conoce.
  itemUnavailable,

  /// La fecha elegida ya no se puede elegir y se pasó a otra (casos límite).
  dateMoved,

  /// En la edición, se añadió un servicio desde su detalle (spec 006,
  /// RF-28; spec 014, D-5). Con [BookingNotice.before] y
  /// [BookingNotice.after].
  editItemChanged,

  /// En la edición, con el servicio pedido desde su detalle la duración
  /// total no cabe en la hora elegida (spec 006, RF-29). Con
  /// [BookingNotice.name], [BookingNotice.minutes] (la duración total) y
  /// [BookingNotice.freeMinutes].
  editItemDoesNotFit,

  /// Al abrir la edición, algún adicional del turno ya no está disponible y
  /// se quitó (spec 006, RF-6).
  editAddonsUnavailable,

  /// El turno en edición dejó de ser el activo (se canceló o terminó) y la
  /// edición se cerró (spec 006, casos límite).
  editNotActive,
}

/// Un aviso para la clienta.
class BookingNotice {
  const BookingNotice(
    this.kind, {
    this.minutes,
    this.name,
    this.freeMinutes,
    this.before,
    this.after,
  });

  final BookingNoticeKind kind;

  /// Duración que cita el aviso, si la cita.
  final int? minutes;

  /// Servicio que cita el aviso, en los dos idiomas.
  final BilingualText? name;

  /// Minutos libres que cita el aviso.
  final int? freeMinutes;

  /// Lo elegido antes y después de un cambio.
  final BookingDraft? before;
  final BookingDraft? after;

  @override
  bool operator ==(Object other) =>
      other is BookingNotice &&
      other.kind == kind &&
      other.minutes == minutes &&
      other.name?.es == name?.es &&
      other.name?.pt == name?.pt &&
      other.freeMinutes == freeMinutes &&
      other.before == before &&
      other.after == after;

  @override
  int get hashCode => Object.hash(
    kind,
    minutes,
    name?.es,
    name?.pt,
    freeMinutes,
    before,
    after,
  );

  @override
  String toString() => 'BookingNotice(${kind.name}, $minutes)';
}

/// La selección nueva y los avisos que provoca.
typedef BookingUpdate = ({
  BookingSelection selection,
  List<BookingNotice> notices,
});

/// Lo que se sabe al decidir: el catálogo, el calendario, los turnos
/// ocupados y "ahora". Un dato que aún no ha llegado es `null`, y lo que
/// depende de él no se toca.
class BookingContext {
  const BookingContext({
    this.catalog,
    this.settings,
    this.busy,
    this.closures = const [],
    required this.nowSalon,
    this.original,
    this.windowDays = bookingWindowDays,
    this.knownNames = const {},
  });

  final BookableCatalog? catalog;
  final CalendarSettingsModel? settings;

  /// Sin el propio turno durante la edición (spec 006, RF-7).
  final List<BusyRange>? busy;

  /// Los cierres de la agenda, en hora de pared (spec 008, RF-12). `null`
  /// mientras no han llegado.
  final List<BusyRange>? closures;
  final DateTime nowSalon;

  /// El turno en edición, o `null` en una reserva nueva (spec 006). Con él,
  /// su día y su hora valen aunque ya no cumplan las reglas (RF-5, RF-8).
  final EditOriginal? original;

  /// Días de la ventana de reserva: 60 para la clienta, 365 para la admin
  /// (spec 007, RF-12).
  final int windowDays;

  /// Nombres de servicios y combos vistos antes en la lista de precios, para
  /// decir cuál se quitó cuando uno deja de estar (spec 014, RF-7).
  final Map<BookableRef, BilingualText> knownNames;

  bool get _scheduleKnown =>
      settings != null && busy != null && closures != null;

  /// Las horas libres del día de [day], o ninguna si el calendario, los
  /// turnos ocupados o los cierres aún no han llegado. En la edición, con su
  /// hora original (`editFreeSlots`). Los cierres ocupan su tiempo como un
  /// turno más (spec 008, RF-12, RF-14).
  List<FreeSlot> freeSlotsOf(DateTime day) {
    final settings = this.settings;
    final known = this.busy;
    final closures = this.closures;
    if (settings == null || known == null || closures == null) {
      return const [];
    }
    final busy = [...known, ...closures];
    final original = this.original;
    if (original != null) {
      return editFreeSlots(
        day: salonDay(day),
        settings: settings,
        busy: busy,
        nowSalon: nowSalon,
        original: original,
      );
    }
    return freeSlots(
      day: salonDay(day),
      settings: settings,
      busy: busy,
      nowSalon: nowSalon,
    );
  }

  /// Si [day] se puede elegir: con las reglas de la reserva o, en la
  /// edición, también el día original (RF-5, RF-9).
  bool isDaySelectable(DateTime day, CalendarSettingsModel settings) {
    final window = bookingWindow(nowSalon, days: windowDays);
    final original = this.original;
    final closures = this.closures ?? const [];
    return original == null
        ? isSelectableDay(day, settings, window, closures: closures)
        : isEditDaySelectable(
            day,
            settings,
            window,
            original,
            closures: closures,
          );
  }

  /// La duración total de [items]: la suma de sus servicios y combos
  /// disponibles; los adicionales cuentan 0 minutos (spec 014, RF-4, D-6).
  /// `null` sin elementos o si el catálogo aún no ha llegado.
  int? durationOfSelection(List<SelectedItem> items) {
    final catalog = this.catalog;
    if (catalog == null || items.isEmpty) return null;
    return items.fold<int>(
      0,
      (total, item) =>
          total + (findBookable(catalog, item.ref)?.durationMinutes ?? 0),
    );
  }

  /// El nombre de [ref]: el de la lista de precios, el visto antes o el de
  /// la copia del turno en edición. `null` si no se conoce.
  BilingualText? nameOf(BookableRef ref) {
    final catalog = this.catalog;
    final bookable = catalog == null ? null : findBookable(catalog, ref);
    if (bookable != null) return bookable.name;
    final known = knownNames[ref];
    if (known != null) return known;
    for (final booked in original?.bookedItems ?? const []) {
      if (booked.kind == ref.kind && booked.id == ref.id) return booked.name;
    }
    return null;
  }

  /// La hora libre de [start], o `null` si ya no lo es.
  FreeSlot? slotAt(DateTime start) {
    for (final slot in freeSlotsOf(start)) {
      if (slot.start == start) return slot;
    }
    return null;
  }
}

BookingUpdate _unchanged(BookingSelection selection, [BookingNotice? notice]) =>
    (selection: selection, notices: [?notice]);

/// Cambia de fecha: quita la hora y conserva lo reservado (RF-8).
BookingSelection selectDay(BookingSelection selection, DateTime day) =>
    BookingSelection(day: salonDay(day), items: selection.items);

/// Elige la hora [slot], salvo que lo elegido no quepa en ella (RF-15; spec
/// 014, RF-5). Si ya era la elegida, la quita (RF-59).
BookingUpdate selectSlot(
  BookingSelection selection,
  BookingContext context,
  FreeSlot slot,
) {
  if (slot.start == selection.start) {
    return _unchanged(selection._with(start: null));
  }
  final duration = context.durationOfSelection(selection.items);
  if (duration != null && !fits(duration, slot)) {
    return _unchanged(
      selection,
      BookingNotice(BookingNoticeKind.slotTooShortFor, minutes: duration),
    );
  }
  return _unchanged(selection._with(start: slot.start));
}

/// Si con [items] la duración total cabe en la hora elegida en [selection].
/// Sin hora, sin catálogo o si la hora ya no es libre, cabe: lo decide
/// [reconcile].
({bool fits, int? minutes}) _fitsAtStart(
  BookingSelection selection,
  BookingContext context,
  List<SelectedItem> items,
) {
  final total = context.durationOfSelection(items);
  final start = selection.start;
  if (total == null || start == null) return (fits: true, minutes: total);
  final slot = context.slotAt(start);
  return (fits: slot == null || fits(total, slot), minutes: total);
}

/// Marca o desmarca el servicio o combo [ref] (spec 014, RF-1 a RF-3, RF-6):
/// - si ya estaba, lo quita con sus adicionales y conserva lo demás;
/// - si no, lo añade al final sin adicionales, salvo que con él la duración
///   total no quepa en la hora elegida: entonces avisa con esa duración.
BookingUpdate toggleItem(
  BookingSelection selection,
  BookingContext context,
  BookableRef ref,
) {
  if (selection.contains(ref)) {
    return _unchanged(
      selection._with(
        start: selection.start,
        items: [
          for (final item in selection.items)
            if (item.ref != ref) item,
        ],
      ),
    );
  }
  final items = [...selection.items, SelectedItem(ref)];
  final check = _fitsAtStart(selection, context, items);
  if (!check.fits) {
    return _unchanged(
      selection,
      BookingNotice(BookingNoticeKind.needsLongerSlot, minutes: check.minutes),
    );
  }
  return _unchanged(selection._with(start: selection.start, items: items));
}

/// Marca o desmarca el adicional [addonId] del servicio [ref], si [ref] está
/// elegido y el adicional es de los disponibles para él (RF-18; spec 014,
/// RF-2). Los adicionales no suman minutos (D-6): no cambian lo que cabe.
BookingSelection toggleAddon(
  BookingSelection selection,
  BookingContext context,
  BookableRef ref,
  String addonId,
) {
  final catalog = context.catalog;
  if (catalog == null || !selection.contains(ref)) return selection;
  final available = availableAddons(catalog, ref).any((a) => a.id == addonId);
  if (!available) return selection;
  return selection._with(
    start: selection.start,
    items: [
      for (final item in selection.items)
        if (item.ref != ref)
          item
        else
          SelectedItem(
            ref,
            item.addonIds.contains(addonId)
                ? {...item.addonIds}.difference({addonId})
                : {...item.addonIds, addonId},
          ),
    ],
  );
}

/// Añade [ref] al llegar desde el detalle de un servicio (RF-40; spec 014,
/// D-5): conserva lo elegido y la fecha; si ya estaba, no cambia nada. La
/// hora se conserva solo si la duración total cabe; si no, se quita y se
/// avisa (D-10).
///
/// Si el servicio aún no se conoce (la lista de precios está cargando), se
/// guarda tal cual: [reconcile] lo quita y avisa si al llegar la lista no
/// está disponible (RF-43, RF-44).
BookingUpdate requestItem(
  BookingSelection selection,
  BookingContext context,
  BookableRef ref,
) {
  if (selection.contains(ref)) return _unchanged(selection);
  final items = [...selection.items, SelectedItem(ref)];
  if (_fitsAtStart(selection, context, items).fits) {
    return _unchanged(selection._with(start: selection.start, items: items));
  }
  return _unchanged(
    selection._with(start: null, items: items),
    const BookingNotice(BookingNoticeKind.slotNoLongerFits),
  );
}

/// Mantiene [selection] coherente con [context] cuando cambian los datos:
/// - sin fecha, o con una que ya no se puede elegir, pasa a la de RF-1; en
///   la edición, el día original sigue valiendo (spec 006, RF-5);
/// - quita cada servicio o combo que ya no está disponible, con sus
///   adicionales, avisa de cuál y conserva los demás (RF-17; spec 014,
///   RF-7), y desmarca los adicionales que ya no lo están (RF-21); en la
///   edición, avisa si alguno era del turno original (spec 006, RF-6);
/// - quita la hora que dejó de ser libre (RF-9) o en la que la duración
///   total ya no cabe (RF-16; spec 014, RF-8).
BookingUpdate reconcile(BookingSelection selection, BookingContext context) {
  final notices = <BookingNotice>[];
  var day = selection.day;
  var start = selection.start;
  var items = selection.items;

  final settings = context.settings;
  if (settings != null && context._scheduleKnown) {
    if (day == null || !context.isDaySelectable(day, settings)) {
      final next = initialDay(
        nowSalon: context.nowSalon,
        settings: settings,
        hasFreeSlot: (d) => context.freeSlotsOf(d).isNotEmpty,
        windowDays: context.windowDays,
        closures: context.closures ?? const [],
      );
      if (day != null && next != day) {
        notices.add(const BookingNotice(BookingNoticeKind.dateMoved));
      }
      day = next;
      start = null;
    }
  }

  final catalog = context.catalog;
  if (catalog != null && items.isNotEmpty) {
    final originalIds = {
      for (final booked in context.original?.bookedItems ?? const [])
        for (final addon in booked.addons) addon.id,
    };
    var lostOriginalAddon = false;
    final kept = <SelectedItem>[];
    for (final item in items) {
      if (findBookable(catalog, item.ref) == null) {
        notices.add(
          BookingNotice(
            BookingNoticeKind.itemUnavailable,
            name: context.nameOf(item.ref),
          ),
        );
        continue;
      }
      final available = {
        for (final a in availableAddons(catalog, item.ref)) a.id,
      };
      if (available.containsAll(item.addonIds)) {
        kept.add(item);
        continue;
      }
      final removed = item.addonIds.where((id) => !available.contains(id));
      if (removed.any(originalIds.contains)) lostOriginalAddon = true;
      kept.add(
        SelectedItem(item.ref, item.addonIds.where(available.contains).toSet()),
      );
    }
    if (lostOriginalAddon) {
      notices.add(const BookingNotice(BookingNoticeKind.editAddonsUnavailable));
    }
    items = kept;
  }

  if (start != null && context._scheduleKnown) {
    final slot = context.slotAt(start);
    final duration = context.durationOfSelection(items);
    if (slot == null) {
      start = null;
      notices.add(const BookingNotice(BookingNoticeKind.slotGone));
    } else if (duration != null && !fits(duration, slot)) {
      start = null;
      notices.add(const BookingNotice(BookingNoticeKind.slotNoLongerFits));
    }
  }

  return (
    selection: BookingSelection(day: day, start: start, items: items),
    notices: notices,
  );
}

/// Lo que falta para poder agendar (RF-24). [recipient], para quién, solo
/// en la reserva de la admin (spec 007, RF-17).
enum BookingPart { recipient, slot, item }

/// Lo que falta en [selection]. Con [admin], también para quién: falta si
/// no hay [recipient] o si es una persona sin cuenta con errores (spec 007,
/// RF-9, RF-17).
Set<BookingPart> missingParts(
  BookingSelection selection, {
  bool admin = false,
  Recipient? recipient,
}) => {
  if (admin &&
      (recipient == null ||
          (recipient is GuestRecipient && guestErrors(recipient).isNotEmpty)))
    BookingPart.recipient,
  if (selection.start == null) BookingPart.slot,
  if (selection.items.isEmpty) BookingPart.item,
};

/// La selección al abrir la edición de [original] (spec 006, RF-4 a RF-6):
/// su día, su hora y todos sus servicios y combos con sus adicionales, en
/// su orden (spec 014). Lo que ya no está disponible se quita y se avisa; si
/// el catálogo aún carga, lo hace [reconcile] cuando llega.
BookingUpdate selectionOf(EditOriginal original, BookingContext context) =>
    reconcile(
      BookingSelection(
        day: salonDay(original.start),
        start: original.start,
        items: [
          for (final booked in original.bookedItems)
            SelectedItem(BookableRef(booked.kind, booked.id), {
              for (final addon in booked.addons) addon.id,
            }),
        ],
      ),
      context,
    );

/// "Reservar cita" en el detalle de [ref] con la edición abierta (spec 006,
/// RF-27 a RF-30; spec 014, D-5):
/// - ya elegido: sin cambios, con sus adicionales;
/// - no disponible: sin cambios, y avisa (RF-30);
/// - con él la duración total no cabe en la hora elegida (sin contar el
///   propio turno): sin cambios, y avisa con su nombre, la duración total y
///   los minutos libres (RF-29);
/// - si cabe, o no hay hora: lo añade al final y avisa con el antes y el
///   después (RF-28).
///
/// `null` si aún no se puede decidir: el catálogo carga o, con hora, aún no
/// se conocen el calendario y los turnos ocupados. Quien la llama la vuelve
/// a pedir cuando lleguen.
BookingUpdate? requestItemInEdit(
  BookingSelection selection,
  BookingContext context,
  BookableRef ref,
) {
  if (selection.contains(ref)) return _unchanged(selection);
  final catalog = context.catalog;
  if (catalog == null) return null;
  final bookable = findBookable(catalog, ref);
  if (bookable == null) {
    return _unchanged(
      selection,
      const BookingNotice(BookingNoticeKind.itemUnavailable),
    );
  }
  final items = [...selection.items, SelectedItem(ref)];
  final start = selection.start;
  if (start != null) {
    if (!context._scheduleKnown) return null;
    final slot = context.slotAt(start);
    final total = context.durationOfSelection(items)!;
    if (slot == null || !fits(total, slot)) {
      return _unchanged(
        selection,
        BookingNotice(
          BookingNoticeKind.editItemDoesNotFit,
          name: bookable.name,
          minutes: total,
          freeMinutes: slot?.coverageMinutes ?? 0,
        ),
      );
    }
  }
  final next = selection._with(start: start, items: items);
  return _unchanged(
    next,
    BookingNotice(
      BookingNoticeKind.editItemChanged,
      before: draftOfSelection(selection, catalog),
      after: draftOfSelection(next, catalog),
    ),
  );
}
