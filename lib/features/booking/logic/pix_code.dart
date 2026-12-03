// El código «Pix copia e cola» y las validaciones de los datos de Pix
// (spec 014, RF-16, RF-17, RF-27; RNF-3; plan § 3.1).
//
// BR Code estático con importe (EMV MPM del Banco Central de Brasil): cada
// campo es id (2 cifras) + longitud (2 cifras) + valor, y termina con el
// CRC16-CCITT (polinomio 0x1021, inicial 0xFFFF) de todo lo anterior,
// incluido el `6304` del propio campo.
import '../../../data/models/payment_settings_model.dart';

/// Por qué no vale un dato de Pix del formulario de la admin.
enum PixFieldError { empty, invalid, tooLong }

/// Longitudes máximas del BR Code.
const pixKeyMaxLength = 77;
const pixNameMaxLength = 25;
const pixCityMaxLength = 15;

const _accents = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', //
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', //
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', //
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', //
  'ç': 'c', 'ñ': 'n', //
  'Á': 'A', 'À': 'A', 'Â': 'A', 'Ã': 'A', 'Ä': 'A', //
  'É': 'E', 'È': 'E', 'Ê': 'E', 'Ë': 'E', //
  'Í': 'I', 'Ì': 'I', 'Î': 'I', 'Ï': 'I', //
  'Ó': 'O', 'Ò': 'O', 'Ô': 'O', 'Õ': 'O', 'Ö': 'O', //
  'Ú': 'U', 'Ù': 'U', 'Û': 'U', 'Ü': 'U', //
  'Ç': 'C', 'Ñ': 'N',
};

/// [text] sin acentos y solo con caracteres ASCII imprimibles, sin espacios
/// al principio ni al final.
String _plain(String text) {
  final buffer = StringBuffer();
  for (final char in text.split('')) {
    final plain = _accents[char] ?? char;
    final code = plain.codeUnitAt(0);
    if (plain.length == 1 && code >= 0x20 && code <= 0x7E) buffer.write(plain);
  }
  return buffer.toString().trim();
}

/// Los primeros [max] caracteres de [text], sin espacios al final.
String _cut(String text, int max) =>
    (text.length > max ? text.substring(0, max) : text).trimRight();

String _digits(String raw) => raw.replaceAll(RegExp(r'\D'), '');

/// La clave como la espera el BR Code: CNPJ y CPF, solo dígitos; teléfono,
/// `+55` y los dígitos (sin duplicar el 55); correo y aleatoria, en
/// minúsculas.
String normalizePixKey(PixKeyType type, String raw) => switch (type) {
  PixKeyType.cnpj || PixKeyType.cpf => _digits(raw),
  PixKeyType.phone => () {
    final digits = _digits(raw);
    final national = digits.startsWith('55') && digits.length >= 12
        ? digits.substring(2)
        : digits;
    return '+55$national';
  }(),
  PixKeyType.email || PixKeyType.random => raw.trim().toLowerCase(),
};

final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
);

/// La validación de la clave (RF-27): el número de dígitos de CNPJ (14),
/// CPF (11) y teléfono (DDD + 8 o 9 dígitos), la forma de un correo o de una
/// clave aleatoria, y la longitud máxima.
PixFieldError? pixKeyError(PixKeyType type, String raw) {
  if (raw.trim().isEmpty) return PixFieldError.empty;
  final key = normalizePixKey(type, raw);
  if (key.length > pixKeyMaxLength) return PixFieldError.tooLong;
  final valid = switch (type) {
    PixKeyType.cnpj => key.length == 14,
    PixKeyType.cpf => key.length == 11,
    PixKeyType.phone => key.length == 13 || key.length == 14,
    PixKeyType.email => _email.hasMatch(key),
    PixKeyType.random => _uuid.hasMatch(key),
  };
  return valid ? null : PixFieldError.invalid;
}

PixFieldError? _textError(String raw, int max) {
  final plain = _plain(raw);
  if (plain.isEmpty) return PixFieldError.empty;
  return plain.length > max ? PixFieldError.tooLong : null;
}

/// El nombre del beneficiario: obligatorio, hasta 25 caracteres sin acentos.
PixFieldError? pixNameError(String raw) => _textError(raw, pixNameMaxLength);

/// La ciudad: obligatoria, hasta 15 caracteres sin acentos.
PixFieldError? pixCityError(String raw) => _textError(raw, pixCityMaxLength);

/// El identificador del pago: los primeros 25 caracteres alfanuméricos del
/// id del turno, para que la admin reconozca el pago en su banco; «***» (sin
/// identificador) si no queda ninguno.
String pixTxid(String appointmentId) {
  final id = appointmentId.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  if (id.isEmpty) return '***';
  return id.length > 25 ? id.substring(0, 25) : id;
}

/// El CRC16-CCITT (0x1021, inicial 0xFFFF) de [payload], en 4 cifras
/// hexadecimales en mayúsculas.
String pixCrc16(String payload) {
  var crc = 0xFFFF;
  for (final byte in payload.codeUnits) {
    crc ^= byte << 8;
    for (var bit = 0; bit < 8; bit++) {
      crc = (crc & 0x8000) != 0 ? ((crc << 1) ^ 0x1021) : (crc << 1);
      crc &= 0xFFFF;
    }
  }
  return crc.toRadixString(16).toUpperCase().padLeft(4, '0');
}

String _field(String id, String value) =>
    '$id${value.length.toString().padLeft(2, '0')}$value';

/// El código «Pix copia e cola» (RF-16, RNF-3) con la clave ya normalizada
/// ([normalizePixKey]), el nombre y la ciudad (sin acentos y recortados a
/// sus límites; la ciudad en mayúsculas), el importe ([amountCents], sin el
/// campo si es `null`) y el identificador [txid] ([pixTxid]).
String pixCopyPaste({
  required String key,
  required String name,
  required String city,
  int? amountCents,
  required String txid,
}) {
  final account = _field('00', 'br.gov.bcb.pix') + _field('01', key);
  final payload = StringBuffer()
    ..write(_field('00', '01'))
    ..write(_field('26', account))
    ..write(_field('52', '0000'))
    ..write(_field('53', '986'));
  if (amountCents != null) {
    final reais = amountCents ~/ 100;
    final cents = (amountCents % 100).toString().padLeft(2, '0');
    payload.write(_field('54', '$reais.$cents'));
  }
  payload
    ..write(_field('58', 'BR'))
    ..write(_field('59', _cut(_plain(name), pixNameMaxLength)))
    ..write(_field('60', _cut(_plain(city).toUpperCase(), pixCityMaxLength)))
    ..write(_field('62', _field('05', txid)))
    ..write('6304');
  final text = payload.toString();
  return '$text${pixCrc16(text)}';
}
