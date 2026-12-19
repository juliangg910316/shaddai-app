/// Reglas puras de validación de productos e imágenes de tienda (spec 017,
/// RF-11 a RF-14, RF-18 a RF-20, RF-24; plan § 3 y § 9.3).
library;

import 'dart:math';

import '../../../data/models/shop_product_model.dart';
import '../../../data/repositories/shop_image_repository.dart';

const int shopMaxImages = 5;
const int shopMaxImageBytes = 5 * 1024 * 1024;
const int shopMaxPriceCents = 99999999;
const int shopMaxStock = 99999;
const int shopMaxNameLength = 120;
const int shopMaxTagCodeLength = 40;
const int shopMaxSizeLength = 20;
const int shopMaxColorLength = 40;
const int shopMaxCategoryLength = 60;
const int shopMaxSupplierLength = 100;
const int shopMaxNotesLength = 500;

const Set<String> shopAllowedImageMimeTypes = {
  'image/jpeg',
  'image/png',
  'image/webp',
};

const Set<String> _allowedImageExtensions = {'.jpg', '.jpeg', '.png', '.webp'};

final _pricePattern = RegExp(r'^(\d+)(?:[.,](\d{1,2}))?$');
final _stockPattern = RegExp(r'^\d+$');

/// Normaliza el código de etiqueta para comparar unicidad sin espacios
/// externos ni distinción de mayúsculas (RF-12).
String normalizeTagCode(String raw) => raw.trim().toLowerCase();

/// Convierte un importe en reales (con `,` o `.` y hasta 2 decimales) a
/// céntimos enteros, o devuelve `null` si es inválido o fuera de rango.
int? parseShopPriceCents(String input, {required bool allowZero}) {
  final trimmed = input.trim();
  final match = _pricePattern.firstMatch(trimmed);
  if (match == null) return null;

  final whole = int.tryParse(match.group(1)!);
  if (whole == null || whole > shopMaxPriceCents ~/ 100) return null;

  final fracRaw = match.group(2);
  final frac = fracRaw == null ? 0 : int.parse(fracRaw.padRight(2, '0'));
  final cents = whole * 100 + frac;

  final minCents = allowZero ? 0 : 1;
  if (cents < minCents || cents > shopMaxPriceCents) return null;
  return cents;
}

/// Convierte una cadena de stock entero en el rango `0..shopMaxStock`, o
/// devuelve `null` si no es válida.
int? parseShopStock(String input) {
  final trimmed = input.trim();
  if (!_stockPattern.hasMatch(trimmed)) return null;
  final stock = int.tryParse(trimmed);
  if (stock == null || stock < 0 || stock > shopMaxStock) return null;
  return stock;
}

/// Indica si [rawTagCode] normalizado coincide con el de otro producto activo
/// distinto de [excludeId] (RF-12, RF-24).
bool hasDuplicateActiveTagCode(
  String rawTagCode,
  Iterable<ShopProductModel> products, {
  String? excludeId,
}) {
  final normalized = normalizeTagCode(rawTagCode);
  if (normalized.isEmpty) return false;
  for (final product in products) {
    if (!product.isActive) continue;
    if (excludeId != null && product.id == excludeId) continue;
    if (product.tagCodeNormalized == normalized) return true;
  }
  return false;
}

enum ShopProductField {
  name,
  tagCode,
  price,
  cost,
  size,
  color,
  gender,
  category,
  stock,
  supplier,
  notes,
}

enum ShopFieldError {
  required,
  invalidPrice,
  invalidCost,
  invalidStock,
  tooLong,
  duplicateTagCode,
}

class ShopProductFormInput {
  const ShopProductFormInput({
    required this.name,
    required this.tagCode,
    required this.price,
    this.cost = '',
    required this.size,
    required this.color,
    required this.gender,
    required this.category,
    required this.stock,
    this.supplier = '',
    this.notes = '',
    this.isActive = true,
  });

  final String name;
  final String tagCode;
  final String price;
  final String cost;
  final String size;
  final String color;
  final ShopGender? gender;
  final String category;
  final String stock;
  final String supplier;
  final String notes;
  final bool isActive;
}

class ValidatedShopProductData {
  const ValidatedShopProductData({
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
    required this.isActive,
  });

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
  final bool isActive;
}

class ShopProductFormResult {
  const ShopProductFormResult({required this.errors, this.data});

  final Map<ShopProductField, ShopFieldError> errors;
  final ValidatedShopProductData? data;

  bool get isValid => errors.isEmpty && data != null;
}

String? _validateRequiredText(
  String raw,
  int maxLength,
  ShopProductField field,
  Map<ShopProductField, ShopFieldError> errors,
) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) {
    errors[field] = ShopFieldError.required;
    return null;
  }
  if (trimmed.length > maxLength) {
    errors[field] = ShopFieldError.tooLong;
    return null;
  }
  return trimmed;
}

String? _validateOptionalText(
  String raw,
  int maxLength,
  ShopProductField field,
  Map<ShopProductField, ShopFieldError> errors,
) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.length > maxLength) {
    errors[field] = ShopFieldError.tooLong;
    return null;
  }
  return trimmed;
}

/// Valida todos los campos del formulario de producto (RF-11 a RF-14).
ShopProductFormResult validateShopProductForm(
  ShopProductFormInput input, {
  required Iterable<ShopProductModel> existingProducts,
  String? editingId,
}) {
  final errors = <ShopProductField, ShopFieldError>{};

  final name = _validateRequiredText(
    input.name,
    shopMaxNameLength,
    ShopProductField.name,
    errors,
  );

  final tagCode = _validateRequiredText(
    input.tagCode,
    shopMaxTagCodeLength,
    ShopProductField.tagCode,
    errors,
  );
  if (tagCode != null &&
      input.isActive &&
      hasDuplicateActiveTagCode(
        tagCode,
        existingProducts,
        excludeId: editingId,
      )) {
    errors[ShopProductField.tagCode] = ShopFieldError.duplicateTagCode;
  }

  final priceTrimmed = input.price.trim();
  int? priceCents;
  if (priceTrimmed.isEmpty) {
    errors[ShopProductField.price] = ShopFieldError.required;
  } else {
    priceCents = parseShopPriceCents(priceTrimmed, allowZero: false);
    if (priceCents == null) {
      errors[ShopProductField.price] = ShopFieldError.invalidPrice;
    }
  }

  final costTrimmed = input.cost.trim();
  int? costCents;
  if (costTrimmed.isNotEmpty) {
    costCents = parseShopPriceCents(costTrimmed, allowZero: true);
    if (costCents == null) {
      errors[ShopProductField.cost] = ShopFieldError.invalidCost;
    }
  }

  final size = _validateRequiredText(
    input.size,
    shopMaxSizeLength,
    ShopProductField.size,
    errors,
  );
  final color = _validateRequiredText(
    input.color,
    shopMaxColorLength,
    ShopProductField.color,
    errors,
  );

  final gender = input.gender;
  if (gender == null) {
    errors[ShopProductField.gender] = ShopFieldError.required;
  }

  final category = _validateRequiredText(
    input.category,
    shopMaxCategoryLength,
    ShopProductField.category,
    errors,
  );

  final stockTrimmed = input.stock.trim();
  int? stock;
  if (stockTrimmed.isEmpty) {
    errors[ShopProductField.stock] = ShopFieldError.required;
  } else {
    stock = parseShopStock(stockTrimmed);
    if (stock == null) {
      errors[ShopProductField.stock] = ShopFieldError.invalidStock;
    }
  }

  final supplier = _validateOptionalText(
    input.supplier,
    shopMaxSupplierLength,
    ShopProductField.supplier,
    errors,
  );
  final notes = _validateOptionalText(
    input.notes,
    shopMaxNotesLength,
    ShopProductField.notes,
    errors,
  );

  if (errors.isNotEmpty) {
    return ShopProductFormResult(errors: Map.unmodifiable(errors));
  }

  return ShopProductFormResult(
    errors: const {},
    data: ValidatedShopProductData(
      name: name!,
      tagCode: tagCode!,
      priceCents: priceCents!,
      costCents: costCents,
      size: size!,
      color: color!,
      gender: gender!,
      category: category!,
      stock: stock!,
      supplier: supplier,
      notes: notes,
      isActive: input.isActive,
    ),
  );
}

enum ShopImageRejection { invalidFormat, tooLarge }

class ShopImageSelectionResult {
  const ShopImageSelectionResult({
    required this.accepted,
    required this.rejections,
    required this.overflowCount,
  });

  final List<PendingShopImage> accepted;
  final List<ShopImageRejection> rejections;
  final int overflowCount;
}

bool _isAllowedImageFormat(PendingShopImage image) {
  final mime = image.mimeType.trim().toLowerCase();
  if (mime.isNotEmpty) {
    return shopAllowedImageMimeTypes.contains(mime);
  }
  final lowerName = image.fileName.trim().toLowerCase();
  return _allowedImageExtensions.any(lowerName.endsWith);
}

/// Filtra las imágenes seleccionadas según formato (JPEG/PNG/WebP), tamaño
/// máximo (5 MB) y cupos disponibles hasta [shopMaxImages] (RF-18, RF-19).
ShopImageSelectionResult filterPickedImages({
  required List<PendingShopImage> picked,
  required int currentCount,
}) {
  final remaining = max(0, shopMaxImages - currentCount);
  final accepted = <PendingShopImage>[];
  final rejections = <ShopImageRejection>[];
  var overflowCount = 0;

  for (final image in picked) {
    if (!_isAllowedImageFormat(image)) {
      rejections.add(ShopImageRejection.invalidFormat);
      continue;
    }
    if (image.bytes.length > shopMaxImageBytes) {
      rejections.add(ShopImageRejection.tooLarge);
      continue;
    }
    if (accepted.length < remaining) {
      accepted.add(image);
    } else {
      overflowCount++;
    }
  }

  return ShopImageSelectionResult(
    accepted: List.unmodifiable(accepted),
    rejections: List.unmodifiable(rejections),
    overflowCount: overflowCount,
  );
}

/// Mueve la imagen en [index] a la posición 0 (portada), conservando el orden
/// relativo del resto (RF-20).
List<T> promoteCoverImage<T>(List<T> images, int index) {
  if (index <= 0 || index >= images.length) return List<T>.of(images);
  return [
    images[index],
    ...images.sublist(0, index),
    ...images.sublist(index + 1),
  ];
}

/// Quita la imagen en [index]. Si era la portada (0), la siguiente pasa a
/// ocupar la posición 0 automáticamente (RF-20).
List<T> removeImageAt<T>(List<T> images, int index) {
  if (index < 0 || index >= images.length) return List<T>.of(images);
  return [...images.sublist(0, index), ...images.sublist(index + 1)];
}
