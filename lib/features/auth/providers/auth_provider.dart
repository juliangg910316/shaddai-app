import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/errors/error_reporting.dart';
import '../../../data/repositories/user_repository.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/models/user_model.dart';
import '../../admin/providers/admin_push_provider.dart';
import '../logic/auth_errors.dart';
import '../../../data/error_reporter.dart';
import 'auth_failure.dart';

final authRepositoryProvider = Provider(
  (ref) => AuthRepository(errorReporter: ref.watch(errorReporterProvider)),
);
final userRepositoryProvider = Provider((ref) => UserRepository());

final authStateProvider = StreamProvider((ref) {
  return ref.watch(authRepositoryProvider).authStateChanges;
});

/// La ficha de la usuaria con sesión, en vivo: un bloqueo o un cambio de rol
/// llegan sin recargar (spec 005, RF-38, D-5). `null` sin sesión o sin ficha.
final currentUserProvider = StreamProvider<UserModel?>((ref) {
  final authUser = ref.watch(authStateProvider).value;
  if (authUser == null) return Stream.value(null);

  return ref.read(userRepositoryProvider).watchUser(authUser.uid);
});

void _noop() {}

class AuthController extends StateNotifier<AsyncValue<void>> {
  final AuthRepository _authRepo;
  final UserRepository _userRepo;
  StreamSubscription<GoogleSignInAuthenticationEvent>? _webAuthSubscription;

  /// Vuelve a leer la ficha de la usuaria con sesión.
  final void Function() _reloadCurrentUser;

  /// Lo que se hace antes de cerrar sesión: dar de baja el dispositivo de la
  /// admin para los avisos push (spec 011, RF-20, plan D-7).
  final Future<void> Function()? _beforeSignOut;

  /// Cuánto se espera a [_beforeSignOut] antes de cerrar sesión igual
  /// (RF-25).
  final Duration _beforeSignOutTimeout;

  static const defaultBeforeSignOutTimeout = Duration(seconds: 5);

  /// Registra los fallos técnicos; no la cancelación, `blocked` ni
  /// `useGoogle` (spec 015, RF-4).
  final ErrorReporter _reporter;

  AuthController(
    this._authRepo,
    this._userRepo, {
    void Function()? reloadCurrentUser,
    this._beforeSignOut,
    this._beforeSignOutTimeout = defaultBeforeSignOutTimeout,
    ErrorReporter errorReporter = const DebugErrorReporter(),
  }) : _reloadCurrentUser = reloadCurrentUser ?? _noop,
       _reporter = errorReporter,
       super(const AsyncData(null)) {
    // Web has no imperative sign-in call: the user completes sign-in by
    // interacting with the GIS button rendered via renderButton(), and the
    // result arrives on this stream instead of a returned credential.
    if (kIsWeb) {
      _authRepo.ensureInitialized().then((_) {
        _webAuthSubscription = _authRepo.authenticationEvents.listen(
          _handleWebAuthEvent,
        );
      });
    }
  }

  Future<void> _handleWebAuthEvent(
    GoogleSignInAuthenticationEvent event,
  ) async {
    if (event is! GoogleSignInAuthenticationEventSignIn) return;
    state = const AsyncLoading();
    try {
      final credential = await _authRepo.signInWithGoogleAccount(event.user);
      await _syncFirestoreUser(credential);
    } catch (e, st) {
      _fail(e, st);
    }
  }

  Future<void> signInWithGoogle() async {
    state = const AsyncLoading();
    try {
      final credential = await _authRepo.signInWithGoogle();
      await _syncFirestoreUser(credential);
    } catch (e, st) {
      _fail(e, st);
    }
  }

  /// Inicio de sesión con Apple (spec 013, RF-22, RF-24, RF-26): la ficha se
  /// crea y se comprueba igual que con Google.
  Future<void> signInWithApple() async {
    state = const AsyncLoading();
    try {
      final credential = await _authRepo.signInWithApple();
      await _syncFirestoreUser(credential);
    } catch (e, st) {
      final failure = authFailureForCode(
        e is FirebaseAuthException ? e.code : null,
      );
      if (failure == AuthFailure.unknown) {
        _reporter.record(e, st, reason: 'Error con Apple');
      }
      state = AsyncError(failure, st);
    }
  }

  /// Error técnico de un servicio externo: al log, y a la vista solo
  /// [AuthFailure.unknown] (RF-22).
  void _fail(Object error, StackTrace stackTrace) {
    _reporter.record(error, stackTrace, reason: 'Error al iniciar sesión');
    state = AsyncError(AuthFailure.unknown, stackTrace);
  }

  Future<void> _syncFirestoreUser(UserCredential? credential) async {
    // El repositorio devuelve null cuando se cancela el diálogo de Google.
    if (credential == null) {
      state = AsyncError(AuthFailure.cancelled, StackTrace.current);
      return;
    }
    if (credential.user != null) {
      final fbUser = credential.user!;

      // Check if user exists in Firestore
      final existingUser = await _userRepo.getUser(fbUser.uid);

      if (existingUser == null) {
        // Create new user in Firestore
        final newUser = UserModel(
          uid: fbUser.uid,
          email: fbUser.email ?? '',
          displayName: fbUser.displayName ?? '',
          photoUrl: fbUser.photoURL,
        );
        await _userRepo.saveUser(newUser);
        // La sesión se avisa antes de crear la ficha, así que
        // `currentUserProvider` la leyó vacía: sin esto no se pide el
        // WhatsApp hasta reiniciar la app.
        _reloadCurrentUser();
      } else if (existingUser.isBlocked) {
        await _authRepo.signOut();
        state = AsyncError(AuthFailure.blocked, StackTrace.current);
        return;
      }
    }
    state = const AsyncData(null);
  }

  /// Cierra la sesión. Antes da de baja el dispositivo para los avisos; si
  /// eso falla o tarda más de [_beforeSignOutTimeout], la sesión se cierra
  /// igual (spec 011, RF-20, RF-25).
  Future<void> signOut() async {
    final before = _beforeSignOut;
    if (before != null) {
      try {
        await before().timeout(_beforeSignOutTimeout);
      } catch (e, stack) {
        _reporter.record(
          e,
          stack,
          reason: 'Cierre de sesión sin dar de baja el dispositivo',
        );
      }
    }
    await _authRepo.signOut();
  }

  @override
  void dispose() {
    _webAuthSubscription?.cancel();
    super.dispose();
  }
}

final authControllerProvider =
    StateNotifierProvider<AuthController, AsyncValue<void>>((ref) {
      return AuthController(
        ref.read(authRepositoryProvider),
        ref.read(userRepositoryProvider),
        reloadCurrentUser: () => ref.invalidate(currentUserProvider),
        beforeSignOut: () => ref.read(adminPushControllerProvider).unregister(),
        errorReporter: ref.read(errorReporterProvider),
      );
    });
