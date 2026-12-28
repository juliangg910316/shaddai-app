// Spec 017 — Acceso, seguridad de rutas, listado, búsqueda, filtros, tiempo
// real, errores y no regresión del panel de admin (CA-1 a CA-8, CA-21).
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_product_model.dart';

import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_error_reporter.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/fake_shop.dart';
import '../../helpers/pump_web_app.dart';

final _t0 = DateTime.utc(2026, 11, 10, 14, 0);

ShopProductModel _product({
  required String id,
  required String name,
  required String tagCode,
  int priceCents = 9990,
  int? costCents,
  String size = 'M',
  String color = 'Negro',
  ShopGender gender = ShopGender.female,
  String category = 'Blusas',
  int stock = 3,
  List<ShopProductImage> images = const [],
  bool isActive = true,
}) => ShopProductModel(
  id: id,
  name: name,
  tagCode: tagCode,
  priceCents: priceCents,
  costCents: costCents,
  size: size,
  color: color,
  gender: gender,
  category: category,
  stock: stock,
  images: images,
  isActive: isActive,
  createdAt: _t0,
  updatedAt: _t0,
);

String _collectText(WidgetTester tester, Finder root) {
  final buffer = StringBuffer();
  final richTexts = find.descendant(of: root, matching: find.byType(RichText));
  for (final element in richTexts.evaluate()) {
    final widget = element.widget as RichText;
    buffer.writeln(widget.text.toPlainText());
  }
  return buffer.toString();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  expect(finder, findsOneWidget, reason: 'Debe existir Key($key)');
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settleWeb(tester);
}

void main() {
  group('CA-1 (RF-1): Acceso a Tienda / Stock desde el panel de admin', () {
    testWidgets(
      'CA-1 (RF-1): en Web la admin abre Tienda / Stock desde /admin',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(
          initial: [_product(id: 'p1', name: 'Blusa Lino', tagCode: 'ETQ-01')],
        );

        await pumpWebApp(
          tester,
          location: '/admin',
          user: testAdmin,
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _tapKey(tester, 'admin-open-shop');

        expect(webLocation(tester).path, '/admin/shop');
        expect(find.byKey(const ValueKey('shop-summary')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(reporter.records, isEmpty);
      },
    );

    testWidgets(
      'CA-1 (RF-1): en Android/iOS la admin abre Tienda / Stock desde el panel',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(
          initial: [_product(id: 'p1', name: 'Blusa Lino', tagCode: 'ETQ-01')],
        );

        await pumpMobileApp(
          tester,
          location: '/admin',
          user: testAdmin,
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _tapKey(tester, 'admin-open-shop');

        expect(find.byKey(const ValueKey('shop-summary')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(reporter.records, isEmpty);
      },
    );
  });

  group('CA-2 (RF-2, RF-3): Restricción de acceso en Web para no-admin', () {
    for (final route in [
      '/admin/shop',
      '/admin/shop/new',
      '/admin/shop/p1',
      '/admin/shop/p1/edit',
    ]) {
      testWidgets(
        'CA-2 (RF-3): visitante sin sesión no puede abrir $route en Web',
        (tester) async {
          final shopRepo = FakeShopProductRepository(
            initial: [
              _product(id: 'p1', name: 'Prenda Privada', tagCode: 'PRIV-1'),
            ],
          );

          await pumpWebApp(
            tester,
            location: route,
            user: null,
            shopProductRepository: shopRepo,
            overrides: bookingScheduleOverrides(
              bookings: FakeBookingRepository(),
              config: FakeConfigRepository(),
            ),
          );

          expect(webLocation(tester).path, isNot(startsWith('/admin')));
          expect(find.textContaining('Prenda Privada'), findsNothing);
        },
      );
    }

    testWidgets(
      'CA-2 (RF-3): clienta activa es redirigida fuera de /admin/shop en Web',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(id: 'p1', name: 'Prenda Privada', tagCode: 'PRIV-1'),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop',
          user: testClient,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        expect(webLocation(tester).path, isNot(startsWith('/admin')));
        expect(find.textContaining('Prenda Privada'), findsNothing);
      },
    );

    testWidgets(
      'CA-2 (RF-3): clienta bloqueada es redirigida fuera de /admin/shop en Web',
      (tester) async {
        final blockedClient = testClient.copyWith(isBlocked: true);
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(id: 'p1', name: 'Prenda Privada', tagCode: 'PRIV-1'),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop',
          user: blockedClient,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        expect(webLocation(tester).path, isNot(startsWith('/admin')));
        expect(find.textContaining('Prenda Privada'), findsNothing);
      },
    );
  });

  group('CA-3 a CA-8 (RF-4 a RF-10): Listado, resumen, búsqueda, filtros y '
      'tiempo real', () {
    testWidgets('CA-3 (RF-4, RF-5): muestra resumen de activos (3 productos, '
        '6 unidades, 1 agotado), orden alfabético sin acentos desempatando '
        'por código y todos los datos de cada prenda', (tester) async {
      final shopRepo = FakeShopProductRepository(
        initial: [
          _product(
            id: 'p-camisa',
            name: 'Camisa Lino',
            tagCode: 'ETQ-010',
            priceCents: 12990,
            size: 'M',
            color: 'Beige',
            gender: ShopGender.female,
            category: 'Camisas',
            stock: 4,
            images: const [
              ShopProductImage(
                url: 'https://fake.storage/p-camisa/cover.jpg',
                path: 'shopProducts/p-camisa/cover.jpg',
              ),
            ],
          ),
          _product(
            id: 'p-blusa-b',
            name: 'blusa Floral',
            tagCode: 'ETQ-002',
            priceCents: 8990,
            size: 'P',
            color: 'Rosa',
            gender: ShopGender.female,
            category: 'Blusas',
            stock: 2,
          ),
          _product(
            id: 'p-blusa-a',
            name: 'Blúsa Floral',
            tagCode: 'ETQ-001',
            priceCents: 5990,
            size: 'G',
            color: 'Negro',
            gender: ShopGender.unisex,
            category: 'Blusas',
            stock: 0,
          ),
          _product(
            id: 'p-inactive',
            name: 'Abrigo Desactivado',
            tagCode: 'ETQ-000',
            priceCents: 29900,
            stock: 10,
            isActive: false,
          ),
        ],
      );

      await pumpWebApp(
        tester,
        width: 700,
        location: '/admin/shop',
        user: testAdmin,
        shopProductRepository: shopRepo,
        overrides: bookingScheduleOverrides(
          bookings: FakeBookingRepository(),
          config: FakeConfigRepository(),
        ),
      );

      final summaryFinder = find.byKey(const ValueKey('shop-summary'));
      expect(summaryFinder, findsOneWidget);
      final summaryText = _collectText(tester, summaryFinder);
      expect(summaryText, contains('3'));
      expect(summaryText, contains('6'));
      expect(summaryText, contains('1'));

      final rowA = find.byKey(const ValueKey('shop-product-p-blusa-a'));
      final rowB = find.byKey(const ValueKey('shop-product-p-blusa-b'));
      final rowCamisa = find.byKey(const ValueKey('shop-product-p-camisa'));

      expect(rowA, findsOneWidget);
      expect(rowB, findsOneWidget);
      expect(rowCamisa, findsOneWidget);
      expect(
        find.byKey(const ValueKey('shop-product-p-inactive')),
        findsNothing,
      );

      // Orden alfabético sin acentos/mayúsculas y desempate por código.
      expect(tester.getTopLeft(rowA).dy, lessThan(tester.getTopLeft(rowB).dy));
      expect(
        tester.getTopLeft(rowB).dy,
        lessThan(tester.getTopLeft(rowCamisa).dy),
      );

      // Portada real en el producto con foto y atributos visibles.
      expect(
        find.descendant(
          of: rowCamisa,
          matching: find.byKey(
            const ValueKey(
              'shop-network-image-https://fake.storage/p-camisa/cover.jpg',
            ),
          ),
        ),
        findsOneWidget,
      );

      final camisaText = _collectText(tester, rowCamisa);
      expect(camisaText, contains('Camisa Lino'));
      expect(camisaText, contains('ETQ-010'));
      expect(camisaText, contains('M'));
      expect(camisaText, contains('Beige'));
      expect(camisaText, contains('Camisas'));
      expect(camisaText, contains('R\$'));
      expect(camisaText, contains('129,90'));
      expect(camisaText, contains('4'));

      final outOfStockText = _collectText(tester, rowA);
      expect(outOfStockText, contains('Blúsa Floral'));
      expect(outOfStockText, contains('ETQ-001'));
      expect(outOfStockText.toLowerCase(), contains('agotad'));
    });

    testWidgets(
      'CA-4 (RF-6): sin productos activos muestra estado vacío con botón para '
      'crear el primero',
      (tester) async {
        final shopRepo = FakeShopProductRepository(initial: const []);

        await pumpMobileApp(
          tester,
          location: '/admin/shop',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _tapKey(tester, 'shop-empty-add');

        expect(find.byKey(const ValueKey('shop-field-name')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-form-save')), findsOneWidget);
      },
    );

    testWidgets(
      'CA-5 (RF-6, RF-7): búsqueda en tiempo real por nombre o código sin '
      'acentos ni mayúsculas, estado sin resultados y limpiar filtros',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(id: 'p1', name: 'Blúsa Floral', tagCode: 'ETQ-05'),
            _product(id: 'p2', name: 'Pantalón Lino', tagCode: 'PT-99'),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        final searchField = find.byKey(const ValueKey('shop-search-field'));
        await tester.enterText(searchField, 'blusa');
        await settleWeb(tester);

        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-p2')), findsNothing);

        await tester.enterText(searchField, 'pt-99');
        await settleWeb(tester);

        expect(find.byKey(const ValueKey('shop-product-p1')), findsNothing);
        expect(find.byKey(const ValueKey('shop-product-p2')), findsOneWidget);

        await tester.enterText(searchField, 'no-existe-zzz');
        await settleWeb(tester);

        expect(find.byKey(const ValueKey('shop-product-p1')), findsNothing);
        expect(find.byKey(const ValueKey('shop-product-p2')), findsNothing);

        await _tapKey(tester, 'shop-clear-filters');

        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-p2')), findsOneWidget);

        // Limpiar directamente desde el botón del campo de búsqueda.
        await tester.enterText(searchField, 'blusa');
        await settleWeb(tester);
        expect(find.byKey(const ValueKey('shop-product-p2')), findsNothing);

        await _tapKey(tester, 'shop-search-clear');
        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-p2')), findsOneWidget);
      },
    );

    testWidgets(
      'CA-6 (RF-8): combina filtros de sexo, disponibilidad y estado junto '
      'con el buscador',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'f-in',
              name: 'Vestido Sol',
              tagCode: 'V-01',
              gender: ShopGender.female,
              stock: 3,
              isActive: true,
            ),
            _product(
              id: 'f-out',
              name: 'Vestido Luna',
              tagCode: 'V-02',
              gender: ShopGender.female,
              stock: 0,
              isActive: true,
            ),
            _product(
              id: 'm-in',
              name: 'Camisa Polo',
              tagCode: 'M-01',
              gender: ShopGender.male,
              stock: 5,
              isActive: true,
            ),
            _product(
              id: 'u-in',
              name: 'Buzo Unisex',
              tagCode: 'U-01',
              gender: ShopGender.unisex,
              stock: 2,
              isActive: true,
            ),
            _product(
              id: 'f-off',
              name: 'Vestido Archivo',
              tagCode: 'V-99',
              gender: ShopGender.female,
              stock: 1,
              isActive: false,
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _tapKey(tester, 'shop-filter-gender-female');
        expect(find.byKey(const ValueKey('shop-product-f-in')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('shop-product-f-out')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('shop-product-m-in')), findsNothing);
        expect(find.byKey(const ValueKey('shop-product-u-in')), findsNothing);

        await _tapKey(tester, 'shop-filter-availability-outOfStock');
        expect(find.byKey(const ValueKey('shop-product-f-in')), findsNothing);
        expect(
          find.byKey(const ValueKey('shop-product-f-out')),
          findsOneWidget,
        );

        await _tapKey(tester, 'shop-filter-availability-inStock');
        expect(find.byKey(const ValueKey('shop-product-f-in')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-f-out')), findsNothing);

        await _tapKey(tester, 'shop-filter-status-inactive');
        expect(
          find.byKey(const ValueKey('shop-product-f-off')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('shop-product-f-in')), findsNothing);

        await tester.enterText(
          find.byKey(const ValueKey('shop-search-field')),
          'archivo',
        );
        await settleWeb(tester);
        expect(
          find.byKey(const ValueKey('shop-product-f-off')),
          findsOneWidget,
        );

        await _tapKey(tester, 'shop-filter-status-active');
        await _tapKey(tester, 'shop-filter-gender-male');
        await _tapKey(tester, 'shop-filter-availability-all');
        await _tapKey(tester, 'shop-search-clear');
        expect(find.byKey(const ValueKey('shop-product-m-in')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-f-in')), findsNothing);
      },
    );

    testWidgets(
      'CA-7 (RF-9): ante fallo de carga muestra aviso legible (sin error '
      'técnico en crudo) y permite Reintentar',
      (tester) async {
        const rawErrorToken = 'RAW_FIRESTORE_ERR_98765';
        final shopRepo = FakeShopProductRepository(
          initial: [_product(id: 'p1', name: 'Blusa Lino', tagCode: 'ETQ-01')],
        )..loadError = Exception(rawErrorToken);

        await pumpWebApp(
          tester,
          location: '/admin/shop',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        expect(find.textContaining(rawErrorToken), findsNothing);
        expect(find.byKey(const ValueKey('shop-retry')), findsOneWidget);

        shopRepo.loadError = null;
        await _tapKey(tester, 'shop-retry');

        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);
      },
    );

    testWidgets(
      'CA-8 (RF-10): actualiza la lista y los contadores en tiempo real sin '
      'recargar cuando cambia la fuente de datos',
      (tester) async {
        final p1 = _product(
          id: 'p1',
          name: 'Blusa Uno',
          tagCode: 'ETQ-01',
          stock: 4,
        );
        final p2 = _product(
          id: 'p2',
          name: 'Camisa Dos',
          tagCode: 'ETQ-02',
          stock: 0,
        );
        final shopRepo = FakeShopProductRepository(initial: [p1]);

        await pumpWebApp(
          tester,
          location: '/admin/shop',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-p2')), findsNothing);

        shopRepo.emit([p1.copyWith(stock: 5), p2]);
        await settleWeb(tester);

        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-p2')), findsOneWidget);
        final summaryText = _collectText(
          tester,
          find.byKey(const ValueKey('shop-summary')),
        );
        expect(summaryText, contains('2'));
        expect(summaryText, contains('5'));
        expect(summaryText, contains('1'));

        shopRepo.emit([p2]);
        await settleWeb(tester);

        expect(find.byKey(const ValueKey('shop-product-p1')), findsNothing);
        expect(find.byKey(const ValueKey('shop-product-p2')), findsOneWidget);
      },
    );
  });

  group('CA-21 (RF-27): No regresión del panel de administración', () {
    testWidgets(
      'CA-21 (RF-27): el panel de admin conserva sus secciones existentes al '
      'incorporar Tienda / Stock y al ir y volver',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository();

        await pumpWebApp(
          tester,
          location: '/admin',
          user: testAdmin,
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        expect(find.byKey(const ValueKey('admin-open-shop')), findsOneWidget);

        // Navega a la tienda y vuelve atrás al panel de admin.
        await _tapKey(tester, 'admin-open-shop');
        expect(webLocation(tester).path, '/admin/shop');

        webRouter(tester).go('/admin');
        await settleWeb(tester);

        expect(webLocation(tester).path, '/admin');
        expect(find.byKey(const ValueKey('admin-open-shop')), findsOneWidget);
        expect(tester.takeException(), isNull);
        expect(reporter.records, isEmpty);
      },
    );
  });
}
