import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/features/auth/logic/auth_errors.dart';
import 'package:shaddai/features/auth/providers/auth_failure.dart';

/// Qué ve la persona según el código del error de Firebase Auth (spec 013,
/// RF-24, RF-26; plan § 2).
void main() {
  test('la cuenta ya existe con Google: useGoogle (RF-24)', () {
    expect(
      authFailureForCode('account-exists-with-different-credential'),
      AuthFailure.useGoogle,
    );
  });

  test('cada código de cancelación: cancelled, sin aviso (RF-26)', () {
    for (final code in [
      'canceled',
      'web-context-canceled',
      'web-context-cancelled',
      'popup-closed-by-user',
      'cancelled-popup-request',
    ]) {
      expect(authFailureForCode(code), AuthFailure.cancelled, reason: code);
    }
  });

  test('cualquier otro código, o ninguno: unknown (RF-26)', () {
    for (final code in ['network-request-failed', 'internal-error', '', null]) {
      expect(authFailureForCode(code), AuthFailure.unknown, reason: '$code');
    }
  });
}
