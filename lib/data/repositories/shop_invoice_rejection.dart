import '../models/shop_invoice_model.dart';

/// Motivos de rechazo al crear o anular una factura de tienda (spec 018).
/// Archivo puro (sin Firebase) para uso compartido con lógica y UI.
enum ShopInvoiceRejection {
  notAllowed,
  invalid,
  productNotFound,
  productInactive,
  insufficientStock,
  stockOverflow,
  duplicateTagCode,
  alreadyExists,
  notFound,
  alreadyVoided,
  failed,
}

/// Resultado de invocar `createShopInvoice` o `voidShopInvoice`.
class ShopInvoiceWriteResult {
  const ShopInvoiceWriteResult.ok(String this.id)
    : rejection = null,
      productId = null,
      productName = null,
      tagCode = null,
      availableStock = null;

  const ShopInvoiceWriteResult.rejected(
    ShopInvoiceRejection this.rejection, {
    this.productId,
    this.productName,
    this.tagCode,
    this.availableStock,
  }) : id = null;

  final String? id;
  final ShopInvoiceRejection? rejection;
  final String? productId;
  final String? productName;
  final String? tagCode;
  final int? availableStock;

  bool get isOk => rejection == null;
}

/// Línea de petición para crear una factura en el servidor.
class ShopInvoiceLineInput {
  const ShopInvoiceLineInput({
    required this.productId,
    required this.quantity,
    this.unitPriceCents,
  });

  final String productId;
  final int quantity;
  final int? unitPriceCents;

  Map<String, Object?> toMap({bool includeUnitPrice = false}) => {
    'productId': productId,
    'quantity': quantity,
    if (includeUnitPrice && unitPriceCents != null)
      'unitPriceCents': unitPriceCents,
  };
}

/// Petición para la callable `createShopInvoice` (spec 018, plan § 7.1).
class ShopInvoiceCreateRequest {
  const ShopInvoiceCreateRequest({
    required this.id,
    required this.type,
    required this.invoiceDate,
    this.items = const [],
    this.returnedItems = const [],
    this.discountCents = 0,
    this.paymentMethod,
    this.clientId,
    this.clientName,
    this.clientPhone,
    this.supplier,
    this.notes,
  });

  final String id;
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

  Map<String, Object?> toMap() => {
    'id': id,
    'type': type.wireValue,
    'invoiceDate': invoiceDate.toUtc().toIso8601String(),
    'items': [
      for (final line in items)
        line.toMap(includeUnitPrice: type == ShopInvoiceType.supplierReturn),
    ],
    'returnedItems': [for (final line in returnedItems) line.toMap()],
    'discountCents': discountCents,
    'paymentMethod': paymentMethod?.wireValue,
    'clientId': clientId,
    'clientName': clientName,
    'clientPhone': clientPhone,
    'supplier': supplier,
    'notes': notes,
  };
}
