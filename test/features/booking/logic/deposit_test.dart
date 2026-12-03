import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/data/models/deposit_model.dart';
import 'package:shaddai/data/models/payment_settings_model.dart';
import 'package:shaddai/features/booking/logic/deposit.dart';

/// Cuándo la clienta puede volver a ver los datos de pago (spec 014, RF-19,
/// RF-20; plan D-9, D-10). Las sumas y la seña están en
/// `deposit_cases_test.dart`.
void main() {
  const ready = PaymentSettingsModel(
    depositPercent: 30,
    pixKeyType: PixKeyType.cnpj,
    pixKey: '12345678000195',
    pixName: 'Studio Shaddai',
    pixCity: 'Curitiba',
  );

  AppointmentModel appointment({
    DepositModel? deposit = const DepositModel(
      percent: 30,
      cents: 2400,
      dueCents: 750,
    ),
    String status = 'waiting_confirmation',
  }) => AppointmentModel(
    id: 't1',
    clientId: 'c1',
    clientName: 'Ana',
    clientPhone: '+5541999999999',
    startTime: DateTime.utc(2026, 12, 10, 13),
    endTime: DateTime.utc(2026, 12, 10, 14),
    status: status,
    createdAt: DateTime.utc(2026, 12, 2),
    deposit: deposit,
  );

  test('con seña pendiente, esperando confirmación y Pix completo (RF-19)', () {
    expect(canShowPayment(appointment(), ready), isTrue);
  });

  test('sin seña, no', () {
    expect(canShowPayment(appointment(deposit: null), ready), isFalse);
  });

  test('sin nada que pagar (dueCents 0), no', () {
    expect(
      canShowPayment(
        appointment(
          deposit: const DepositModel(percent: 30, cents: 0, dueCents: 0),
        ),
        ready,
      ),
      isFalse,
    );
  });

  test('confirmado (RF-20) o cancelado, no', () {
    expect(canShowPayment(appointment(status: 'confirmed'), ready), isFalse);
    expect(canShowPayment(appointment(status: 'cancelled'), ready), isFalse);
  });

  test('sin los datos de Pix completos, no (D-9)', () {
    expect(
      canShowPayment(
        appointment(),
        const PaymentSettingsModel(depositPercent: 30),
      ),
      isFalse,
    );
  });
}
