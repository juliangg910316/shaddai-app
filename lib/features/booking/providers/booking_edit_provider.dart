import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/deposit_model.dart';
import '../../../data/repositories/agenda_functions.dart';
import '../../services/providers/price_list_provider.dart';
import '../logic/bookable_catalog.dart';
import '../logic/booking_edit.dart';
import '../logic/booking_rules.dart';
import '../logic/deposit.dart';
import '../logic/salon_time.dart';
import '../../../core/errors/error_reporting.dart';
import 'agenda_functions_provider.dart';
import 'booking_provider.dart';

export 'booking_provider.dart' show EditTargetController, editTargetProvider;

/// Qué se ve bajo el turno activo (spec 006, RF-1 a RF-3, RF-22): el botón
/// "Editar turno", el aviso de que ya no se puede cambiar, el del error del
/// calendario o, si está bloqueada, nada más que su aviso. `null` sin turno
/// activo. Cambia en vivo con la ficha, el calendario y "ahora".
final editAvailabilityProvider = Provider<EditAvailability?>((ref) {
  final screen = ref.watch(bookingScreenProvider);
  final (appointment, isBlocked) = switch (screen) {
    BookingScreenActive(:final appointment, :final isBlocked) => (
      appointment,
      isBlocked,
    ),
    BookingScreenEditing(:final appointment) => (appointment, false),
    _ => (null, false),
  };
  if (appointment == null) return null;
  final settings = ref.watch(calendarSettingsProvider);
  final now =
      ref.watch(salonNowProvider).value ?? toSalon(ref.read(clockProvider)());
  return editAvailability(
    isBlocked: isBlocked,
    settingsError: settings.hasError,
    marginMinutes: settings.value?.editMarginMinutes,
    start: appointment.startTime,
    now: fromSalon(now),
  );
});

/// Cómo terminó "Guardar cambios" (RF-12 a RF-17).
enum EditSaveOutcome {
  ok,
  slotTaken,
  doesNotFit,
  notEditable,
  notActive,
  changed,

  /// Lo reservado ya no está en la lista de precios (spec 012, RF-12).
  itemUnavailable,

  /// Lo reservado cambió en la lista de precios (spec 012, RF-12).
  itemChanged,
  failed,
}

/// Lo que da "Guardar cambios" cuando el servidor responde [rejection]
/// (`null`: guardado; spec 012, plan § 6). Las reglas de horas se avisan
/// como hora ocupada, igual que la comprobación de la app.
EditSaveOutcome editOutcomeOf(AgendaRejection? rejection) =>
    switch (rejection) {
      null => EditSaveOutcome.ok,
      AgendaRejection.slotTaken ||
      AgendaRejection.closed ||
      AgendaRejection.outsideHours ||
      AgendaRejection.outsideWindow ||
      AgendaRejection.past => EditSaveOutcome.slotTaken,
      AgendaRejection.doesNotFit => EditSaveOutcome.doesNotFit,
      AgendaRejection.notEditable => EditSaveOutcome.notEditable,
      AgendaRejection.notActive => EditSaveOutcome.notActive,
      AgendaRejection.changed => EditSaveOutcome.changed,
      AgendaRejection.itemUnavailable => EditSaveOutcome.itemUnavailable,
      AgendaRejection.itemChanged => EditSaveOutcome.itemChanged,
      _ => EditSaveOutcome.failed,
    };

/// El resultado de guardar la edición. Con [EditSaveOutcome.ok], [changes]
/// son los valores que cambiaron (vacío si no cambió nada, RF-17) y
/// [payment], los datos de pago si la seña subió (spec 014, RF-22, RF-23).
class EditSaveResult {
  const EditSaveResult(this.outcome, [this.changes = const {}, this.payment]);

  final EditSaveOutcome outcome;
  final Set<EditField> changes;
  final DepositPaymentData? payment;
}

/// Guarda la edición del turno tras comprobarla en el servidor (plan D-5).
class BookingEditor {
  BookingEditor(this._ref);

  final Ref _ref;

  /// Comprueba y guarda lo elegido. Con la hora ocupada o sin sitio, quita la
  /// hora y conserva lo demás (RF-14). Si el turno ya no es editable, no
  /// está activo o cambió, termina la edición (RF-15), igual que al guardar.
  /// Si falla, no toca nada para poder reintentar (RF-16).
  Future<EditSaveResult> save() async {
    const failed = EditSaveResult(EditSaveOutcome.failed);
    final original = _ref.read(editTargetProvider);
    final selection = _ref.read(bookingSelectionProvider).selection;
    final start = selection.start;
    final settings = _ref.read(calendarSettingsProvider).value;
    final catalog = switch (_ref.read(bookableCatalogProvider)) {
      PriceViewReady(:final value) => value,
      _ => null,
    };
    // La copia de cada servicio elegido, en su orden (spec 014, RF-12).
    final items = selection.items.isEmpty || catalog == null
        ? null
        : snapshotsOf(catalog, selection.items);
    if (original == null ||
        start == null ||
        items == null ||
        settings == null) {
      return failed;
    }

    final repository = _ref.read(bookingRepositoryProvider);
    final selector = _ref.read(bookingSelectionProvider.notifier);
    final target = _ref.read(editTargetProvider.notifier);
    final day = salonDay(start);
    final EditSaveOutcome outcome;
    DepositModel? deposit;
    try {
      final data = await repository.fetchEditCheck(
        appointmentId: original.id,
        from: fromSalon(day),
        to: fromSalon(day.add(const Duration(days: 1))),
      );
      final closures = await fetchClosureRanges(_ref, day);
      final check = checkEditBeforeSave(
        original: original,
        current: data.appointment,
        start: start,
        durationMinutes: durationOfItems(items),
        settings: settings,
        busy: [
          for (final slot in data.busy)
            if (slot.id != original.id)
              (start: toSalon(slot.start), end: toSalon(slot.end)),
        ],
        closures: closures,
        nowSalon: toSalon(_ref.read(clockProvider)()),
        marginMinutes: settings.editMarginMinutes,
      );
      if (check != EditCheck.ok) {
        outcome = switch (check) {
          EditCheck.slotTaken => EditSaveOutcome.slotTaken,
          EditCheck.doesNotFit => EditSaveOutcome.doesNotFit,
          EditCheck.notEditable => EditSaveOutcome.notEditable,
          EditCheck.notActive => EditSaveOutcome.notActive,
          EditCheck.changed || EditCheck.ok => EditSaveOutcome.changed,
        };
      } else {
        // Guarda el servidor, con lo que tenía el turno al comprobarlo, que
        // es lo que se abrió (spec 012, D-1).
        final agenda = _ref.read(agendaFunctionsProvider);
        final saved = await agenda
            .edit(
              id: original.id,
              start: fromSalon(start),
              items: items,
              expected: data.appointment!,
            )
            .timeout(agenda.timeout);
        outcome = editOutcomeOf(saved.rejection);
        // Lo que pide el servidor: la diferencia si la seña subió (RF-22).
        deposit = saved.deposit;
      }
    } catch (error, stack) {
      _ref
          .read(errorReporterProvider)
          .record(
            error,
            stack,
            reason: 'No se pudo guardar la edición del turno',
          );
      return failed;
    }

    switch (outcome) {
      case EditSaveOutcome.slotTaken || EditSaveOutcome.doesNotFit:
        selector.dropSlot();
      case EditSaveOutcome.ok:
        final changes = changedFields(
          draftOfOriginal(original),
          draftOfSelection(selection, catalog!)!,
        );
        target.end();
        final payment = paymentAfterSave(
          deposit: deposit,
          settings: _ref.read(paymentSettingsProvider).value,
          appointmentId: original.id,
          start: fromSalon(start),
          end: fromSalon(start).add(Duration(minutes: durationOfItems(items))),
          items: items,
          difference: true,
        );
        return EditSaveResult(outcome, changes, payment);
      case EditSaveOutcome.notEditable ||
          EditSaveOutcome.notActive ||
          EditSaveOutcome.changed:
        target.end();
      case EditSaveOutcome.itemUnavailable ||
          EditSaveOutcome.itemChanged ||
          EditSaveOutcome.failed:
        break;
    }
    return EditSaveResult(outcome);
  }
}

final bookingEditSaveProvider = Provider(BookingEditor.new);
