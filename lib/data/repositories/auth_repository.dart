import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../error_reporter.dart';

class AuthRepository {
  final FirebaseAuth _auth;
  final GoogleSignIn _googleSignIn;

  /// Registra los errores al entrar con Google, salvo que la persona cierre
  /// la ventana (spec 015, RF-4).
  final ErrorReporter _reporter;

  // OAuth "Web application" client auto-created by Firebase Auth for this
  // project (see android/app/google-services.json, client_type 3). GIS on
  // web needs this explicitly; native platforms pick their client id up
  // from google-services.json / GoogleService-Info.plist instead.
  static const _webClientId =
      '788834679654-nic5seginmam9rtruq46g36g9pet3q9e.apps.googleusercontent.com';

  AuthRepository({
    FirebaseAuth? auth,
    GoogleSignIn? googleSignIn,
    ErrorReporter errorReporter = const DebugErrorReporter(),
  }) : _auth = auth ?? FirebaseAuth.instance,
       _googleSignIn = googleSignIn ?? GoogleSignIn.instance,
       _reporter = errorReporter;

  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  // GoogleSignIn.initialize() must be called exactly once and awaited before
  // any other method is used; memoize so repeated calls (e.g. from every
  // sign-in attempt) don't re-trigger it.
  Future<void>? _initFuture;

  Future<void> ensureInitialized() {
    return _initFuture ??= _googleSignIn.initialize(
      clientId: kIsWeb ? _webClientId : null,
    );
  }

  /// Fires when a user completes sign-in/sign-out, notably via the web
  /// GIS button rendered by `google_sign_in_web/web_only.dart`.
  Stream<GoogleSignInAuthenticationEvent> get authenticationEvents =>
      _googleSignIn.authenticationEvents;

  Future<UserCredential?> signInWithGoogle() async {
    try {
      await ensureInitialized();
      final googleUser = await _googleSignIn.authenticate();
      return await signInWithGoogleAccount(googleUser);
    } catch (e, stack) {
      if (e is GoogleSignInException &&
          e.code == GoogleSignInExceptionCode.canceled) {
        // La persona cerró la ventana: no es un error (spec 015, RF-4).
        debugPrint('Google Sign In cancelado');
      } else {
        _reporter.record(e, stack, reason: 'Error en Google Sign In');
      }
      return null;
    }
  }

  Future<UserCredential?> signInWithGoogleAccount(
    GoogleSignInAccount account,
  ) async {
    final credential = GoogleAuthProvider.credential(
      idToken: account.authentication.idToken,
    );
    return await _auth.signInWithCredential(credential);
  }

  /// Inicio de sesión con Apple (spec 013, RF-21, D-10): la hoja del sistema
  /// en iOS, la página de Apple en Android y su ventana en la web, todo con
  /// el proveedor de Firebase. Los errores, también la cancelación, se
  /// lanzan como `FirebaseAuthException` y los traduce el controlador.
  Future<UserCredential?> signInWithApple() {
    final provider = AppleAuthProvider()
      ..addScope('email')
      ..addScope('name');
    return kIsWeb
        ? _auth.signInWithPopup(provider)
        : _auth.signInWithProvider(provider);
  }

  /// Si la sesión es de Apple (spec 013, RF-25).
  bool get signedInWithApple =>
      _auth.currentUser?.providerData.any(
        (info) => info.providerId == 'apple.com',
      ) ??
      false;

  /// Vuelve a entrar con Apple antes de borrar la cuenta, para obtener el
  /// código con el que se retira el acceso (spec 013, RF-25, D-6). Solo en
  /// la app de iOS. Devuelve `null` sin sesión o sin código; los fallos,
  /// también la cancelación, se lanzan como `FirebaseAuthException`.
  Future<String?> reauthenticateWithAppleForDeletion() async {
    final user = _auth.currentUser;
    if (user == null) return null;
    final credential = await user.reauthenticateWithProvider(
      AppleAuthProvider(),
    );
    return credential.additionalUserInfo?.authorizationCode;
  }

  /// Retira el acceso de la app en la cuenta de Apple (spec 013, RF-25).
  /// Firebase solo lo hace en iOS (D-6).
  Future<void> revokeAppleToken(String authorizationCode) =>
      _auth.revokeTokenWithAuthorizationCode(authorizationCode);

  Future<void> signOut() async {
    await _googleSignIn.signOut();
    await _auth.signOut();
  }
}
