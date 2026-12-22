import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/repositories/shop_image_repository.dart';
import 'package:shaddai/features/shop/logic/shop_product_rules.dart';

ShopProductModel _product({
  String id = 'p1',
  String tagCode = 'ETQ-01',
  bool isActive = true,
}) => ShopProductModel(
  id: id,
  name: 'Blusa',
  tagCode: tagCode,
  priceCents: 10000,
  size: 'M',
  color: 'Azul',
  gender: ShopGender.female,
  category: 'Blusas',
  stock: 5,
  isActive: isActive,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

PendingShopImage _pending({
  String fileName = 'foto.jpg',
  String mimeType = 'image/jpeg',
  int sizeBytes = 1024,
}) => PendingShopImage(
  fileName: fileName,
  mimeType: mimeType,
  bytes: Uint8List(sizeBytes),
);

ShopProductFormInput _validInput({
  String name = 'Vestido Midi',
  String tagCode = 'VM-01',
  String price = '129,90',
  String cost = '',
  String size = 'M',
  String color = 'Negro',
  ShopGender? gender = ShopGender.female,
  String category = 'Vestidos',
  String stock = '3',
  String supplier = '',
  String notes = '',
  bool isActive = true,
}) => ShopProductFormInput(
  name: name,
  tagCode: tagCode,
  price: price,
  cost: cost,
  size: size,
  color: color,
  gender: gender,
  category: category,
  stock: stock,
  supplier: supplier,
  notes: notes,
  isActive: isActive,
);

void main() {
  group('normalizeTagCode', () {
    test('recorta espacios y convierte a minúsculas', () {
      expect(normalizeTagCode('  AB-12  '), 'ab-12');
      expect(normalizeTagCode('EtQ_99'), 'etq_99');
    });
  });

  group('parseShopPriceCents', () {
    test('acepta coma, punto y enteros con hasta 2 decimales', () {
      expect(parseShopPriceCents('129,90', allowZero: false), 12990);
      expect(parseShopPriceCents('129.90', allowZero: false), 12990);
      expect(parseShopPriceCents('129.9', allowZero: false), 12990);
      expect(parseShopPriceCents('89', allowZero: false), 8900);
      expect(parseShopPriceCents(' 0,01 ', allowZero: false), 1);
      expect(parseShopPriceCents('999999,99', allowZero: false), 99999999);
    });

    test('respeta allowZero', () {
      expect(parseShopPriceCents('0', allowZero: false), isNull);
      expect(parseShopPriceCents('0,00', allowZero: false), isNull);
      expect(parseShopPriceCents('0', allowZero: true), 0);
      expect(parseShopPriceCents('0.00', allowZero: true), 0);
    });

    test('rechaza negativos, 3 decimales, texto o mayores al máximo', () {
      expect(parseShopPriceCents('-10', allowZero: true), isNull);
      expect(parseShopPriceCents('89,999', allowZero: true), isNull);
      expect(parseShopPriceCents('abc', allowZero: true), isNull);
      expect(parseShopPriceCents('', allowZero: true), isNull);
      expect(parseShopPriceCents('1000000,00', allowZero: true), isNull);
      expect(
        parseShopPriceCents('99999999999999999999999', allowZero: true),
        isNull,
      );
    });
  });

  group('parseShopStock', () {
    test('acepta enteros de 0 a 99999', () {
      expect(parseShopStock('0'), 0);
      expect(parseShopStock(' 42 '), 42);
      expect(parseShopStock('99999'), 99999);
    });

    test('rechaza negativos, decimales, texto o exceso', () {
      expect(parseShopStock('-1'), isNull);
      expect(parseShopStock('1.5'), isNull);
      expect(parseShopStock('100000'), isNull);
      expect(parseShopStock('abc'), isNull);
      expect(parseShopStock(''), isNull);
    });
  });

  group('hasDuplicateActiveTagCode', () {
    final existing = [
      _product(id: 'p1', tagCode: 'ETQ-100', isActive: true),
      _product(id: 'p2', tagCode: 'ETQ-200', isActive: false),
    ];

    test('detecta duplicado normalizado solo entre activos', () {
      expect(hasDuplicateActiveTagCode(' etq-100 ', existing), isTrue);
      expect(hasDuplicateActiveTagCode('etq-200', existing), isFalse);
      expect(hasDuplicateActiveTagCode('etq-300', existing), isFalse);
    });

    test('excluye el propio id al editar', () {
      expect(
        hasDuplicateActiveTagCode(' etq-100 ', existing, excludeId: 'p1'),
        isFalse,
      );
    });
  });

  group('validateShopProductForm', () {
    test('valida formulario completo con stock 0 y opcionales', () {
      final result = validateShopProductForm(
        _validInput(
          cost: '65,50',
          stock: '0',
          supplier: 'Moda Sul',
          notes: 'Colección verano',
        ),
        existingProducts: const [],
      );

      expect(result.isValid, isTrue);
      expect(result.errors, isEmpty);
      expect(result.data!.priceCents, 12990);
      expect(result.data!.costCents, 6550);
      expect(result.data!.stock, 0);
      expect(result.data!.supplier, 'Moda Sul');
      expect(result.data!.notes, 'Colección verano');
    });

    test('marca todos los obligatorios vacíos o solo espacios', () {
      final result = validateShopProductForm(
        const ShopProductFormInput(
          name: '   ',
          tagCode: '',
          price: ' ',
          size: '',
          color: ' ',
          gender: null,
          category: '',
          stock: ' ',
        ),
        existingProducts: const [],
      );

      expect(result.isValid, isFalse);
      expect(result.errors, {
        ShopProductField.name: ShopFieldError.required,
        ShopProductField.tagCode: ShopFieldError.required,
        ShopProductField.price: ShopFieldError.required,
        ShopProductField.size: ShopFieldError.required,
        ShopProductField.color: ShopFieldError.required,
        ShopProductField.gender: ShopFieldError.required,
        ShopProductField.category: ShopFieldError.required,
        ShopProductField.stock: ShopFieldError.required,
      });
    });

    test('rechaza longitudes mayores al máximo en todos los textos', () {
      final result = validateShopProductForm(
        _validInput(
          name: 'a' * (shopMaxNameLength + 1),
          tagCode: 'b' * (shopMaxTagCodeLength + 1),
          size: 'c' * (shopMaxSizeLength + 1),
          color: 'd' * (shopMaxColorLength + 1),
          category: 'e' * (shopMaxCategoryLength + 1),
          supplier: 'f' * (shopMaxSupplierLength + 1),
          notes: 'g' * (shopMaxNotesLength + 1),
        ),
        existingProducts: const [],
      );

      expect(result.isValid, isFalse);
      expect(result.errors[ShopProductField.name], ShopFieldError.tooLong);
      expect(result.errors[ShopProductField.tagCode], ShopFieldError.tooLong);
      expect(result.errors[ShopProductField.size], ShopFieldError.tooLong);
      expect(result.errors[ShopProductField.color], ShopFieldError.tooLong);
      expect(result.errors[ShopProductField.category], ShopFieldError.tooLong);
      expect(result.errors[ShopProductField.supplier], ShopFieldError.tooLong);
      expect(result.errors[ShopProductField.notes], ShopFieldError.tooLong);
    });

    test('rechaza precios, costo y stock inválidos', () {
      final result = validateShopProductForm(
        _validInput(price: '0', cost: '-5', stock: '100000'),
        existingProducts: const [],
      );

      expect(result.isValid, isFalse);
      expect(
        result.errors[ShopProductField.price],
        ShopFieldError.invalidPrice,
      );
      expect(result.errors[ShopProductField.cost], ShopFieldError.invalidCost);
      expect(
        result.errors[ShopProductField.stock],
        ShopFieldError.invalidStock,
      );
    });

    test('detecta código duplicado en activos y permite edición propia', () {
      final existing = [_product(id: 'p1', tagCode: 'VM-01', isActive: true)];

      final createDup = validateShopProductForm(
        _validInput(tagCode: ' vm-01 '),
        existingProducts: existing,
      );
      expect(
        createDup.errors[ShopProductField.tagCode],
        ShopFieldError.duplicateTagCode,
      );

      final editSelf = validateShopProductForm(
        _validInput(tagCode: ' vm-01 '),
        existingProducts: existing,
        editingId: 'p1',
      );
      expect(editSelf.isValid, isTrue);

      final createInactive = validateShopProductForm(
        _validInput(tagCode: 'vm-01', isActive: false),
        existingProducts: existing,
      );
      expect(createInactive.isValid, isTrue);
    });
  });

  group('filterPickedImages', () {
    test('acepta JPEG, PNG, WebP y extensiones cuando MIME está vacío', () {
      final result = filterPickedImages(
        picked: [
          _pending(fileName: 'a.jpg', mimeType: 'image/jpeg'),
          _pending(fileName: 'b.png', mimeType: 'image/png'),
          _pending(fileName: 'c.webp', mimeType: 'image/webp'),
          _pending(fileName: 'd.jpeg', mimeType: ''),
        ],
        currentCount: 0,
      );

      expect(result.accepted, hasLength(4));
      expect(result.rejections, isEmpty);
      expect(result.overflowCount, 0);
    });

    test('rechaza formatos no permitidos y archivos > 5 MB', () {
      final result = filterPickedImages(
        picked: [
          _pending(fileName: 'doc.pdf', mimeType: 'application/pdf'),
          _pending(fileName: 'anim.gif', mimeType: ''),
          _pending(
            fileName: 'big.jpg',
            mimeType: 'image/jpeg',
            sizeBytes: shopMaxImageBytes + 1,
          ),
          _pending(
            fileName: 'exact.png',
            mimeType: 'image/png',
            sizeBytes: shopMaxImageBytes,
          ),
        ],
        currentCount: 0,
      );

      expect(result.accepted, hasLength(1));
      expect(result.accepted.first.fileName, 'exact.png');
      expect(result.rejections, [
        ShopImageRejection.invalidFormat,
        ShopImageRejection.invalidFormat,
        ShopImageRejection.tooLarge,
      ]);
      expect(result.overflowCount, 0);
    });

    test('completa hasta 5 imágenes y cuenta el exceso', () {
      final result = filterPickedImages(
        picked: [
          _pending(fileName: '1.jpg'),
          _pending(fileName: '2.jpg'),
          _pending(fileName: '3.jpg'),
          _pending(fileName: '4.jpg'),
        ],
        currentCount: 3,
      );

      expect(result.accepted.map((e) => e.fileName), ['1.jpg', '2.jpg']);
      expect(result.rejections, isEmpty);
      expect(result.overflowCount, 2);
    });
  });

  group('promoteCoverImage y removeImageAt', () {
    test('mueve la imagen elegida a portada conservando orden', () {
      expect(promoteCoverImage(['a', 'b', 'c'], 2), ['c', 'a', 'b']);
      expect(promoteCoverImage(['a', 'b', 'c'], 0), ['a', 'b', 'c']);
      expect(promoteCoverImage(['a', 'b'], 5), ['a', 'b']);
    });

    test('quita una imagen y promueve la siguiente si era portada', () {
      expect(removeImageAt(['a', 'b', 'c'], 0), ['b', 'c']);
      expect(removeImageAt(['a', 'b', 'c'], 1), ['a', 'c']);
      expect(removeImageAt(['a', 'b'], -1), ['a', 'b']);
    });
  });
}
