import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/deposit_model.dart';
import 'package:shaddai/data/models/payment_settings_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/features/booking/logic/salon_time.dart';

import 'fake_session.dart';

// Datos de la seña para los tests (spec 014). "Ahora" es el martes
// 10/11/2026 a las 7:00 ([bookingTestNow]).

/// La seña del 30 % con los datos de Pix completos.
const ready = PaymentSettingsModel(
  depositPercent: 30,
  pixKeyType: PixKeyType.cnpj,
  pixKey: '12345678000195',
  pixName: 'Studio Shaddai',
  pixCity: 'Curitiba',
);

/// El botón «Ver datos de pago».
const viewPayment = 'VER DATOS DE PAGO';

/// Su turno del jueves 12 a las 10:00 con el spa y la seña [deposit].
AppointmentModel active({
  String status = 'waiting_confirmation',
  DepositModel? deposit = const DepositModel(
    percent: 30,
    cents: 1650,
    dueCents: 1650,
  ),
}) => AppointmentModel(
  id: 't1',
  clientId: testClient.uid,
  clientName: testClient.displayName,
  clientPhone: testClient.phoneNumber!,
  startTime: fromSalon(DateTime.utc(2026, 11, 12, 10)),
  endTime: fromSalon(DateTime.utc(2026, 11, 12, 10, 45)),
  status: status,
  createdAt: bookingTestNow,
  bookedItems: const [
    BookedServiceModel(
      kind: BookedKind.service,
      id: 'spa',
      name: BilingualText(es: 'Spa de manos', pt: 'Spa das mãos'),
      priceCents: 5500,
      durationMinutes: 45,
    ),
  ],
  deposit: deposit,
);
