import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/user_model.dart';
import 'package:shaddai/features/auth/presentation/auth_error_text.dart';
import 'package:shaddai/features/auth/providers/auth_failure.dart';
import 'package:shaddai/features/auth/providers/auth_provider.dart';
import 'package:shaddai/l10n/app_localizations.dart';

import '../../helpers/fake_auth.dart';

/// Iniciar sesión con Apple en el controlador (spec 013, RF-22, RF-24,
/// RF-26; plan § 3). Con Google no cambia nada (specs 003 y 005).
void main() {
  ({
    ProviderContainer container,
    FakeAuthRepository auth,
    FakeUserRepository users,
  })
  setUp0({UserCredential? apple, Object? appleError, UserModel? stored}) {
    final auth = FakeAuthRepository(
      appleCredential: apple,
      appleError: appleError,
    );
    final users = FakeUserRepository(stored: stored);
    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        userRepositoryProvider.overrideWithValue(users),
      ],
    );
    addTearDown(container.dispose);
    return (container: container, auth: auth, users: users);
  }

  Future<Object?> signIn(ProviderContainer container) async {
    await container.read(authControllerProvider.notifier).signInWithApple();
    return container.read(authControllerProvider).error;
  }

  test('una persona nueva: ficha de clienta sin foto, con el nombre vacío '
      'si Apple no lo da (RF-22)', () async {
    final apple = FakeUserCredential(
      FakeFirebaseUser(
        'u-apple',
        email: 'abc@privaterelay.appleid.com',
        displayName: null,
      ),
    );
    final s = setUp0(apple: apple);

    expect(await signIn(s.container), isNull);
    expect(s.auth.appleSignIns, 1);
    final saved = s.users.saved.single;
    expect(saved.uid, 'u-apple');
    expect(saved.email, 'abc@privaterelay.appleid.com');
    expect(saved.displayName, '');
    expect(saved.photoUrl, isNull);
    expect(saved.role, 'cliente');
    expect(saved.isBlocked, isFalse);
  });

  test('con el nombre que da Apple, se guarda', () async {
    final apple = FakeUserCredential(
      FakeFirebaseUser('u-apple', displayName: 'Bia Souza'),
    );
    final s = setUp0(apple: apple);

    await signIn(s.container);
    expect(s.users.saved.single.displayName, 'Bia Souza');
  });

  test('una persona que ya tiene ficha no se vuelve a crear (RF-22)', () async {
    final s = setUp0(
      apple: FakeUserCredential(FakeFirebaseUser('u1')),
      stored: UserModel(
        uid: 'u1',
        email: 'ana@example.com',
        displayName: 'Ana',
      ),
    );

    expect(await signIn(s.container), isNull);
    expect(s.users.saved, isEmpty);
  });

  test('bloqueada: blocked y cierra la sesión (RF-22)', () async {
    final s = setUp0(
      apple: FakeUserCredential(FakeFirebaseUser('u1')),
      stored: UserModel(
        uid: 'u1',
        email: 'ana@example.com',
        displayName: 'Ana',
        isBlocked: true,
      ),
    );

    expect(await signIn(s.container), AuthFailure.blocked);
    expect(s.auth.signOutCalls, 1);
  });

  test('sin credencial (cancelada): cancelled, sin ficha (RF-26)', () async {
    final s = setUp0();
    expect(await signIn(s.container), AuthFailure.cancelled);
    expect(s.users.saved, isEmpty);
  });

  test('la ventana de Apple cerrada: cancelled (RF-26)', () async {
    final s = setUp0(
      appleError: FirebaseAuthException(code: 'popup-closed-by-user'),
    );
    expect(await signIn(s.container), AuthFailure.cancelled);
  });

  test('el correo ya tiene cuenta con Google: useGoogle, sin ficha '
      '(RF-24)', () async {
    final s = setUp0(
      appleError: FirebaseAuthException(
        code: 'account-exists-with-different-credential',
      ),
    );
    expect(await signIn(s.container), AuthFailure.useGoogle);
    expect(s.users.saved, isEmpty);
  });

  test('otro fallo: unknown (RF-26)', () async {
    final s = setUp0(appleError: Exception('red'));
    expect(await signIn(s.container), AuthFailure.unknown);
  });

  group('el aviso de useGoogle (RF-24)', () {
    for (final (language, text) in [
      ('es', 'Ya tienes una cuenta con este correo. Entra con Google.'),
      ('pt', 'Você já tem uma conta com este e-mail. Entre com o Google.'),
    ]) {
      test(language, () {
        final l10n = lookupAppLocalizations(Locale(language));
        expect(authErrorMessage(AuthFailure.useGoogle, l10n), text);
      });
    }
  });
}
