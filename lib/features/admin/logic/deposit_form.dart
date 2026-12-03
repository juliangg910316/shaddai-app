// El formulario de la seña y los datos de Pix de la admin (spec 014, RF-26
// a RF-28). Sin Flutter ni Firebase: lee lo escrito, dice qué falla y
// devuelve lo que se guarda.
import '../../../data/models/payment_settings_model.dart';
import '../../booking/logic/pix_code.dart';

/// Lo que falla en cada campo; todo `null`/`false` si se puede guardar.
typedef DepositFormErrors = ({
  bool percent,
  bool keyType,
  PixFieldError? key,
  PixFieldError? name,
  PixFieldError? city,
});

/// Lo escrito en el formulario: [settings] si vale, o `null` y [errors].
typedef DepositFormResult = ({
  PaymentSettingsModel? settings,
  DepositFormErrors errors,
});

final _wholeNumber = RegExp(r'^\d+$');

/// Lee el formulario:
/// - el porcentaje, un entero de 0 a 100 (RF-26);
/// - los datos de Pix, todos o ninguno: sin ninguno se guarda solo el
///   porcentaje (y no se pide seña, RF-28); con alguno, hacen falta el tipo,
///   la clave válida para ese tipo, el beneficiario y la ciudad (RF-27).
///
/// La clave se guarda normalizada; el nombre y la ciudad, sin espacios
/// alrededor (el código Pix les quita los acentos al construirse).
DepositFormResult readDepositForm({
  required String percent,
  required PixKeyType? keyType,
  required String key,
  required String name,
  required String city,
}) {
  final percentText = percent.trim();
  final value = _wholeNumber.hasMatch(percentText)
      ? int.tryParse(percentText)
      : null;
  final percentError = value == null || value > 100;

  final anyPix = [key, name, city].any((text) => text.trim().isNotEmpty);
  final errors = (
    percent: percentError,
    keyType: anyPix && keyType == null,
    key: !anyPix
        ? null
        : keyType == null
        ? (key.trim().isEmpty ? PixFieldError.empty : null)
        : pixKeyError(keyType, key),
    name: anyPix ? pixNameError(name) : null,
    city: anyPix ? pixCityError(city) : null,
  );
  final valid =
      !errors.percent &&
      !errors.keyType &&
      errors.key == null &&
      errors.name == null &&
      errors.city == null;
  if (!valid) return (settings: null, errors: errors);
  return (
    settings: PaymentSettingsModel(
      depositPercent: value!,
      pixKeyType: keyType,
      pixKey: anyPix ? normalizePixKey(keyType!, key) : '',
      pixName: anyPix ? name.trim() : '',
      pixCity: anyPix ? city.trim() : '',
    ),
    errors: errors,
  );
}
