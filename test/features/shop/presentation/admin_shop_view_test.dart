import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/features/shop/presentation/admin_shop_view.dart';
import 'package:shaddai/features/shop/presentation/shop_widgets.dart';

import '../../../helpers/fake_shop.dart';
import '../../../helpers/pump_app.dart';

ShopProductModel _product({
  required String id,
  required String name,
  required String tagCode,
  int priceCents = 12990,
  String size = 'M',
  String color = 'Negro',
  ShopGender gender = ShopGender.female,
  String category = 'Vestidos',
  int stock = 3,
  List<ShopProductImage> images = const [],
  bool isActive = true,
}) {
  final now = DateTime.utc(2026, 12, 10, 14, 0);
  return ShopProductModel(
    id: id,
    name: name,
    tagCode: tagCode,
    priceCents: priceCents,
    size: size,
    color: color,
    gender: gender,
    category: category,
    stock: stock,
    images: images,
    isActive: isActive,
    createdAt: now,
    updatedAt: now,
  );
}

GoRouter _shopTestRouter() => GoRouter(
  initialLocation: '/admin/shop',
  routes: [
    GoRoute(
      path: '/admin/shop',
      builder: (context, state) => const AdminShopView(),
    ),
    GoRoute(
      path: '/admin/shop/new',
      builder: (context, state) => const Scaffold(body: Text('route-new')),
    ),
    GoRoute(
      path: '/admin/shop/:id',
      builder: (context, state) =>
          Scaffold(body: Text('route-detail-${state.pathParameters['id']}')),
    ),
  ],
);

void main() {
  group('AdminShopView (T6)', () {
    testWidgets(
      'muestra resumen de activos, orden alfabético sin acentos y campos',
      (tester) async {
        final repo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'p1',
              name: 'Áurea Blusa',
              tagCode: 'BLU-02',
              priceCents: 8990,
              size: 'P',
              color: 'Blanco',
              gender: ShopGender.female,
              category: 'Blusas',
              stock: 4,
              images: const [
                ShopProductImage(
                  url: 'https://fake.storage/p1/0.jpg',
                  path: 'shopProducts/p1/0.jpg',
                ),
              ],
            ),
            _product(
              id: 'p2',
              name: 'Aurea Blusa',
              tagCode: 'BLU-01',
              priceCents: 9990,
              size: 'M',
              color: 'Azul',
              gender: ShopGender.unisex,
              category: 'Blusas',
              stock: 0,
            ),
            _product(
              id: 'p3',
              name: 'Camisa Lino',
              tagCode: 'CAM-01',
              priceCents: 14990,
              size: 'G',
              color: 'Beige',
              gender: ShopGender.male,
              category: 'Camisas',
              stock: 2,
            ),
            _product(
              id: 'p4',
              name: 'Archivado',
              tagCode: 'ARC-01',
              stock: 10,
              isActive: false,
            ),
          ],
        );

        await pumpApp(
          tester,
          router: _shopTestRouter(),
          shopProductRepository: repo,
        );
        await tester.pumpAndSettle();

        final summary = find.byKey(const ValueKey('shop-summary'));
        expect(summary, findsOneWidget);
        expect(
          find.descendant(of: summary, matching: find.text('3 productos')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: summary, matching: find.text('6 unidades')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: summary, matching: find.text('1 agotado')),
          findsOneWidget,
        );

        // El producto desactivado no aparece en la vista activa.
        expect(find.byKey(const ValueKey('shop-product-p4')), findsNothing);

        // Orden: p2 (BLU-01) antes que p1 (BLU-02) antes que p3 (CAM-01).
        final yP2 = tester
            .getTopLeft(find.byKey(const ValueKey('shop-product-p2')))
            .dy;
        final yP1 = tester
            .getTopLeft(find.byKey(const ValueKey('shop-product-p1')))
            .dy;
        expect(yP2, lessThan(yP1));

        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('shop-product-p3')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byKey(const ValueKey('shop-product-p3')), findsOneWidget);

        // Volver arriba para verificar p1 y p2.
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('shop-product-p1')),
          -200,
          scrollable: find.byType(Scrollable).first,
        );

        // p1 muestra su imagen de red; p2 muestra placeholder sin foto y badge Agotado.
        expect(
          find.byKey(
            const ValueKey('shop-network-image-https://fake.storage/p1/0.jpg'),
          ),
          findsOneWidget,
        );
        final cardP2 = find.byKey(const ValueKey('shop-product-p2'));
        expect(
          find.descendant(
            of: cardP2,
            matching: find.byType(ShopImagePlaceholder),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(of: cardP2, matching: find.text('Agotado')),
          findsOneWidget,
        );
        expect(
          find.descendant(of: cardP2, matching: find.textContaining('R\$')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'filtra por búsqueda sin acentos, limpia búsqueda y combina filtros',
      (tester) async {
        final repo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'p1',
              name: 'Blúsa Floral',
              tagCode: 'ETQ-05',
              gender: ShopGender.female,
              stock: 3,
            ),
            _product(
              id: 'p2',
              name: 'Camisa Básica',
              tagCode: 'ETQ-06',
              gender: ShopGender.male,
              stock: 0,
            ),
            _product(
              id: 'p3',
              name: 'Saco Gris',
              tagCode: 'ETQ-07',
              gender: ShopGender.unisex,
              stock: 5,
              isActive: false,
            ),
          ],
        );

        await pumpApp(
          tester,
          router: _shopTestRouter(),
          shopProductRepository: repo,
        );
        await tester.pumpAndSettle();

        // Búsqueda sin acentos por nombre.
        await tester.enterText(
          find.byKey(const ValueKey('shop-search-field')),
          'blusa',
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-p2')), findsNothing);

        // Limpiar búsqueda.
        await tester.tap(find.byKey(const ValueKey('shop-search-clear')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-p2')), findsOneWidget);

        // Combinar género Masculino + Agotados.
        await tester.tap(find.byKey(const ValueKey('shop-filter-gender-male')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('shop-filter-availability-outOfStock')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('shop-product-p2')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-p1')), findsNothing);

        // Sin resultados -> limpiar filtros.
        await tester.tap(
          find.byKey(const ValueKey('shop-filter-availability-inStock')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('shop-clear-filters')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('shop-clear-filters')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-p2')), findsOneWidget);

        // Cambiar a Desactivados.
        await tester.tap(
          find.byKey(const ValueKey('shop-filter-status-inactive')),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('shop-product-p3')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-p1')), findsNothing);
      },
    );

    testWidgets(
      'muestra estado vacío cuando no hay productos activos y navega al crear',
      (tester) async {
        final repo = FakeShopProductRepository();

        await pumpApp(
          tester,
          router: _shopTestRouter(),
          shopProductRepository: repo,
        );
        await tester.pumpAndSettle();

        final emptyAdd = find.byKey(const ValueKey('shop-empty-add'));
        expect(emptyAdd, findsOneWidget);

        await tester.tap(emptyAdd);
        await tester.pumpAndSettle();
        expect(find.text('route-new'), findsOneWidget);
      },
    );

    testWidgets(
      'muestra error legible sin detalles técnicos y permite reintentar',
      (tester) async {
        final repo = FakeShopProductRepository()
          ..loadError = Exception('RAW_FIREBASE_PERMISSION_DETAIL');

        await pumpApp(
          tester,
          router: _shopTestRouter(),
          shopProductRepository: repo,
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('RAW_FIREBASE_PERMISSION_DETAIL'),
          findsNothing,
        );
        final retry = find.byKey(const ValueKey('shop-retry'));
        expect(retry, findsOneWidget);

        repo.loadError = null;
        repo.emit([_product(id: 'p1', name: 'Vestido', tagCode: 'VES-01')]);
        await tester.tap(retry);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);
      },
    );

    testWidgets('actualiza lista y contadores en vivo y navega al detalle', (
      tester,
    ) async {
      final repo = FakeShopProductRepository(
        initial: [
          _product(id: 'p1', name: 'Vestido', tagCode: 'VES-01', stock: 2),
        ],
      );

      await pumpApp(
        tester,
        router: _shopTestRouter(),
        shopProductRepository: repo,
      );
      await tester.pumpAndSettle();

      expect(find.text('1 producto'), findsOneWidget);
      expect(find.text('2 unidades'), findsOneWidget);

      repo.emit([
        _product(id: 'p1', name: 'Vestido', tagCode: 'VES-01', stock: 0),
        _product(id: 'p2', name: 'Falda', tagCode: 'FAL-01', stock: 5),
      ]);
      await tester.pumpAndSettle();

      expect(find.text('2 productos'), findsOneWidget);
      expect(find.text('5 unidades'), findsOneWidget);
      expect(find.text('1 agotado'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('shop-product-p2')));
      await tester.pumpAndSettle();
      expect(find.text('route-detail-p2'), findsOneWidget);
    });

    testWidgets(
      'es usable en 320 px de ancho con texto al 200 % sin desbordes',
      (tester) async {
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final repo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'p1',
              name: 'Vestido Largo Estampado',
              tagCode: 'VES-100',
              stock: 0,
            ),
          ],
        );

        await pumpApp(
          tester,
          router: _shopTestRouter(),
          shopProductRepository: repo,
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('shop-summary')), findsOneWidget);
        await tester.scrollUntilVisible(
          find.byKey(const ValueKey('shop-product-p1')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
