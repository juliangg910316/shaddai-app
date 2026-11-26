/// Qué fallo ve la persona según el código de un error de Firebase Auth, sin
/// Flutter ni Firebase (spec 013, RF-24, RF-26; plan § 2).
library;

import '../providers/auth_failure.dart';

/// Códigos con los que Firebase Auth dice que la persona cerró la ventana o
/// la hoja de Apple: iOS (`canceled`), Android (`web-context-*`) y Web
/// (`popup-*`, `cancelled-popup-request`).
const _cancelCodes = {
  'canceled',
  'web-context-canceled',
  'web-context-cancelled',
  'popup-closed-by-user',
  'cancelled-popup-request',
};

/// [AuthFailure.useGoogle] si el correo ya tiene una cuenta con otro
/// proveedor (Google); [AuthFailure.cancelled] si la persona cerró Apple;
/// [AuthFailure.unknown] en cualquier otro caso.
AuthFailure authFailureForCode(String? code) => switch (code) {
  'account-exists-with-different-credential' => AuthFailure.useGoogle,
  final code? when _cancelCodes.contains(code) => AuthFailure.cancelled,
  _ => AuthFailure.unknown,
};
