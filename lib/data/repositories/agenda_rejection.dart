// Sin imports: la lógica pura de informes de errores (spec 015) lo usa
// sin cargar Firebase. `agenda_functions.dart` lo reexporta.

/// Por qué el servidor no escribió en la agenda (spec 012, plan § 6). La
/// app traduce cada motivo al aviso que ya da su propia comprobación.
enum AgendaRejection {
  /// Otro turno ocupa esa hora (RF-1 a RF-3).
  slotTaken,

  /// Un cierre o una fecha bloqueada (RF-4).
  closed,

  /// Fuera del horario o de la rejilla de horas (RF-9).
  outsideHours,

  /// Fuera de la ventana de reserva (RF-10).
  outsideWindow,

  /// La hora ya pasó.
  past,

  /// El servicio no cabe hasta el siguiente turno o el cierre (RF-9, RF-11).
  doesNotFit,

  /// La clienta ya tiene un turno activo (RF-6, RF-8).
  alreadyActive,

  /// La persona de la admin ya tiene un turno activo (RF-6, RF-7).
  personActive,

  /// La clienta destinataria está bloqueada.
  recipientBlocked,

  /// El servicio, el combo o un adicional ya no se ofrece (RF-12).
  itemUnavailable,

  /// Cambió el nombre, el precio o la duración en la lista (RF-12).
  itemChanged,

  /// La edición encontró el turno cancelado, terminado o borrado.
  notActive,

  /// Alguien cambió el turno desde que se abrió la edición.
  changed,

  /// El turno ya no se puede editar (margen, bloqueo u otra dueña).
  notEditable,

  /// La clienta está bloqueada.
  blocked,

  /// El cierre pisa turnos activos: sus ids en `conflictIds` (RF-5).
  conflicts,

  /// Los datos no tienen la forma que espera el servidor.
  invalid,

  /// Sin ficha, o sin ser la admin.
  notAllowed,

  /// Sin conexión u otro fallo: se puede reintentar (RF-17).
  failed,
}
