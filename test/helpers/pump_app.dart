import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shaddai/core/errors/error_reporting.dart';
import 'package:shaddai/core/router/app_router.dart';
import 'package:shaddai/core/update/app_update_provider.dart';
import 'package:shaddai/data/repositories/agenda_functions.dart';
import 'package:shaddai/data/repositories/preferences_repository.dart';
import 'package:shaddai/data/repositories/price_list_repository.dart';
import 'package:shaddai/data/repositories/push_repository.dart';
import 'package:shaddai/data/repositories/shop_image_picker.dart';
import 'package:shaddai/data/repositories/shop_image_repository.dart';
import 'package:shaddai/data/repositories/shop_invoice_functions.dart';
import 'package:shaddai/data/repositories/shop_invoice_repository.dart';
import 'package:shaddai/data/repositories/shop_product_repository.dart';
import 'package:shaddai/features/home/presentation/google_map_container.dart';
import 'package:shaddai/features/admin/providers/admin_push_provider.dart';
import 'package:shaddai/features/booking/providers/agenda_functions_provider.dart';
import 'package:shaddai/features/preferences/providers/preferences_provider.dart';
import 'package:shaddai/features/services/providers/price_list_provider.dart';
import 'package:shaddai/features/shop/providers/shop_invoice_provider.dart';
import 'package:shaddai/features/shop/providers/shop_provider.dart';
import 'package:shaddai/l10n/app_localizations.dart';
import 'package:shaddai/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_agenda.dart';
import 'fake_error_reporter.dart';
import 'fake_price_list.dart';
import 'fake_push.dart';
import 'fake_shop.dart';
import 'fake_shop_invoices.dart';

/// Monta la app real ([MyApp]) sin Firebase: el router se sustituye por
/// [router] o, si no se pasa, por una sola ruta con [home]. Las preferencias
/// usan un almacenamiento en memoria con los valores [stored], y [overrides]
/// sustituye los providers que tocarían Firebase. La lista de precios es
/// [priceListRepository] o, si no se pasa, la de la carga inicial. Los
/// avisos push van por [pushRepository] o, si no se pasa, por un
/// [FakePushRepository] con el permiso concedido (spec 011, plan D-11). Las
/// escrituras en la agenda van por [agendaFunctions] o, si no se pasa, por
/// una [FakeAgendaFunctions.linked], que guarda en los repositorios falsos
/// de [overrides] (spec 012). La versión mínima la da [fetchMinBuild] o, si
/// no se pasa, no hay ninguna (spec 013). Los errores van a [errorReporter]
/// o, si no se pasa, a un [FakeErrorReporter] (spec 015).
Future<void> pumpApp(
  WidgetTester tester, {
  Map<String, Object> stored = const {},
  Widget home = const ProbePage(),
  GoRouter? router,
  List<Override> overrides = const [],
  PriceListRepository? priceListRepository,
  PushRepository? pushRepository,
  AgendaFunctions? agendaFunctions,
  Future<int?> Function()? fetchMinBuild,
  FakeErrorReporter? errorReporter,
  ShopProductRepository? shopProductRepository,
  ShopImageRepository? shopImageRepository,
  ShopImagePicker? shopImagePicker,
  ShopInvoiceRepository? shopInvoiceRepository,
  ShopInvoiceFunctions? shopInvoiceFunctions,
}) async {
  SharedPreferences.setMockInitialValues(stored);
  final store = await SharedPreferences.getInstance();
  final appRouter =
      router ??
      GoRouter(
        routes: [GoRoute(path: '/', builder: (context, state) => home)],
      );
  addTearDown(appRouter.dispose);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        preferencesRepositoryProvider.overrideWithValue(
          PreferencesRepository(store),
        ),
        goRouterProvider.overrideWithValue(appRouter),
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
        // El mapa de Google no se pinta en los tests (spec 013, RF-4).
        salonMapProvider.overrideWithValue(
          const SizedBox(key: Key('salon-map'), height: 220),
        ),
        minBuildFetcherProvider.overrideWithValue(fetchMinBuild ?? _noMinBuild),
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
}

Future<int?> _noMinBuild() async => null;

/// Contenedor de providers de la app montada con [pumpApp].
ProviderContainer appContainer(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MyApp)));

/// Página de prueba que muestra un texto de la app, uno de Material y un campo
/// de texto, para comprobar el idioma, el tema y que el estado se conserva.
class ProbePage extends StatelessWidget {
  const ProbePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Text(AppLocalizations.of(context)!.homeTab, key: const Key('app')),
          Text(
            MaterialLocalizations.of(context).okButtonLabel,
            key: const Key('material'),
          ),
          const TextField(key: Key('field')),
        ],
      ),
    );
  }
}

/// Tema y idioma efectivos en la página de prueba.
Brightness probeBrightness(WidgetTester tester) =>
    Theme.of(tester.element(find.byType(ProbePage))).brightness;

String probeLanguage(WidgetTester tester) =>
    Localizations.localeOf(tester.element(find.byType(ProbePage))).languageCode;
