import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import '../../core/errors/error_reporting_logic.dart';
import '../error_reporter.dart';
import '../models/appointment_model.dart';
import '../models/booked_service_model.dart';
import '../models/deposit_model.dart';
import 'agenda_rejection.dart';

export 'agenda_rejection.dart';

const _reasons = {
  'slot_taken': AgendaRejection.slotTaken,
  'closed': AgendaRejection.closed,
  'outside_hours': AgendaRejection.outsideHours,
  'outside_window': AgendaRejection.outsideWindow,
  'past': AgendaRejection.past,
  'does_not_fit': AgendaRejection.doesNotFit,
  'already_active': AgendaRejection.alreadyActive,
  'person_active': AgendaRejection.personActive,
  'recipient_blocked': AgendaRejection.recipientBlocked,
  'item_unavailable': AgendaRejection.itemUnavailable,
  'item_changed': AgendaRejection.itemChanged,
  'not_active': AgendaRejection.notActive,
  'changed': AgendaRejection.changed,
  'not_editable': AgendaRejection.notEditable,
  'blocked': AgendaRejection.blocked,
  'conflicts': AgendaRejection.conflicts,
  'invalid': AgendaRejection.invalid,
};

/// Lo que respondió una función de la agenda.
class AgendaWriteResult {
  const AgendaWriteResult.ok(String this.id, {this.deposit})
    : rejection = null,
      conflictIds = const [];

  const AgendaWriteResult.rejected(
    AgendaRejection this.rejection, {
    this.conflictIds = const [],
  }) : id = null,
       deposit = null;

  /// El id del turno o del cierre guardado.
  final String? id;

  /// Por qué no se guardó; `null` si se guardó.
  final AgendaRejection? rejection;

  /// Con [AgendaRejection.conflicts], los turnos que pisa el cierre.
  final List<String> conflictIds;

  /// La seña que pide este guardado (spec 014, D-4, D-8): `dueCents` es la
  /// seña entera al reservar y la diferencia, o 0, al editar. `null` si el
  /// turno no tiene seña, si escribe la admin o si el servidor es antiguo.
  final DepositModel? deposit;

  bool get isOk => rejection == null;
}

/// Para quién reserva la admin (spec 007).
sealed class AgendaRecipient {
  const AgendaRecipient();

  Map<String, Object?> toMap();
}

/// Una clienta con cuenta: el servidor lee su ficha.
class AgendaAccountRecipient extends AgendaRecipient {
  const AgendaAccountRecipient(this.clientId);

  final String clientId;

  @override
  Map<String, Object?> toMap() => {'clientId': clientId};
}

/// Una persona sin cuenta.
class AgendaGuestRecipient extends AgendaRecipient {
  const AgendaGuestRecipient({required this.name, required this.phone});

  final String name;
  final String phone;

  @override
  Map<String, Object?> toMap() => {'name': name, 'phone': phone};
}

/// Escribe en la agenda llamando a las funciones del servidor (spec 012,
/// plan D-1): turnos y cierres solo se crean y editan así. Las fechas
/// viajan como texto ISO 8601 en UTC. No toca Firestore.
class AgendaFunctions {
  AgendaFunctions({
    FirebaseFunctions? functions,
    this.timeout = const Duration(seconds: 15),
    ErrorReporter errorReporter = const DebugErrorReporter(),
  }) : _functions =
           functions ??
           FirebaseFunctions.instanceFor(region: 'southamerica-east1'),
       _reporter = errorReporter;

  final FirebaseFunctions _functions;

  /// Registra los fallos, no los rechazos del negocio (spec 015, RF-4).
  final ErrorReporter _reporter;

  /// Tiempo máximo de cada llamada, como el de guardar hasta ahora.
  final Duration timeout;

  static String _instant(DateTime time) => time.toUtc().toIso8601String();

  /// Lo elegido (spec 014): cada servicio o combo con sus adicionales, que
  /// salen de su copia, y la copia de cada uno, en el orden de [items].
  static Map<String, Object?> _selection(
    String id,
    DateTime start,
    List<BookedServiceModel> items,
  ) => {
    'id': id,
    'start': _instant(start),
    'items': [
      for (final booked in items)
        {
          'kind': booked.kind.name,
          'id': booked.id,
          'addonIds': [for (final addon in booked.addons) addon.id],
        },
    ],
    'booked': [for (final booked in items) booked.toMap()],
  };

  /// Reserva el turno [id] con [items] (spec 005 y 014; la admin, con
  /// [recipient], spec 007).
  Future<AgendaWriteResult> book({
    required String id,
    required DateTime start,
    required List<BookedServiceModel> items,
    AgendaRecipient? recipient,
  }) => _call('bookAppointment', {
    ..._selection(id, start, items),
    'recipient': ?recipient?.toMap(),
  });

  /// Edita el turno [id], que tenía [expected] al abrir la edición (spec
  /// 006 y 008). La admin pasa [recipient] con la persona elegida.
  Future<AgendaWriteResult> edit({
    required String id,
    required DateTime start,
    required List<BookedServiceModel> items,
    required AppointmentModel expected,
    AgendaRecipient? recipient,
  }) => _call('editAppointment', {
    ..._selection(id, start, items),
    'expected': {
      'startTime': _instant(expected.startTime),
      'endTime': _instant(expected.endTime),
      'status': expected.status,
      'bookedItems': [
        for (final booked in expected.bookedItems) booked.toMap(),
      ],
      'clientId': expected.clientId,
      'clientName': expected.clientName,
      'clientPhone': expected.clientPhone,
      'clientPhotoUrl': expected.clientPhotoUrl,
      'createdByAdmin': expected.createdByAdmin,
    },
    'recipient': ?recipient?.toMap(),
  });

  /// Guarda un cierre de [start] a [end] (spec 008).
  Future<AgendaWriteResult> saveClosure({
    required DateTime start,
    required DateTime end,
  }) => _call('saveClosure', {'start': _instant(start), 'end': _instant(end)});

  /// Llama a [name]. Un rechazo o un fallo llegan como resultado; si no
  /// responde a tiempo, lanza `TimeoutException`.
  Future<AgendaWriteResult> _call(
    String name,
    Map<String, Object?> data,
  ) async {
    try {
      final result = await _functions
          .httpsCallable(name, options: HttpsCallableOptions(timeout: timeout))
          .call<Object?>(data)
          .timeout(timeout);
      final response = result.data;
      final id = response is Map ? response['id'] : null;
      return AgendaWriteResult.ok(
        id is String ? id : '',
        deposit: response is Map
            ? DepositModel.fromMap(response['deposit'])
            : null,
      );
    } on TimeoutException {
      rethrow;
    } on FirebaseFunctionsException catch (error, stack) {
      if (error.code == 'deadline-exceeded') {
        debugPrint('Error en $name: ${error.code}');
        throw TimeoutException('$name no respondió', timeout);
      }
      final result = _rejection(error);
      final rejection = result.rejection;
      if (rejection != null && isUnexpectedAgendaRejection(rejection)) {
        _reporter.record(error, stack, reason: 'Error en $name');
      } else {
        // Un rechazo del negocio: solo en la consola (RF-4).
        debugPrint('Error en $name: ${error.code} ${error.message}');
      }
      return result;
    } catch (error, stack) {
      _reporter.record(error, stack, reason: 'Error en $name');
      return const AgendaWriteResult.rejected(AgendaRejection.failed);
    }
  }

  static AgendaWriteResult _rejection(FirebaseFunctionsException error) {
    final details = error.details;
    final reason = details is Map ? details['reason'] : null;
    switch (error.code) {
      case 'permission-denied':
        return const AgendaWriteResult.rejected(AgendaRejection.notAllowed);
      case 'invalid-argument':
        return const AgendaWriteResult.rejected(AgendaRejection.invalid);
      case 'failed-precondition':
        final rejection = _reasons[reason];
        if (rejection == null) break;
        final ids = details is Map ? details['ids'] : null;
        return AgendaWriteResult.rejected(
          rejection,
          conflictIds: [
            if (ids is List)
              for (final id in ids)
                if (id is String) id,
          ],
        );
    }
    return const AgendaWriteResult.rejected(AgendaRejection.failed);
  }
}
