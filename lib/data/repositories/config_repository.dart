import 'package:cloud_firestore/cloud_firestore.dart';

import '../firestore_dates.dart';
import '../models/calendar_settings_model.dart';
import '../models/closure_model.dart';
import '../models/payment_settings_model.dart';
import '../../core/update/update_logic.dart';

/// El calendario del salón (`settings/calendar`) y sus cierres (`closures`,
/// spec 008, plan § 2, D-9).
class ConfigRepository {
  final FirebaseFirestore _firestore;

  /// Tiempo máximo para guardar o borrar, como los turnos.
  final Duration saveTimeout;

  ConfigRepository({
    FirebaseFirestore? firestore,
    this.saveTimeout = const Duration(seconds: 15),
  }) : _firestore = firestore ?? FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> get _calendar =>
      _firestore.collection('settings').doc('calendar');

  /// Datos de la app publicada: la versión mínima (spec 013, plan § 5).
  DocumentReference<Map<String, dynamic>> get _app =>
      _firestore.collection('settings').doc('app');

  /// La seña y los datos de Pix (spec 014, plan § 2.3).
  DocumentReference<Map<String, dynamic>> get _payment =>
      _firestore.collection('settings').doc('payment');

  CollectionReference<Map<String, dynamic>> get _closures =>
      _firestore.collection('closures');

  /// La versión mínima de la app (spec 013, RF-9, D-1). `null` si no hay
  /// documento ni campo válido, o si no se puede leer (RF-10). Sin conexión,
  /// Firestore responde con la caché si la tiene.
  Future<int?> fetchMinBuild() async {
    try {
      final doc = await _app.get().timeout(const Duration(seconds: 10));
      return parseMinBuild(doc.data()?['minBuild']);
    } catch (_) {
      return null;
    }
  }

  Stream<CalendarSettingsModel> getCalendarSettings() {
    return _calendar.snapshots().map((doc) {
      if (doc.exists && doc.data() != null) {
        return CalendarSettingsModel.fromMap(doc.data()!);
      }
      // Sin documento, el horario por defecto.
      return CalendarSettingsModel.defaultSettings();
    });
  }

  /// Guarda el horario semanal. Con `merge`, no toca el margen ni las fechas
  /// bloqueadas, que `toMap` no escribe (spec 008, RF-41, D-6).
  Future<void> updateSettings(CalendarSettingsModel settings) async {
    await _calendar.set(settings.toMap(), SetOptions(merge: true));
  }

  /// Guarda solo el margen de edición, como entero (spec 008, RF-38).
  Future<void> updateEditMargin(int minutes) => _calendar
      .set({'editMarginMinutes': minutes}, SetOptions(merge: true))
      .timeout(saveTimeout);

  /// Quita la fecha bloqueada existente [key] (`yyyy-MM-dd`), sin tocar las
  /// demás (spec 008, RF-8).
  Future<void> removeBlockedDate(String key) => _calendar
      .update({
        'blockedDates': FieldValue.arrayRemove([key]),
      })
      .timeout(saveTimeout);

  /// La seña y los datos de Pix en vivo (spec 014, RF-14, RF-26 a RF-28).
  /// Sin documento, los valores por defecto (30 %, sin Pix).
  Stream<PaymentSettingsModel> watchPaymentSettings() => _payment
      .snapshots()
      .map((doc) => PaymentSettingsModel.fromMap(doc.data() ?? const {}));

  /// Guarda la seña y los datos de Pix de la admin (spec 014, RF-26, RF-27).
  Future<void> updatePaymentSettings(PaymentSettingsModel settings) => _payment
      .set(settings.toMap(), SetOptions(merge: true))
      .timeout(saveTimeout);

  Query<Map<String, dynamic>> _endingFrom(DateTime from) =>
      _closures.where('end', isGreaterThanOrEqualTo: Timestamp.fromDate(from));

  static List<ClosureModel> _read(QuerySnapshot<Map<String, dynamic>> s) => [
    for (final doc in s.docs)
      ?ClosureModel.fromMap(decodeDates(doc.data()), doc.id),
  ];

  /// Los cierres que terminan en [from] o después, en vivo (spec 008, RF-1,
  /// RF-9, RF-12, RF-15). Un solo campo filtrado: sin índice compuesto.
  Stream<List<ClosureModel>> watchClosures(DateTime from) =>
      _endingFrom(from).snapshots().map(_read);

  /// Lee **del servidor** los cierres que terminan en [from] o después, para
  /// comprobar un turno antes de guardarlo (spec 008, RF-12). Sin conexión
  /// falla, en lugar de responder con la caché.
  Future<List<ClosureModel>> fetchClosures(DateTime from) async => _read(
    await _endingFrom(from).get(const GetOptions(source: Source.server)),
  );

  /// Borra el cierre [id] (spec 008, RF-7).
  Future<void> deleteClosure(String id) =>
      _closures.doc(id).delete().timeout(saveTimeout);
}
