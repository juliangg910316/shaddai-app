import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/error_reporter.dart';
import 'error_reporting_logic.dart';

/// El informador de errores de la app (spec 015, plan § 2). `main` lo
/// sustituye por el de Crashlytics en Android/iOS en modo publicación; por
/// defecto escribe en la consola, así que ningún test llega a Crashlytics
/// (RF-11, RF-14, RNF-3).
final errorReporterProvider = Provider<ErrorReporter>(
  (ref) => DebugErrorReporter(),
);

/// Registra los errores que nadie controla (RF-2, plan § 4.1, D-3): los del
/// framework y los asíncronos. Todos son no fatales: la app sigue abierta.
void installErrorHandlers(ErrorReporter reporter) {
  FlutterError.onError = (details) {
    // En desarrollo se siguen viendo en la consola, como siempre.
    FlutterError.presentError(details);
    reporter.recordFlutterError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    reporter.record(error, stack, reason: 'no controlado', uncaught: true);
    return true;
  };
}

/// Registra el error de un provider una vez, cuando falla (RF-3, plan D-4),
/// y no en cada `build` de la vista que lo muestra. Los fallos propios de
/// la app (enums como `AuthFailure.cancelled`) no cuentan (RF-4).
final class ErrorReportingObserver extends ProviderObserver {
  const ErrorReportingObserver(this.reporter);

  final ErrorReporter reporter;

  @override
  void providerDidFail(
    ProviderObserverContext context,
    Object error,
    StackTrace stackTrace,
  ) {
    if (!isReportableProviderError(error)) return;
    final provider = context.provider;
    final name = provider.name ?? provider.runtimeType.toString();
    reporter.record(error, stackTrace, reason: 'provider:$name');
  }
}
