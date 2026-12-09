import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/errors/error_reporting.dart';
import 'package:shaddai/core/platform/external_links.dart';
import 'package:shaddai/core/platform/platform_provider.dart';
import 'package:shaddai/core/update/app_update_provider.dart';
import 'package:shaddai/data/repositories/account_repository.dart';
import 'package:shaddai/features/auth/providers/auth_provider.dart';
import 'package:shaddai/features/profile/providers/account_deletion_provider.dart';
import 'package:shaddai/features/profile/providers/profile_provider.dart';
import 'package:shaddai/features/profile/providers/whatsapp_change_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/fake_error_reporter.dart';
import '../../helpers/fake_session.dart';

/// Los errores controlados de la sesión, el perfil y `core/` van al
/// informador; los fallos propios de la app, no (spec 015, RF-3, RF-4).
void main() {
  late FakeErrorReporter reporter;

  setUp(() => reporter = FakeErrorReporter());

  ProviderContainer container(List<Override> overrides) {
    final c = ProviderContainer(
      overrides: [
        errorReporterProvider.overrideWithValue(reporter),
        ...overrides,
      ],
    );
    addTearDown(c.dispose);
    return c;
  }

  group('AuthController', () {
    ProviderContainer auth({
      UserCredential? credential,
      Object? appleError,
      UserCredential? apple,
      Object? userError,
    }) => container([
      authRepositoryProvider.overrideWithValue(
        FakeAuthRepository(
          credential: credential,
          appleCredential: apple,
          appleError: appleError,
        ),
      ),
      userRepositoryProvider.overrideWithValue(
        FakeUserRepository(error: userError),
      ),
    ]);

    test('un fallo al crear la ficha se registra', () async {
      final c = auth(
        credential: FakeUserCredential(FakeFirebaseUser('u1')),
        userError: StateError('sin red'),
      );
      await c.read(authControllerProvider.notifier).signInWithGoogle();
      expect(reporter.reasons, ['Error al iniciar sesión']);
      expect(reporter.records.single.error, isA<StateError>());
    });

    test('Google cancelado, no (RF-4)', () async {
      final c = auth();
      await c.read(authControllerProvider.notifier).signInWithGoogle();
      expect(reporter.records, isEmpty);
    });

    test('un fallo de Apple se registra', () async {
      final c = auth(appleError: Exception('red'));
      await c.read(authControllerProvider.notifier).signInWithApple();
      expect(reporter.reasons, ['Error con Apple']);
    });

    for (final code in [
      'popup-closed-by-user',
      'account-exists-with-different-credential',
    ]) {
      test('Apple con $code (cancelado o useGoogle), no (RF-4)', () async {
        final c = auth(appleError: FirebaseAuthException(code: code));
        await c.read(authControllerProvider.notifier).signInWithApple();
        expect(reporter.records, isEmpty);
      });
    }

    test('el cierre de sesión que no da de baja el dispositivo', () async {
      final controller = AuthController(
        FakeAuthRepository(),
        FakeUserRepository(),
        beforeSignOut: () async => throw StateError('sin red'),
        errorReporter: reporter,
      );
      addTearDown(controller.dispose);
      await controller.signOut();
      expect(reporter.reasons, [
        'Cierre de sesión sin dar de baja el dispositivo',
      ]);
    });
  });

  test('cambiar el WhatsApp', () async {
    final users = FakeUserRepository()..whatsAppError = Exception('denied');
    final c = container([
      currentUserProvider.overrideWith((ref) => Stream.value(testClient)),
      userRepositoryProvider.overrideWithValue(users),
      profileAppointmentsProvider.overrideWithValue(const AsyncLoading()),
    ]);
    c.listen(currentUserProvider, (_, _) {});
    await pumpEventQueue();

    expect(
      await c.read(whatsAppChangeProvider).save('+55 41 98888-7777'),
      WhatsAppChangeOutcome.failed,
    );
    expect(reporter.reasons, ['Error al cambiar el WhatsApp']);
  });

  group('retirar el acceso de Apple al borrar la cuenta', () {
    setUp(() => debugDefaultTargetPlatformOverride = TargetPlatform.iOS);
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    Future<AccountDeletionFailure?> delete(Object error) => container([
      authRepositoryProvider.overrideWithValue(_AppleAccount(error)),
      isWebProvider.overrideWithValue(false),
    ]).read(accountDeletionProvider).delete(onDeleted: () {});

    test('si falla, se registra', () async {
      expect(await delete(Exception('red')), AccountDeletionFailure.failed);
      expect(reporter.reasons, ['No se pudo retirar el acceso de Apple']);
    });

    test('si la persona cierra Apple, no (RF-4)', () async {
      expect(
        await delete(FirebaseAuthException(code: 'popup-closed-by-user')),
        AccountDeletionFailure.cancelled,
      );
      expect(reporter.records, isEmpty);
    });
  });

  test('leer la versión mínima', () async {
    final c = container([
      isWebProvider.overrideWithValue(false),
      minBuildFetcherProvider.overrideWithValue(
        () async => throw StateError('sin red'),
      ),
    ]);
    await c.read(appUpdateProvider.notifier).check();
    expect(c.read(appUpdateProvider), isFalse);
    expect(reporter.reasons, ['No se pudo leer la versión mínima']);
  });

  group('abrir un enlace', () {
    ExternalLinkLauncher launcher(Future<bool> Function() result) =>
        externalLinkLauncher(
          launch: (
            url, {
            mode = LaunchMode.platformDefault,
            webOnlyWindowName,
          }) => result(),
          errorReporter: reporter,
        );

    test('una excepción se registra, sin la dirección (RF-10)', () async {
      await launcher(() async => throw Exception('bloqueado'))(
        Uri.parse('https://wa.me/5541999990000'),
      );
      expect(reporter.reasons, ['Error al abrir un enlace']);
    });

    test('si no hay app que lo abra, no (RF-4)', () async {
      await launcher(() async => false)(Uri.parse('tel:+5541999990000'));
      expect(reporter.records, isEmpty);
    });

    test('el provider usa el informador de la app', () async {
      final c = container([]);
      expect(c.read(externalLinkLauncherProvider), isA<ExternalLinkLauncher>());
    });
  });
}

/// Una sesión de Apple cuya nueva entrada para borrar la cuenta falla con
/// [error].
class _AppleAccount extends FakeAuthRepository {
  _AppleAccount(this.error);

  final Object error;

  @override
  bool get signedInWithApple => true;

  @override
  Future<String?> reauthenticateWithAppleForDeletion() async => throw error;
}
