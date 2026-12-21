import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_product_model.dart';

void main() {
  group('ShopGender', () {
    test('fromWire convierte valores conocidos y devuelve null en otros', () {
      expect(ShopGender.fromWire('female'), ShopGender.female);
      expect(ShopGender.fromWire('male'), ShopGender.male);
      expect(ShopGender.fromWire('unisex'), ShopGender.unisex);
      expect(ShopGender.fromWire('other'), isNull);
      expect(ShopGender.fromWire(null), isNull);
      expect(ShopGender.fromWire(123), isNull);
    });
  });

  group('ShopProductImage', () {
    test('fromMap y toMap conservan url y path', () {
      const image = ShopProductImage(
        url: 'https://example.com/a.jpg',
        path: 'shopProducts/p1/a.jpg',
      );
      final map = image.toMap();
      expect(map, {
        'url': 'https://example.com/a.jpg',
        'path': 'shopProducts/p1/a.jpg',
      });

      final parsed = ShopProductImage.fromMap(map);
      expect(parsed.url, image.url);
      expect(parsed.path, image.path);
    });
  });

  group('ShopProductModel', () {
    final created = DateTime.utc(2026, 12, 18, 12, 0);
    final updated = DateTime.utc(2026, 12, 18, 14, 30);

    ShopProductModel sample({
      String tagCode = '  AB-12  ',
      int stock = 5,
      List<ShopProductImage> images = const [
        ShopProductImage(
          url: 'https://example.com/1.jpg',
          path: 'shopProducts/p1/1.jpg',
        ),
        ShopProductImage(
          url: 'https://example.com/2.jpg',
          path: 'shopProducts/p1/2.jpg',
        ),
      ],
    }) => ShopProductModel(
      id: 'p1',
      name: 'Vestido Lino',
      tagCode: tagCode,
      priceCents: 18990,
      costCents: 9500,
      size: 'M',
      color: 'Beige',
      gender: ShopGender.female,
      category: 'Vestidos',
      stock: stock,
      supplier: 'Fornecedor Sul',
      notes: 'Tela fresca',
      images: images,
      isActive: true,
      createdAt: created,
      updatedAt: updated,
    );

    test(
      'propiedades derivadas tagCodeNormalized, coverUrl y isOutOfStock',
      () {
        final p = sample();
        expect(p.tagCodeNormalized, 'ab-12');
        expect(p.coverUrl, 'https://example.com/1.jpg');
        expect(p.isOutOfStock, isFalse);

        final empty = sample(stock: 0, images: const []);
        expect(empty.coverUrl, isNull);
        expect(empty.isOutOfStock, isTrue);
      },
    );

    test('toMap y fromMap serializan y deserializan todos los campos', () {
      final product = sample(tagCode: 'AB-12');
      final map = product.toMap();

      expect(map['name'], 'Vestido Lino');
      expect(map['tagCode'], 'AB-12');
      expect(map['tagCodeNormalized'], 'ab-12');
      expect(map['priceCents'], 18990);
      expect(map['costCents'], 9500);
      expect(map['size'], 'M');
      expect(map['color'], 'Beige');
      expect(map['gender'], 'female');
      expect(map['category'], 'Vestidos');
      expect(map['stock'], 5);
      expect(map['supplier'], 'Fornecedor Sul');
      expect(map['notes'], 'Tela fresca');
      expect(map['isActive'], isTrue);
      expect(map['images'], hasLength(2));

      final parsed = ShopProductModel.fromMap('p1', {
        ...map,
        'createdAt': Timestamp.fromDate(created),
        'updatedAt': Timestamp.fromDate(updated),
      });

      expect(parsed.id, 'p1');
      expect(parsed.name, product.name);
      expect(parsed.tagCode, product.tagCode);
      expect(parsed.tagCodeNormalized, 'ab-12');
      expect(parsed.priceCents, 18990);
      expect(parsed.costCents, 9500);
      expect(parsed.size, 'M');
      expect(parsed.color, 'Beige');
      expect(parsed.gender, ShopGender.female);
      expect(parsed.category, 'Vestidos');
      expect(parsed.stock, 5);
      expect(parsed.supplier, 'Fornecedor Sul');
      expect(parsed.notes, 'Tela fresca');
      expect(parsed.isActive, isTrue);
      expect(parsed.images, hasLength(2));
      expect(parsed.images.first.url, 'https://example.com/1.jpg');
      expect(parsed.createdAt.isAtSameMomentAs(created), isTrue);
      expect(parsed.updatedAt.isAtSameMomentAs(updated), isTrue);
    });

    test('fromMap tolera campos opcionales ausentes', () {
      final parsed = ShopProductModel.fromMap('p2', {
        'name': 'Camisa',
        'tagCode': 'C-1',
        'priceCents': 7900,
        'size': 'G',
        'color': 'Negro',
        'gender': 'male',
        'category': 'Camisas',
        'stock': 2,
        'createdAt': created,
        'updatedAt': updated,
      });

      expect(parsed.costCents, isNull);
      expect(parsed.supplier, isNull);
      expect(parsed.notes, isNull);
      expect(parsed.images, isEmpty);
      expect(parsed.isActive, isTrue);
      expect(parsed.hasInvoices, isFalse);
    });

    test('hasInvoices se lee con defecto false, se copia y nunca se escribe en toMap', () {
      final base = sample(tagCode: 'AB-12');
      expect(base.hasInvoices, isFalse);
      expect(base.toMap().containsKey('hasInvoices'), isFalse);

      final withInvoices = base.copyWith(hasInvoices: true);
      expect(withInvoices.hasInvoices, isTrue);
      expect(withInvoices.toMap().containsKey('hasInvoices'), isFalse);

      final parsedTrue = ShopProductModel.fromMap('p3', {
        ...withInvoices.toMap(),
        'hasInvoices': true,
        'createdAt': Timestamp.fromDate(created),
        'updatedAt': Timestamp.fromDate(updated),
      });
      expect(parsedTrue.hasInvoices, isTrue);

      final parsedInvalid = ShopProductModel.fromMap('p4', {
        ...withInvoices.toMap(),
        'hasInvoices': 'yes',
        'createdAt': Timestamp.fromDate(created),
        'updatedAt': Timestamp.fromDate(updated),
      });
      expect(parsedInvalid.hasInvoices, isFalse);
    });

    test('copyWith permite actualizar y limpiar opcionales', () {
      final base = sample(tagCode: 'AB-12');
      final cleared = base.copyWith(
        name: 'Vestido Editado',
        costCents: () => null,
        supplier: () => null,
        notes: () => null,
        isActive: false,
      );

      expect(cleared.name, 'Vestido Editado');
      expect(cleared.costCents, isNull);
      expect(cleared.supplier, isNull);
      expect(cleared.notes, isNull);
      expect(cleared.isActive, isFalse);
      expect(cleared.tagCode, 'AB-12');
    });
  });
}
