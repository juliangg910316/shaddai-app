import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/providers/auth_provider.dart';
import '../router/app_router.dart';
import 'error_reporting.dart';
import 'error_reporting_logic.dart';

/// Anota en los informes de errores la cuenta, su rol y la pantalla abierta
/// (spec 015, RF-7 a RF-9, plan § 4.3). Va en el `builder` de
/// `MaterialApp.router` y no pinta nada: devuelve su hijo (RNF-1).
class ErrorContextSync extends ConsumerStatefulWidget {
  const ErrorContextSync({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<ErrorContextSync> createState() => _ErrorContextSyncState();
}

class _ErrorContextSyncState extends ConsumerState<ErrorContextSync> {
  GoRouter? _router;
  String? _screen;

  @override
  void initState() {
    super.initState();
    // La cuenta con sesión y su rol, o ninguna al cerrarla (RF-7, RF-8).
    // Mientras carga, se queda la anterior.
    ref.listenManual(currentUserProvider, (_, next) {
      if (next.isLoading || next.hasError) return;
      final user = next.value;
      ref
          .read(errorReporterProvider)
          .setAccount(uid: user?.uid, role: roleOf(user?.role));
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_syncScreen);
    super.dispose();
  }

  /// Se engancha al router de la app; si cambia, al nuevo.
  void _watchRouter(GoRouter router) {
    if (identical(router, _router)) return;
    _router?.routerDelegate.removeListener(_syncScreen);
    _router = router..routerDelegate.addListener(_syncScreen);
    _syncScreen();
  }

  /// La pantalla como patrón de ruta, sin ids ni consulta (RF-9, D-6). Una
  /// página abierta con `push` (la edición de la admin en Android/iOS) no
  /// cuenta en el `fullPath` de go_router: se toma la suya.
  void _syncScreen() {
    final config = _router?.routerDelegate.currentConfiguration;
    if (config == null || config.isEmpty) return;
    final last = config.matches.last;
    final fullPath = last is ImperativeRouteMatch
        ? last.matches.fullPath
        : config.fullPath;
    final screen = screenOf(fullPath);
    if (screen == _screen) return;
    _screen = screen;
    ref.read(errorReporterProvider).setScreen(screen);
  }

  @override
  Widget build(BuildContext context) {
    _watchRouter(ref.watch(goRouterProvider));
    return widget.child;
  }
}
