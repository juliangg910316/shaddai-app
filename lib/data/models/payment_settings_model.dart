/// El tipo de clave Pix del salón (spec 014, RF-27).
enum PixKeyType { cnpj, cpf, phone, email, random }

/// La seña y los datos de Pix (`settings/payment`, spec 014, plan § 2.3).
/// El servidor lee lo mismo con `readPaymentSettings` (`functions/src/
/// deposit.ts`), con los casos de `test/fixtures/deposit_cases.json`.
class PaymentSettingsModel {
  /// El porcentaje por defecto, sin documento o con uno inválido.
  static const defaultPercent = 30;

  /// Entero de 0 a 100 (RF-26).
  final int depositPercent;

  /// `null` sin tipo o con uno desconocido.
  final PixKeyType? pixKeyType;
  final String pixKey;
  final String pixName;
  final String pixCity;

  const PaymentSettingsModel({
    this.depositPercent = defaultPercent,
    this.pixKeyType,
    this.pixKey = '',
    this.pixName = '',
    this.pixCity = '',
  });

  /// Si están todos los datos de Pix (RF-28): sin ellos no se pide seña a
  /// nadie ni se ofrecen los datos de pago.
  bool get pixReady =>
      pixKeyType != null &&
      pixKey.trim().isNotEmpty &&
      pixName.trim().isNotEmpty &&
      pixCity.trim().isNotEmpty;

  /// Lectura tolerante: un porcentaje que no es un entero de 0 a 100 vale
  /// [defaultPercent]; un texto que no es texto, vacío.
  factory PaymentSettingsModel.fromMap(Map<String, dynamic> data) {
    final percent = data['depositPercent'];
    String text(String key) => switch (data[key]) {
      final String value => value,
      _ => '',
    };
    return PaymentSettingsModel(
      depositPercent: percent is int && percent >= 0 && percent <= 100
          ? percent
          : defaultPercent,
      pixKeyType: switch (data['pixKeyType']) {
        final String name => PixKeyType.values.asNameMap()[name],
        _ => null,
      },
      pixKey: text('pixKey'),
      pixName: text('pixName'),
      pixCity: text('pixCity'),
    );
  }

  Map<String, dynamic> toMap() => {
    'depositPercent': depositPercent,
    'pixKeyType': ?pixKeyType?.name,
    'pixKey': pixKey,
    'pixName': pixName,
    'pixCity': pixCity,
  };

  @override
  bool operator ==(Object other) =>
      other is PaymentSettingsModel &&
      other.depositPercent == depositPercent &&
      other.pixKeyType == pixKeyType &&
      other.pixKey == pixKey &&
      other.pixName == pixName &&
      other.pixCity == pixCity;

  @override
  int get hashCode =>
      Object.hash(depositPercent, pixKeyType, pixKey, pixName, pixCity);
}
