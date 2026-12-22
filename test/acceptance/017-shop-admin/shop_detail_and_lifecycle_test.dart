// Spec 017 — Detalle de producto, galería, hora del salón, desactivación,
// reactivación y eliminación con sus imágenes (CA-17 a CA-20).
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_product_model.dart';

import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_error_reporter.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/fake_shop.dart';
import '../../helpers/pump_web_app.dart';

final _createdUtc = DateTime.utc(2026, 11, 10, 1, 30); // 09/11 22:30 Curitiba
final _updatedUtc = DateTime.utc(2026, 11, 10, 15, 45); // 10/11 12:45 Curitiba

ShopProductModel _product({
  required String id,
  required String name,
  required String tagCode,
  int priceCents = 14990,
  int? costCents = 8000,
  String size = 'M',
  String color = 'Esmeralda',
  ShopGender gender = ShopGender.female,
  String category = 'Vestidos',
  int stock = 4,
  String? supplier = 'Atelier Curitiba',
  String? notes = 'Tela fresca de lino',
  List<ShopProductImage> images = const [],
  bool isActive = true,
  DateTime? createdAt,
  DateTime? updatedAt,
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
  supplier: supplier,
  notes: notes,
  images: images,
  isActive: isActive,
  createdAt: createdAt ?? _createdUtc,
  updatedAt: updatedAt ?? _updatedUtc,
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
  group('CA-17 (RF-22): Vista de detalle, galería y hora del salón', () {
    testWidgets(
      'CA-17 (RF-22): al tocar un producto abre su detalle con galería '
      'navegable, todos los atributos, fechas en hora de Curitiba y acciones',
      (tester) async {
        const img1 = ShopProductImage(
          url: 'https://fake.storage/p1/1.jpg',
          path: 'shopProducts/p1/1.jpg',
        );
        const img2 = ShopProductImage(
          url: 'https://fake.storage/p1/2.jpg',
          path: 'shopProducts/p1/2.jpg',
        );
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'p1',
              name: 'Vestido Esmeralda',
              tagCode: 'ETQ-300',
              images: const [img1, img2],
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop',
          user: testAdmin,
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            deviceOffset: const Duration(hours: 2),
          ),
        );

        await _tapKey(tester, 'shop-product-p1');
        expect(webLocation(tester).path, '/admin/shop/p1');

        // Galería navegable entre la primera y segunda imagen.
        expect(
          find.byKey(ValueKey('shop-network-image-${img1.url}')),
          findsOneWidget,
        );
        await _tapKey(tester, 'shop-gallery-next');
        expect(
          find.byKey(ValueKey('shop-network-image-${img2.url}')),
          findsOneWidget,
        );
        await _tapKey(tester, 'shop-gallery-prev');
        expect(
          find.byKey(ValueKey('shop-network-image-${img1.url}')),
          findsOneWidget,
        );

        // Todos los atributos y fechas en hora del salón (Curitiba, UTC-3).
        final pageText = _collectText(tester, find.byType(Scaffold).last);
        expect(pageText, contains('Vestido Esmeralda'));
        expect(pageText, contains('ETQ-300'));
        expect(pageText, contains('M'));
        expect(pageText, contains('Esmeralda'));
        expect(pageText, contains('Vestidos'));
        expect(pageText, contains('149,90'));
        expect(pageText, contains(RegExp(r'R\$\s*80(?:,00)?(?!\d)')));
        expect(pageText, contains('Atelier Curitiba'));
        expect(pageText, contains('Tela fresca de lino'));
        expect(pageText, contains('22:30'));
        expect(pageText, contains('12:45'));

        // Acciones de producto activo.
        expect(find.byKey(const ValueKey('shop-detail-edit')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('shop-detail-deactivate')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-detail-reactivate')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('shop-detail-delete')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        expect(reporter.records, isEmpty);
      },
    );

    testWidgets(
      'CA-17 (RF-22): un producto sin imágenes muestra marcador sin controles '
      'de galería',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'p-noimg',
              name: 'Blusa Sin Foto',
              tagCode: 'ETQ-NF',
              costCents: null,
              supplier: null,
              notes: null,
              images: const [],
            ),
          ],
        );

        await pumpMobileApp(
          tester,
          location: '/admin/shop/p-noimg',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        expect(find.text('Blusa Sin Foto'), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-gallery-next')), findsNothing);
        expect(find.byKey(const ValueKey('shop-gallery-prev')), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('CA-18 (RF-23, RF-26): Desactivar producto', () {
    testWidgets(
      'CA-18 (RF-23): cancelar desactivar no cambia nada; confirmar lo '
      'desactiva y aparece bajo el filtro Desactivados',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'p1',
              name: 'Vestido Verano',
              tagCode: 'ETQ-VER',
              isActive: true,
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/p1',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        // Abre diálogo, muestra nombre y código, y cancela.
        await _tapKey(tester, 'shop-detail-deactivate');
        final dialog = find.byKey(const ValueKey('shop-deactivate-dialog'));
        expect(dialog, findsOneWidget);
        final dialogText = _collectText(tester, dialog);
        expect(dialogText, contains('Vestido Verano'));
        expect(dialogText, contains('ETQ-VER'));

        await _tapKey(tester, 'shop-dialog-cancel');
        expect(dialog, findsNothing);
        expect(shopRepo.currentProducts.single.isActive, isTrue);

        // Ahora confirma la desactivación.
        await _tapKey(tester, 'shop-detail-deactivate');
        await _tapKey(tester, 'shop-deactivate-confirm');

        expect(shopRepo.currentProducts.single.isActive, isFalse);

        // En la lista: ya no está en activos y sí en desactivados.
        webRouter(tester).go('/admin/shop');
        await settleWeb(tester);
        expect(find.byKey(const ValueKey('shop-product-p1')), findsNothing);

        await _tapKey(tester, 'shop-filter-status-inactive');
        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);
      },
    );

    testWidgets(
      'CA-18 (RF-26): mientras desactiva muestra progreso y si falla mantiene '
      'el producto activo con aviso legible',
      (tester) async {
        const rawErr = 'RAW_DEACTIVATE_FAIL_500';
        final gate = Completer<void>();
        final shopRepo =
            FakeShopProductRepository(
                initial: [
                  _product(id: 'p1', name: 'Vestido Error', tagCode: 'E-1'),
                ],
              )
              ..actionCompleter = gate
              ..setActiveError = Exception(rawErr);

        await pumpWebApp(
          tester,
          location: '/admin/shop/p1',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _tapKey(tester, 'shop-detail-deactivate');
        final confirm = find.byKey(const ValueKey('shop-deactivate-confirm'));
        await tester.ensureVisible(confirm);
        await tester.pump();
        await tester.tap(confirm);
        await tester.pump();

        // En curso: indicador de progreso visible.
        expect(find.byType(CircularProgressIndicator), findsWidgets);

        gate.complete();
        await settleWeb(tester);

        expect(shopRepo.currentProducts.single.isActive, isTrue);
        expect(find.textContaining(rawErr), findsNothing);
      },
    );
  });

  group('CA-19 (RF-24): Reactivar producto', () {
    testWidgets(
      'CA-19 (RF-24): reactiva sin diálogo de confirmación cuando el código '
      'está libre entre los productos activos',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'p1',
              name: 'Blusa Archivada',
              tagCode: 'ETQ-200',
              isActive: false,
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/p1',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        expect(
          find.byKey(const ValueKey('shop-detail-reactivate')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-detail-deactivate')),
          findsNothing,
        );

        await _tapKey(tester, 'shop-detail-reactivate');

        // Sin diálogo de confirmación, pasa directo a activo.
        expect(find.byType(AlertDialog), findsNothing);
        expect(shopRepo.currentProducts.single.isActive, isTrue);
      },
    );

    testWidgets(
      'CA-19 (RF-24): impide reactivar si otro producto activo ya usa el '
      'mismo código normalizado',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'p1',
              name: 'Blusa Vieja',
              tagCode: 'ETQ-200',
              isActive: false,
            ),
            _product(
              id: 'p2',
              name: 'Blusa Activa',
              tagCode: ' etq-200 ',
              isActive: true,
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/p1',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _tapKey(tester, 'shop-detail-reactivate');

        final p1 = shopRepo.currentProducts.firstWhere((p) => p.id == 'p1');
        expect(p1.isActive, isFalse);
      },
    );
  });

  group('CA-20 (RF-25, RF-26): Eliminar producto y sus imágenes', () {
    testWidgets(
      'CA-20 (RF-25): cancelar no borra nada; confirmar elimina el producto '
      'y todas sus imágenes y regresa a la lista',
      (tester) async {
        const img1 = ShopProductImage(
          url: 'https://fake.storage/p1/1.jpg',
          path: 'shopProducts/p1/1.jpg',
        );
        const img2 = ShopProductImage(
          url: 'https://fake.storage/p1/2.jpg',
          path: 'shopProducts/p1/2.jpg',
        );
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'p1',
              name: 'Vestido Eliminar',
              tagCode: 'ETQ-DEL',
              images: const [img1, img2],
            ),
          ],
        );
        final imageRepo = FakeShopImageRepository();

        await pumpWebApp(
          tester,
          location: '/admin/shop/p1',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopImageRepository: imageRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        // Abre diálogo con nombre y código y cancela.
        await _tapKey(tester, 'shop-detail-delete');
        final dialog = find.byKey(const ValueKey('shop-delete-dialog'));
        expect(dialog, findsOneWidget);
        final dialogText = _collectText(tester, dialog);
        expect(dialogText, contains('Vestido Eliminar'));
        expect(dialogText, contains('ETQ-DEL'));

        await _tapKey(tester, 'shop-dialog-cancel');
        expect(dialog, findsNothing);
        expect(shopRepo.currentProducts, hasLength(1));
        expect(imageRepo.deletedPaths, isEmpty);

        // Confirma eliminación.
        await _tapKey(tester, 'shop-detail-delete');
        await _tapKey(tester, 'shop-delete-confirm');

        expect(shopRepo.currentProducts, isEmpty);
        expect(imageRepo.deletedPaths, containsAll([img1.path, img2.path]));
        expect(webLocation(tester).path, '/admin/shop');
      },
    );

    testWidgets(
      'CA-20 (RF-26): si falla eliminar avisa sin error técnico crudo y el '
      'producto y sus imágenes permanecen intactos',
      (tester) async {
        const rawErr = 'RAW_DELETE_ERR_777';
        const img1 = ShopProductImage(
          url: 'https://fake.storage/p1/1.jpg',
          path: 'shopProducts/p1/1.jpg',
        );
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'p1',
              name: 'Vestido Protegido',
              tagCode: 'ETQ-SAFE',
              images: const [img1],
            ),
          ],
        )..deleteError = Exception(rawErr);
        final imageRepo = FakeShopImageRepository();

        await pumpWebApp(
          tester,
          location: '/admin/shop/p1',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopImageRepository: imageRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        await _tapKey(tester, 'shop-detail-delete');
        await _tapKey(tester, 'shop-delete-confirm');

        expect(shopRepo.currentProducts, hasLength(1));
        expect(imageRepo.deletedPaths, isEmpty);
        expect(find.textContaining(rawErr), findsNothing);
      },
    );
  });
}
