/// Las secciones del panel y los pasos para ir a ellas o salir, sin Flutter ni
/// Firebase (spec 020, plan § 3).
///
/// Las pilas son las direcciones de las páginas abiertas, de abajo arriba.
library;

/// Las secciones, en el orden del menú (RF-3).
enum AdminSection {
  agenda('/admin'),
  clients('/admin/users'),
  services('/admin/services'),
  closures('/admin/closures'),
  shop('/admin/shop'),
  schedule('/admin/settings');

  const AdminSection(this.path);

  /// La dirección de su página principal.
  final String path;
}

/// Cómo ir a [target] en el móvil, donde la agenda queda siempre debajo de las
/// otras secciones (RF-5): cerrar `pops` páginas; si `replace`, cambiar la de
/// arriba por la agenda (no estaba en la pila); y abrir `push`, si lo hay.
({int pops, bool replace, String? push}) adminSectionMove(
  List<String> stack,
  AdminSection target,
) {
  final agenda = AdminSection.agenda.path;
  final push = target.path == agenda ? null : target.path;
  final root = stack.indexOf(agenda);
  if (root < 0) return (pops: 0, replace: true, push: push);

  final top = stack.length - 1;
  final open = stack.indexOf(target.path, root);
  if (open >= 0) return (pops: top - open, replace: false, push: null);
  return (pops: top - root, replace: false, push: push);
}

/// Cuántas páginas cerrar para salir del panel en el móvil (RF-8): desde la
/// primera del panel hasta la de arriba. `null` si no hay ninguna página
/// debajo de ellas.
int? adminExitPops(List<String> stack) {
  final agenda = AdminSection.agenda.path;
  final first = stack.indexWhere(
    (path) => path == agenda || path.startsWith('$agenda/'),
  );
  return first > 0 ? stack.length - first : null;
}
