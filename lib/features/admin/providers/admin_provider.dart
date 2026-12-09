import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../../../data/models/appointment_model.dart';
import '../../../data/models/user_model.dart';
import '../../../data/models/calendar_settings_model.dart';
import '../../../data/models/payment_settings_model.dart';
import '../../../data/repositories/config_repository.dart';
import '../../auth/providers/auth_provider.dart';
import '../../booking/logic/salon_time.dart';
import '../../booking/providers/booking_provider.dart';
import '../logic/admin_agenda.dart';
import '../logic/admin_clients.dart';
import '../../../core/errors/error_reporting.dart';
import '../../../data/error_reporter.dart';

/// El día que muestra la agenda: un día del salón (`DateTime.utc` a las
/// 0:00 con la fecha de Curitiba). Empieza en hoy del salón (spec 010, RF-2,
/// plan D-1). Quien escriba una fecha local también vale: se lee con
/// [agendaDay].
final adminSelectedDateProvider = StateProvider<DateTime>(
  (ref) => agendaToday(toSalon(ref.read(clockProvider)())),
);

/// Hoy del salón; cambia solo a medianoche. Decide "Hoy" (spec 010, RF-3).
final adminTodayProvider = Provider<DateTime>((ref) {
  final clock = ref.watch(clockProvider);
  return ref.watch(
    salonNowProvider.select(
      (now) => agendaToday(now.value ?? toSalon(clock())),
    ),
  );
});

/// Los turnos del día de la agenda, de medianoche a medianoche del salón
/// (spec 010, RF-1).
final adminAppointmentsProvider = StreamProvider<List<AppointmentModel>>((ref) {
  final range = agendaRange(ref.watch(adminSelectedDateProvider));
  return ref
      .watch(bookingRepositoryProvider)
      .watchAppointmentsBetween(range.from, range.to);
});

final adminUsersProvider = StreamProvider<List<UserModel>>((ref) {
  return ref.watch(userRepositoryProvider).getAllUsers();
});

/// Las clientas para la lista del panel: sin admins y por nombre (spec 010,
/// RF-19, RF-20). Con error si no se pudieron cargar: el error manda
/// (MEMORY).
final adminClientsProvider = Provider<AsyncValue<List<UserModel>>>((ref) {
  final users = ref.watch(adminUsersProvider);
  if (users.hasError) return AsyncError(users.error!, users.stackTrace!);
  return users.whenData(clientsForAdmin);
});

class AdminController {
  final ConfigRepository _configRepo;

  AdminController(this._configRepo);

  Future<void> updateSettings(CalendarSettingsModel settings) async {
    await _configRepo.updateSettings(settings);
  }

  /// Guarda solo el margen de edición (spec 008, RF-38, RF-41).
  Future<void> updateEditMargin(int minutes) =>
      _configRepo.updateEditMargin(minutes);
}

final adminControllerProvider = Provider((ref) {
  return AdminController(ref.watch(configRepositoryProvider));
});

/// Guarda la seña y los datos de Pix de la admin (spec 014, RF-26, RF-27).
class AdminDepositSettingsController {
  AdminDepositSettingsController(
    this._configRepo, {
    ErrorReporter errorReporter = const DebugErrorReporter(),
  }) : _reporter = errorReporter;

  final ConfigRepository _configRepo;

  /// Registra los fallos al guardar (spec 015, RF-3).
  final ErrorReporter _reporter;

  /// Devuelve si se guardó; si no, lo deja en el registro.
  Future<bool> save(PaymentSettingsModel settings) async {
    try {
      await _configRepo.updatePaymentSettings(settings);
      return true;
    } catch (error, stack) {
      _reporter.record(error, stack, reason: 'No se pudo guardar la seña');
      return false;
    }
  }
}

final adminDepositSettingsControllerProvider = Provider(
  (ref) => AdminDepositSettingsController(
    ref.watch(configRepositoryProvider),
    errorReporter: ref.watch(errorReporterProvider),
  ),
);
