import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/features/booking/logic/booked_label.dart';
import 'package:shaddai/features/booking/logic/salon_time.dart';
import 'package:shaddai/features/booking/presentation/recipient_picker.dart';
import 'package:shaddai/l10n/app_localizations_es.dart';

const manicure = BookedServiceModel(
  kind: BookedKind.service,
  id: 's1',
  name: BilingualText(es: 'Manicura', pt: 'Manicure'),
  priceCents: 3000,
  durationMinutes: 45,
  addons: [
    BookedAddonModel(
      id: 'a1',
      name: BilingualText(es: 'Decoración', pt: 'Decoração'),
      priceCents: 1000,
    ),
    BookedAddonModel(
      id: 'a2',
      name: BilingualText(es: 'Brillo', pt: 'Brilho'),
      priceCents: 500,
    ),
  ],
);

const combo = BookedServiceModel(
  kind: BookedKind.combo,
  id: 'c1',
  name: BilingualText(es: 'Pies y manos', pt: 'Pés e mãos'),
  priceCents: 7000,
  durationMinutes: 90,
);

/// Lo reservado en una línea (spec 014, RF-11).
void main() {
  setUpAll(() => initializeDateFormatting('es'));

  test('un elemento: su nombre y sus adicionales (como antes)', () {
    expect(
      bookedItemsLabel(const [manicure], 'es'),
      'Manicura · Decoración, Brillo',
    );
    expect(bookedItemsLabel(const [combo], 'pt'), 'Pés e mãos');
  });

  test('varios: cada uno con sus adicionales, unidos con « + », en orden', () {
    expect(
      bookedItemsLabel(const [manicure, combo], 'es'),
      'Manicura · Decoración, Brillo + Pies y manos',
    );
    expect(
      bookedItemsLabel(const [combo, manicure], 'pt'),
      'Pés e mãos + Manicure · Decoração, Brilho',
    );
  });

  test('sin adicionales, solo los nombres', () {
    expect(
      bookedItemsLabel(const [manicure, combo], 'es', addons: false),
      'Manicura + Pies y manos',
    );
  });

  test('un turno sin lo reservado: texto vacío', () {
    expect(bookedItemsLabel(const [], 'es'), '');
  });

  test('el aviso del turno activo de la persona (spec 007, RF-14) nombra '
      'todos sus servicios', () {
    final start = fromSalon(DateTime.utc(2026, 11, 20, 10));
    final message = activeAppointmentMessage(
      AppLocalizationsEs(),
      AppointmentModel(
        id: 't1',
        clientId: 'ana',
        clientName: 'Ana',
        clientPhone: '41 99111-0000',
        startTime: start,
        endTime: start.add(const Duration(minutes: 135)),
        status: 'confirmed',
        createdAt: DateTime.utc(2026, 11, 1),
        bookedItems: const [manicure, combo],
      ),
    );
    expect(message, contains('Manicura · Decoración, Brillo + Pies y manos'));
  });
}
