import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/errors/error_reporting.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/repositories/shop_image_repository.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';
import 'package:shaddai/features/shop/logic/shop_catalog_logic.dart';
import 'package:shaddai/features/shop/logic/shop_product_rules.dart';
import 'package:shaddai/features/shop/providers/shop_provider.dart';

import '../../../helpers/fake_error_reporter.dart';
import '../../../helpers/fake_shop.dart';

void main() {
  final fixedNow = DateTime.utc(2026, 12, 18, 15, 0);

  ShopProductModel makeProduct({
    String id = 'p1',
    String name = 'Vestido Lino',
    String tagCode = 'VL-01',
    int priceCents = 15990,
    int stock = 5,
    ShopGender gender = ShopGender.female,
    bool isActive = true,
    List<ShopProductImage> images = const [],
  }) => ShopProductModel(
    id: id,
    name: name,
    tagCode: tagCode,
    priceCents: priceCents,
    size: 'M',
    color: 'Beige',
    gender: gender,
    category: 'Vestidos',
    stock: stock,
    images: images,
    isActive: isActive,
    createdAt: fixedNow,
    updatedAt: fixedNow,
  );

  ValidatedShopProductData makeValidatedData({
    String name = 'Camisa Lino',
    String tagCode = 'CL-01',
    int priceCents = 12990,
    int? costCents = 6500,
    int stock = 3,
    ShopGender gender = ShopGender.unisex,
    bool isActive = true,
  }) => ValidatedShopProductData(
    name: name,
    tagCode: tagCode,
    priceCents: priceCents,
    costCents: costCents,
    size: 'G',
    color: 'Blanco',
    gender: gender,
    category: 'Camisas',
    stock: stock,
    supplier: 'Taller Sul',
    notes: 'Tela fresca',
    isActive: isActive,
  );

  PendingShopImage makePending(String name) => PendingShopImage(
    fileName: name,
    mimeType: 'image/jpeg',
    bytes: Uint8List.fromList([1, 2, 3, 4]),
  );

  ProviderContainer createContainer({
    FakeShopProductRepository? productRepo,
    FakeShopImageRepository? imageRepo,
    FakeErrorReporter? errorReporter,
  }) {
    final container = ProviderContainer(
      overrides: [
        shopProductRepositoryProvider.overrideWithValue(
          productRepo ?? FakeShopProductRepository(),
        ),
        shopImageRepositoryProvider.overrideWithValue(
          imageRepo ?? FakeShopImageRepository(),
        ),
        errorReporterProvider.overrideWithValue(
          errorReporter ?? FakeErrorReporter(),
        ),
        clockProvider.overrideWithValue(() => fixedNow),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  group('Streams, resumen y filtros de catálogo', () {
    test('emite productos en vivo, resumen activo y filtra/ordena', () async {
      final repo = FakeShopProductRepository(
        initial: [
          makeProduct(
            id: 'p1',
            name: 'Zapatilla',
            tagCode: 'Z-1',
            stock: 4,
            gender: ShopGender.male,
          ),
          makeProduct(
            id: 'p2',
            name: 'Árbol Camisa',
            tagCode: 'A-1',
            stock: 0,
            gender: ShopGender.female,
          ),
          makeProduct(
            id: 'p3',
            name: 'Inactivo',
            tagCode: 'I-1',
            stock: 10,
            isActive: false,
          ),
        ],
      );
      final container = createContainer(productRepo: repo);

      final sub = container.listen(shopProductsStreamProvider, (_, _) {});
      addTearDown(sub.close);
      await container.read(shopProductsStreamProvider.future);

      expect(
        container.read(shopInventorySummaryProvider),
        const ShopInventorySummary(
          activeProducts: 2,
          totalUnits: 4,
          outOfStockProducts: 1,
        ),
      );

      final initialFiltered = container
          .read(filteredShopProductsProvider)
          .requireValue;
      expect(initialFiltered.map((p) => p.id), ['p2', 'p1']);

      final filterController = container.read(
        shopCatalogFilterProvider.notifier,
      );
      filterController.setQuery('arbol');
      expect(
        container
            .read(filteredShopProductsProvider)
            .requireValue
            .map((p) => p.id),
        ['p2'],
      );

      filterController.reset();
      filterController.setStatus(ShopStatusFilter.inactive);
      expect(
        container
            .read(filteredShopProductsProvider)
            .requireValue
            .map((p) => p.id),
        ['p3'],
      );

      filterController.reset();
      filterController.setGender(ShopGender.male);
      filterController.setAvailability(ShopAvailabilityFilter.inStock);
      expect(
        container
            .read(filteredShopProductsProvider)
            .requireValue
            .map((p) => p.id),
        ['p1'],
      );

      final byIdSub = container.listen(
        shopProductByIdProvider('p1'),
        (_, _) {},
      );
      addTearDown(byIdSub.close);
      final byId = await container.read(shopProductByIdProvider('p1').future);
      expect(byId?.name, 'Zapatilla');

      final missingSub = container.listen(
        shopProductByIdProvider('no-existe'),
        (_, _) {},
      );
      addTearDown(missingSub.close);
      expect(
        await container.read(shopProductByIdProvider('no-existe').future),
        isNull,
      );
    });
  });

  group('ShopProductActions.saveProduct', () {
    test('crea producto sin imágenes y con imágenes en orden', () async {
      final productRepo = FakeShopProductRepository();
      final imageRepo = FakeShopImageRepository();
      final container = createContainer(
        productRepo: productRepo,
        imageRepo: imageRepo,
      );
      final actions = container.read(shopProductActionsProvider);

      final res1 = await actions.saveProduct(
        productId: 'prod-1',
        data: makeValidatedData(),
        isEditing: false,
      );
      expect(res1.isOk, isTrue);
      expect(res1.productId, 'prod-1');
      expect(productRepo.currentProducts, hasLength(1));

      final res2 = await actions.saveProduct(
        productId: 'prod-2',
        data: makeValidatedData(tagCode: 'CL-02'),
        isEditing: false,
        orderedImages: [
          NewShopImage(makePending('a.jpg')),
          NewShopImage(makePending('b.png')),
        ],
      );
      expect(res2.isOk, isTrue);
      expect(imageRepo.uploaded, hasLength(2));
      final saved = productRepo.currentProducts.firstWhere(
        (p) => p.id == 'prod-2',
      );
      expect(saved.images, hasLength(2));
      expect(saved.images[0].path, contains('a.jpg'));
      expect(saved.images[1].path, contains('b.png'));
    });

    test(
      'hace rollback best-effort si falla la subida de una segunda imagen',
      () async {
        final productRepo = FakeShopProductRepository();
        final imageRepo = FakeShopImageRepository()..failUploadAtIndex = 1;
        final reporter = FakeErrorReporter();
        final container = createContainer(
          productRepo: productRepo,
          imageRepo: imageRepo,
          errorReporter: reporter,
        );

        final res = await container
            .read(shopProductActionsProvider)
            .saveProduct(
              productId: 'prod-fail',
              data: makeValidatedData(),
              isEditing: false,
              orderedImages: [
                NewShopImage(makePending('first.jpg')),
                NewShopImage(makePending('second.jpg')),
              ],
            );

        expect(res.isFailed, isTrue);
        expect(productRepo.currentProducts, isEmpty);
        expect(imageRepo.uploaded, hasLength(1));
        expect(imageRepo.deletedPaths, [imageRepo.uploaded.first.result.path]);
        expect(reporter.records, hasLength(1));
      },
    );

    test('hace rollback de imágenes si Firestore devuelve DuplicateTagCodeException sin reportar a ErrorReporter', () async {
      final productRepo = FakeShopProductRepository(
        initial: [makeProduct(id: 'existing', tagCode: 'CL-01')],
      );
      final imageRepo = FakeShopImageRepository();
      final reporter = FakeErrorReporter();
      final container = createContainer(
        productRepo: productRepo,
        imageRepo: imageRepo,
        errorReporter: reporter,
      );

      final res = await container
          .read(shopProductActionsProvider)
          .saveProduct(
            productId: 'prod-dup',
            data: makeValidatedData(tagCode: ' cl-01 '),
            isEditing: false,
            orderedImages: [NewShopImage(makePending('foto.jpg'))],
          );

      expect(res.isDuplicateTagCode, isTrue);
      expect(imageRepo.uploaded, hasLength(1));
      expect(imageRepo.deletedPaths, [imageRepo.uploaded.first.result.path]);
      expect(reporter.records, isEmpty);
    });

    test(
      'hace rollback y reporta a ErrorReporter si Firestore falla al guardar',
      () async {
        final productRepo = FakeShopProductRepository()
          ..saveError = Exception('Firestore down');
        final imageRepo = FakeShopImageRepository();
        final reporter = FakeErrorReporter();
        final container = createContainer(
          productRepo: productRepo,
          imageRepo: imageRepo,
          errorReporter: reporter,
        );

        final res = await container
            .read(shopProductActionsProvider)
            .saveProduct(
              productId: 'prod-err',
              data: makeValidatedData(),
              isEditing: false,
              orderedImages: [NewShopImage(makePending('foto.jpg'))],
            );

        expect(res.isFailed, isTrue);
        expect(imageRepo.deletedPaths, [imageRepo.uploaded.first.result.path]);
        expect(reporter.records, hasLength(1));
      },
    );

    test(
      'al editar limpia imágenes quitadas y no revierte si falla su borrado',
      () async {
        const keepImg = ShopProductImage(
          url: 'https://fake/keep.jpg',
          path: 'shopProducts/p1/keep.jpg',
        );
        const removeImg = ShopProductImage(
          url: 'https://fake/remove.jpg',
          path: 'shopProducts/p1/remove.jpg',
        );
        final productRepo = FakeShopProductRepository(
          initial: [
            makeProduct(id: 'p1', images: [keepImg, removeImg]),
          ],
        );
        final imageRepo = FakeShopImageRepository()
          ..deleteError = Exception('delete failed');
        final reporter = FakeErrorReporter();
        final container = createContainer(
          productRepo: productRepo,
          imageRepo: imageRepo,
          errorReporter: reporter,
        );

        final res = await container
            .read(shopProductActionsProvider)
            .saveProduct(
              productId: 'p1',
              data: makeValidatedData(tagCode: 'VL-01', name: 'Vestido Nuevo'),
              isEditing: true,
              orderedImages: [
                const ExistingShopImage(keepImg),
                NewShopImage(makePending('new.jpg')),
              ],
              removedExistingPaths: [removeImg.path],
              existingCreatedAt: fixedNow,
            );

        expect(res.isOk, isTrue);
        final updated = productRepo.currentProducts.single;
        expect(updated.name, 'Vestido Nuevo');
        expect(updated.images, hasLength(2));
        expect(updated.images.first.path, keepImg.path);
        expect(updated.images.last.path, contains('new.jpg'));
        expect(reporter.records, hasLength(1));
      },
    );

    test('al editar devuelve notFound si el producto fue borrado y limpia nuevas imágenes', () async {
      final productRepo = FakeShopProductRepository();
      final imageRepo = FakeShopImageRepository();
      final reporter = FakeErrorReporter();
      final container = createContainer(
        productRepo: productRepo,
        imageRepo: imageRepo,
        errorReporter: reporter,
      );

      final res = await container
          .read(shopProductActionsProvider)
          .saveProduct(
            productId: 'missing',
            data: makeValidatedData(),
            isEditing: true,
            orderedImages: [NewShopImage(makePending('new.jpg'))],
            removedExistingPaths: ['shopProducts/missing/old.jpg'],
          );

      expect(res.isNotFound, isTrue);
      expect(imageRepo.deletedPaths, [imageRepo.uploaded.first.result.path]);
      expect(reporter.records, isEmpty);
    });
  });

  group('ShopProductActions desactivar, reactivar y eliminar', () {
    test(
      'desactivar cambia isActive a false y maneja notFound/failed',
      () async {
        final productRepo = FakeShopProductRepository(
          initial: [makeProduct(id: 'p1', isActive: true)],
        );
        final reporter = FakeErrorReporter();
        final container = createContainer(
          productRepo: productRepo,
          errorReporter: reporter,
        );
        final actions = container.read(shopProductActionsProvider);

        final ok = await actions.deactivateProduct('p1');
        expect(ok.isOk, isTrue);
        expect(productRepo.currentProducts.single.isActive, isFalse);

        final missing = await actions.deactivateProduct('no-existe');
        expect(missing.isNotFound, isTrue);
        expect(reporter.records, isEmpty);

        productRepo.setActiveError = Exception('network');
        final failed = await actions.deactivateProduct('p1');
        expect(failed.isFailed, isTrue);
        expect(reporter.records, hasLength(1));
      },
    );

    test('reactivar funciona si libre y devuelve duplicateTagCode si hay conflicto', () async {
      final productRepo = FakeShopProductRepository(
        initial: [
          makeProduct(id: 'p1', tagCode: 'A-1', isActive: false),
          makeProduct(id: 'p2', tagCode: 'B-1', isActive: false),
          makeProduct(id: 'p3', tagCode: 'b-1', isActive: true),
        ],
      );
      final reporter = FakeErrorReporter();
      final container = createContainer(
        productRepo: productRepo,
        errorReporter: reporter,
      );
      final actions = container.read(shopProductActionsProvider);

      final ok = await actions.reactivateProduct('p1');
      expect(ok.isOk, isTrue);
      expect(
        productRepo.currentProducts.firstWhere((p) => p.id == 'p1').isActive,
        isTrue,
      );

      final conflict = await actions.reactivateProduct('p2');
      expect(conflict.isDuplicateTagCode, isTrue);
      expect(
        productRepo.currentProducts.firstWhere((p) => p.id == 'p2').isActive,
        isFalse,
      );
      expect(reporter.records, isEmpty);
    });

    test(
      'eliminar borra primero doc y luego imágenes; reporta si falla imagen',
      () async {
        const img1 = ShopProductImage(
          url: 'https://fake/1.jpg',
          path: 'shopProducts/p1/1.jpg',
        );
        const img2 = ShopProductImage(
          url: 'https://fake/2.jpg',
          path: 'shopProducts/p1/2.jpg',
        );
        final product = makeProduct(id: 'p1', images: [img1, img2]);
        final productRepo = FakeShopProductRepository(initial: [product]);
        final imageRepo = FakeShopImageRepository();
        final reporter = FakeErrorReporter();
        final container = createContainer(
          productRepo: productRepo,
          imageRepo: imageRepo,
          errorReporter: reporter,
        );
        final actions = container.read(shopProductActionsProvider);

        final ok = await actions.deleteProduct(product);
        expect(ok.isOk, isTrue);
        expect(productRepo.currentProducts, isEmpty);
        expect(imageRepo.deletedPaths, [img1.path, img2.path]);
        expect(reporter.records, isEmpty);

        final notFound = await actions.deleteProduct(product);
        expect(notFound.isNotFound, isTrue);
        expect(imageRepo.deletedPaths, hasLength(2));

        // Si falla borrar doc, no toca imágenes y reporta.
        final p2 = makeProduct(id: 'p2', images: [img1]);
        productRepo
          ..emit([p2])
          ..deleteError = Exception('permiso');
        final failedDoc = await actions.deleteProduct(p2);
        expect(failedDoc.isFailed, isTrue);
        expect(imageRepo.deletedPaths, hasLength(2));
        expect(reporter.records, hasLength(1));

        // Si falla borrar imagen tras borrar doc, reporta pero devuelve ok.
        productRepo.deleteError = null;
        imageRepo.deleteError = Exception('storage');
        final partialImg = await actions.deleteProduct(p2);
        expect(partialImg.isOk, isTrue);
        expect(productRepo.currentProducts, isEmpty);
        expect(reporter.records, hasLength(2));

        // Si el producto tiene facturas asociadas, devuelve inUse sin reportar
        // a ErrorReporter ni borrar imágenes (spec 018, RF-26, RF-28).
        final pInUse = makeProduct(
          id: 'p-in-use',
          images: [img1],
        ).copyWith(hasInvoices: true);
        productRepo.emit([pInUse]);
        final inUse = await actions.deleteProduct(pInUse);
        expect(inUse.isInUse, isTrue);
        expect(productRepo.currentProducts, hasLength(1));
        expect(reporter.records, hasLength(2));
      },
    );
  });
}
