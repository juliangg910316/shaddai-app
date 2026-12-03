import 'booked_service_model.dart';
import 'deposit_model.dart';

/// Un turno (`appointments/{uuid}`). Las fechas son `DateTime`: el
/// repositorio las convierte desde y hacia `Timestamp`, para que el modelo no
/// importe Firebase (spec 005, plan D-6).
class AppointmentModel {
  final String id;

  /// La cuenta de la clienta, o `null` si es una persona sin cuenta que
  /// agendó la admin (spec 007, RF-19).
  final String? clientId;
  final String clientName;
  final String clientPhone;
  final String? clientPhotoUrl;
  final DateTime startTime;
  final DateTime endTime;
  final String status; // 'waiting_confirmation', 'confirmed', 'cancelled'
  final DateTime createdAt;

  /// Lo reservado, en el orden en que se eligió (spec 005, RF-27; spec 014,
  /// RF-10). Vacío en los turnos guardados antes de la spec 005 (RF-51).
  final List<BookedServiceModel> bookedItems;

  /// Si lo agendó la admin (spec 007, RF-19, RF-23).
  final bool createdByAdmin;

  /// Si lo canceló la clienta (`cancelledBy: 'client'`, spec 009, RF-18,
  /// RF-20). Sin el campo, un turno cancelado lo canceló el salón (plan D-1).
  final bool cancelledByClient;

  /// Si la cuenta de la clienta se eliminó (spec 009, RF-35, plan D-2). El
  /// turno conserva su nombre y su WhatsApp para la agenda de la admin.
  final bool accountDeleted;

  /// La seña, si el turno la tiene (spec 014, plan § 2.1, D-8). `null` en
  /// los turnos sin seña: antiguos, de la admin, de clientas con la seña
  /// desactivada o reservados con el porcentaje en 0 o sin datos de Pix.
  final DepositModel? deposit;

  AppointmentModel({
    required this.id,
    required this.clientId,
    required this.clientName,
    required this.clientPhone,
    this.clientPhotoUrl,
    required this.startTime,
    required this.endTime,
    required this.status,
    required this.createdAt,
    this.bookedItems = const [],
    this.createdByAdmin = false,
    this.cancelledByClient = false,
    this.accountDeleted = false,
    this.deposit,
  });

  /// El precio de todo lo reservado, en céntimos (spec 014, RF-4).
  int get totalCents =>
      bookedItems.fold(0, (total, item) => total + item.totalCents);

  /// La duración de todo lo reservado (spec 014, RF-4). Los adicionales no
  /// tienen duración (plan D-6).
  int get bookedMinutes =>
      bookedItems.fold(0, (total, item) => total + item.durationMinutes);

  /// Si el turno es de una clienta con cuenta (spec 007).
  bool get hasAccount => clientId != null;

  static final _epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  static DateTime _readDate(Object? value) =>
      value is DateTime ? value : _epoch;

  factory AppointmentModel.fromMap(Map<String, dynamic> data, String id) {
    return AppointmentModel(
      id: id,
      clientId: switch (data['clientId']) {
        final String id when id.isNotEmpty => id,
        _ => null,
      },
      clientName: data['clientName'] ?? '',
      clientPhone: data['clientPhone'] ?? '',
      clientPhotoUrl: data['clientPhotoUrl'],
      startTime: _readDate(data['startTime']),
      endTime: _readDate(data['endTime']),
      status: data['status'] ?? 'waiting_confirmation',
      createdAt: _readDate(data['createdAt']),
      bookedItems: readBookedItems(data),
      createdByAdmin: data['createdByAdmin'] == true,
      cancelledByClient: data['cancelledBy'] == 'client',
      accountDeleted: data['accountDeleted'] == true,
      deposit: DepositModel.fromMap(data['deposit']),
    );
  }

  /// Escribe `clientId` siempre, también `null`: las reglas comprueban
  /// `== null` en la persona sin cuenta (spec 007, plan D-3).
  ///
  /// No escribe `cancelledBy` ni `accountDeleted`: un turno nace sin ellos, y
  /// solo los escriben la cancelación de la clienta y el borrado de la cuenta
  /// (spec 009, plan § 3). La app no escribe turnos (spec 012): este mapa
  /// tiene la forma que guardan las funciones, con la lista `bookedItems` y
  /// sin el `booked` antiguo (spec 014, RF-10), y la seña si la tiene.
  Map<String, dynamic> toMap() {
    return {
      'clientId': clientId,
      'clientName': clientName,
      'clientPhone': clientPhone,
      'clientPhotoUrl': clientPhotoUrl,
      'startTime': startTime,
      'endTime': endTime,
      'status': status,
      'createdAt': createdAt,
      'createdByAdmin': createdByAdmin,
      if (bookedItems.isNotEmpty)
        'bookedItems': [for (final booked in bookedItems) booked.toMap()],
      'deposit': ?deposit?.toMap(),
    };
  }
}
