import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/logic/profile_completion.dart';
import '../../features/legal/logic/legal_links.dart';
import '../../features/legal/presentation/legal_page_view.dart';
import '../../features/navigation/presentation/main_scaffold.dart';
import '../../features/home/presentation/home_view.dart';
import '../../features/auth/presentation/login_view.dart';
import '../../features/auth/presentation/phone_capture_view.dart';
import '../../features/auth/providers/auth_provider.dart';
import '../../features/booking/logic/booking_request.dart';
import '../../features/booking/presentation/booking_view.dart';
import '../../features/admin/logic/admin_section.dart';
import '../../features/admin/presentation/admin_dashboard_view.dart';
import '../../features/admin/presentation/admin_frame.dart';
import '../../features/admin/presentation/admin_closure_form_view.dart';
import '../../features/admin/presentation/admin_edit_view.dart';
import '../../features/admin/presentation/admin_closures_view.dart';
import '../../features/admin/presentation/admin_users_view.dart';
import '../../features/admin/presentation/admin_category_form_view.dart';
import '../../features/admin/presentation/admin_combo_form_view.dart';
import '../../features/admin/presentation/admin_price_item_form_view.dart';
import '../../features/admin/presentation/admin_services_view.dart';
import '../../features/admin/presentation/admin_settings_view.dart';
import '../../features/shop/presentation/admin_shop_invoice_detail_view.dart';
import '../../features/shop/presentation/admin_shop_invoice_form_view.dart';
import '../../features/shop/presentation/admin_shop_product_detail_view.dart';
import '../../features/shop/presentation/admin_shop_product_form_view.dart';
import '../../features/shop/presentation/admin_shop_view.dart';
import '../../data/models/price_list_model.dart';
import '../../features/services/logic/price_list_view_logic.dart';
import '../../features/services/presentation/price_detail_view.dart';
import '../../features/services/presentation/services_view.dart';
import '../../features/profile/presentation/profile_view.dart';
import '../../features/landing/landing_section.dart';
import '../../features/landing/presentation/landing_page.dart';
import '../../features/navigation/presentation/web_shell.dart';
import '../platform/platform_provider.dart';
import 'redirect_logic.dart';

// Placeholder views for other tabs
class PlaceholderView extends StatelessWidget {
  final String title;
  const PlaceholderView({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(child: Text(title)),
    );
  }
}

final rootNavigatorKey = GlobalKey<NavigatorState>();
final sectionNavigatorKeyHome = GlobalKey<NavigatorState>();
final sectionNavigatorKeyServices = GlobalKey<NavigatorState>();
final sectionNavigatorKeyBooking = GlobalKey<NavigatorState>();
final sectionNavigatorKeyProfile = GlobalKey<NavigatorState>();

class RouterNotifier extends ChangeNotifier {
  final Ref _ref;

  RouterNotifier(this._ref) {
    _ref.listen(authStateProvider, (_, _) => notifyListeners());
    _ref.listen(currentUserProvider, (_, _) => notifyListeners());
  }
}

final routerNotifierProvider = Provider<RouterNotifier>((ref) {
  return RouterNotifier(ref);
});

final goRouterProvider = Provider<GoRouter>((ref) {
  final notifier = ref.watch(routerNotifierProvider);
  final isWeb = ref.watch(isWebProvider);

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: isWeb ? '/' : '/home',
    refreshListenable: notifier,
    // Las reglas viven en la función pura `resolveRedirect` (spec 002, D-3).
    redirect: (context, state) {
      final currentUser = ref.read(currentUserProvider);
      final user = currentUser.value;

      return resolveRedirect(
        RedirectInput(
          isWeb: isWeb,
          path: state.uri.path,
          query: state.uri.queryParameters,
          isLoggedIn: ref.read(authStateProvider).value != null,
          isUserLoading: currentUser.isLoading,
          needsProfile: needsProfileCompletion(user),
          isAdmin: user?.role == 'admin',
        ),
      );
    },
    routes: isWeb ? _webRoutes() : _mobileRoutes(),
  );
});

/// Formulario de servicio o adicional; `?kind=addon` al crear un adicional.
Widget _priceItemForm(GoRouterState state) => AdminPriceItemFormView(
  categoryId: state.pathParameters['categoryId']!,
  itemId: state.pathParameters['id']!,
  kind: PriceItemKind.fromName(state.uri.queryParameters['kind']),
);

/// Una página del panel, con su marco (spec 020, D-1). [root] marca la página
/// principal de la sección.
Widget _admin(AdminSection section, Widget child, {bool root = false}) =>
    AdminFrame(section: section, isSectionRoot: root, child: child);

/// Web: todas las páginas dentro de [WebShell], con la barra superior
/// (spec 002, RF-13). La landing es la entrada.
List<RouteBase> _webRoutes() => [
  ShellRoute(
    builder: (context, state, child) => WebShell(child: child),
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => LandingPage(
          key: landingPageKey,
          section: LandingSection.fromQuery(
            state.uri.queryParameters['section'],
          ),
        ),
        routes: [
          // Detalle de un servicio o combo: público, con su dirección propia
          // (`/services/service/:id`). Es hija de la landing para que esta
          // siga debajo: "atrás" vuelve a ella en la misma posición (spec
          // 004, RF-43, D-7).
          GoRoute(
            path: 'services/:kind/:id',
            builder: (context, state) => WebPriceDetailPage(
              kind: DetailKind.fromPath(state.pathParameters['kind']),
              id: state.pathParameters['id']!,
            ),
          ),
        ],
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const WebAccountPage(child: LoginView()),
      ),
      GoRoute(
        path: '/capture_phone',
        builder: (context, state) =>
            const WebAccountPage(child: PhoneCaptureView()),
      ),
      // Páginas legales, públicas (spec 013, RF-13 a RF-15; plan D-4).
      for (final page in LegalPage.values)
        GoRoute(
          path: page.route,
          builder: (context, state) => WebAccountPage(
            child: LegalPageView(
              page: page,
              languageQuery: state.uri.queryParameters['lang'],
            ),
          ),
        ),
      GoRoute(
        path: '/booking',
        builder: (context, state) => WebAccountPage(
          child: BookingView(
            request: bookingRequestOf(state.uri.queryParameters),
          ),
        ),
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const WebAccountPage(child: ProfileView()),
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) =>
            _admin(AdminSection.agenda, const AdminDashboardView(), root: true),
        // Cierres de la agenda (spec 008, RF-1), anidados: cada página queda
        // debajo de la siguiente, como en Android/iOS, y la edición de un
        // turno que choca vuelve al cierre con lo elegido (Navegación).
        routes: [
          GoRoute(
            path: 'closures',
            builder: (context, state) => _admin(
              AdminSection.closures,
              const AdminClosuresView(),
              root: true,
            ),
            routes: [
              GoRoute(
                path: 'new',
                builder: (context, state) =>
                    _admin(AdminSection.closures, const AdminClosureFormView()),
                routes: [
                  GoRoute(
                    path: 'appointments/:id/edit',
                    builder: (context, state) => _admin(
                      AdminSection.agenda,
                      AdminAppointmentEditView(
                        appointmentId: state.pathParameters['id']!,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          // Stock de tienda (spec 017, RF-1, RF-3, RF-22), anidado bajo `/admin`
          // para conservar el historial de navegación y el botón Atrás en AppBar.
          GoRoute(
            path: 'shop',
            builder: (context, state) =>
                _admin(AdminSection.shop, const AdminShopView(), root: true),
            routes: [
              GoRoute(
                path: 'new',
                builder: (context, state) =>
                    _admin(AdminSection.shop, const AdminShopProductFormView()),
              ),
              GoRoute(
                path: 'invoices',
                builder: (context, state) => _admin(
                  AdminSection.shop,
                  const AdminShopView(initialTab: ShopTab.invoices),
                  root: true,
                ),
                routes: [
                  GoRoute(
                    path: 'new',
                    builder: (context, state) => _admin(
                      AdminSection.shop,
                      const AdminShopInvoiceFormView(),
                    ),
                  ),
                  GoRoute(
                    path: ':invoiceId',
                    builder: (context, state) => _admin(
                      AdminSection.shop,
                      AdminShopInvoiceDetailView(
                        invoiceId: state.pathParameters['invoiceId']!,
                      ),
                    ),
                  ),
                ],
              ),
              GoRoute(
                path: ':id',
                builder: (context, state) => _admin(
                  AdminSection.shop,
                  AdminShopProductDetailView(
                    productId: state.pathParameters['id']!,
                  ),
                ),
                routes: [
                  GoRoute(
                    path: 'edit',
                    builder: (context, state) => _admin(
                      AdminSection.shop,
                      AdminShopProductFormView(
                        productId: state.pathParameters['id']!,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/admin/users',
        builder: (context, state) =>
            _admin(AdminSection.clients, const AdminUsersView(), root: true),
      ),
      GoRoute(
        path: '/admin/settings',
        builder: (context, state) => _admin(
          AdminSection.schedule,
          const AdminSettingsView(),
          root: true,
        ),
      ),
      // La edición de un turno por la admin (spec 008, RF-19).
      GoRoute(
        path: '/admin/appointments/:id/edit',
        builder: (context, state) => _admin(
          AdminSection.agenda,
          AdminAppointmentEditView(appointmentId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/admin/services',
        builder: (context, state) => _admin(
          AdminSection.services,
          const AdminServicesView(),
          root: true,
        ),
      ),
      GoRoute(
        path: '/admin/services/category/:id',
        builder: (context, state) => _admin(
          AdminSection.services,
          AdminCategoryFormView(categoryId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/admin/services/category/:categoryId/item/:id',
        builder: (context, state) =>
            _admin(AdminSection.services, _priceItemForm(state)),
      ),
      GoRoute(
        path: '/admin/services/combo/:id',
        builder: (context, state) => _admin(
          AdminSection.services,
          AdminComboFormView(comboId: state.pathParameters['id']!),
        ),
      ),
      // Direcciones de las pestañas móviles: `resolveRedirect` las lleva a
      // la landing antes de que se muestren (RF-29).
      GoRoute(path: '/home', builder: (context, state) => const SizedBox()),
      GoRoute(path: '/services', builder: (context, state) => const SizedBox()),
    ],
  ),
];

/// Android/iOS: la barra inferior con sus cuatro pestañas, sin cambios.
List<RouteBase> _mobileRoutes() => [
  GoRoute(
    path: '/admin',
    builder: (context, state) =>
        _admin(AdminSection.agenda, const AdminDashboardView(), root: true),
  ),
  GoRoute(
    path: '/admin/users',
    builder: (context, state) =>
        _admin(AdminSection.clients, const AdminUsersView(), root: true),
  ),
  GoRoute(
    path: '/admin/settings',
    builder: (context, state) =>
        _admin(AdminSection.schedule, const AdminSettingsView(), root: true),
  ),
  // Cierres de la agenda (spec 008, RF-1).
  GoRoute(
    path: '/admin/closures',
    builder: (context, state) =>
        _admin(AdminSection.closures, const AdminClosuresView(), root: true),
  ),
  GoRoute(
    path: '/admin/closures/new',
    builder: (context, state) =>
        _admin(AdminSection.closures, const AdminClosureFormView()),
  ),
  // La edición de un turno por la admin (spec 008, RF-19).
  GoRoute(
    path: '/admin/appointments/:id/edit',
    builder: (context, state) => _admin(
      AdminSection.agenda,
      AdminAppointmentEditView(appointmentId: state.pathParameters['id']!),
    ),
  ),
  GoRoute(
    path: '/admin/services',
    builder: (context, state) =>
        _admin(AdminSection.services, const AdminServicesView(), root: true),
  ),
  GoRoute(
    path: '/admin/services/category/:id',
    builder: (context, state) => _admin(
      AdminSection.services,
      AdminCategoryFormView(categoryId: state.pathParameters['id']!),
    ),
  ),
  GoRoute(
    path: '/admin/services/category/:categoryId/item/:id',
    builder: (context, state) =>
        _admin(AdminSection.services, _priceItemForm(state)),
  ),
  GoRoute(
    path: '/admin/services/combo/:id',
    builder: (context, state) => _admin(
      AdminSection.services,
      AdminComboFormView(comboId: state.pathParameters['id']!),
    ),
  ),
  // Stock de tienda (spec 017, RF-1, RF-22).
  GoRoute(
    path: '/admin/shop',
    builder: (context, state) =>
        _admin(AdminSection.shop, const AdminShopView(), root: true),
  ),
  GoRoute(
    path: '/admin/shop/new',
    builder: (context, state) =>
        _admin(AdminSection.shop, const AdminShopProductFormView()),
  ),
  GoRoute(
    path: '/admin/shop/invoices',
    builder: (context, state) => _admin(
      AdminSection.shop,
      const AdminShopView(initialTab: ShopTab.invoices),
      root: true,
    ),
  ),
  GoRoute(
    path: '/admin/shop/invoices/new',
    builder: (context, state) =>
        _admin(AdminSection.shop, const AdminShopInvoiceFormView()),
  ),
  GoRoute(
    path: '/admin/shop/invoices/:invoiceId',
    builder: (context, state) => _admin(
      AdminSection.shop,
      AdminShopInvoiceDetailView(invoiceId: state.pathParameters['invoiceId']!),
    ),
  ),
  GoRoute(
    path: '/admin/shop/:id',
    builder: (context, state) => _admin(
      AdminSection.shop,
      AdminShopProductDetailView(productId: state.pathParameters['id']!),
    ),
  ),
  GoRoute(
    path: '/admin/shop/:id/edit',
    builder: (context, state) => _admin(
      AdminSection.shop,
      AdminShopProductFormView(productId: state.pathParameters['id']!),
    ),
  ),
  GoRoute(path: '/login', builder: (context, state) => const LoginView()),
  GoRoute(
    path: '/capture_phone',
    builder: (context, state) => const PhoneCaptureView(),
  ),
  StatefulShellRoute.indexedStack(
    builder: (context, state, navigationShell) {
      return MainScaffold(navigationShell: navigationShell);
    },
    branches: [
      StatefulShellBranch(
        navigatorKey: sectionNavigatorKeyHome,
        routes: [
          GoRoute(path: '/home', builder: (context, state) => const HomeView()),
        ],
      ),
      StatefulShellBranch(
        navigatorKey: sectionNavigatorKeyServices,
        routes: [
          GoRoute(
            path: '/services',
            builder: (context, state) => const ServicesView(),
            routes: [
              // Detalle de un servicio o combo, dentro de la pestaña: la
              // barra inferior sigue visible y la lista, debajo (spec 004,
              // D-7).
              GoRoute(
                path: ':kind/:id',
                builder: (context, state) => PriceDetailView(
                  kind: DetailKind.fromPath(state.pathParameters['kind']),
                  id: state.pathParameters['id']!,
                ),
              ),
            ],
          ),
        ],
      ),
      StatefulShellBranch(
        navigatorKey: sectionNavigatorKeyBooking,
        routes: [
          GoRoute(
            path: '/booking',
            builder: (context, state) => BookingView(
              request: bookingRequestOf(state.uri.queryParameters),
            ),
          ),
        ],
      ),
      StatefulShellBranch(
        navigatorKey: sectionNavigatorKeyProfile,
        routes: [
          GoRoute(
            path: '/profile',
            builder: (context, state) => const ProfileView(),
          ),
        ],
      ),
    ],
  ),
];
