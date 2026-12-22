/// Lógica pura del catálogo, resumen, búsqueda y filtros de tienda (spec 017,
/// RF-4 a RF-8, RF-22; plan § 3 y § 9.3).
library;

import '../../../data/models/shop_product_model.dart';
import '../../booking/logic/recipient.dart';
import '../../booking/logic/salon_time.dart';

enum ShopAvailabilityFilter { all, inStock, outOfStock }

enum ShopStatusFilter { active, inactive }

class ShopCatalogFilter {
  const ShopCatalogFilter({
    this.query = '',
    this.gender,
    this.availability = ShopAvailabilityFilter.all,
    this.status = ShopStatusFilter.active,
  });

  final String query;
  final ShopGender? gender;
  final ShopAvailabilityFilter availability;
  final ShopStatusFilter status;

  bool get hasActiveFilters =>
      query.trim().isNotEmpty ||
      gender != null ||
      availability != ShopAvailabilityFilter.all ||
      status != ShopStatusFilter.active;

  ShopCatalogFilter copyWith({
    String? query,
    ShopGender? Function()? gender,
    ShopAvailabilityFilter? availability,
    ShopStatusFilter? status,
  }) => ShopCatalogFilter(
    query: query ?? this.query,
    gender: gender != null ? gender() : this.gender,
    availability: availability ?? this.availability,
    status: status ?? this.status,
  );

  @override
  bool operator ==(Object other) =>
      other is ShopCatalogFilter &&
      other.query == query &&
      other.gender == gender &&
      other.availability == availability &&
      other.status == status;

  @override
  int get hashCode => Object.hash(query, gender, availability, status);
}

class ShopInventorySummary {
  const ShopInventorySummary({
    required this.activeProducts,
    required this.totalUnits,
    required this.outOfStockProducts,
  });

  final int activeProducts;
  final int totalUnits;
  final int outOfStockProducts;

  @override
  bool operator ==(Object other) =>
      other is ShopInventorySummary &&
      other.activeProducts == activeProducts &&
      other.totalUnits == totalUnits &&
      other.outOfStockProducts == outOfStockProducts;

  @override
  int get hashCode =>
      Object.hash(activeProducts, totalUnits, outOfStockProducts);
}

/// Resume el inventario activo: cantidad de productos activos, suma de unidades
/// en stock y cantidad de productos activos agotados (RF-4).
ShopInventorySummary summarizeActiveInventory(
  Iterable<ShopProductModel> products,
) {
  var activeProducts = 0;
  var totalUnits = 0;
  var outOfStockProducts = 0;

  for (final product in products) {
    if (!product.isActive) continue;
    activeProducts++;
    totalUnits += product.stock;
    if (product.isOutOfStock) outOfStockProducts++;
  }

  return ShopInventorySummary(
    activeProducts: activeProducts,
    totalUnits: totalUnits,
    outOfStockProducts: outOfStockProducts,
  );
}

/// Filtra por estado, sexo, disponibilidad y búsqueda sin acentos ni
/// mayúsculas, y ordena alfabéticamente por nombre desempatando por código de
/// etiqueta (RF-4, RF-7, RF-8).
List<ShopProductModel> filterAndSortShopProducts(
  Iterable<ShopProductModel> products,
  ShopCatalogFilter filter,
) {
  final foldedQuery = foldText(filter.query.trim());

  final result = [
    for (final product in products)
      if (_matchesFilter(product, filter, foldedQuery)) product,
  ];

  result.sort((a, b) {
    final byName = foldText(a.name).compareTo(foldText(b.name));
    if (byName != 0) return byName;
    final byCode = a.tagCodeNormalized.compareTo(b.tagCodeNormalized);
    if (byCode != 0) return byCode;
    return a.id.compareTo(b.id);
  });

  return result;
}

bool _matchesFilter(
  ShopProductModel product,
  ShopCatalogFilter filter,
  String foldedQuery,
) {
  final wantActive = filter.status == ShopStatusFilter.active;
  if (product.isActive != wantActive) return false;

  if (filter.gender != null && product.gender != filter.gender) return false;

  switch (filter.availability) {
    case ShopAvailabilityFilter.all:
      break;
    case ShopAvailabilityFilter.inStock:
      if (product.stock <= 0) return false;
    case ShopAvailabilityFilter.outOfStock:
      if (product.stock != 0) return false;
  }

  if (foldedQuery.isNotEmpty) {
    final matchesName = foldText(product.name).contains(foldedQuery);
    final matchesCode = foldText(product.tagCode).contains(foldedQuery);
    if (!matchesName && !matchesCode) return false;
  }

  return true;
}

/// Convierte un instante a la hora de pared del salón (Curitiba, `-3 h`) para
/// mostrar fechas en el detalle del producto (RF-22).
DateTime shopDisplayTime(DateTime timestamp) => toSalon(timestamp);
