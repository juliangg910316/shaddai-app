import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shaddai/data/repositories/auth_repository.dart';

import '../helpers/fake_error_reporter.dart';

/// Un `GoogleSignIn` cuya ventana falla con [error].
class _FailingGoogleSignIn implements GoogleSignIn {
  _FailingGoogleSignIn(this.error);

  final Object error;

  @override
  Future<void> initialize({
    String? clientId,
    String? serverClientId,
    String? nonce,
    String? hostedDomain,
  }) async {}

  @override
  Future<GoogleSignInAccount> authenticate({
    List<String> scopeHint = const [],
  }) async => throw error;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Un `FirebaseAuth` al que el test nunca llega.
class _UnusedAuth implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Los errores al entrar con Google (spec 015, RF-3, RF-4).
void main() {
  Future<FakeErrorReporter> signInFailing(Object error) async {
    final reporter = FakeErrorReporter();
    final result = await AuthRepository(
      auth: _UnusedAuth(),
      googleSignIn: _FailingGoogleSignIn(error),
      errorReporter: reporter,
    ).signInWithGoogle();
    expect(result, isNull);
    return reporter;
  }

  test('un error de Google se registra', () async {
    final reporter = await signInFailing(
      const GoogleSignInException(
        code: GoogleSignInExceptionCode.clientConfigurationError,
      ),
    );
    expect(reporter.reasons, ['Error en Google Sign In']);
    expect(reporter.records.single.error, isA<GoogleSignInException>());
  });

  test('otro error también', () async {
    final reporter = await signInFailing(StateError('roto'));
    expect(reporter.reasons, ['Error en Google Sign In']);
  });

  test('si la persona cierra la ventana, no (RF-4)', () async {
    final reporter = await signInFailing(
      const GoogleSignInException(code: GoogleSignInExceptionCode.canceled),
    );
    expect(reporter.records, isEmpty);
  });
}
