import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../core/errors/error_reporting_logic.dart';

/// Registra los errores de la app (spec 015, plan § 2, D-1). Es el único
/// sitio que conoce Crashlytics: los controladores y los repositorios solo
/// ven esta interfaz.
abstract interface class ErrorReporter {
  /// Un error, siempre no fatal (RF-2, RF-3). [reason] es el texto fijo del
  /// sitio, sin datos de la persona; [uncaught] marca los que nadie
  /// controló.
  void record(
    Object error,
    StackTrace? stack, {
    required String reason,
    bool uncaught = false,
  });

  /// Un error del framework de Flutter, no controlado (RF-2).
  void recordFlutterError(FlutterErrorDetails details);

  /// La cuenta con sesión y su rol, o nada sin sesión (RF-7, RF-8).
  void setAccount({String? uid, String? role});

  /// La pantalla abierta, como patrón de ruta (RF-9).
  void setScreen(String screen);
}

/// El informador de Web, desarrollo y tests: solo escribe en la consola,
/// como antes de la spec 015 (RF-11, RF-14, RNF-3).
class DebugErrorReporter implements ErrorReporter {
  const DebugErrorReporter();

  @override
  void record(
    Object error,
    StackTrace? stack, {
    required String reason,
    bool uncaught = false,
  }) => debugPrint('$reason: $error');

  @override
  void recordFlutterError(FlutterErrorDetails details) =>
      debugPrint('Error de Flutter: ${details.exception}');

  @override
  void setAccount({String? uid, String? role}) {}

  @override
  void setScreen(String screen) {}
}

/// El error que se envía en lugar del original, con el texto de
/// [reportedMessage]: así nunca sale el mensaje de un error de Firebase o
/// del sistema (RF-10).
class ReportedError implements Exception {
  const ReportedError(this.message);

  final String message;

  @override
  String toString() => message;
}

/// El informador de Android/iOS en modo publicación: envía a Crashlytics
/// (RF-2 a RF-10). Si una llamada a Crashlytics falla, la ignora (RNF-2).
/// Ningún test lo crea (RNF-3).
class CrashlyticsErrorReporter implements ErrorReporter {
  CrashlyticsErrorReporter([FirebaseCrashlytics? crashlytics])
    : _crashlytics = crashlytics ?? FirebaseCrashlytics.instance;

  final FirebaseCrashlytics _crashlytics;
  final _debug = DebugErrorReporter();

  @override
  void record(
    Object error,
    StackTrace? stack, {
    required String reason,
    bool uncaught = false,
  }) {
    _debug.record(error, stack, reason: reason, uncaught: uncaught);
    _send(reportedErrorOf(error), stack, reason: reason, uncaught: uncaught);
  }

  @override
  void recordFlutterError(FlutterErrorDetails details) {
    _debug.recordFlutterError(details);
    _send(
      reportedErrorOf(details.exception),
      details.stack,
      reason: 'Error de Flutter',
      uncaught: true,
    );
  }

  @override
  void setAccount({String? uid, String? role}) {
    _safely(() => _crashlytics.setUserIdentifier(uid ?? ''));
    _safely(
      () => _crashlytics.setCustomKey(
        'role',
        roleOf(uid == null ? null : role) ?? 'none',
      ),
    );
  }

  @override
  void setScreen(String screen) =>
      _safely(() => _crashlytics.setCustomKey('screen', screen));

  void _send(
    ReportedError error,
    StackTrace? stack, {
    required String reason,
    required bool uncaught,
  }) {
    _safely(() async {
      await _crashlytics.setCustomKey('kind', uncaught ? 'uncaught' : 'caught');
      await _crashlytics.setCustomKey('reason', reason);
      await _crashlytics.recordError(
        error,
        stack,
        reason: reason,
        printDetails: false,
      );
    });
  }

  /// Ejecuta una llamada a Crashlytics sin dejar que su fallo, síncrono o
  /// asíncrono, llegue a la app (RNF-2).
  void _safely(Future<void> Function() call) {
    try {
      unawaited(call().catchError((Object _) {}));
    } catch (_) {}
  }
}

/// El informador de la app al arrancar, después de `Firebase.initializeApp`
/// (plan § 2 `main.dart`, D-5). En Android/iOS en modo publicación es el de
/// Crashlytics, con la recogida activada; en Android/iOS en desarrollo se
/// desactiva, porque el ajuste persiste y una compilación anterior de
/// publicación pudo dejarlo activado. En Web no hay Crashlytics (RF-14).
/// Si Crashlytics no está disponible, queda el de la consola (RNF-2).
Future<ErrorReporter> startErrorReporter({
  required bool isWeb,
  required bool isRelease,
}) async {
  if (isWeb) return DebugErrorReporter();
  final enabled = reportsToCrashlytics(isWeb: isWeb, isRelease: isRelease);
  try {
    await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(enabled);
    return enabled ? CrashlyticsErrorReporter() : DebugErrorReporter();
  } catch (e) {
    debugPrint('Crashlytics no disponible: $e');
    return DebugErrorReporter();
  }
}

/// El error que se envía para [error]: los externos (Firebase, la
/// plataforma, Google) solo con su tipo y su código; los de Dart y de la
/// app, con su mensaje (RF-10, plan D-2).
ReportedError reportedErrorOf(Object error) {
  final type = error.runtimeType.toString();
  return ReportedError(switch (error) {
    FirebaseException(:final code) => reportedMessage(
      type: type,
      code: code,
      external: true,
    ),
    PlatformException(:final code) => reportedMessage(
      type: type,
      code: code,
      external: true,
    ),
    GoogleSignInException(:final code) => reportedMessage(
      type: type,
      code: code.name,
      external: true,
    ),
    _ => reportedMessage(
      type: type,
      message: error.toString(),
      external: false,
    ),
  });
}
