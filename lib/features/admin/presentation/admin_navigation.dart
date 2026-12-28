import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/platform/platform_provider.dart';
import '../logic/admin_section.dart';
import '../providers/admin_unsaved_provider.dart';
import 'admin_unsaved.dart';

/// Abre la página [location] del panel: en Web con `go`, para que tenga su
/// dirección y la de debajo siga montada (rutas anidadas); en Android/iOS
/// con `push` (spec 008, Navegación).
void openAdminPage(BuildContext context, WidgetRef ref, String location) {
  if (ref.read(isWebProvider)) {
    context.go(location);
  } else {
    context.push(location);
  }
}

/// El formulario de un cierre nuevo: la edición abierta desde sus turnos
/// que chocan vuelve a él (spec 008, Navegación).
const closureFormPath = '/admin/closures/new';

/// Abre la edición del turno [id] desde la agenda o, con [fromClosure],
/// desde los turnos que chocan con un cierre (spec 008, D-5). En Web con
/// `go`, para que la edición tenga su dirección y "atrás" del navegador
/// salga de ella; desde un cierre, como ruta hija del formulario, que sigue
/// debajo con lo elegido. En Android/iOS con `push`, como las demás páginas
/// del panel.
void openAdminEdit(
  BuildContext context,
  WidgetRef ref,
  String id, {
  bool fromClosure = false,
}) {
  if (ref.read(isWebProvider)) {
    final base = fromClosure ? closureFormPath : '/admin';
    context.go('$base/appointments/$id/edit');
  } else {
    context.push('/admin/appointments/$id/edit');
  }
}

/// Sale de la edición de un turno a donde se abrió (spec 008, RF-28, RF-30,
/// RF-35, Navegación): en Android/iOS vuelve atrás si puede; en Web, al
/// cierre si se abrió desde él y, si no, a la agenda (`/admin`).
void closeAdminEdit(BuildContext context, WidgetRef ref) {
  if (!ref.read(isWebProvider) && context.canPop()) {
    context.pop();
  } else if (GoRouterState.of(context).uri.path
      .startsWith('$closureFormPath/')) {
    context.go(closureFormPath);
  } else {
    context.go('/admin');
  }
}

/// Las direcciones de las páginas abiertas, de abajo arriba.
List<String> _pageStack(GoRouter router) => [
  for (final match in router.routerDelegate.currentConfiguration.matches)
    match.matchedLocation,
];

/// Abre la página principal de [section] desde una página de [current] (spec
/// 020, RF-5). En la principal de esa misma sección no hace nada. En Web, con
/// su dirección; en Android/iOS, dejando siempre la agenda debajo (plan § 3).
/// Con un formulario a medias, pregunta antes (RF-16).
Future<void> openAdminSection(
  BuildContext context,
  WidgetRef ref,
  AdminSection section, {
  required AdminSection current,
  required bool isSectionRoot,
}) async {
  if (isSectionRoot && section == current) return;
  final router = GoRouter.of(context);
  final isWeb = ref.read(isWebProvider);
  final forms = ref.read(adminUnsavedProvider).forms;
  if (!await confirmAdminLeave(context, forms) || !context.mounted) return;
  if (isWeb) {
    router.go(section.path);
    return;
  }
  final stack = _pageStack(router);
  final move = adminSectionMove(stack, section);
  for (var i = 0; i < move.pops; i++) {
    router.pop();
  }
  final push = move.push;
  if (!move.replace) {
    if (push != null) router.push(push);
    return;
  }
  // La agenda ocupa el sitio de la página de arriba. Si era la única, no se
  // puede sustituir: se va a ella.
  if (stack.length == 1) {
    router.go(AdminSection.agenda.path);
  } else {
    router.pushReplacement(AdminSection.agenda.path);
  }
  if (push != null) router.push(push);
}

/// Sale del panel (spec 020, RF-8): en Web, a la landing; en Android/iOS, a la
/// pantalla desde la que se abrió o, si no la hay, a Inicio. Con un formulario
/// a medias, pregunta antes (RF-16).
Future<void> leaveAdminPanel(BuildContext context, WidgetRef ref) async {
  final router = GoRouter.of(context);
  final isWeb = ref.read(isWebProvider);
  final forms = ref.read(adminUnsavedProvider).forms;
  if (!await confirmAdminLeave(context, forms) || !context.mounted) return;
  if (isWeb) {
    router.go('/');
    return;
  }
  final pops = adminExitPops(_pageStack(router));
  if (pops == null) {
    router.go('/home');
    return;
  }
  for (var i = 0; i < pops; i++) {
    router.pop();
  }
}
