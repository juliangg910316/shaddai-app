import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/error_reporter.dart';

/// El informador de errores de la app (spec 015, plan § 2). `main` lo
/// sustituye por el de Crashlytics en Android/iOS en modo publicación; por
/// defecto escribe en la consola, así que ningún test llega a Crashlytics
/// (RF-11, RF-14, RNF-3).
final errorReporterProvider = Provider<ErrorReporter>(
  (ref) => DebugErrorReporter(),
);
