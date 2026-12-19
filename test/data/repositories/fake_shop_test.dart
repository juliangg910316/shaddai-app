import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/repositories/shop_image_repository.dart';
import 'package:shaddai/data/repositories/shop_product_repository.dart';

import '../../helpers/fake_shop.dart';

void main() {
  final now = DateTime.utc(2026, 12, 18, 12, 0);

  ShopProductModel product({
    String id = 'p1',
    String name = 'Vestido',
    String tagCode = 'AB-1',
    bool isActive = true,
  }) => ShopProductModel(
    id: id,
    name: name,
    tagCode: tagCode,
    priceCents: 10000,
    size: 'M',
    color: 'Negro',
    gender: ShopGender.female,
    category: 'Vestidos',
    stock: 3,
    isActive: isActive,
    createdAt: now,
    updatedAt: now,
  );

  group('FakeShopProductRepository', () {
    test('watchAll y watchById emiten cambios en vivo', () async {
      final repo = FakeShopProductRepository(initial: [product()]);
      final allFuture = repo.watchAll().first;
      expect((await allFuture).map((p) => p.id), ['p1']);

      final byIdEvents = <ShopProductModel?>[];
      final sub = repo.watchById('p2').listen(byIdEvents.add);
      await Future<void>.delayed(Duration.zero);
      expect(byIdEvents, [isNull]);

      await repo.create(product(id: 'p2', tagCode: 'AB-2'));
      await Future<void>.delayed(Duration.zero);
      expect(byIdEvents.last?.id, 'p2');
      await sub.cancel();
    });

    test('create y update validan código activo duplicado', () async {
      final repo = FakeShopProductRepository(
        initial: [product(id: 'p1', tagCode: 'AB-1')],
      );

      await expectLater(
        repo.create(product(id: 'p2', tagCode: ' ab-1 ')),
        throwsA(isA<DuplicateTagCodeException>()),
      );

      await repo.create(product(id: 'p2', tagCode: 'AB-2'));
      expect(repo.currentProducts, hasLength(2));

      await expectLater(
        repo.update(product(id: 'p2', tagCode: 'AB-1')),
        throwsA(isA<DuplicateTagCodeException>()),
      );

      // Editar el mismo producto conservando su código no falla.
      await repo.update(product(id: 'p2', name: 'Nuevo', tagCode: 'ab-2'));
      expect((await repo.fetchById('p2'))?.name, 'Nuevo');
    });

    test('setActive detecta conflicto al reactivar y delete borra', () async {
      final repo = FakeShopProductRepository(
        initial: [
          product(id: 'p1', tagCode: 'X-1', isActive: false),
          product(id: 'p2', tagCode: 'x-1', isActive: true),
        ],
      );

      await expectLater(
        repo.setActive('p1', isActive: true),
        throwsA(isA<DuplicateTagCodeException>()),
      );

      await repo.setActive('p2', isActive: false);
      await repo.setActive('p1', isActive: true);
      expect((await repo.fetchById('p1'))?.isActive, isTrue);

      await repo.delete('p2');
      expect(await repo.fetchById('p2'), isNull);
      await expectLater(
        repo.delete('p2'),
        throwsA(isA<ShopProductNotFoundException>()),
      );
    });
  });

  group('FakeShopImageRepository y FakeShopImagePicker', () {
    test(
      'upload registra subidas, respeta failUploadAtIndex y delete',
      () async {
        final repo = FakeShopImageRepository()..failUploadAtIndex = 1;
        final pending = PendingShopImage(
          fileName: 'foto.jpg',
          mimeType: 'image/jpeg',
          bytes: Uint8List.fromList([1, 2, 3]),
        );

        final first = await repo.upload(productId: 'p1', image: pending);
        expect(first.path, contains('p1'));
        expect(repo.uploaded, hasLength(1));

        await expectLater(
          repo.upload(productId: 'p1', image: pending),
          throwsException,
        );

        await repo.deleteByPath(first.path);
        expect(repo.deletedPaths, [first.path]);
      },
    );

    test('picker devuelve resultados configurados', () async {
      final img = PendingShopImage(
        fileName: 'a.png',
        mimeType: 'image/png',
        bytes: Uint8List.fromList([4, 5]),
      );
      final picker = FakeShopImagePicker(
        galleryResult: [img, img, img],
        cameraResult: img,
      );

      expect(await picker.pickFromGallery(limit: 2), hasLength(2));
      expect(await picker.pickFromCamera(), isNotNull);
    });
  });
}
