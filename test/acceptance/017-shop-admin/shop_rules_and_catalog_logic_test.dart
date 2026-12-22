// Spec 017 — Lógica pura, validaciones, búsqueda, filtros y zona horaria del
// stock de tienda (CA-3, CA-5, CA-6, CA-9, CA-10, CA-11, CA-12, CA-14, CA-15,
// CA-17, CA-19 y casos límite).
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/repositories/shop_image_repository.dart';
import 'package:shaddai/features/shop/logic/shop_catalog_logic.dart';
import 'package:shaddai/features/shop/logic/shop_product_rules.dart';

final _t0 = DateTime.utc(2026, 11, 10, 13, 0);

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
  String? supplier,
  String? notes,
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
  createdAt: createdAt ?? _t0,
  updatedAt: updatedAt ?? _t0,
);

PendingShopImage _pendingImage({
  String fileName = 'foto.jpg',
  String mimeType = 'image/jpeg',
  int byteLength = 128,
}) => PendingShopImage(
  fileName: fileName,
  mimeType: mimeType,
  bytes: Uint8List(byteLength),
);

void main() {
  group('Modelos de producto de tienda (spec 017)', () {
    test('ShopProductModel expone tagCodeNormalized, coverUrl, isOutOfStock, '
        'serialización y copyWith', () {
      const img1 = ShopProductImage(
        url: 'https://example.com/1.jpg',
        path: 'shopProducts/p1/1.jpg',
      );
      const img2 = ShopProductImage(
        url: 'https://example.com/2.jpg',
        path: 'shopProducts/p1/2.jpg',
      );
      final original = _product(
        id: 'p1',
        name: 'Blusa Seda',
        tagCode: ' ab-12 ',
        priceCents: 14990,
        costCents: 8000,
        size: 'P',
        color: 'Marfil',
        gender: ShopGender.female,
        category: 'Blusas',
        stock: 0,
        supplier: 'Atelier Curitiba',
        notes: 'Edición primavera',
        images: const [img1, img2],
      );

      expect(original.tagCodeNormalized, normalizeTagCode('AB-12'));
      expect(original.coverUrl, img1.url);
      expect(original.isOutOfStock, isTrue);

      final roundTrip = ShopProductModel.fromMap(original.id, original.toMap());
      expect(roundTrip.id, original.id);
      expect(roundTrip.name, original.name);
      expect(roundTrip.tagCode, original.tagCode);
      expect(roundTrip.priceCents, original.priceCents);
      expect(roundTrip.costCents, original.costCents);
      expect(roundTrip.size, original.size);
      expect(roundTrip.color, original.color);
      expect(roundTrip.gender, original.gender);
      expect(roundTrip.category, original.category);
      expect(roundTrip.stock, original.stock);
      expect(roundTrip.supplier, original.supplier);
      expect(roundTrip.notes, original.notes);
      expect(roundTrip.images.length, 2);
      expect(roundTrip.images.first.url, img1.url);
      expect(roundTrip.images.first.path, img1.path);
      expect(roundTrip.isActive, isTrue);

      final withoutOptionals = original.copyWith(
        costCents: () => null,
        supplier: () => null,
        notes: () => null,
        images: const [],
        stock: 5,
      );
      expect(withoutOptionals.costCents, isNull);
      expect(withoutOptionals.supplier, isNull);
      expect(withoutOptionals.notes, isNull);
      expect(withoutOptionals.coverUrl, isNull);
      expect(withoutOptionals.isOutOfStock, isFalse);

      for (final gender in ShopGender.values) {
        expect(ShopGender.fromWire(gender.name), gender);
      }
      expect(ShopGender.fromWire('desconocido'), isNull);
      expect(ShopGender.fromWire(null), isNull);
    });
  });

  group('Resumen, orden, búsqueda y filtros del catálogo', () {
    test(
      'CA-3 (RF-4, RF-5): resume solo el inventario activo y ordena por '
      'nombre sin distinguir mayúsculas ni acentos desempatando por código',
      () {
        final products = [
          _product(id: 'p1', name: 'Camisa Lino', tagCode: 'ETQ-004', stock: 4),
          _product(
            id: 'p2',
            name: 'blusa Básica',
            tagCode: 'ETQ-002',
            stock: 2,
          ),
          _product(
            id: 'p3',
            name: 'Blúsa Básica',
            tagCode: 'ETQ-001',
            stock: 0,
          ),
          _product(
            id: 'p4',
            name: 'Abrigo Archivado',
            tagCode: 'ETQ-000',
            stock: 10,
            isActive: false,
          ),
        ];

        final summary = summarizeActiveInventory(products);
        expect(summary.activeProducts, 3);
        expect(summary.totalUnits, 6);
        expect(summary.outOfStockProducts, 1);

        final activeSorted = filterAndSortShopProducts(
          products,
          const ShopCatalogFilter(),
        );
        expect(activeSorted.map((p) => p.id).toList(), ['p3', 'p2', 'p1']);
      },
    );

    test('CA-5 (RF-7): filtra en tiempo real por coincidencia parcial en '
        'nombre o código sin distinguir mayúsculas ni acentos', () {
      final products = [
        _product(id: 'p1', name: 'Blúsa Floral', tagCode: 'ETQ-05'),
        _product(id: 'p2', name: 'Pantalón Lino', tagCode: 'PT-99'),
        _product(
          id: 'p3',
          name: 'Blusa Desactivada',
          tagCode: 'ETQ-06',
          isActive: false,
        ),
      ];

      final byName = filterAndSortShopProducts(
        products,
        const ShopCatalogFilter(query: 'blusa'),
      );
      expect(byName.map((p) => p.id).toList(), ['p1']);

      final byCode = filterAndSortShopProducts(
        products,
        const ShopCatalogFilter(query: 'etq-05'),
      );
      expect(byCode.map((p) => p.id).toList(), ['p1']);

      final noMatch = filterAndSortShopProducts(
        products,
        const ShopCatalogFilter(query: 'vestido'),
      );
      expect(noMatch, isEmpty);
    });

    test('CA-6 (RF-8): combina filtros de sexo, disponibilidad, estado y '
        'búsqueda', () {
      final products = [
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
          id: 'u-out',
          name: 'Buzo Básico',
          tagCode: 'U-01',
          gender: ShopGender.unisex,
          stock: 0,
          isActive: true,
        ),
        _product(
          id: 'f-inactive',
          name: 'Vestido Archivo',
          tagCode: 'V-99',
          gender: ShopGender.female,
          stock: 2,
          isActive: false,
        ),
      ];

      expect(const ShopCatalogFilter().hasActiveFilters, isFalse);

      final femaleOut = const ShopCatalogFilter(
        gender: ShopGender.female,
        availability: ShopAvailabilityFilter.outOfStock,
      );
      expect(femaleOut.hasActiveFilters, isTrue);
      expect(filterAndSortShopProducts(products, femaleOut).map((p) => p.id), [
        'f-out',
      ]);

      final activeInStockQuery = const ShopCatalogFilter(
        query: 'vestido',
        gender: ShopGender.female,
        availability: ShopAvailabilityFilter.inStock,
        status: ShopStatusFilter.active,
      );
      expect(
        filterAndSortShopProducts(
          products,
          activeInStockQuery,
        ).map((p) => p.id),
        ['f-in'],
      );

      final inactiveOnly = const ShopCatalogFilter(
        status: ShopStatusFilter.inactive,
      );
      expect(
        filterAndSortShopProducts(products, inactiveOnly).map((p) => p.id),
        ['f-inactive'],
      );

      final unisexOut = const ShopCatalogFilter(
        gender: ShopGender.unisex,
        availability: ShopAvailabilityFilter.outOfStock,
      );
      expect(filterAndSortShopProducts(products, unisexOut).map((p) => p.id), [
        'u-out',
      ]);
    });
  });

  group('Validaciones del formulario y unicidad del código de etiqueta', () {
    test('CA-9 (RF-11, RF-14): acepta precio con coma o punto, stock 0 y '
        'campos opcionales válidos o vacíos', () {
      expect(parseShopPriceCents('89,90', allowZero: false), 8990);
      expect(parseShopPriceCents('89.90', allowZero: false), 8990);
      expect(parseShopPriceCents('89', allowZero: false), 8900);
      expect(parseShopPriceCents('149,90', allowZero: false), 14990);
      expect(parseShopPriceCents('999999,99', allowZero: false), 99999999);
      expect(parseShopPriceCents('0', allowZero: true), 0);
      expect(parseShopPriceCents('0,00', allowZero: true), 0);
      expect(parseShopStock('0'), 0);
      expect(parseShopStock('99999'), 99999);

      final withOptionals = validateShopProductForm(
        const ShopProductFormInput(
          name: '  Vestido Midi  ',
          tagCode: ' ETQ-010 ',
          price: '149,90',
          cost: '80,50',
          size: 'M',
          color: 'Terracota',
          gender: ShopGender.female,
          category: 'Vestidos',
          stock: '0',
          supplier: 'Atelier Sul',
          notes: 'Sin mangas',
        ),
        existingProducts: const [],
      );

      expect(withOptionals.isValid, isTrue);
      expect(withOptionals.errors, isEmpty);
      expect(withOptionals.data, isNotNull);
      expect(withOptionals.data!.name, 'Vestido Midi');
      expect(withOptionals.data!.tagCode, 'ETQ-010');
      expect(withOptionals.data!.priceCents, 14990);
      expect(withOptionals.data!.costCents, 8050);
      expect(withOptionals.data!.stock, 0);
      expect(withOptionals.data!.supplier, 'Atelier Sul');
      expect(withOptionals.data!.notes, 'Sin mangas');

      final withoutOptionals = validateShopProductForm(
        const ShopProductFormInput(
          name: 'Camiseta',
          tagCode: 'ETQ-011',
          price: '59.90',
          cost: '',
          size: 'Única',
          color: 'Blanco',
          gender: ShopGender.unisex,
          category: 'Remeras',
          stock: '0',
        ),
        existingProducts: const [],
      );
      expect(withoutOptionals.isValid, isTrue);
      expect(withoutOptionals.data!.costCents, isNull);
      expect(withoutOptionals.data!.supplier, isNull);
      expect(withoutOptionals.data!.notes, isNull);

      final zeroCost = validateShopProductForm(
        const ShopProductFormInput(
          name: 'Pañuelo',
          tagCode: 'ETQ-012',
          price: '25',
          cost: '0',
          size: 'Única',
          color: 'Rojo',
          gender: ShopGender.female,
          category: 'Accesorios',
          stock: '2',
        ),
        existingProducts: const [],
      );
      expect(zeroCost.isValid, isTrue);
      expect(zeroCost.data!.costCents, 0);
    });

    test('CA-10 (RF-12): rechaza código duplicado entre productos activos '
        'ignorando mayúsculas y espacios', () {
      expect(normalizeTagCode(' etq-100 '), normalizeTagCode('ETQ-100'));

      final existing = [
        _product(id: 'p1', name: 'Blusa A', tagCode: 'ETQ-100', isActive: true),
      ];

      expect(hasDuplicateActiveTagCode(' etq-100 ', existing), isTrue);

      final result = validateShopProductForm(
        const ShopProductFormInput(
          name: 'Blusa B',
          tagCode: ' etq-100 ',
          price: '120,00',
          size: 'G',
          color: 'Azul',
          gender: ShopGender.female,
          category: 'Blusas',
          stock: '3',
        ),
        existingProducts: existing,
      );

      expect(result.isValid, isFalse);
      expect(
        result.errors[ShopProductField.tagCode],
        ShopFieldError.duplicateTagCode,
      );
    });

    test('CA-11 (RF-12) y CA-19 (RF-24): editar un producto con su propio '
        'código y reutilizar el código de un producto desactivado están '
        'permitidos', () {
      final existing = [
        _product(id: 'p1', name: 'Blusa A', tagCode: 'ETQ-100', isActive: true),
        _product(
          id: 'p2',
          name: 'Blusa Vieja',
          tagCode: 'ETQ-200',
          isActive: false,
        ),
      ];

      expect(
        hasDuplicateActiveTagCode(' etq-100 ', existing, excludeId: 'p1'),
        isFalse,
      );
      final selfEdit = validateShopProductForm(
        const ShopProductFormInput(
          name: 'Blusa A Actualizada',
          tagCode: 'ETQ-100',
          price: '130,00',
          size: 'M',
          color: 'Negro',
          gender: ShopGender.female,
          category: 'Blusas',
          stock: '8',
        ),
        existingProducts: existing,
        editingId: 'p1',
      );
      expect(selfEdit.isValid, isTrue);

      expect(hasDuplicateActiveTagCode('etq-200', existing), isFalse);
      final reuseInactive = validateShopProductForm(
        const ShopProductFormInput(
          name: 'Blusa Nueva',
          tagCode: 'ETQ-200',
          price: '110,00',
          size: 'P',
          color: 'Verde',
          gender: ShopGender.female,
          category: 'Blusas',
          stock: '4',
        ),
        existingProducts: existing,
      );
      expect(reuseInactive.isValid, isTrue);
    });

    test('CA-12 (RF-13): rechaza campos obligatorios vacíos, precios o stock '
        'inválidos y textos que exceden su longitud máxima', () {
      expect(parseShopPriceCents('0', allowZero: false), isNull);
      expect(parseShopPriceCents('-10', allowZero: false), isNull);
      expect(parseShopPriceCents('-1', allowZero: true), isNull);
      expect(parseShopPriceCents('89,999', allowZero: false), isNull);
      expect(parseShopPriceCents('abc', allowZero: false), isNull);
      expect(parseShopPriceCents('1000000,00', allowZero: false), isNull);

      expect(parseShopStock('-1'), isNull);
      expect(parseShopStock('1.5'), isNull);
      expect(parseShopStock('1,5'), isNull);
      expect(parseShopStock('100000'), isNull);
      expect(parseShopStock('abc'), isNull);

      final emptyFields = validateShopProductForm(
        const ShopProductFormInput(
          name: '   ',
          tagCode: '',
          price: '',
          size: ' ',
          color: '',
          gender: ShopGender.female,
          category: '   ',
          stock: '',
        ),
        existingProducts: const [],
      );
      expect(emptyFields.isValid, isFalse);
      expect(
        emptyFields.errors[ShopProductField.name],
        ShopFieldError.required,
      );
      expect(
        emptyFields.errors[ShopProductField.tagCode],
        ShopFieldError.required,
      );
      expect(
        emptyFields.errors[ShopProductField.size],
        ShopFieldError.required,
      );
      expect(
        emptyFields.errors[ShopProductField.color],
        ShopFieldError.required,
      );
      expect(
        emptyFields.errors[ShopProductField.category],
        ShopFieldError.required,
      );
      expect(emptyFields.errors[ShopProductField.price], isNotNull);
      expect(emptyFields.errors[ShopProductField.stock], isNotNull);

      final invalidNumbers = validateShopProductForm(
        const ShopProductFormInput(
          name: 'Camisa',
          tagCode: 'C-1',
          price: '10,999',
          cost: '-5',
          size: 'M',
          color: 'Azul',
          gender: ShopGender.male,
          category: 'Camisas',
          stock: '2.5',
        ),
        existingProducts: const [],
      );
      expect(invalidNumbers.isValid, isFalse);
      expect(
        invalidNumbers.errors[ShopProductField.price],
        ShopFieldError.invalidPrice,
      );
      expect(
        invalidNumbers.errors[ShopProductField.cost],
        ShopFieldError.invalidCost,
      );
      expect(
        invalidNumbers.errors[ShopProductField.stock],
        ShopFieldError.invalidStock,
      );

      final zeroSalePrice = validateShopProductForm(
        const ShopProductFormInput(
          name: 'Camisa',
          tagCode: 'C-2',
          price: '0',
          size: 'M',
          color: 'Azul',
          gender: ShopGender.male,
          category: 'Camisas',
          stock: '-1',
        ),
        existingProducts: const [],
      );
      expect(
        zeroSalePrice.errors[ShopProductField.price],
        ShopFieldError.invalidPrice,
      );
      expect(
        zeroSalePrice.errors[ShopProductField.stock],
        ShopFieldError.invalidStock,
      );

      final tooLong = validateShopProductForm(
        ShopProductFormInput(
          name: 'a' * (shopMaxNameLength + 1),
          tagCode: 'b' * (shopMaxTagCodeLength + 1),
          price: '50,00',
          size: 'c' * (shopMaxSizeLength + 1),
          color: 'd' * (shopMaxColorLength + 1),
          gender: ShopGender.unisex,
          category: 'e' * (shopMaxCategoryLength + 1),
          stock: '1',
          supplier: 'f' * (shopMaxSupplierLength + 1),
          notes: 'g' * (shopMaxNotesLength + 1),
        ),
        existingProducts: const [],
      );
      expect(tooLong.isValid, isFalse);
      expect(tooLong.errors[ShopProductField.name], ShopFieldError.tooLong);
      expect(tooLong.errors[ShopProductField.tagCode], ShopFieldError.tooLong);
      expect(tooLong.errors[ShopProductField.size], ShopFieldError.tooLong);
      expect(tooLong.errors[ShopProductField.color], ShopFieldError.tooLong);
      expect(tooLong.errors[ShopProductField.category], ShopFieldError.tooLong);
      expect(tooLong.errors[ShopProductField.supplier], ShopFieldError.tooLong);
      expect(tooLong.errors[ShopProductField.notes], ShopFieldError.tooLong);
    });
  });

  group('Reglas puras de imágenes y hora del salón', () {
    test('CA-14 (RF-18, RF-20): limita a 5 imágenes con overflow, promueve '
        'portada y al quitar portada promueve la siguiente', () {
      final batch = [
        _pendingImage(fileName: '1.jpg', mimeType: 'image/jpeg'),
        _pendingImage(fileName: '2.png', mimeType: 'image/png'),
        _pendingImage(fileName: '3.webp', mimeType: 'image/webp'),
        _pendingImage(fileName: '4.jpg', mimeType: 'image/jpeg'),
      ];

      final overflow = filterPickedImages(picked: batch, currentCount: 3);
      expect(overflow.accepted.map((i) => i.fileName).toList(), [
        '1.jpg',
        '2.png',
      ]);
      expect(overflow.overflowCount, 2);
      expect(overflow.rejections, isEmpty);

      final alreadyFull = filterPickedImages(
        picked: [_pendingImage(fileName: '6.jpg')],
        currentCount: shopMaxImages,
      );
      expect(alreadyFull.accepted, isEmpty);
      expect(alreadyFull.overflowCount, 1);

      final promoted = promoteCoverImage(['a', 'b', 'c'], 2);
      expect(promoted.first, 'c');
      expect(promoted, hasLength(3));
      expect(promoted, containsAll(['a', 'b', 'c']));

      final afterRemovingCover = removeImageAt(['a', 'b', 'c'], 0);
      expect(afterRemovingCover, ['b', 'c']);
    });

    test('CA-15 (RF-19): rechaza formatos no admitidos y archivos > 5 MB '
        'conservando las imágenes válidas', () {
      final result = filterPickedImages(
        picked: [
          _pendingImage(
            fileName: 'ok.webp',
            mimeType: 'image/webp',
            byteLength: shopMaxImageBytes,
          ),
          _pendingImage(
            fileName: 'doc.pdf',
            mimeType: 'application/pdf',
            byteLength: 500,
          ),
          _pendingImage(
            fileName: 'anim.gif',
            mimeType: 'image/gif',
            byteLength: 500,
          ),
          _pendingImage(
            fileName: 'pesada.png',
            mimeType: 'image/png',
            byteLength: shopMaxImageBytes + 1,
          ),
        ],
        currentCount: 0,
      );

      expect(result.accepted.map((i) => i.fileName).toList(), ['ok.webp']);
      expect(result.rejections, contains(ShopImageRejection.invalidFormat));
      expect(result.rejections, contains(ShopImageRejection.tooLarge));
      expect(result.overflowCount, 0);
    });

    test('CA-17 (RF-22): convierte las fechas del producto a hora del salón '
        '(Curitiba, UTC-3)', () {
      final utcMidnightNextDay = DateTime.utc(2026, 11, 10, 1, 30);
      final salonTime = shopDisplayTime(utcMidnightNextDay);

      expect(salonTime.year, 2026);
      expect(salonTime.month, 11);
      expect(salonTime.day, 9);
      expect(salonTime.hour, 22);
      expect(salonTime.minute, 30);
    });
  });
}
