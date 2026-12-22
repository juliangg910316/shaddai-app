import 'dart:async';

import 'package:shaddai/data/repositories/agenda_functions.dart';
import 'package:shaddai/features/booking/providers/agenda_functions_provider.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shaddai/core/errors/error_reporting.dart';
import 'package:shaddai/core/platform/platform_provider.dart';
import 'package:shaddai/core/router/app_router.dart';
import 'package:shaddai/core/update/app_update_provider.dart';
import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/data/models/user_model.dart';
import 'package:shaddai/data/repositories/auth_repository.dart';
import 'package:shaddai/data/repositories/preferences_repository.dart';
import 'package:shaddai/data/repositories/price_list_repository.dart';
import 'package:shaddai/data/repositories/push_repository.dart';
import 'package:shaddai/data/repositories/shop_image_picker.dart';
import 'package:shaddai/data/repositories/shop_image_repository.dart';
import 'package:shaddai/data/repositories/shop_invoice_functions.dart';
import 'package:shaddai/data/repositories/shop_invoice_repository.dart';
import 'package:shaddai/data/repositories/shop_product_repository.dart';
import 'package:shaddai/data/repositories/user_repository.dart';
import 'package:shaddai/features/admin/providers/admin_push_provider.dart';
import 'package:shaddai/features/auth/providers/auth_provider.dart';
import 'package:shaddai/features/home/presentation/google_map_container.dart';
import 'package:shaddai/features/preferences/providers/preferences_provider.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';
import 'package:shaddai/features/services/providers/price_list_provider.dart';
import 'package:shaddai/features/shop/providers/shop_invoice_provider.dart';
import 'package:shaddai/features/shop/providers/shop_provider.dart';
import 'package:shaddai/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_auth.dart';
import 'fake_error_reporter.dart';
import 'fake_price_list.dart';
import 'fake_agenda.dart';
import 'fake_push.dart';
import 'fake_session.dart';
import 'fake_shop.dart';
import 'fake_shop_invoices.dart';
import 'pump_app.dart';

/// Clienta con sesión y sin WhatsApp.
final testClientWithoutPhone = UserModel(
  uid: 'u2',
  email: 'bia@example.com',
  displayName: 'Bia Souza',
);

/// Admin con sesión y WhatsApp.
final testAdmin = testClient.copyWith(role: 'admin');

/// Carga en el test las fuentes reales de la app (Inter y Cormorant). Sin
/// ellas, Flutter usa una fuente de prueba en la que cada letra mide lo mismo
/// que su tamaño, y los textos ocupan casi el doble que en la app.
Future<void> loadAppFonts() async {
  if (_fontsLoaded) return;
  for (final (family, asset) in [
    ('Inter', 'assets/fonts/Inter-Variable.ttf'),
    ('Cormorant Garamond', 'assets/fonts/CormorantGaramond-Variable.ttf'),
  ]) {
    await (FontLoader(family)..addFont(rootBundle.load(asset))).load();
  }
  // En Flutter 3.50+, `loadFontFromList` emite `fontsChange` de forma
  // asíncrona por el canal del sistema; drenarlo antes de montar el árbol
  // evita que quede un callback transitorio pendiente al cerrar el primer test.
  final binding = WidgetsBinding.instance;
  if (binding is TestWidgetsFlutterBinding && binding.inTest) {
    await binding.runAsync(() => Future<void>.delayed(Duration.zero));
  }
  _fontsLoaded = true;
}

var _fontsLoaded = false;

/// Sesión falsa que puede cambiar durante el test: [signIn] simula que la
/// persona termina el inicio de sesión con Google y [signOut], que la cierra.
class FakeWebSession {
  FakeWebSession([this.user]);

  UserModel? user;
  final _changes = StreamController<User?>.broadcast();

  void signIn(UserModel user) {
    this.user = user;
    _changes.add(FakeFirebaseUser(user.uid));
  }

  void signOut() {
    user = null;
    _changes.add(null);
  }

  /// Estado de Firebase Auth: el actual y, después, cada cambio.
  Stream<User?> authState() async* {
    final current = user;
    yield current == null ? null : FakeFirebaseUser(current.uid);
    yield* _changes.stream;
  }

  Future<void> dispose() => _changes.close();
}

/// Repositorio de autenticación falso cuyo `signOut` cierra [session].
class _SessionAuthRepository extends FakeAuthRepository {
  _SessionAuthRepository(this.session);

  final FakeWebSession session;

  @override
  Future<void> signOut() async {
    await super.signOut();
    session.signOut();
  }
}

/// Repositorio de usuarias falso que guarda el WhatsApp y el nombre en
/// [session], como hace Firestore con la ficha (captura, spec 013).
class _SessionUserRepository extends FakeUserRepository {
  _SessionUserRepository(this.session);

  final FakeWebSession session;

  @override
  Future<void> completeProfile(
    String uid, {
    required String phone,
    String? name,
  }) async {
    session.user = session.user?.copyWith(
      phoneNumber: phone,
      displayName: name,
    );
  }
}

/// Monta la app real en Web: el router de verdad (rutas y redirecciones de
/// Web), sin Firebase. La sesión es [session] o, si no se pasa, una con
/// [user] (sin sesión si es `null`). La ventana mide [width] × [height] px, y
/// la app abre en [location]. [authRepository] y [userRepository] sustituyen
/// a los de la sesión falsa (p. ej., para una clienta bloqueada). Devuelve la
/// sesión, para cambiarla en el test.
///
/// La lista de precios es [priceListRepository] o, si no se pasa, la de la
/// carga inicial (spec 004). Los turnos de la clienta son [appointments] o,
/// con `null`, los del repositorio de turnos, en vivo.
///
/// Con [reduceMotion] (por defecto), el sistema pide reducir las animaciones:
/// la franja animada de la landing se para y `pumpAndSettle` puede terminar.
Future<FakeWebSession> pumpWebApp(
  WidgetTester tester, {
  String location = '/',
  UserModel? user,
  FakeWebSession? session,
  AuthRepository? authRepository,
  UserRepository? userRepository,
  Map<String, Object> stored = const {'language': 'es'},
  double width = 1280,
  double height = 900,
  bool reduceMotion = true,
  List<Override> overrides = const [],
  PriceListRepository? priceListRepository,
  List<AppointmentModel>? appointments = const [],
  PushRepository? pushRepository,
  AgendaFunctions? agendaFunctions,
  Future<int?> Function()? fetchMinBuild,
  FakeErrorReporter? errorReporter,
  ShopProductRepository? shopProductRepository,
  ShopImageRepository? shopImageRepository,
  ShopImagePicker? shopImagePicker,
  ShopInvoiceRepository? shopInvoiceRepository,
  ShopInvoiceFunctions? shopInvoiceFunctions,
}) => _pumpRealApp(
  tester,
  isWeb: true,
  location: location,
  user: user,
  session: session,
  authRepository: authRepository,
  userRepository: userRepository,
  stored: stored,
  width: width,
  height: height,
  reduceMotion: reduceMotion,
  overrides: overrides,
  priceListRepository: priceListRepository,
  appointments: appointments,
  pushRepository: pushRepository,
  agendaFunctions: agendaFunctions,
  fetchMinBuild: fetchMinBuild,
  errorReporter: errorReporter,
  shopProductRepository: shopProductRepository,
  shopImageRepository: shopImageRepository,
  shopImagePicker: shopImagePicker,
  shopInvoiceRepository: shopInvoiceRepository,
  shopInvoiceFunctions: shopInvoiceFunctions,
);

/// Como [pumpWebApp], pero en Android/iOS: la barra inferior y sus pestañas
/// (spec 003). El mapa nativo de Google, que no se pinta en los tests, se
/// sustituye por un recuadro.
Future<FakeWebSession> pumpMobileApp(
  WidgetTester tester, {
  String location = '/home',
  UserModel? user,
  FakeWebSession? session,
  AuthRepository? authRepository,
  UserRepository? userRepository,
  Map<String, Object> stored = const {'language': 'es'},
  double width = 412,
  double height = 900,
  bool reduceMotion = true,
  List<Override> overrides = const [],
  PriceListRepository? priceListRepository,
  List<AppointmentModel>? appointments = const [],
  PushRepository? pushRepository,
  AgendaFunctions? agendaFunctions,
  Future<int?> Function()? fetchMinBuild,
  FakeErrorReporter? errorReporter,
  ShopProductRepository? shopProductRepository,
  ShopImageRepository? shopImageRepository,
  ShopImagePicker? shopImagePicker,
  ShopInvoiceRepository? shopInvoiceRepository,
  ShopInvoiceFunctions? shopInvoiceFunctions,
}) => _pumpRealApp(
  tester,
  isWeb: false,
  location: location,
  user: user,
  session: session,
  authRepository: authRepository,
  userRepository: userRepository,
  stored: stored,
  width: width,
  height: height,
  reduceMotion: reduceMotion,
  priceListRepository: priceListRepository,
  appointments: appointments,
  pushRepository: pushRepository,
  agendaFunctions: agendaFunctions,
  fetchMinBuild: fetchMinBuild,
  errorReporter: errorReporter,
  shopProductRepository: shopProductRepository,
  shopImageRepository: shopImageRepository,
  shopImagePicker: shopImagePicker,
  shopInvoiceRepository: shopInvoiceRepository,
  shopInvoiceFunctions: shopInvoiceFunctions,
  overrides: overrides,
);

Future<FakeWebSession> _pumpRealApp(
  WidgetTester tester, {
  required bool isWeb,
  required String location,
  required UserModel? user,
  required FakeWebSession? session,
  required AuthRepository? authRepository,
  required UserRepository? userRepository,
  required Map<String, Object> stored,
  required double width,
  required double height,
  required bool reduceMotion,
  required List<Override> overrides,
  required PriceListRepository? priceListRepository,
  required List<AppointmentModel>? appointments,
  required PushRepository? pushRepository,
  required AgendaFunctions? agendaFunctions,
  required Future<int?> Function()? fetchMinBuild,
  required FakeErrorReporter? errorReporter,
  required ShopProductRepository? shopProductRepository,
  required ShopImageRepository? shopImageRepository,
  required ShopImagePicker? shopImagePicker,
  required ShopInvoiceRepository? shopInvoiceRepository,
  required ShopInvoiceFunctions? shopInvoiceFunctions,
}) async {
  await loadAppFonts();
  if (reduceMotion) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, height);
  addTearDown(tester.view.reset);
  // La app arranca directamente en [location], como al abrirla con un enlace
  // a esa dirección: así no se llega a construir la página de entrada.
  tester.binding.platformDispatcher.defaultRouteNameTestValue = location;
  addTearDown(tester.binding.platformDispatcher.clearDefaultRouteNameTestValue);

  final webSession = session ?? FakeWebSession(user);
  addTearDown(webSession.dispose);

  SharedPreferences.setMockInitialValues(stored);
  final store = await SharedPreferences.getInstance();

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        preferencesRepositoryProvider.overrideWithValue(
          PreferencesRepository(store),
        ),
        isWebProvider.overrideWithValue(isWeb),
        authRepositoryProvider.overrideWithValue(
          authRepository ?? _SessionAuthRepository(webSession),
        ),
        userRepositoryProvider.overrideWithValue(
          userRepository ?? _SessionUserRepository(webSession),
        ),
        authStateProvider.overrideWith((ref) => webSession.authState()),
        currentUserProvider.overrideWith((ref) {
          ref.watch(authStateProvider);
          return Stream.value(webSession.user);
        }),
        // Sin [appointments], los de la clienta llegan en vivo del
        // repositorio de turnos, como en la app.
        if (appointments != null)
          myAppointmentsProvider.overrideWith(
            (ref) => Stream.value(appointments),
          ),
        priceListRepositoryProvider.overrideWithValue(
          priceListRepository ??
              FakePriceListRepository(stored: initialTestPriceList()),
        ),
        pushRepositoryProvider.overrideWithValue(
          pushRepository ?? FakePushRepository(),
        ),
        agendaFunctions == null
            ? agendaFunctionsProvider.overrideWith(FakeAgendaFunctions.linked)
            : agendaFunctionsProvider.overrideWithValue(agendaFunctions),
        // El mapa de Google no se pinta en los tests: un recuadro en su
        // lugar, en Inicio (spec 003) y en la landing web (spec 013).
        salonMapProvider.overrideWithValue(
          const SizedBox(key: Key('salon-map'), height: 220),
        ),
        // Sin versión mínima, salvo que el test la dé (spec 013).
        minBuildFetcherProvider.overrideWithValue(
          fetchMinBuild ?? () async => null,
        ),
        errorReporterProvider.overrideWithValue(
          errorReporter ?? FakeErrorReporter(),
        ),
        shopProductRepositoryProvider.overrideWithValue(
          shopProductRepository ?? FakeShopProductRepository(),
        ),
        shopImageRepositoryProvider.overrideWithValue(
          shopImageRepository ?? FakeShopImageRepository(),
        ),
        shopImagePickerProvider.overrideWithValue(
          shopImagePicker ?? FakeShopImagePicker(),
        ),
        shopNetworkImageBuilderProvider.overrideWithValue(
          fakeShopNetworkImageBuilder,
        ),
        shopInvoiceRepositoryProvider.overrideWithValue(
          shopInvoiceRepository ?? FakeShopInvoiceRepository(),
        ),
        shopInvoiceFunctions == null
            ? shopInvoiceFunctionsProvider.overrideWith(
                FakeShopInvoiceFunctions.linked,
              )
            : shopInvoiceFunctionsProvider.overrideWithValue(
                shopInvoiceFunctions,
              ),
        ...overrides,
      ],
      child: const MyApp(),
    ),
  );
  await settleWeb(tester);

  // Si la ruta inicial no se tomó (p. ej., redirecciones), se navega a ella.
  if (webLocation(tester).toString() != location &&
      webLocation(tester).path == (isWeb ? '/' : '/home')) {
    webRouter(tester).go(location);
    await settleWeb(tester);
  }
  return webSession;
}

/// Deja terminar la carga de la sesión y las transiciones de página. No usa
/// `pumpAndSettle`, que no acaba con animaciones continuas.
Future<void> settleWeb(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

/// Router de la app montada con [pumpWebApp].
GoRouter webRouter(WidgetTester tester) =>
    appContainer(tester).read(goRouterProvider);

/// Ruta actual (con su query) de la app montada con [pumpWebApp].
Uri webLocation(WidgetTester tester) =>
    webRouter(tester).routerDelegate.currentConfiguration.uri;
