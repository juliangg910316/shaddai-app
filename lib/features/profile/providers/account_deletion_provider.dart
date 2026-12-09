import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/error_reporting.dart';
import '../../../core/platform/platform_provider.dart';

import '../../../data/repositories/account_repository.dart';
import '../../auth/logic/auth_errors.dart';
import '../../auth/providers/auth_failure.dart';
import '../../auth/providers/auth_provider.dart';
import '../logic/account_deletion.dart';

/// El repositorio del borrado de la cuenta (spec 009). Solo lo usa el
/// perfil.
final accountRepositoryProvider = Provider<AccountRepository>(
  (ref) => AccountRepository(errorReporter: ref.watch(errorReporterProvider)),
);

/// Borra la cuenta de la clienta (spec 009, RF-36, RF-39, RF-40; plan D-14).
class AccountDeleter {
  AccountDeleter(this._ref);

  final Ref _ref;

  /// Pide el borrado al servidor. Si va bien, llama a [onDeleted] (para
  /// navegar antes de que la vista se quede sin sesión) y cierra la sesión.
  /// Devuelve `null` si se borró, o por qué no.
  ///
  /// Con una cuenta de Apple en la app de iOS, antes vuelve a entrar con
  /// Apple y retira el acceso; si la persona cierra Apple, no se borra nada
  /// ([AccountDeletionFailure.cancelled]), y si falla, tampoco
  /// ([AccountDeletionFailure.failed]) (spec 013, RF-25, D-6).
  Future<AccountDeletionFailure?> delete({
    required void Function() onDeleted,
  }) async {
    final auth = _ref.read(authRepositoryProvider);
    final apple = appleAccessOnDeletion(
      appleAccount: auth.signedInWithApple,
      iosApp: isIosApp(isWeb: _ref.read(isWebProvider)),
    );
    if (apple == AppleAccessOnDeletion.revoke) {
      try {
        final code = await auth.reauthenticateWithAppleForDeletion();
        if (code == null) return AccountDeletionFailure.cancelled;
        await auth.revokeAppleToken(code);
      } catch (error, stack) {
        if (error is FirebaseAuthException &&
            authFailureForCode(error.code) == AuthFailure.cancelled) {
          return AccountDeletionFailure.cancelled;
        }
        _ref
            .read(errorReporterProvider)
            .record(
              error,
              stack,
              reason: 'No se pudo retirar el acceso de Apple',
            );
        return AccountDeletionFailure.failed;
      }
    }
    final failure = await _ref.read(accountRepositoryProvider).deleteAccount();
    if (failure != null) return failure;
    onDeleted();
    await _ref.read(authControllerProvider.notifier).signOut();
    return null;
  }
}

final accountDeletionProvider = Provider(AccountDeleter.new);

/// La app de iOS (no la web abierta en un iPhone).
bool isIosApp({required bool isWeb}) =>
    !isWeb && defaultTargetPlatform == TargetPlatform.iOS;
