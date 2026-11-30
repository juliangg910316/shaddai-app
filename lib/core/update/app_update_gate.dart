import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../platform/platform_provider.dart';
import 'app_update_provider.dart';
import 'update_required_view.dart';

/// Tapa toda la app con [UpdateRequiredView] cuando es más antigua que la
/// versión mínima (spec 013, RF-9, plan D-9). Comprueba al abrir la app y al
/// volver a primer plano (RF-11). En Web devuelve [child] sin más (RF-12).
class AppUpdateGate extends ConsumerWidget {
  const AppUpdateGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(isWebProvider)) return child;
    return _MobileUpdateGate(child: child);
  }
}

class _MobileUpdateGate extends ConsumerStatefulWidget {
  const _MobileUpdateGate({required this.child});

  final Widget child;

  @override
  ConsumerState<_MobileUpdateGate> createState() => _MobileUpdateGateState();
}

class _MobileUpdateGateState extends ConsumerState<_MobileUpdateGate> {
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    // Fuera del build: comprobar cambia el provider.
    Future.microtask(() {
      if (!mounted) return;
      final controller = ref.read(appUpdateProvider.notifier);
      controller.check();
      _lifecycle = AppLifecycleListener(onResume: controller.check);
    });
  }

  @override
  void dispose() {
    _lifecycle?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Lo que se estaba eligiendo se pierde: la spec lo acepta (casos límite).
    if (ref.watch(appUpdateProvider)) return const UpdateRequiredView();
    return widget.child;
  }
}
