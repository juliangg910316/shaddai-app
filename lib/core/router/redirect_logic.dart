/// Reglas de redirección del router, sin Flutter ni Firebase (spec 002, D-3).
library;

/// Lo que el router sabe al decidir una redirección.
class RedirectInput {
  const RedirectInput({
    required this.isWeb,
    required this.path,
    this.query = const {},
    required this.isLoggedIn,
    required this.isUserLoading,
    required this.needsProfile,
    required this.isAdmin,
  });

  final bool isWeb;

  /// Ruta pedida, sin la query (p. ej. `/booking`).
  final String path;
  final Map<String, String> query;
  final bool isLoggedIn;

  /// La ficha de la usuaria en Firestore aún se está cargando.
  final bool isUserLoading;

  /// Tiene sesión y ficha, pero le falta el WhatsApp o, si Apple no lo dio,
  /// el nombre (spec 013, RF-23): la captura los pide.
  final bool needsProfile;
  final bool isAdmin;
}

/// Destinos a los que se puede volver tras el login (`?next=`), además de
/// la página de entrada de cada plataforma.
const _allowedNext = {
  '/booking',
  '/profile',
  '/admin',
  '/admin/users',
  '/admin/settings',
  '/admin/services',
  '/admin/closures',
  '/admin/closures/new',
  '/admin/shop',
  '/admin/shop/new',
  '/admin/shop/invoices',
  '/admin/shop/invoices/new',
};

/// La edición de un turno por la admin (spec 008):
/// `/admin/appointments/<id>/edit` o, abierta desde un cierre en Web,
/// `/admin/closures/new/appointments/<id>/edit`.
final _adminEditPath = RegExp(
  r'^/admin(/closures/new)?/appointments/[A-Za-z0-9_-]{1,64}/edit$',
);

/// Detalle o edición de un producto de tienda (spec 017, RF-3):
/// `/admin/shop/<id>` o `/admin/shop/<id>/edit`.
final _adminShopPath = RegExp(r'^/admin/shop/[A-Za-z0-9_-]{1,64}(/edit)?$');

/// Detalle de una factura de tienda (spec 018, RF-3):
/// `/admin/shop/invoices/<id>`.
final _adminShopInvoicePath = RegExp(
  r'^/admin/shop/invoices/[A-Za-z0-9_-]{1,64}$',
);

bool _isAllowed(String? next, Set<String> allowed) =>
    next != null &&
    (allowed.contains(next) ||
        _adminEditPath.hasMatch(next) ||
        _adminShopPath.hasMatch(next) ||
        _adminShopInvoicePath.hasMatch(next));

/// En Android/iOS también se vuelve a las pestañas Inicio y Servicios.
const _allowedNextMobile = {..._allowedNext, '/home', '/services'};

/// Páginas de cuenta de Web: piden sesión y el perfil completo.
bool _isAccountPage(String path) =>
    path == '/booking' ||
    path == '/profile' ||
    path == '/admin' ||
    path.startsWith('/admin/');

bool _isAdminPage(String path) =>
    path == '/admin' || path.startsWith('/admin/');

/// Id de un servicio o combo en `/booking?service=<id>` (spec 005, RF-40).
final _bookableId = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

/// `/booking` con una sola clave `service` o `combo` y un id válido, tal
/// cual; `/booking` con cualquier otra query, sin ella; y `null` si [next]
/// no es `/booking` con query (spec 005, RF-41, RF-42).
String? _safeBooking(String next) {
  if (!next.startsWith('/booking?')) return null;
  final uri = Uri.tryParse(next);
  if (uri == null || uri.path != '/booking') return '/booking';
  final query = uri.queryParametersAll;
  if (query.length == 1) {
    final MapEntry(:key, :value) = query.entries.single;
    if ((key == 'service' || key == 'combo') &&
        value.length == 1 &&
        _bookableId.hasMatch(value.single)) {
      return Uri(
        path: '/booking',
        queryParameters: {key: value.single},
      ).toString();
    }
  }
  return '/booking';
}

/// [next] si es un destino interno conocido; si no, la página de entrada: la
/// landing en Web, Inicio en Android/iOS. Así un enlace manipulado no saca a
/// la persona de la app tras el login (spec 002, D-4). La reserva puede
/// llevar el servicio pedido ([_safeBooking]).
String safeNext(String? next, {required bool isWeb}) {
  final booking = next == null ? null : _safeBooking(next);
  if (booking != null) return booking;
  if (isWeb) return next == '/' || _isAllowed(next, _allowedNext) ? next! : '/';
  return _isAllowed(next, _allowedNextMobile) ? next! : '/home';
}

String _withNext(String path, String next) =>
    Uri(path: path, queryParameters: {'next': next}).toString();

/// A dónde volver tras el login o la captura: la ruta pedida y, en la
/// reserva, también su query, para no perder el servicio pedido (spec 005,
/// RF-41, RF-42).
String _nextOf(RedirectInput input) =>
    input.path == '/booking' && input.query.isNotEmpty
    ? Uri(path: input.path, queryParameters: input.query).toString()
    : input.path;

/// Ruta a la que hay que ir, o `null` para quedarse en [RedirectInput.path].
String? resolveRedirect(RedirectInput input) =>
    input.isWeb ? _web(input) : _mobile(input);

/// Android/iOS (spec 003). Sin sesión no se redirige: la pestaña Reservas
/// muestra su propio aviso de inicio de sesión (RF-16). La captura de
/// WhatsApp devuelve a la pestaña de origen (RF-17).
String? _mobile(RedirectInput input) {
  final path = input.path;

  if (!input.isLoggedIn) return null;
  // Con la ficha cargando no se redirige con datos incompletos.
  if (input.isUserLoading) return null;

  if (input.needsProfile) {
    if (path == '/capture_phone') return null;
    final next = safeNext(input.query['next'] ?? _nextOf(input), isWeb: false);
    return _withNext('/capture_phone', next);
  }
  if (path == '/login' || path == '/capture_phone') {
    return safeNext(input.query['next'], isWeb: false);
  }
  return null;
}

/// Web: landing pública y páginas de cuenta (spec 002, plan § 4).
String? _web(RedirectInput input) {
  final path = input.path;

  // Direcciones de las pestañas móviles (RF-29).
  if (path == '/home') return '/';
  if (path == '/services') return '/?section=prices';

  final isAccountPage = _isAccountPage(path);

  // Sin sesión, las páginas de cuenta piden iniciarla y vuelven después
  // (RF-19, RF-29; también si la sesión caducó).
  if (!input.isLoggedIn) {
    return isAccountPage
        ? _withNext('/login', safeNext(_nextOf(input), isWeb: true))
        : null;
  }
  if (input.isUserLoading) return null;

  // Con el perfil incompleto, la landing se ve; las páginas de cuenta lo
  // piden antes.
  if (input.needsProfile) {
    if (path == '/capture_phone') return null;
    if (isAccountPage || path == '/login') {
      return _withNext(
        '/capture_phone',
        safeNext(input.query['next'] ?? _nextOf(input), isWeb: true),
      );
    }
    return null;
  }

  // La guarda de admin es solo de interfaz: la seguridad va en las reglas de
  // Firestore (spec 012).
  if (_isAdminPage(path) && !input.isAdmin) return '/';

  // Tras el login o la captura, al destino pedido o a la landing (RF-20, RF-24).
  if (path == '/login' || path == '/capture_phone') {
    return safeNext(input.query['next'], isWeb: true);
  }
  return null;
}
