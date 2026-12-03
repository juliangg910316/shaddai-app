import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/closure_model.dart';
import 'package:shaddai/data/models/deposit_model.dart';
import 'package:shaddai/data/models/payment_settings_model.dart';
import 'package:shaddai/data/models/user_model.dart';
import 'package:shaddai/data/repositories/agenda_functions.dart';
import 'package:shaddai/features/auth/providers/auth_provider.dart';
import 'package:shaddai/features/booking/logic/bookable_catalog.dart';
import 'package:shaddai/features/booking/logic/deposit.dart';
import 'package:shaddai/features/booking/logic/whatsapp.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';

import 'fake_auth.dart';
import 'fake_booking.dart';
import 'fake_config.dart';

/// Una llamada a reservar o editar.
typedef AgendaCall = ({
  String id,
  DateTime start,
  List<BookedServiceModel> items,
  AppointmentModel? expected,
  AgendaRecipient? recipient,
});

/// Las funciones de la agenda en memoria (spec 012): nunca llaman al
/// servidor. Los helpers de los tests la ponen por defecto.
///
/// Registra cada llamada ([books], [edits], [closures]). Con [booking] y
/// [config], guarda en ellos lo que escribiría la función, para que los
/// turnos y cierres lleguen en vivo como en la app: la clienta ([caller])
/// reserva a su nombre esperando confirmación; la admin, confirmado y
/// marcado para la persona elegida (sus fichas en [users]). Con [rejection],
/// responde con ese rechazo (y [conflictIds]) sin guardar nada; con [error],
/// lanza; con [latency], tarda.
///
/// La seña (spec 014, T9), con las mismas funciones puras que el servidor:
/// al reservar, con `payment` de [config] y la marca de [caller]; al
/// editar (la clienta), con la seña guardada del turno. La admin no la toca.
/// Responde con la seña que pide el guardado, como la función.
///
/// [FakeAgendaFunctions.linked], la que ponen los helpers, lee en cada
/// llamada los repositorios falsos, la sesión y el reloj del test: lo que
/// guarda llega a quien escucha, y los errores de guardado de los
/// repositorios falsos (`saveError`, `updateError`) siguen fallando igual.
class FakeAgendaFunctions implements AgendaFunctions {
  FakeAgendaFunctions({
    FakeBookingRepository? booking,
    FakeConfigRepository? config,
    UserModel? caller,
    Map<String, UserModel> users = const {},
    DateTime Function()? clock,
  }) : _booking = (() => booking),
       _config = (() => config),
       _caller = (() => caller),
       _user = ((uid) => users[uid]),
       _clock = clock ?? DateTime.now;

  /// Unida a los providers de [ref]: `bookingRepositoryProvider`,
  /// `configRepositoryProvider`, `currentUserProvider`, `clockProvider` y,
  /// para las fichas de las personas de la admin, la `FakeUserRepository`
  /// de `userRepositoryProvider` (sin contar como lectura del test).
  FakeAgendaFunctions.linked(Ref ref)
    : _booking = (() => _tryRead(() => ref.read(bookingRepositoryProvider))),
      _config = (() => _tryRead(() => ref.read(configRepositoryProvider))),
      _caller = (() => _tryRead(() => ref.read(currentUserProvider).value)),
      _user = ((uid) {
        final repository = _tryRead<FakeUserRepository>(
          () => ref.read(userRepositoryProvider),
        );
        if (repository == null) return null;
        for (final user in repository.serverUsers ?? repository.users) {
          if (user.uid == uid) return user;
        }
        return null;
      }),
      _clock = (() => ref.read(clockProvider)());

  /// Lo que hay en el provider si es un doble; nada si no lo es o si leerlo
  /// tocaría Firebase.
  static T? _tryRead<T>(Object? Function() read) {
    try {
      final value = read();
      return value is T ? value : null;
    } catch (_) {
      return null;
    }
  }

  final FakeBookingRepository? Function() _booking;
  final FakeConfigRepository? Function() _config;
  final UserModel? Function() _caller;
  final UserModel? Function(String uid) _user;
  final DateTime Function() _clock;

  FakeBookingRepository? get booking => _booking();
  FakeConfigRepository? get config => _config();
  UserModel? get caller => _caller();

  AgendaRejection? rejection;
  List<String> conflictIds = const [];
  Object? error;
  Duration? latency;

  /// Se ejecuta en cada llamada antes de responder: lo que pasa en el
  /// servidor entre la comprobación de la app y la función.
  void Function()? beforeAnswer;

  final books = <AgendaCall>[];
  final edits = <AgendaCall>[];
  final closures = <({DateTime start, DateTime end})>[];

  @override
  Duration get timeout => const Duration(seconds: 15);

  bool get _admin => caller?.role == 'admin';

  PaymentSettingsModel get _payment =>
      config?.payment ?? const PaymentSettingsModel();

  /// Lo que responde antes de guardar: el error, el rechazo o nada.
  Future<AgendaWriteResult?> _answer() async {
    final wait = latency;
    if (wait != null) await Future<void>.delayed(wait);
    beforeAnswer?.call();
    final thrown = error;
    if (thrown != null) throw thrown;
    final rejected = rejection;
    if (rejected == null) return null;
    return AgendaWriteResult.rejected(rejected, conflictIds: conflictIds);
  }

  /// La persona del turno, como la escribe la función.
  AppointmentPerson? _person(AgendaRecipient? recipient) => switch (recipient) {
    null => null,
    AgendaAccountRecipient(:final clientId) => (
      clientId: clientId,
      clientName: _user(clientId)?.displayName ?? '',
      clientPhone: _user(clientId)?.phoneNumber ?? '',
      clientPhotoUrl: _user(clientId)?.photoUrl,
    ),
    AgendaGuestRecipient(:final name, :final phone) => (
      clientId: null,
      clientName: name.trim(),
      clientPhone: phone.trim(),
      clientPhotoUrl: null,
    ),
  };

  @override
  Future<AgendaWriteResult> book({
    required String id,
    required DateTime start,
    required List<BookedServiceModel> items,
    AgendaRecipient? recipient,
  }) async {
    books.add((
      id: id,
      start: start,
      items: items,
      expected: null,
      recipient: recipient,
    ));
    final answer = await _answer();
    if (answer != null) return answer;
    final deposit = newDeposit(
      admin: _admin,
      clientRequired: caller?.depositRequired ?? true,
      settings: _payment,
      totalCents: totalOfItems(items).cents,
    );
    final repository = booking;
    if (repository != null) {
      final person =
          _person(recipient) ??
          (
            clientId: caller?.uid,
            clientName: caller?.displayName ?? '',
            clientPhone: caller?.phoneNumber ?? '',
            clientPhotoUrl: caller?.photoUrl,
          );
      await repository.createAppointment(
        AppointmentModel(
          id: id,
          clientId: person.clientId,
          clientName: person.clientName,
          clientPhone: person.clientPhone,
          clientPhotoUrl: person.clientPhotoUrl,
          startTime: start,
          endTime: start.add(Duration(minutes: durationOfItems(items))),
          status: _admin ? 'confirmed' : 'waiting_confirmation',
          createdAt: _clock(),
          createdByAdmin: _admin,
          bookedItems: items,
          deposit: deposit,
        ),
      );
    }
    return AgendaWriteResult.ok(id, deposit: deposit);
  }

  @override
  Future<AgendaWriteResult> edit({
    required String id,
    required DateTime start,
    required List<BookedServiceModel> items,
    required AppointmentModel expected,
    AgendaRecipient? recipient,
  }) async {
    edits.add((
      id: id,
      start: start,
      items: items,
      expected: expected,
      recipient: recipient,
    ));
    final answer = await _answer();
    if (answer != null) return answer;
    final repository = booking;
    if (repository == null) return AgendaWriteResult.ok(id);

    bool same(AppointmentModel? current) =>
        current != null &&
        current.startTime == expected.startTime &&
        current.endTime == expected.endTime &&
        current.status == expected.status &&
        sameBookedItems(current.bookedItems, expected.bookedItems);
    final end = start.add(Duration(minutes: durationOfItems(items)));
    final person = _person(recipient);
    final change = _admin
        ? null
        : editDeposit(
            current: repository.appointmentById(id)?.deposit,
            newTotalCents: totalOfItems(items).cents,
            pixReady: _payment.pixReady,
          );
    // Como el servidor (`personChanged`): con cuenta, si es otra; sin
    // cuenta, si el turno tenía cuenta, otro nombre u otro WhatsApp.
    final changedPerson = switch (recipient) {
      null => false,
      AgendaAccountRecipient(:final clientId) => clientId != expected.clientId,
      AgendaGuestRecipient(:final name, :final phone) =>
        expected.clientId != null ||
            expected.clientName.trim() != name.trim() ||
            !sameWhatsApp(expected.clientPhone, phone),
    };
    final saved = _admin
        ? await repository.updateAppointmentByAdmin(
            id: id,
            expected: same,
            start: start,
            end: end,
            items: items,
            person: changedPerson ? person : null,
          )
        : await repository.updateEditedAppointment(
            id: id,
            expected: same,
            start: start,
            end: end,
            items: items,
            deposit: change != null && change.chargeCents > 0
                ? change.deposit
                : null,
          );
    if (!saved) {
      return const AgendaWriteResult.rejected(AgendaRejection.changed);
    }
    return AgendaWriteResult.ok(
      id,
      deposit: change == null
          ? null
          : DepositModel(
              percent: change.deposit.percent,
              cents: change.deposit.cents,
              dueCents: change.chargeCents,
            ),
    );
  }

  @override
  Future<AgendaWriteResult> saveClosure({
    required DateTime start,
    required DateTime end,
  }) async {
    closures.add((start: start, end: end));
    final answer = await _answer();
    if (answer != null) return answer;
    final id = 'cierre-${closures.length}';
    await config?.createClosure(ClosureModel(id: id, start: start, end: end));
    return AgendaWriteResult.ok(id);
  }
}
