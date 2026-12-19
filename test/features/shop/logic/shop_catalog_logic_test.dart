import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/features/shop/logic/shop_catalog_logic.dart';

ShopProductModel _product({
  required String id,
  required String name,
  required String tagCode,
  ShopGender gender = ShopGender.female,
  int stock = 1,
  bool isActive = true,
}) => ShopProductModel(
  id: id,
  name: name,
  tagCode: tagCode,
  priceCents: 9900,
  size: 'M',
  color: 'Azul',
  gender: gender,
  category: 'Ropa',
  stock: stock,
  isActive: isActive,
  createdAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 1, 1),
);

void main() {
  group('summarizeActiveInventory', () {
    test('resume solo productos activos, unidades y agotados', () {
      final products = [
        _product(id: '1', name: 'A', tagCode: 'A1', stock: 4, isActive: true),
        _product(id: '2', name: 'B', tagCode: 'B1', stock: 2, isActive: true),
        _product(id: '3', name: 'C', tagCode: 'C1', stock: 0, isActive: true),
        _product(id: '4', name: 'D', tagCode: 'D1', stock: 9, isActive: false),
      ];

      final summary = summarizeActiveInventory(products);
      expect(summary.activeProducts, 3);
      expect(summary.totalUnits, 6);
      expect(summary.outOfStockProducts, 1);
    });
  });

  group('filterAndSortShopProducts', () {
    final products = [
      _product(
        id: 'p1',
        name: 'Blúsa Floral',
        tagCode: 'ETQ-05',
        gender: ShopGender.female,
        stock: 3,
      ),
      _product(
        id: 'p2',
        name: 'Ábrigo Urbano',
        tagCode: 'ETQ-01',
        gender: ShopGender.unisex,
        stock: 0,
      ),
      _product(
        id: 'p3',
        name: 'Blusa Floral',
        tagCode: 'ETQ-02',
        gender: ShopGender.male,
        stock: 2,
      ),
      _product(
        id: 'p4',
        name: 'Camisa Lino',
        tagCode: 'ETQ-09',
        gender: ShopGender.male,
        stock: 5,
        isActive: false,
      ),
    ];

    test('ordena alfabéticamente sin acentos y desempata por código', () {
      final result = filterAndSortShopProducts(
        products,
        const ShopCatalogFilter(),
      );

      expect(result.map((p) => p.id), ['p2', 'p3', 'p1']);
    });

    test('busca por nombre o código sin distinguir mayúsculas ni acentos', () {
      final byName = filterAndSortShopProducts(
        products,
        const ShopCatalogFilter(query: '  blusa '),
      );
      expect(byName.map((p) => p.id), ['p3', 'p1']);

      final byCode = filterAndSortShopProducts(
        products,
        const ShopCatalogFilter(query: 'etq-05'),
      );
      expect(byCode.map((p) => p.id), ['p1']);
    });

    test('combina estado, sexo, disponibilidad y búsqueda', () {
      final inactiveMale = filterAndSortShopProducts(
        products,
        const ShopCatalogFilter(
          status: ShopStatusFilter.inactive,
          gender: ShopGender.male,
          availability: ShopAvailabilityFilter.inStock,
          query: 'lino',
        ),
      );
      expect(inactiveMale.map((p) => p.id), ['p4']);

      final outOfStock = filterAndSortShopProducts(
        products,
        const ShopCatalogFilter(
          availability: ShopAvailabilityFilter.outOfStock,
        ),
      );
      expect(outOfStock.map((p) => p.id), ['p2']);
    });

    test(
      'hasActiveFilters refleja si hay filtros distintos al por defecto',
      () {
        expect(const ShopCatalogFilter().hasActiveFilters, isFalse);
        expect(const ShopCatalogFilter(query: 'a').hasActiveFilters, isTrue);
        expect(
          const ShopCatalogFilter(gender: ShopGender.female).hasActiveFilters,
          isTrue,
        );
        expect(
          const ShopCatalogFilter(availability: ShopAvailabilityFilter.inStock)
              .hasActiveFilters,
          isTrue,
        );
        expect(
          const ShopCatalogFilter(status: ShopStatusFilter.inactive)
              .hasActiveFilters,
          isTrue,
        );
      },
    );
  });

  group('shopDisplayTime', () {
    test('convierte a hora del salón Curitiba (-3h)', () {
      final utc = DateTime.utc(2026, 12, 18, 15, 30);
      final salon = shopDisplayTime(utc);
      expect(salon, DateTime.utc(2026, 12, 18, 12, 30));
    });
  });
}
