import 'package:cloud_firestore/cloud_firestore.dart';

/// Género al que va dirigida una prenda de la tienda (spec 017, RF-11).
enum ShopGender {
  female,
  male,
  unisex;

  /// Convierte el valor guardado en Firestore, o `null` si no es válido.
  static ShopGender? fromWire(Object? value) => switch (value) {
    'female' => ShopGender.female,
    'male' => ShopGender.male,
    'unisex' => ShopGender.unisex,
    _ => null,
  };
}

/// Imagen subida a Firebase Storage para un producto de la tienda.
class ShopProductImage {
  const ShopProductImage({required this.url, required this.path});

  final String url;
  final String path;

  factory ShopProductImage.fromMap(Map<String, dynamic> map) =>
      ShopProductImage(
        url: map['url'] as String? ?? '',
        path: map['path'] as String? ?? '',
      );

  Map<String, dynamic> toMap() => {'url': url, 'path': path};
}

/// Producto de ropa gestionado en la sección de Stock de tienda (spec 017).
class ShopProductModel {
  const ShopProductModel({
    required this.id,
    required this.name,
    required this.tagCode,
    required this.priceCents,
    this.costCents,
    required this.size,
    required this.color,
    required this.gender,
    required this.category,
    required this.stock,
    this.supplier,
    this.notes,
    this.images = const [],
    this.isActive = true,
    this.hasInvoices = false,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String tagCode;
  final int priceCents;
  final int? costCents;
  final String size;
  final String color;
  final ShopGender gender;
  final String category;
  final int stock;
  final String? supplier;
  final String? notes;
  final List<ShopProductImage> images;
  final bool isActive;
  final bool hasInvoices;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Código de etiqueta normalizado para comparar unicidad sin espacios
  /// externos ni distinción de mayúsculas (RF-12).
  String get tagCodeNormalized => tagCode.trim().toLowerCase();

  /// URL de la imagen de portada (primera de la lista), o `null` si no tiene.
  String? get coverUrl => images.isEmpty ? null : images.first.url;

  /// Indica si el producto no tiene unidades en stock.
  bool get isOutOfStock => stock == 0;

  factory ShopProductModel.fromMap(String id, Map<String, dynamic> map) {
    final rawImages = map['images'];
    final images = rawImages is List
        ? rawImages
              .whereType<Map>()
              .map(
                (item) =>
                    ShopProductImage.fromMap(Map<String, dynamic>.from(item)),
              )
              .toList()
        : const <ShopProductImage>[];

    final rawSupplier = map['supplier'] as String?;
    final rawNotes = map['notes'] as String?;

    return ShopProductModel(
      id: id,
      name: map['name'] as String? ?? '',
      tagCode: map['tagCode'] as String? ?? '',
      priceCents: (map['priceCents'] as num?)?.toInt() ?? 0,
      costCents: (map['costCents'] as num?)?.toInt(),
      size: map['size'] as String? ?? '',
      color: map['color'] as String? ?? '',
      gender: ShopGender.fromWire(map['gender']) ?? ShopGender.unisex,
      category: map['category'] as String? ?? '',
      stock: (map['stock'] as num?)?.toInt() ?? 0,
      supplier: rawSupplier == null || rawSupplier.isEmpty ? null : rawSupplier,
      notes: rawNotes == null || rawNotes.isEmpty ? null : rawNotes,
      images: images,
      isActive: map['isActive'] is bool ? map['isActive'] as bool : true,
      hasInvoices: map['hasInvoices'] is bool
          ? map['hasInvoices'] as bool
          : false,
      createdAt: _readDate(map['createdAt']),
      updatedAt: _readDate(map['updatedAt']),
    );
  }

  /// Convierte los campos del producto al mapa de Firestore. Las marcas de
  /// tiempo (`createdAt`, `updatedAt`) las añade el repositorio con
  /// `FieldValue.serverTimestamp()`.
  Map<String, dynamic> toMap() => {
    'name': name,
    'tagCode': tagCode,
    'tagCodeNormalized': tagCodeNormalized,
    'priceCents': priceCents,
    'costCents': costCents,
    'size': size,
    'color': color,
    'gender': gender.name,
    'category': category,
    'stock': stock,
    'supplier': supplier,
    'notes': notes,
    'images': images.map((e) => e.toMap()).toList(),
    'isActive': isActive,
  };

  ShopProductModel copyWith({
    String? name,
    String? tagCode,
    int? priceCents,
    int? Function()? costCents,
    String? size,
    String? color,
    ShopGender? gender,
    String? category,
    int? stock,
    String? Function()? supplier,
    String? Function()? notes,
    List<ShopProductImage>? images,
    bool? isActive,
    bool? hasInvoices,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => ShopProductModel(
    id: id,
    name: name ?? this.name,
    tagCode: tagCode ?? this.tagCode,
    priceCents: priceCents ?? this.priceCents,
    costCents: costCents != null ? costCents() : this.costCents,
    size: size ?? this.size,
    color: color ?? this.color,
    gender: gender ?? this.gender,
    category: category ?? this.category,
    stock: stock ?? this.stock,
    supplier: supplier != null ? supplier() : this.supplier,
    notes: notes != null ? notes() : this.notes,
    images: images ?? this.images,
    isActive: isActive ?? this.isActive,
    hasInvoices: hasInvoices ?? this.hasInvoices,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
}

DateTime _readDate(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}
