/// Reglas puras de facturas de tienda (spec 018, RF-12 a RF-19, RF-23, RF-24,
/// RNF-6; plan § 3 y § 10.3). Sin imports de Flutter ni Firebase.
library;

import 'dart:math';

import '../../../data/models/shop_invoice_model.dart';
import '../../../data/models/shop_product_model.dart';
import '../../../data/repositories/shop_invoice_rejection.dart';
import '../../booking/logic/salon_time.dart';
import 'shop_product_rules.dart';

const int shopInvoiceMaxLines = 50;
const int shopInvoiceMaxClientNameLength = 120;
const int shopInvoiceMaxClientPhoneLength = 30;
const int shopInvoiceMaxVoidReasonLength = 300;

/// Dirección del saldo resultante en una Troca (RF-14).
enum ShopExchangeDirection { toCollect, even, inClientFavor }

/// Entrada mínima de línea para calcular totales en céntimos.
class ShopInvoiceLineCalc {
  const ShopInvoiceLineCalc({
    required this.quantity,
    required this.unitPriceCents,
  });

  final int quantity;
  final int unitPriceCents;
}

/// Totales de una factura calculados en céntimos enteros (RNF-6).
class ShopInvoiceTotals {
  const ShopInvoiceTotals({
    required this.itemsTotalCents,
    required this.returnedTotalCents,
    required this.grossTotalCents,
    required this.discountCents,
    required this.finalTotalCents,
    required this.requiresPaymentMethod,
    this.exchangeDirection,
  });

  final int itemsTotalCents;
  final int returnedTotalCents;
  final int grossTotalCents;
  final int discountCents;
  final int finalTotalCents;
  final bool requiresPaymentMethod;

  /// `null` si `type != ShopInvoiceType.exchange`; en `exchange`, según el signo
  /// de `finalTotalCents` (`> 0` toCollect, `== 0` even, `< 0` inClientFavor).
  final ShopExchangeDirection? exchangeDirection;
}

/// Calcula los totales en céntimos de una factura de tienda (RF-13 a RF-15,
/// RNF-6).
ShopInvoiceTotals computeShopInvoiceTotals({
  required ShopInvoiceType type,
  required List<ShopInvoiceLineCalc> items,
  List<ShopInvoiceLineCalc> returnedItems = const [],
  int discountCents = 0,
}) {
  var itemsTotalCents = 0;
  for (final line in items) {
    itemsTotalCents += line.quantity * line.unitPriceCents;
  }

  var returnedTotalCents = 0;
  if (type == ShopInvoiceType.exchange) {
    for (final line in returnedItems) {
      returnedTotalCents += line.quantity * line.unitPriceCents;
    }
  }

  final grossTotalCents = type == ShopInvoiceType.exchange
      ? itemsTotalCents - returnedTotalCents
      : itemsTotalCents;

  final effectiveDiscountCents =
      (type == ShopInvoiceType.exchange && grossTotalCents <= 0)
      ? 0
      : discountCents;

  final finalTotalCents = grossTotalCents - effectiveDiscountCents;
  final requiresPaymentMethod =
      type != ShopInvoiceType.supplierReturn && finalTotalCents > 0;

  final ShopExchangeDirection? exchangeDirection;
  if (type == ShopInvoiceType.exchange) {
    if (finalTotalCents > 0) {
      exchangeDirection = ShopExchangeDirection.toCollect;
    } else if (finalTotalCents == 0) {
      exchangeDirection = ShopExchangeDirection.even;
    } else {
      exchangeDirection = ShopExchangeDirection.inClientFavor;
    }
  } else {
    exchangeDirection = null;
  }

  return ShopInvoiceTotals(
    itemsTotalCents: itemsTotalCents,
    returnedTotalCents: returnedTotalCents,
    grossTotalCents: grossTotalCents,
    discountCents: effectiveDiscountCents,
    finalTotalCents: finalTotalCents,
    requiresPaymentMethod: requiresPaymentMethod,
    exchangeDirection: exchangeDirection,
  );
}

DateTime _salonDayOfInput(DateTime d) {
  if (!d.isUtc &&
      d.hour == 0 &&
      d.minute == 0 &&
      d.second == 0 &&
      d.millisecond == 0 &&
      d.microsecond == 0) {
    return DateTime.utc(d.year, d.month, d.day);
  }
  return salonDay(toSalon(d));
}

/// Indica si [candidate] cae en un día posterior al de [now] en hora del
/// salón (Curitiba, `-3 h`) (RF-12).
bool isFutureSalonDay(DateTime candidate, DateTime now) {
  final candidateDay = _salonDayOfInput(candidate);
  final today = salonDay(toSalon(now));
  return candidateDay.isAfter(today);
}

/// Resuelve el instante de la factura en UTC: si [chosenDay] es hoy en
/// Curitiba conserva [now]; si es un día pasado devuelve las 00:00 de Curitiba
/// convertidas a UTC (RF-12, plan D-6).
DateTime resolveInvoiceDate(DateTime chosenDay, DateTime now) {
  final day = _salonDayOfInput(chosenDay);
  final today = salonDay(toSalon(now));
  if (day == today) return now.toUtc();
  return fromSalon(day);
}

enum ShopInvoiceField {
  type,
  invoiceDate,
  items,
  returnedItems,
  linePrice,
  discount,
  paymentMethod,
  clientName,
  clientPhone,
  supplier,
  notes,
}

enum ShopInvoiceFieldError {
  required,
  futureDate,
  tooManyLines,
  duplicateProduct,
  productInBothLists,
  productNotFound,
  productInactive,
  insufficientStock,
  stockOverflow,
  duplicateTagCode,
  invalidPrice,
  invalidDiscount,
  discountExceedsTotal,
  tooLong,
}

class ShopInvoiceFormLineInput {
  const ShopInvoiceFormLineInput({
    required this.productId,
    required this.quantity,
    this.unitPriceText,
  });

  final String productId;
  final int quantity;
  final String? unitPriceText;
}

class ShopInvoiceFormInput {
  const ShopInvoiceFormInput({
    required this.type,
    required this.invoiceDate,
    this.items = const [],
    this.returnedItems = const [],
    this.discountText = '',
    this.paymentMethod,
    this.clientId,
    this.clientName = '',
    this.clientPhone = '',
    this.supplier = '',
    this.notes = '',
  });

  final ShopInvoiceType type;
  final DateTime invoiceDate;
  final List<ShopInvoiceFormLineInput> items;
  final List<ShopInvoiceFormLineInput> returnedItems;
  final String discountText;
  final ShopPaymentMethod? paymentMethod;
  final String? clientId;
  final String clientName;
  final String clientPhone;
  final String supplier;
  final String notes;
}

class ValidatedShopInvoiceData {
  const ValidatedShopInvoiceData({
    required this.type,
    required this.invoiceDate,
    required this.items,
    required this.returnedItems,
    required this.discountCents,
    this.paymentMethod,
    this.clientId,
    this.clientName,
    this.clientPhone,
    this.supplier,
    this.notes,
    required this.totals,
  });

  final ShopInvoiceType type;
  final DateTime invoiceDate;
  final List<ShopInvoiceLineInput> items;
  final List<ShopInvoiceLineInput> returnedItems;
  final int discountCents;
  final ShopPaymentMethod? paymentMethod;
  final String? clientId;
  final String? clientName;
  final String? clientPhone;
  final String? supplier;
  final String? notes;
  final ShopInvoiceTotals totals;
}

class ShopInvoiceFormResult {
  const ShopInvoiceFormResult({
    required this.errors,
    this.linePriceErrors = const {},
    this.duplicateTagProduct,
    this.data,
  });

  final Map<ShopInvoiceField, ShopInvoiceFieldError> errors;

  /// Clave = `productId` de la línea con precio unitario inválido (devolución al
  /// proveedor).
  final Map<String, ShopInvoiceFieldError> linePriceErrors;

  /// Producto desactivado cuyo código normalizado choca con otro activo en
  /// Troca.
  final ShopProductModel? duplicateTagProduct;
  final ValidatedShopInvoiceData? data;

  bool get isValid => errors.isEmpty && linePriceErrors.isEmpty && data != null;
}

/// Valida el formulario de creación de factura en los 3 tipos (RF-12 a RF-16,
/// RF-19).
ShopInvoiceFormResult validateShopInvoiceForm(
  ShopInvoiceFormInput input, {
  required Iterable<ShopProductModel> products,
  required DateTime now,
}) {
  final errors = <ShopInvoiceField, ShopInvoiceFieldError>{};
  final linePriceErrors = <String, ShopInvoiceFieldError>{};
  ShopProductModel? duplicateTagProduct;

  final byId = <String, ShopProductModel>{for (final p in products) p.id: p};

  if (isFutureSalonDay(input.invoiceDate, now)) {
    errors[ShopInvoiceField.invoiceDate] = ShopInvoiceFieldError.futureDate;
  }

  if (input.type == ShopInvoiceType.exchange) {
    if (input.returnedItems.isEmpty) {
      errors[ShopInvoiceField.returnedItems] = ShopInvoiceFieldError.required;
    }
  } else if (input.items.isEmpty) {
    errors[ShopInvoiceField.items] = ShopInvoiceFieldError.required;
  }

  if (input.items.length + input.returnedItems.length > shopInvoiceMaxLines) {
    final targetField =
        input.type == ShopInvoiceType.exchange && input.items.isEmpty
        ? ShopInvoiceField.returnedItems
        : ShopInvoiceField.items;
    errors[targetField] = ShopInvoiceFieldError.tooManyLines;
  }

  final returnedIds = <String>{};
  final returnedCalcs = <ShopInvoiceLineCalc>[];
  final validatedReturned = <ShopInvoiceLineInput>[];

  if (input.type == ShopInvoiceType.exchange) {
    for (final line in input.returnedItems) {
      if (!returnedIds.add(line.productId)) {
        errors[ShopInvoiceField.returnedItems] ??=
            ShopInvoiceFieldError.duplicateProduct;
        continue;
      }
      final product = byId[line.productId];
      if (product == null) {
        errors[ShopInvoiceField.returnedItems] ??=
            ShopInvoiceFieldError.productNotFound;
        continue;
      }
      if (line.quantity < 1 || product.stock + line.quantity > shopMaxStock) {
        errors[ShopInvoiceField.returnedItems] ??=
            ShopInvoiceFieldError.stockOverflow;
        continue;
      }
      if (!product.isActive &&
          hasDuplicateActiveTagCode(
            product.tagCode,
            products,
            excludeId: product.id,
          )) {
        errors[ShopInvoiceField.returnedItems] ??=
            ShopInvoiceFieldError.duplicateTagCode;
        duplicateTagProduct ??= product;
        continue;
      }
      returnedCalcs.add(
        ShopInvoiceLineCalc(
          quantity: line.quantity,
          unitPriceCents: product.priceCents,
        ),
      );
      validatedReturned.add(
        ShopInvoiceLineInput(
          productId: line.productId,
          quantity: line.quantity,
        ),
      );
    }
  }

  final itemIds = <String>{};
  final itemCalcs = <ShopInvoiceLineCalc>[];
  final validatedItems = <ShopInvoiceLineInput>[];

  for (final line in input.items) {
    if (!itemIds.add(line.productId)) {
      errors[ShopInvoiceField.items] ??= ShopInvoiceFieldError.duplicateProduct;
      continue;
    }
    if (input.type == ShopInvoiceType.exchange &&
        returnedIds.contains(line.productId)) {
      errors[ShopInvoiceField.items] ??=
          ShopInvoiceFieldError.productInBothLists;
      continue;
    }
    final product = byId[line.productId];
    if (product == null) {
      errors[ShopInvoiceField.items] ??= ShopInvoiceFieldError.productNotFound;
      continue;
    }
    if (!product.isActive) {
      errors[ShopInvoiceField.items] ??= ShopInvoiceFieldError.productInactive;
      continue;
    }
    if (line.quantity < 1 || line.quantity > product.stock) {
      errors[ShopInvoiceField.items] ??=
          ShopInvoiceFieldError.insufficientStock;
      continue;
    }

    int unitPriceCents;
    if (input.type == ShopInvoiceType.supplierReturn) {
      final parsed = parseShopPriceCents(
        line.unitPriceText ?? '',
        allowZero: true,
      );
      if (parsed == null) {
        linePriceErrors[line.productId] = ShopInvoiceFieldError.invalidPrice;
        continue;
      }
      unitPriceCents = parsed;
    } else {
      unitPriceCents = product.priceCents;
    }

    itemCalcs.add(
      ShopInvoiceLineCalc(
        quantity: line.quantity,
        unitPriceCents: unitPriceCents,
      ),
    );
    validatedItems.add(
      ShopInvoiceLineInput(
        productId: line.productId,
        quantity: line.quantity,
        unitPriceCents: input.type == ShopInvoiceType.supplierReturn
            ? unitPriceCents
            : null,
      ),
    );
  }

  final preTotals = computeShopInvoiceTotals(
    type: input.type,
    items: itemCalcs,
    returnedItems: returnedCalcs,
  );

  var discountCents = 0;
  final discountTrimmed = input.discountText.trim();
  if (discountTrimmed.isNotEmpty) {
    final parsed = parseShopPriceCents(discountTrimmed, allowZero: true);
    if (parsed == null) {
      errors[ShopInvoiceField.discount] = ShopInvoiceFieldError.invalidDiscount;
    } else {
      final maxDiscount = max(0, preTotals.grossTotalCents);
      if (parsed > maxDiscount) {
        if (input.type != ShopInvoiceType.exchange ||
            preTotals.grossTotalCents > 0) {
          errors[ShopInvoiceField.discount] =
              ShopInvoiceFieldError.discountExceedsTotal;
        }
      } else {
        discountCents = parsed;
      }
    }
  }

  final totals = computeShopInvoiceTotals(
    type: input.type,
    items: itemCalcs,
    returnedItems: returnedCalcs,
    discountCents: discountCents,
  );

  if (totals.requiresPaymentMethod && input.paymentMethod == null) {
    errors[ShopInvoiceField.paymentMethod] = ShopInvoiceFieldError.required;
  }

  final isSupplierReturn = input.type == ShopInvoiceType.supplierReturn;
  final clientName = _trimOptional(
    input.clientName,
    shopInvoiceMaxClientNameLength,
    ShopInvoiceField.clientName,
    errors,
  );
  final clientPhone = _trimOptional(
    input.clientPhone,
    shopInvoiceMaxClientPhoneLength,
    ShopInvoiceField.clientPhone,
    errors,
  );
  final supplier = _trimOptional(
    input.supplier,
    shopMaxSupplierLength,
    ShopInvoiceField.supplier,
    errors,
  );
  final notes = _trimOptional(
    input.notes,
    shopMaxNotesLength,
    ShopInvoiceField.notes,
    errors,
  );

  if (errors.isNotEmpty || linePriceErrors.isNotEmpty) {
    return ShopInvoiceFormResult(
      errors: Map.unmodifiable(errors),
      linePriceErrors: Map.unmodifiable(linePriceErrors),
      duplicateTagProduct: duplicateTagProduct,
    );
  }

  final resolvedDate = resolveInvoiceDate(input.invoiceDate, now);
  final clientId = input.clientId?.trim();
  final effectivePayment = totals.requiresPaymentMethod
      ? input.paymentMethod
      : (isSupplierReturn ||
                (input.type == ShopInvoiceType.exchange &&
                    totals.grossTotalCents <= 0)
            ? null
            : input.paymentMethod);

  return ShopInvoiceFormResult(
    errors: const {},
    data: ValidatedShopInvoiceData(
      type: input.type,
      invoiceDate: resolvedDate,
      items: List.unmodifiable(validatedItems),
      returnedItems: List.unmodifiable(validatedReturned),
      discountCents: totals.discountCents,
      paymentMethod: effectivePayment,
      clientId: isSupplierReturn || clientId == null || clientId.isEmpty
          ? null
          : clientId,
      clientName: isSupplierReturn ? null : clientName,
      clientPhone: isSupplierReturn ? null : clientPhone,
      supplier: isSupplierReturn ? supplier : null,
      notes: notes,
      totals: totals,
    ),
  );
}

String? _trimOptional(
  String raw,
  int maxLength,
  ShopInvoiceField field,
  Map<ShopInvoiceField, ShopInvoiceFieldError> errors,
) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  if (trimmed.length > maxLength) {
    errors[field] = ShopInvoiceFieldError.tooLong;
    return null;
  }
  return trimmed;
}

/// Valida que el motivo de anulación opcional no supere el máximo de 300
/// caracteres (RF-22).
bool isValidVoidReason(String? reason) {
  if (reason == null) return true;
  return reason.trim().length <= shopInvoiceMaxVoidReasonLength;
}

/// Actualización de producto derivada de crear una factura.
class ShopInvoiceProductMutation {
  const ShopInvoiceProductMutation({
    required this.stock,
    required this.reactivate,
  });

  final int stock;
  final bool reactivate;
}

/// Resultado de evaluar la creación atómica de una factura (espejo de
/// `functions/src/shop_invoice_rules.ts`).
class ShopInvoiceCreationEvaluation {
  const ShopInvoiceCreationEvaluation.ok({
    required this.invoice,
    required this.productUpdates,
  }) : rejection = null,
       productId = null,
       productName = null,
       tagCode = null,
       availableStock = null;

  const ShopInvoiceCreationEvaluation.rejected(
    ShopInvoiceRejection this.rejection, {
    this.productId,
    this.productName,
    this.tagCode,
    this.availableStock,
  }) : invoice = null,
       productUpdates = const {};

  final ShopInvoiceModel? invoice;
  final Map<String, ShopInvoiceProductMutation> productUpdates;
  final ShopInvoiceRejection? rejection;
  final String? productId;
  final String? productName;
  final String? tagCode;
  final int? availableStock;

  bool get isOk => rejection == null;
}

/// Evalúa la creación atómica de una factura contra el estado actual de los
/// productos (RF-17, RF-18, RF-19).
ShopInvoiceCreationEvaluation evaluateInvoiceCreation({
  required ShopInvoiceCreateRequest request,
  required Map<String, ShopProductModel> productsById,
  Set<String>? duplicateTagProductIds,
  required DateTime now,
}) {
  final id = request.id.trim();
  if (id.isEmpty || id.length > 128 || id.contains('/')) {
    return const ShopInvoiceCreationEvaluation.rejected(
      ShopInvoiceRejection.invalid,
    );
  }
  if (isFutureSalonDay(request.invoiceDate, now)) {
    return const ShopInvoiceCreationEvaluation.rejected(
      ShopInvoiceRejection.invalid,
    );
  }
  if (request.discountCents < 0) {
    return const ShopInvoiceCreationEvaluation.rejected(
      ShopInvoiceRejection.invalid,
    );
  }
  if (request.type == ShopInvoiceType.exchange) {
    if (request.returnedItems.isEmpty) {
      return const ShopInvoiceCreationEvaluation.rejected(
        ShopInvoiceRejection.invalid,
      );
    }
  } else {
    if (request.items.isEmpty || request.returnedItems.isNotEmpty) {
      return const ShopInvoiceCreationEvaluation.rejected(
        ShopInvoiceRejection.invalid,
      );
    }
  }
  if (request.items.length + request.returnedItems.length >
      shopInvoiceMaxLines) {
    return const ShopInvoiceCreationEvaluation.rejected(
      ShopInvoiceRejection.invalid,
    );
  }

  final clientName = _normalizeOptional(request.clientName);
  final clientPhone = _normalizeOptional(request.clientPhone);
  final supplier = _normalizeOptional(request.supplier);
  final notes = _normalizeOptional(request.notes);
  if ((clientName != null &&
          clientName.length > shopInvoiceMaxClientNameLength) ||
      (clientPhone != null &&
          clientPhone.length > shopInvoiceMaxClientPhoneLength) ||
      (supplier != null && supplier.length > shopMaxSupplierLength) ||
      (notes != null && notes.length > shopMaxNotesLength)) {
    return const ShopInvoiceCreationEvaluation.rejected(
      ShopInvoiceRejection.invalid,
    );
  }
  if (request.type == ShopInvoiceType.supplierReturn &&
      request.paymentMethod != null) {
    return const ShopInvoiceCreationEvaluation.rejected(
      ShopInvoiceRejection.invalid,
    );
  }

  final updates = <String, ShopInvoiceProductMutation>{};
  final returnedSnapshots = <ShopInvoiceLineModel>[];
  final returnedCalcs = <ShopInvoiceLineCalc>[];
  final returnedIds = <String>{};

  for (final line in request.returnedItems) {
    if (line.quantity < 1 || !returnedIds.add(line.productId)) {
      return const ShopInvoiceCreationEvaluation.rejected(
        ShopInvoiceRejection.invalid,
      );
    }
    final product = productsById[line.productId];
    if (product == null) {
      return ShopInvoiceCreationEvaluation.rejected(
        ShopInvoiceRejection.productNotFound,
        productId: line.productId,
      );
    }
    final newStock = product.stock + line.quantity;
    if (newStock > shopMaxStock) {
      return ShopInvoiceCreationEvaluation.rejected(
        ShopInvoiceRejection.stockOverflow,
        productId: product.id,
        productName: product.name,
        tagCode: product.tagCode,
        availableStock: product.stock,
      );
    }
    if (!product.isActive) {
      final hasConflict = duplicateTagProductIds != null
          ? duplicateTagProductIds.contains(product.id)
          : hasDuplicateActiveTagCode(
              product.tagCode,
              productsById.values,
              excludeId: product.id,
            );
      if (hasConflict) {
        return ShopInvoiceCreationEvaluation.rejected(
          ShopInvoiceRejection.duplicateTagCode,
          productId: product.id,
          productName: product.name,
          tagCode: product.tagCode,
        );
      }
    }
    updates[product.id] = ShopInvoiceProductMutation(
      stock: newStock,
      reactivate: !product.isActive,
    );
    returnedSnapshots.add(
      ShopInvoiceLineModel(
        productId: product.id,
        name: product.name,
        tagCode: product.tagCode,
        size: product.size,
        color: product.color,
        quantity: line.quantity,
        unitPriceCents: product.priceCents,
        lineTotalCents: line.quantity * product.priceCents,
      ),
    );
    returnedCalcs.add(
      ShopInvoiceLineCalc(
        quantity: line.quantity,
        unitPriceCents: product.priceCents,
      ),
    );
  }

  final itemSnapshots = <ShopInvoiceLineModel>[];
  final itemCalcs = <ShopInvoiceLineCalc>[];
  final itemIds = <String>{};

  for (final line in request.items) {
    if (line.quantity < 1 ||
        !itemIds.add(line.productId) ||
        returnedIds.contains(line.productId)) {
      return const ShopInvoiceCreationEvaluation.rejected(
        ShopInvoiceRejection.invalid,
      );
    }
    final product = productsById[line.productId];
    if (product == null) {
      return ShopInvoiceCreationEvaluation.rejected(
        ShopInvoiceRejection.productNotFound,
        productId: line.productId,
      );
    }
    if (!product.isActive) {
      return ShopInvoiceCreationEvaluation.rejected(
        ShopInvoiceRejection.productInactive,
        productId: product.id,
        productName: product.name,
        tagCode: product.tagCode,
      );
    }
    if (product.stock < line.quantity) {
      return ShopInvoiceCreationEvaluation.rejected(
        ShopInvoiceRejection.insufficientStock,
        productId: product.id,
        productName: product.name,
        tagCode: product.tagCode,
        availableStock: product.stock,
      );
    }

    final int unitPriceCents;
    if (request.type == ShopInvoiceType.supplierReturn) {
      final rawPrice = line.unitPriceCents;
      if (rawPrice == null || rawPrice < 0 || rawPrice > shopMaxPriceCents) {
        return const ShopInvoiceCreationEvaluation.rejected(
          ShopInvoiceRejection.invalid,
        );
      }
      unitPriceCents = rawPrice;
    } else {
      unitPriceCents = product.priceCents;
    }

    updates[product.id] = ShopInvoiceProductMutation(
      stock: product.stock - line.quantity,
      reactivate: false,
    );
    itemSnapshots.add(
      ShopInvoiceLineModel(
        productId: product.id,
        name: product.name,
        tagCode: product.tagCode,
        size: product.size,
        color: product.color,
        quantity: line.quantity,
        unitPriceCents: unitPriceCents,
        lineTotalCents: line.quantity * unitPriceCents,
      ),
    );
    itemCalcs.add(
      ShopInvoiceLineCalc(
        quantity: line.quantity,
        unitPriceCents: unitPriceCents,
      ),
    );
  }

  final preTotals = computeShopInvoiceTotals(
    type: request.type,
    items: itemCalcs,
    returnedItems: returnedCalcs,
  );
  if (request.type == ShopInvoiceType.exchange &&
      preTotals.grossTotalCents <= 0) {
    if (request.discountCents > 0) {
      return const ShopInvoiceCreationEvaluation.rejected(
        ShopInvoiceRejection.invalid,
      );
    }
  } else if (request.discountCents > max(0, preTotals.grossTotalCents)) {
    return const ShopInvoiceCreationEvaluation.rejected(
      ShopInvoiceRejection.invalid,
    );
  }

  final totals = computeShopInvoiceTotals(
    type: request.type,
    items: itemCalcs,
    returnedItems: returnedCalcs,
    discountCents: request.discountCents,
  );
  if (totals.requiresPaymentMethod && request.paymentMethod == null) {
    return const ShopInvoiceCreationEvaluation.rejected(
      ShopInvoiceRejection.invalid,
    );
  }

  final invoice = ShopInvoiceModel(
    id: id,
    type: request.type,
    status: ShopInvoiceStatus.active,
    invoiceDate: request.invoiceDate.toUtc(),
    items: List.unmodifiable(itemSnapshots),
    returnedItems: List.unmodifiable(returnedSnapshots),
    itemsTotalCents: totals.itemsTotalCents,
    returnedTotalCents: totals.returnedTotalCents,
    grossTotalCents: totals.grossTotalCents,
    discountCents: totals.discountCents,
    finalTotalCents: totals.finalTotalCents,
    paymentMethod: totals.requiresPaymentMethod ? request.paymentMethod : null,
    clientId: request.type == ShopInvoiceType.supplierReturn
        ? null
        : _normalizeOptional(request.clientId),
    clientName: request.type == ShopInvoiceType.supplierReturn
        ? null
        : clientName,
    clientPhone: request.type == ShopInvoiceType.supplierReturn
        ? null
        : clientPhone,
    supplier: request.type == ShopInvoiceType.supplierReturn ? supplier : null,
    notes: notes,
    createdAt: now.toUtc(),
  );

  return ShopInvoiceCreationEvaluation.ok(
    invoice: invoice,
    productUpdates: Map.unmodifiable(updates),
  );
}

/// Resultado de evaluar la anulación atómica de una factura.
class ShopInvoiceVoidEvaluation {
  const ShopInvoiceVoidEvaluation.ok({
    required this.productUpdates,
    required this.voidedAt,
    required this.voidReason,
  }) : rejection = null,
       productId = null,
       productName = null,
       tagCode = null,
       availableStock = null;

  const ShopInvoiceVoidEvaluation.rejected(
    ShopInvoiceRejection this.rejection, {
    this.productId,
    this.productName,
    this.tagCode,
    this.availableStock,
  }) : productUpdates = const {},
       voidedAt = null,
       voidReason = null;

  final Map<String, int> productUpdates;
  final DateTime? voidedAt;
  final String? voidReason;
  final ShopInvoiceRejection? rejection;
  final String? productId;
  final String? productName;
  final String? tagCode;
  final int? availableStock;

  bool get isOk => rejection == null;
}

/// Evalúa la anulación atómica de una factura contra el estado actual de los
/// productos (RF-23, RF-24).
ShopInvoiceVoidEvaluation evaluateInvoiceVoid({
  required ShopInvoiceModel invoice,
  required Map<String, ShopProductModel> productsById,
  String? reason,
  required DateTime now,
}) {
  if (!isValidVoidReason(reason)) {
    return const ShopInvoiceVoidEvaluation.rejected(
      ShopInvoiceRejection.invalid,
    );
  }
  if (invoice.isVoided) {
    return const ShopInvoiceVoidEvaluation.rejected(
      ShopInvoiceRejection.alreadyVoided,
    );
  }

  final updates = <String, int>{};

  for (final line in invoice.items) {
    final product = productsById[line.productId];
    if (product == null) {
      return ShopInvoiceVoidEvaluation.rejected(
        ShopInvoiceRejection.productNotFound,
        productId: line.productId,
        productName: line.name,
        tagCode: line.tagCode,
      );
    }
    final newStock = product.stock + line.quantity;
    if (newStock > shopMaxStock) {
      return ShopInvoiceVoidEvaluation.rejected(
        ShopInvoiceRejection.stockOverflow,
        productId: product.id,
        productName: product.name,
        tagCode: product.tagCode,
        availableStock: product.stock,
      );
    }
    updates[product.id] = newStock;
  }

  for (final line in invoice.returnedItems) {
    final product = productsById[line.productId];
    if (product == null) {
      return ShopInvoiceVoidEvaluation.rejected(
        ShopInvoiceRejection.productNotFound,
        productId: line.productId,
        productName: line.name,
        tagCode: line.tagCode,
      );
    }
    final newStock = product.stock - line.quantity;
    if (newStock < 0) {
      return ShopInvoiceVoidEvaluation.rejected(
        ShopInvoiceRejection.insufficientStock,
        productId: product.id,
        productName: product.name,
        tagCode: product.tagCode,
        availableStock: product.stock,
      );
    }
    updates[product.id] = newStock;
  }

  return ShopInvoiceVoidEvaluation.ok(
    productUpdates: Map.unmodifiable(updates),
    voidedAt: now.toUtc(),
    voidReason: _normalizeOptional(reason),
  );
}

String? _normalizeOptional(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}
