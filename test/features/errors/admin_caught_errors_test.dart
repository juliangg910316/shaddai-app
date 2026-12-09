import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/errors/error_reporting.dart';
import 'package:shaddai/data/models/calendar_settings_model.dart';
import 'package:shaddai/data/models/payment_settings_model.dart';
import 'package:shaddai/features/admin/providers/admin_appointment_actions_provider.dart';
import 'package:shaddai/features/admin/providers/admin_clients_provider.dart';
import 'package:shaddai/features/admin/providers/admin_provider.dart';
import 'package:shaddai/features/admin/providers/admin_services_provider.dart';
import 'package:shaddai/features/auth/providers/auth_provider.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';
import 'package:shaddai/features/services/providers/price_list_provider.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_error_reporter.dart';
import '../../helpers/fake_price_list.dart';
import '../../helpers/fake_session.dart';

/// Los errores controlados de la admin van al informador (spec 015, RF-3).
/// Los de los cierres, los avisos push y el margen están en sus tests.
void main() {
  late FakeErrorReporter reporter;

  setUp(() => reporter = FakeErrorReporter());

  ProviderContainer container(List<Override> overrides) {
    final c = ProviderContainer(
      overrides: [
        errorReporterProvider.overrideWithValue(reporter),
        clockProvider.overrideWithValue(() => bookingTestNow),
        ...overrides,
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  test('guardar la seña y el Pix', () async {
    final config = FakeConfigRepository()..saveError = Exception('denied');
    final c = container([configRepositoryProvider.overrideWithValue(config)]);

    expect(
      await c
          .read(adminDepositSettingsControllerProvider)
          .save(const PaymentSettingsModel(depositPercent: 30)),
      isFalse,
    );
    expect(reporter.reasons, ['No se pudo guardar la seña']);
  });

  group('las clientas', () {
    test('bloquear', () async {
      final bookings = FakeBookingRepository()
        ..activeFetchError = Exception('sin red');
      final c = container([
        bookingRepositoryProvider.overrideWithValue(bookings),
        userRepositoryProvider.overrideWithValue(FakeUserRepository()),
      ]);

      expect(
        await c.read(clientBlockerProvider).block('u1', null),
        BlockOutcome.failed,
      );
      expect(reporter.reasons, ['No se pudo bloquear a la clienta']);
    });

    test('desbloquear', () async {
      final users = FakeUserRepository()..unblockError = Exception('denied');
      final c = container([userRepositoryProvider.overrideWithValue(users)]);

      expect(await c.read(clientBlockerProvider).unblock('u1'), isFalse);
      expect(reporter.reasons, ['No se pudo desbloquear a la clienta']);
    });

    test('la seña de una clienta', () async {
      final users = FakeUserRepository()..depositError = Exception('denied');
      final c = container([userRepositoryProvider.overrideWithValue(users)]);

      expect(
        await c.read(clientDepositTogglerProvider).set('u1', false),
        isFalse,
      );
      expect(reporter.reasons, ['No se pudo cambiar la seña de la clienta']);
    });
  });

  group('los turnos de la agenda', () {
    test('cancelar', () async {
      final bookings = FakeBookingRepository()
        ..adminCancelError = Exception('sin red');
      final c = container([
        bookingRepositoryProvider.overrideWithValue(bookings),
      ]);

      expect(
        await c
            .read(adminAppointmentActionsProvider)
            .cancel(
              testAppointment(bookingTestNow.add(const Duration(days: 1))),
            ),
        AdminCancelOutcome.failed,
      );
      expect(reporter.reasons, ['No se pudo cancelar el turno']);
    });

    test('confirmar', () async {
      final bookings = FakeBookingRepository()
        ..confirmError = Exception('sin red');
      final c = container([
        bookingRepositoryProvider.overrideWithValue(bookings),
      ]);

      expect(
        await c.read(adminAppointmentActionsProvider).confirm('a1'),
        AdminConfirmOutcome.failed,
      );
      expect(reporter.reasons, ['No se pudo confirmar el turno']);
    });
  });

  group('la lista de precios', () {
    test('la carga inicial sin calendario sigue y lo registra', () async {
      final prices = FakePriceListRepository();
      final c = container([
        priceListRepositoryProvider.overrideWithValue(prices),
        configRepositoryProvider.overrideWithValue(_NoCalendar()),
      ]);

      expect(
        await c.read(adminServicesControllerProvider).seedInitialList(),
        AdminServicesResult.ok,
      );
      expect(reporter.reasons, [
        'Calendario no disponible para la carga inicial',
      ]);
    });

    test('la carga inicial falla', () async {
      final prices = FakePriceListRepository()..failNext = Exception('denied');
      final c = container([
        priceListRepositoryProvider.overrideWithValue(prices),
        configRepositoryProvider.overrideWithValue(FakeConfigRepository()),
      ]);

      expect(
        await c.read(adminServicesControllerProvider).seedInitialList(),
        AdminServicesResult.failed,
      );
      expect(reporter.reasons, [
        'Error en la carga inicial de la lista de precios',
      ]);
    });

    test('guardar un cambio falla', () async {
      final prices = FakePriceListRepository(stored: initialTestPriceList())
        ..failNext = Exception('denied');
      final c = container([
        priceListRepositoryProvider.overrideWithValue(prices),
        configRepositoryProvider.overrideWithValue(FakeConfigRepository()),
      ]);

      expect(
        await c.read(adminServicesControllerProvider).deleteCombo('x'),
        AdminServicesResult.failed,
      );
      expect(reporter.reasons, ['Error al guardar la lista de precios']);
    });
  });
}

/// Un calendario que no se puede leer.
class _NoCalendar extends FakeConfigRepository {
  @override
  Stream<CalendarSettingsModel> getCalendarSettings() =>
      Stream.error(Exception('sin red'));
}
