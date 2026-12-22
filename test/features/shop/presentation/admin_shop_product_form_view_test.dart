import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shaddai/core/platform/platform_provider.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/repositories/shop_image_repository.dart';
import 'package:shaddai/features/shop/presentation/admin_shop_product_form_view.dart';
import 'package:shaddai/l10n/app_localizations.dart';

import '../../../helpers/fake_booking.dart';
import '../../../helpers/fake_config.dart';
import '../../../helpers/fake_session.dart';
import '../../../helpers/fake_shop.dart';
import '../../../helpers/pump_app.dart';
import '../../../helpers/pump_web_app.dart';

PendingShopImage _pendingImage(
  String name, {
  String mimeType = 'image/jpeg',
  int size = 1024,
}) => PendingShopImage(
  fileName: name,
  mimeType: mimeType,
  bytes: Uint8List(size),
);

ShopProductModel _existingProduct({
  String id = 'p1',
  String name = 'Blusa Seda',
  String tagCode = 'ETQ-100',
  int priceCents = 12990,
  int? costCents = 6500,
  String size = 'M',
  String color = 'Crema',
  ShopGender gender = ShopGender.female,
  String category = 'Blusas',
  int stock = 5,
  String? supplier = 'Atelier Sul',
  String? notes = 'Lote verano',
  List<ShopProductImage> images = const [],
  bool isActive = true,
}) {
  final now = DateTime.utc(2026, 12, 10, 14, 0);
  return ShopProductModel(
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
    createdAt: now,
    updatedAt: now,
  );
}

GoRouter _formRouter({String initialLocation = '/admin/shop/new'}) => GoRouter(
  initialLocation: initialLocation,
  routes: [
    GoRoute(
      path: '/admin/shop',
      builder: (context, state) => const Scaffold(body: Text('route-list')),
      routes: [
        GoRoute(
          path: 'new',
          builder: (context, state) => const AdminShopProductFormView(),
        ),
        GoRoute(
          path: ':id',
          builder: (context, state) => Scaffold(
            body: Text('route-detail-${state.pathParameters['id']}'),
          ),
          routes: [
            GoRoute(
              path: 'edit',
              builder: (context, state) => AdminShopProductFormView(
                productId: state.pathParameters['id'],
              ),
            ),
          ],
        ),
      ],
    ),
  ],
);

Future<void> _fillRequiredFields(
  WidgetTester tester, {
  String name = 'Vestido Lino',
  String tagCode = 'VES-01',
  String category = 'Vestidos',
  String size = 'M',
  String color = 'Beige',
  String genderKey = 'shop-field-gender-female',
  String price = '149,90',
  String stock = '0',
}) async {
  await tester.enterText(find.byKey(const ValueKey('shop-field-name')), name);
  await tester.enterText(
    find.byKey(const ValueKey('shop-field-tagCode')),
    tagCode,
  );
  await tester.enterText(
    find.byKey(const ValueKey('shop-field-category')),
    category,
  );
  await tester.enterText(find.byKey(const ValueKey('shop-field-size')), size);
  await tester.enterText(find.byKey(const ValueKey('shop-field-color')), color);
  final genderFinder = find.byKey(ValueKey(genderKey));
  await tester.ensureVisible(genderFinder);
  await tester.tap(genderFinder);
  await tester.pump();
  await tester.enterText(find.byKey(const ValueKey('shop-field-price')), price);
  await tester.enterText(find.byKey(const ValueKey('shop-field-stock')), stock);
}

void main() {
  group('AdminShopProductFormView (T7)', () {
    testWidgets(
      'crea un producto con stock 0, precio con coma y campos opcionales',
      (tester) async {
        final repo = FakeShopProductRepository();
        final imageRepo = FakeShopImageRepository();

        await pumpApp(
          tester,
          router: _formRouter(),
          shopProductRepository: repo,
          shopImageRepository: imageRepo,
        );
        await tester.pumpAndSettle();

        await _fillRequiredFields(tester);
        await tester.enterText(
          find.byKey(const ValueKey('shop-field-cost')),
          '75.50',
        );
        await tester.enterText(
          find.byKey(const ValueKey('shop-field-supplier')),
          'Moda Curitiba',
        );
        await tester.enterText(
          find.byKey(const ValueKey('shop-field-notes')),
          'Edición limitada',
        );

        final saveFinder = find.byKey(const ValueKey('shop-form-save'));
        await tester.ensureVisible(saveFinder);
        await tester.tap(saveFinder);
        await tester.pumpAndSettle();

        expect(repo.currentProducts, hasLength(1));
        final saved = repo.currentProducts.first;
        expect(saved.name, 'Vestido Lino');
        expect(saved.tagCode, 'VES-01');
        expect(saved.priceCents, 14990);
        expect(saved.costCents, 7550);
        expect(saved.stock, 0);
        expect(saved.gender, ShopGender.female);
        expect(saved.supplier, 'Moda Curitiba');
        expect(saved.notes, 'Edición limitada');
        expect(find.text('route-list'), findsOneWidget);
      },
    );

    testWidgets(
      'muestra errores por campo y bloquea código duplicado normalizado',
      (tester) async {
        final repo = FakeShopProductRepository(
          initial: [_existingProduct(id: 'p1', tagCode: 'ETQ-100')],
        );

        await pumpApp(
          tester,
          router: _formRouter(),
          shopProductRepository: repo,
        );
        await tester.pumpAndSettle();

        // Guardar vacío muestra obligatorios.
        final saveFinder = find.byKey(const ValueKey('shop-form-save'));
        await tester.ensureVisible(saveFinder);
        await tester.tap(saveFinder);
        await tester.pumpAndSettle();

        final context = tester.element(find.byType(AdminShopProductFormView));
        final l10n = AppLocalizations.of(context)!;
        expect(find.text(l10n.adminShopErrorRequired), findsWidgets);
        expect(repo.currentProducts, hasLength(1));

        // Código duplicado, precio inválido y stock inválido.
        await _fillRequiredFields(
          tester,
          tagCode: ' etq-100 ',
          price: '10,999',
          stock: '-2',
        );
        await tester.enterText(
          find.byKey(const ValueKey('shop-field-cost')),
          '-5',
        );

        await tester.ensureVisible(saveFinder);
        await tester.tap(saveFinder);
        await tester.pumpAndSettle();

        expect(find.text(l10n.adminShopErrorDuplicateTagCode), findsOneWidget);
        expect(find.text(l10n.adminShopErrorInvalidPrice), findsOneWidget);
        expect(find.text(l10n.adminShopErrorInvalidCost), findsOneWidget);
        expect(find.text(l10n.adminShopErrorInvalidStock), findsOneWidget);
        expect(repo.currentProducts, hasLength(1));
      },
    );

    testWidgets(
      'edita producto existente sin conflicto de su propio código y limpia fotos quitadas',
      (tester) async {
        final repo = FakeShopProductRepository(
          initial: [
            _existingProduct(
              id: 'p1',
              tagCode: 'ETQ-100',
              images: const [
                ShopProductImage(
                  url: 'https://fake.storage/p1/0.jpg',
                  path: 'shopProducts/p1/0.jpg',
                ),
                ShopProductImage(
                  url: 'https://fake.storage/p1/1.jpg',
                  path: 'shopProducts/p1/1.jpg',
                ),
              ],
            ),
          ],
        );
        final imageRepo = FakeShopImageRepository();

        await pumpApp(
          tester,
          router: _formRouter(initialLocation: '/admin/shop/p1/edit'),
          shopProductRepository: repo,
          shopImageRepository: imageRepo,
        );
        await tester.pumpAndSettle();

        expect(find.text('Blusa Seda'), findsOneWidget);
        expect(find.text('ETQ-100'), findsOneWidget);
        expect(find.text('129,90'), findsOneWidget);

        // Quitar la primera imagen (portada) y actualizar stock.
        final remove0 = find.byKey(const ValueKey('shop-form-remove-image-0'));
        await tester.ensureVisible(remove0);
        await tester.tap(remove0);
        await tester.pump();

        final stockFinder = find.byKey(const ValueKey('shop-field-stock'));
        await tester.ensureVisible(stockFinder);
        await tester.pumpAndSettle();
        await tester.enterText(stockFinder, '12');

        final saveFinder = find.byKey(const ValueKey('shop-form-save'));
        await tester.ensureVisible(saveFinder);
        await tester.pumpAndSettle();
        await tester.tap(saveFinder);
        await tester.pumpAndSettle();

        expect(repo.currentProducts.first.stock, 12);
        expect(repo.currentProducts.first.images, hasLength(1));
        expect(
          repo.currentProducts.first.images.first.path,
          'shopProducts/p1/1.jpg',
        );
        expect(imageRepo.deletedPaths, ['shopProducts/p1/0.jpg']);
        expect(find.text('route-detail-p1'), findsOneWidget);
      },
    );

    testWidgets(
      'muestra progreso al guardar, conserva datos y limpia imágenes nuevas si falla',
      (tester) async {
        final completer = Completer<void>();
        final repo = FakeShopProductRepository()
          ..saveCompleter = completer
          ..saveError = Exception('network error');
        final imageRepo = FakeShopImageRepository();
        final picker = FakeShopImagePicker(
          galleryResult: [_pendingImage('foto1.jpg')],
        );

        await pumpApp(
          tester,
          router: _formRouter(),
          shopProductRepository: repo,
          shopImageRepository: imageRepo,
          shopImagePicker: picker,
          overrides: [isWebProvider.overrideWithValue(true)],
        );
        await tester.pumpAndSettle();

        await _fillRequiredFields(
          tester,
          name: 'Chaqueta Denim',
          tagCode: 'CH-1',
        );

        final addImg = find.byKey(const ValueKey('shop-form-add-image'));
        await tester.ensureVisible(addImg);
        await tester.tap(addImg);
        await tester.pumpAndSettle();

        final saveFinder = find.byKey(const ValueKey('shop-form-save'));
        await tester.ensureVisible(saveFinder);
        await tester.tap(saveFinder);
        await tester.pump();

        final saveButton = tester.widget<ButtonStyleButton>(saveFinder);
        expect(saveButton.onPressed, isNull);

        completer.complete();
        await tester.pumpAndSettle();

        final context = tester.element(find.byType(AdminShopProductFormView));
        final l10n = AppLocalizations.of(context)!;
        expect(find.text(l10n.adminShopSaveError), findsOneWidget);
        expect(find.text('Chaqueta Denim'), findsOneWidget);
        expect(find.text('CH-1'), findsOneWidget);
        expect(imageRepo.uploaded, hasLength(1));
        expect(imageRepo.deletedPaths, [imageRepo.uploaded.first.result.path]);
      },
    );

    testWidgets(
      'gestiona hasta 5 imágenes, portada, rechazos por formato/tamaño y exceso',
      (tester) async {
        final picker = FakeShopImagePicker(
          galleryResult: [
            _pendingImage('bad.gif', mimeType: 'image/gif'),
            _pendingImage('huge.jpg', size: 6 * 1024 * 1024),
            _pendingImage('ok1.jpg'),
            _pendingImage('ok2.png', mimeType: 'image/png'),
          ],
          cameraResult: _pendingImage('cam.webp', mimeType: 'image/webp'),
        );

        await pumpApp(
          tester,
          router: _formRouter(),
          shopImagePicker: picker,
          overrides: [isWebProvider.overrideWithValue(false)],
        );
        await tester.pumpAndSettle();

        final context = tester.element(find.byType(AdminShopProductFormView));
        final l10n = AppLocalizations.of(context)!;

        // Añadir desde galería en móvil (hoja inferior).
        final addImg = find.byKey(const ValueKey('shop-form-add-image'));
        await tester.ensureVisible(addImg);
        await tester.tap(addImg);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('shop-pick-gallery')));
        await tester.pumpAndSettle();

        // Aceptó 2 válidas y avisó rechazos.
        expect(find.byKey(const ValueKey('shop-form-image-0')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-form-image-1')), findsOneWidget);
        expect(find.text(l10n.adminShopCoverBadge), findsOneWidget);

        // Promover imagen 1 a portada.
        final makeCover = find.byKey(const ValueKey('shop-form-make-cover-1'));
        await tester.ensureVisible(makeCover);
        await tester.tap(makeCover);
        await tester.pump();
        expect(
          find.byKey(const ValueKey('shop-form-make-cover-1')),
          findsOneWidget,
        );

        // Añadir 3 más desde galería para alcanzar el límite de 5 (4 seleccionadas -> 1 exceso).
        picker.galleryResult = [
          _pendingImage('ok3.jpg'),
          _pendingImage('ok4.jpg'),
          _pendingImage('ok5.jpg'),
          _pendingImage('ok6.jpg'),
        ];
        await tester.ensureVisible(addImg);
        await tester.tap(addImg);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('shop-pick-gallery')));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('shop-form-image-4')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-form-image-5')), findsNothing);
        expect(find.text(l10n.adminShopImagesLimitReached), findsOneWidget);

        final addButton = tester.widget<ButtonStyleButton>(addImg);
        expect(addButton.onPressed, isNull);
      },
    );

    testWidgets(
      'es usable en 320 px de ancho con texto al 200 % sin desbordes',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(320, 640));
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(() {
          tester.platformDispatcher.clearTextScaleFactorTestValue();
          return tester.binding.setSurfaceSize(null);
        });

        await pumpApp(
          tester,
          router: _formRouter(),
          overrides: [isWebProvider.overrideWithValue(true)],
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'en Android/iOS, notFound al guardar desapila hasta /admin/shop conservando /admin debajo',
      (tester) async {
        final repo = FakeShopProductRepository(initial: [_existingProduct()]);

        await pumpMobileApp(
          tester,
          location: '/home',
          user: testAdmin,
          shopProductRepository: repo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        final router = webRouter(tester);
        router.push('/admin');
        await settleWeb(tester);
        router.push('/admin/shop');
        await settleWeb(tester);
        router.push('/admin/shop/p1');
        await settleWeb(tester);
        router.push('/admin/shop/p1/edit');
        await settleWeb(tester);

        expect(find.byType(AdminShopProductFormView), findsOneWidget);

        // El producto se elimina antes de guardar.
        await repo.delete('p1');
        await tester.pump();

        final saveButton = find.byKey(const ValueKey('shop-form-save'));
        await tester.ensureVisible(saveButton);
        await tester.tap(saveButton);
        await settleWeb(tester);

        // Debe volver a /admin/shop conservando /admin y /home en la pila.
        expect(
          router
              .routerDelegate
              .currentConfiguration
              .matches
              .last
              .matchedLocation,
          '/admin/shop',
        );
        expect(router.canPop(), isTrue);
        router.pop();
        await settleWeb(tester);
        expect(
          router
              .routerDelegate
              .currentConfiguration
              .matches
              .last
              .matchedLocation,
          '/admin',
        );
        expect(router.canPop(), isTrue);
      },
    );
  });
}
