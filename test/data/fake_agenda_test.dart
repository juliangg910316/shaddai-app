import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/payment_settings_model.dart';
import 'package:shaddai/data/models/deposit_model.dart';
import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/data/models/user_model.dart';
import 'package:shaddai/data/repositories/agenda_functions.dart';

import '../helpers/fake_agenda.dart';
import '../helpers/fake_booking.dart';
import '../helpers/fake_config.dart';
import '../helpers/fake_session.dart';

const _mani = BookedServiceModel(
  kind: BookedKind.service,
  id: 'mani',
  name: BilingualText(es: 'Manicura', pt: 'Manicure'),
  priceCents: 3000,
  durationMinutes: 60,
);

final _admin = UserModel(
  uid: 'admin',
  email: 'admin@example.com',
  displayName: 'Beidis',
  role: 'admin',
);

final _bea = UserModel(
  uid: 'bea',
  email: 'bea@example.com',
  displayName: 'Bea',
  phoneNumber: '41888880000',
);

/// El doble de las funciones de la agenda que usan los tests de pantalla
/// (spec 012, T6): guarda lo que escribiría la función y puede rechazar.
void main() {
  final start = DateTime.utc(2026, 11, 24, 13);
  final now = DateTime.utc(2026, 11, 23, 13);

  test('la clienta: a su nombre, esperando confirmación', () async {
    final booking = FakeBookingRepository();
    final agenda = FakeAgendaFunctions(
      booking: booking,
      caller: testClient,
      clock: () => now,
    );
    final result = await agenda.book(
      id: 't1',
      start: start,
      items: const [_mani],
    );

    expect(result.isOk, isTrue);
    final saved = booking.created.single;
    expect(saved.clientId, testClient.uid);
    expect(saved.clientName, testClient.displayName);
    expect(saved.clientPhone, testClient.phoneNumber);
    expect(saved.status, 'waiting_confirmation');
    expect(saved.createdByAdmin, isFalse);
    expect(saved.endTime, start.add(const Duration(hours: 1)));
    expect(saved.createdAt, now);
    expect(booking.mine.single.id, 't1');
  });

  test('varios servicios (spec 014): escribe bookedItems y la duración '
      'total, como el servidor', () async {
    const combo = BookedServiceModel(
      kind: BookedKind.combo,
      id: 'c1',
      name: BilingualText(es: 'Manos y pies', pt: 'Mãos e pés'),
      priceCents: 6000,
      durationMinutes: 90,
    );
    final booking = FakeBookingRepository();
    final agenda = FakeAgendaFunctions(booking: booking, caller: testClient);
    await agenda.book(id: 't1', start: start, items: const [_mani, combo]);
    final saved = booking.created.single;
    expect(saved.bookedItems, const [_mani, combo]);
    expect(saved.endTime, start.add(const Duration(minutes: 150)));
    expect(agenda.books.single.items, const [_mani, combo]);

    final edited = await agenda.edit(
      id: 't1',
      start: start,
      items: const [combo],
      expected: saved,
    );
    expect(edited.isOk, isTrue);
    expect(booking.mine.single.bookedItems, const [combo]);
    expect(booking.mine.single.endTime, start.add(const Duration(minutes: 90)));
  });

  test('la admin: confirmado y marcado, para la persona elegida', () async {
    final booking = FakeBookingRepository();
    final agenda = FakeAgendaFunctions(
      booking: booking,
      caller: _admin,
      users: {'bea': _bea},
    );
    await agenda.book(
      id: 't1',
      start: start,
      items: const [_mani],
      recipient: const AgendaAccountRecipient('bea'),
    );
    await agenda.book(
      id: 't2',
      start: start,
      items: const [_mani],
      recipient: const AgendaGuestRecipient(name: ' Carla ', phone: '419'),
    );
    final [first, second] = booking.created;
    expect(
      (first.clientId, first.clientName, first.status),
      ('bea', 'Bea', 'confirmed'),
    );
    expect(first.createdByAdmin, isTrue);
    expect((second.clientId, second.clientName), (null, 'Carla'));
  });

  test('editar: la clienta en su turno; si cambió, changed', () async {
    final original = testAppointment(start, status: 'waiting_confirmation');
    final booking = FakeBookingRepository(mine: [original]);
    final agenda = FakeAgendaFunctions(booking: booking, caller: testClient);
    final later = start.add(const Duration(hours: 2));

    final ok = await agenda.edit(
      id: original.id,
      start: later,
      items: const [_mani],
      expected: original,
    );
    expect(ok.isOk, isTrue);
    expect(booking.mine.single.startTime, later);

    final stale = await agenda.edit(
      id: original.id,
      start: start,
      items: const [_mani],
      expected: original,
    );
    expect(stale.rejection, AgendaRejection.changed);
  });

  test('cierre: lo guarda en la configuración', () async {
    final config = FakeConfigRepository();
    final agenda = FakeAgendaFunctions(config: config);
    final result = await agenda.saveClosure(
      start: start,
      end: start.add(const Duration(hours: 2)),
    );
    expect(result.isOk, isTrue);
    expect(config.created.single.start, start);
  });

  test('con un rechazo: lo devuelve y no guarda nada', () async {
    final booking = FakeBookingRepository();
    final config = FakeConfigRepository();
    final agenda =
        FakeAgendaFunctions(booking: booking, config: config, caller: _admin)
          ..rejection = AgendaRejection.conflicts
          ..conflictIds = ['t9'];

    final closure = await agenda.saveClosure(start: start, end: start);
    expect(closure.rejection, AgendaRejection.conflicts);
    expect(closure.conflictIds, ['t9']);
    expect(config.created, isEmpty);

    agenda.rejection = AgendaRejection.slotTaken;
    final booked = await agenda.book(
      id: 't1',
      start: start,
      items: const [_mani],
    );
    expect(booked.rejection, AgendaRejection.slotTaken);
    expect(booking.created, isEmpty);
    expect(agenda.books.single.id, 't1');
  });

  test('sin repositorios, solo registra y responde que sí', () async {
    final agenda = FakeAgendaFunctions();
    expect(
      (await agenda.book(id: 't1', start: start, items: const [_mani])).isOk,
      isTrue,
    );
    expect(agenda.books, hasLength(1));
  });

  group('la seña, como el servidor (spec 014, T9)', () {
    const ready = PaymentSettingsModel(
      depositPercent: 30,
      pixKeyType: PixKeyType.cnpj,
      pixKey: '12345678000195',
      pixName: 'Studio Shaddai',
      pixCity: 'Curitiba',
    );
    const deco = BookedAddonModel(
      id: 'deco',
      name: BilingualText(es: 'Decoración', pt: 'Decoração'),
      priceCents: 500,
    );
    const maniDeco = BookedServiceModel(
      kind: BookedKind.service,
      id: 'mani',
      name: BilingualText(es: 'Manicura', pt: 'Manicure'),
      priceCents: 3000,
      durationMinutes: 60,
      addons: [deco],
    );

    test('la clienta con la seña activada: la guarda y la devuelve', () async {
      final booking = FakeBookingRepository();
      final agenda = FakeAgendaFunctions(
        booking: booking,
        config: FakeConfigRepository(payment: ready),
        caller: testClient,
      );
      final result = await agenda.book(
        id: 't1',
        start: start,
        items: const [_mani],
      );
      const deposit = DepositModel(percent: 30, cents: 900, dueCents: 900);
      expect(result.deposit, deposit);
      expect(booking.created.single.deposit, deposit);
    });

    test('sin seña: desactivada, sin Pix o la admin', () async {
      for (final (caller, payment) in [
        (testClient.copyWith(depositRequired: false), ready),
        (testClient, const PaymentSettingsModel()),
        (_admin, ready),
      ]) {
        final booking = FakeBookingRepository();
        final agenda = FakeAgendaFunctions(
          booking: booking,
          config: FakeConfigRepository(payment: payment),
          caller: caller,
          users: {'bea': _bea},
        );
        final result = await agenda.book(
          id: 't1',
          start: start,
          items: const [_mani],
          recipient: caller.role == 'admin'
              ? const AgendaAccountRecipient('bea')
              : null,
        );
        expect(result.deposit, isNull, reason: caller.uid);
        expect(booking.created.single.deposit, isNull, reason: caller.uid);
      }
    });

    AppointmentModel withDeposit(DepositModel deposit) => AppointmentModel(
      id: 't1',
      clientId: testClient.uid,
      clientName: testClient.displayName,
      clientPhone: testClient.phoneNumber!,
      startTime: start,
      endTime: start.add(const Duration(hours: 1)),
      status: 'waiting_confirmation',
      createdAt: now,
      bookedItems: const [_mani],
      deposit: deposit,
    );

    test('editar sube: guarda la nueva y pide la diferencia', () async {
      final original = withDeposit(
        const DepositModel(percent: 30, cents: 900, dueCents: 900),
      );
      final booking = FakeBookingRepository(mine: [original]);
      final agenda = FakeAgendaFunctions(
        booking: booking,
        config: FakeConfigRepository(payment: ready),
        caller: testClient,
      );
      final result = await agenda.edit(
        id: 't1',
        start: start,
        items: const [maniDeco],
        expected: original,
      );
      const raised = DepositModel(percent: 30, cents: 1050, dueCents: 150);
      expect(result.deposit, raised);
      expect(booking.mine.single.deposit, raised);
    });

    test('editar sin subir: la deja como estaba y no pide nada', () async {
      const saved = DepositModel(percent: 30, cents: 900, dueCents: 900);
      final original = withDeposit(saved);
      final booking = FakeBookingRepository(mine: [original]);
      final agenda = FakeAgendaFunctions(
        booking: booking,
        config: FakeConfigRepository(payment: ready),
        caller: testClient,
      );
      final result = await agenda.edit(
        id: 't1',
        start: start.add(const Duration(hours: 2)),
        items: const [_mani],
        expected: original,
      );
      expect(
        result.deposit,
        const DepositModel(percent: 30, cents: 900, dueCents: 0),
      );
      expect(booking.mine.single.deposit, saved);
    });

    test('la admin edita sin tocar la seña', () async {
      const saved = DepositModel(percent: 30, cents: 900, dueCents: 900);
      final original = withDeposit(saved);
      final booking = FakeBookingRepository(active: [original]);
      final agenda = FakeAgendaFunctions(
        booking: booking,
        config: FakeConfigRepository(payment: ready),
        caller: _admin,
      );
      final result = await agenda.edit(
        id: 't1',
        start: start,
        items: const [maniDeco],
        expected: original,
      );
      expect(result.deposit, isNull);
      expect(booking.active.single.deposit, saved);
    });

    test('al confirmar, la seña se conserva', () async {
      const saved = DepositModel(percent: 30, cents: 900, dueCents: 900);
      final booking = FakeBookingRepository(active: [withDeposit(saved)]);
      await booking.confirmByAdmin(id: 't1', expected: (_) => true);
      expect(booking.active.single.status, 'confirmed');
      expect(booking.active.single.deposit, saved);
    });
  });
}
