import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/payment_settings_model.dart';

/// `settings/payment` (spec 014, plan § 2.3). Los casos del porcentaje y de
/// `pixReady` que comparte con el servidor están en `deposit_cases_test.dart`.
void main() {
  test('sin documento: 30 %, sin tipo de clave y sin datos de Pix', () {
    const settings = PaymentSettingsModel();
    expect(settings.depositPercent, 30);
    expect(settings.pixKeyType, isNull);
    expect(settings.pixKey, '');
    expect(settings.pixName, '');
    expect(settings.pixCity, '');
    expect(settings.pixReady, isFalse);
  });

  test('lee cada tipo de clave', () {
    for (final type in PixKeyType.values) {
      expect(
        PaymentSettingsModel.fromMap({'pixKeyType': type.name}).pixKeyType,
        type,
      );
    }
    expect(
      PaymentSettingsModel.fromMap({'pixKeyType': 'iban'}).pixKeyType,
      isNull,
    );
  });

  test('toMap y fromMap dan lo mismo', () {
    const settings = PaymentSettingsModel(
      depositPercent: 40,
      pixKeyType: PixKeyType.phone,
      pixKey: '+5541999999999',
      pixName: 'Beidis Viera',
      pixCity: 'Curitiba',
    );
    expect(settings.toMap(), {
      'depositPercent': 40,
      'pixKeyType': 'phone',
      'pixKey': '+5541999999999',
      'pixName': 'Beidis Viera',
      'pixCity': 'Curitiba',
    });
    expect(PaymentSettingsModel.fromMap(settings.toMap()), settings);
  });
}
