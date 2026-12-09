import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/booking/providers/booking_provider.dart';
import '../app_version.dart';
import '../platform/platform_provider.dart';
import '../errors/error_reporting.dart';
import 'update_logic.dart';

/// Lee la versión mínima (spec 013, D-1). Los tests la sustituyen para no
/// tocar Firebase.
final minBuildFetcherProvider = Provider<Future<int?> Function()>(
  (ref) => ref.read(configRepositoryProvider).fetchMinBuild,
);

/// Si hay que actualizar la app antes de usarla (spec 013, RF-9 a RF-12).
/// Empieza en `false`: mientras no se sabe, la app se usa (RF-10).
/// `AppUpdateGate` llama a [check] al abrir la app y al volver a primer
/// plano.
class AppUpdateController extends Notifier<bool> {
  @override
  bool build() => false;

  /// Vuelve a leer la versión mínima. En Web no hace nada (RF-12).
  Future<void> check() async {
    if (ref.read(isWebProvider)) return;
    int? minBuild;
    try {
      minBuild = await ref.read(minBuildFetcherProvider)();
    } catch (error, stack) {
      ref
          .read(errorReporterProvider)
          .record(error, stack, reason: 'No se pudo leer la versión mínima');
      minBuild = null;
    }
    if (!ref.mounted) return;
    state = mustUpdate(installed: appBuild, minBuild: minBuild, isWeb: false);
  }
}

final appUpdateProvider = NotifierProvider<AppUpdateController, bool>(
  AppUpdateController.new,
);
