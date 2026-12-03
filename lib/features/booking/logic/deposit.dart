// La seña al reservar y al editar (spec 014, RF-14, RF-15, RF-18 a RF-25,
// RF-28; RNF-4; plan § 3.1, D-4, D-8). El servidor tiene las mismas
// funciones en `functions/src/deposit.ts` y las dos pasan los casos de
// `test/fixtures/deposit_cases.json`: el servidor la calcula y la guarda; la
// app, para avisar antes de agendar y para saber si ofrece los datos de pago.
import '../../../data/models/appointment_model.dart';
import '../../../data/models/deposit_model.dart';
import '../../../data/models/payment_settings_model.dart';

/// El [percent] % de [totalCents], redondeado al céntimo (mitad hacia
/// arriba).
int depositCents(int totalCents, int percent) =>
    (totalCents * percent + 50) ~/ 100;

/// Si se pide seña al reservar: no la pide la admin (RF-21), la clienta la
/// tiene activada (RF-15), el porcentaje es mayor que 0 (RF-15) y están los
/// datos de Pix (RF-28).
bool depositApplies({
  required bool admin,
  required bool clientRequired,
  required PaymentSettingsModel settings,
}) =>
    !admin &&
    clientRequired &&
    settings.depositPercent > 0 &&
    settings.pixReady;

/// La seña de un turno nuevo de [totalCents] (RF-14, RF-18): `null` si no
/// aplica o si sale 0.
DepositModel? newDeposit({
  required bool admin,
  required bool clientRequired,
  required PaymentSettingsModel settings,
  required int totalCents,
}) {
  if (!depositApplies(
    admin: admin,
    clientRequired: clientRequired,
    settings: settings,
  )) {
    return null;
  }
  final cents = depositCents(totalCents, settings.depositPercent);
  if (cents <= 0) return null;
  return DepositModel(
    percent: settings.depositPercent,
    cents: cents,
    dueCents: cents,
  );
}

/// La seña tras una edición de la clienta: la que queda guardada y lo que
/// se le pide al guardar.
typedef DepositChange = ({DepositModel deposit, int chargeCents});

/// La seña de un turno con seña [current] editado a [newTotalCents]:
/// - sin seña, `null`: no se pide nada (RF-25);
/// - con el porcentaje guardado (RF-24), si sube y están los datos de Pix,
///   pide solo la diferencia (RF-22);
/// - si no sube, queda como estaba y no pide nada (RF-23, D-8).
DepositChange? editDeposit({
  required DepositModel? current,
  required int newTotalCents,
  required bool pixReady,
}) {
  if (current == null) return null;
  final cents = depositCents(newTotalCents, current.percent);
  if (!pixReady || cents <= current.cents) {
    return (deposit: current, chargeCents: 0);
  }
  final due = cents - current.cents;
  return (
    deposit: DepositModel(
      percent: current.percent,
      cents: cents,
      dueCents: due,
    ),
    chargeCents: due,
  );
}

/// Si la clienta puede (volver a) ver los datos de pago de [appointment]
/// (RF-19): tiene algo que pagar, espera confirmación (RF-20, D-10) y están
/// los datos de Pix para el QR (D-9).
bool canShowPayment(
  AppointmentModel appointment,
  PaymentSettingsModel settings,
) {
  final deposit = appointment.deposit;
  return deposit != null &&
      deposit.dueCents > 0 &&
      appointment.status == 'waiting_confirmation' &&
      settings.pixReady;
}
