import 'package:cloud_firestore/cloud_firestore.dart';

/// Tipo de factura de tienda (spec 018, RF-11).
enum ShopInvoiceType {
  sale('sale'),
  exchange('exchange'),
  supplierReturn('supplier_return');

  const ShopInvoiceType(this.wireValue);

  final String wireValue;

  static ShopInvoiceType? fromWire(Object? value) => switch (value) {
    'sale' => ShopInvoiceType.sale,
    'exchange' => ShopInvoiceType.exchange,
    'supplier_return' => ShopInvoiceType.supplierReturn,
    _ => null,
  };
}

/// Estado de una factura de tienda (spec 018, RF-21, RF-23).
enum ShopInvoiceStatus {
  active,
  voided;

  static ShopInvoiceStatus? fromWire(Object? value) => switch (value) {
    'active' => ShopInvoiceStatus.active,
    'voided' => ShopInvoiceStatus.voided,
    _ => null,
  };
}

/// Método de pago registrado en una factura (spec 018, RF-14).
enum ShopPaymentMethod {
  pix('pix'),
  cash('cash'),
  debitCard('debit_card'),
  creditCard('credit_card');

  const ShopPaymentMethod(this.wireValue);

  final String wireValue;

  static ShopPaymentMethod? fromWire(Object? value) => switch (value) {
    'pix' => ShopPaymentMethod.pix,
    'cash' => ShopPaymentMethod.cash,
    'debit_card' => ShopPaymentMethod.debitCard,
    'credit_card' => ShopPaymentMethod.creditCard,
    _ => null,
  };
}

/// Línea de producto instantánea dentro de una factura (spec 018, RF-21).
class ShopInvoiceLineModel {
  const ShopInvoiceLineModel({
    required this.productId,
    required this.name,
    required this.tagCode,
    required this.size,
    required this.color,
    required this.quantity,
    required this.unitPriceCents,
    required this.lineTotalCents,
  });

  final String productId;
  final String name;
  final String tagCode;
  final String size;
  final String color;
  final int quantity;
  final int unitPriceCents;
  final int lineTotalCents;

  factory ShopInvoiceLineModel.fromMap(Map<String, dynamic> map) =>
      ShopInvoiceLineModel(
        productId: map['productId'] as String? ?? '',
        name: map['name'] as String? ?? '',
        tagCode: map['tagCode'] as String? ?? '',
        size: map['size'] as String? ?? '',
        color: map['color'] as String? ?? '',
        quantity: (map['quantity'] as num?)?.toInt() ?? 0,
        unitPriceCents: (map['unitPriceCents'] as num?)?.toInt() ?? 0,
        lineTotalCents: (map['lineTotalCents'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toMap() => {
    'productId': productId,
    'name': name,
    'tagCode': tagCode,
    'size': size,
    'color': color,
    'quantity': quantity,
    'unitPriceCents': unitPriceCents,
    'lineTotalCents': lineTotalCents,
  };
}

/// Factura inmutable de tienda en Firestore (`shopInvoices/{invoiceId}`).
class ShopInvoiceModel {
  const ShopInvoiceModel({
    required this.id,
    required this.type,
    this.status = ShopInvoiceStatus.active,
    required this.invoiceDate,
    this.items = const [],
    this.returnedItems = const [],
    required this.itemsTotalCents,
    this.returnedTotalCents = 0,
    required this.grossTotalCents,
    this.discountCents = 0,
    required this.finalTotalCents,
    this.paymentMethod,
    this.clientId,
    this.clientName,
    this.clientPhone,
    this.supplier,
    this.notes,
    required this.createdAt,
    this.voidedAt,
    this.voidReason,
  });

  final String id;
  final ShopInvoiceType type;
  final ShopInvoiceStatus status;
  final DateTime invoiceDate;
  final List<ShopInvoiceLineModel> items;
  final List<ShopInvoiceLineModel> returnedItems;
  final int itemsTotalCents;
  final int returnedTotalCents;
  final int grossTotalCents;
  final int discountCents;
  final int finalTotalCents;
  final ShopPaymentMethod? paymentMethod;
  final String? clientId;
  final String? clientName;
  final String? clientPhone;
  final String? supplier;
  final String? notes;
  final DateTime createdAt;
  final DateTime? voidedAt;
  final String? voidReason;

  bool get isActive => status == ShopInvoiceStatus.active;
  bool get isVoided => status == ShopInvoiceStatus.voided;

  factory ShopInvoiceModel.fromMap(String id, Map<String, dynamic> map) {
    final rawClientName = map['clientName'] as String?;
    final rawClientPhone = map['clientPhone'] as String?;
    final rawSupplier = map['supplier'] as String?;
    final rawNotes = map['notes'] as String?;
    final rawVoidReason = map['voidReason'] as String?;

    return ShopInvoiceModel(
      id: id,
      type: ShopInvoiceType.fromWire(map['type']) ?? ShopInvoiceType.sale,
      status:
          ShopInvoiceStatus.fromWire(map['status']) ?? ShopInvoiceStatus.active,
      invoiceDate: _readDate(map['invoiceDate']),
      items: _readLines(map['items']),
      returnedItems: _readLines(map['returnedItems']),
      itemsTotalCents: (map['itemsTotalCents'] as num?)?.toInt() ?? 0,
      returnedTotalCents: (map['returnedTotalCents'] as num?)?.toInt() ?? 0,
      grossTotalCents: (map['grossTotalCents'] as num?)?.toInt() ?? 0,
      discountCents: (map['discountCents'] as num?)?.toInt() ?? 0,
      finalTotalCents: (map['finalTotalCents'] as num?)?.toInt() ?? 0,
      paymentMethod: ShopPaymentMethod.fromWire(map['paymentMethod']),
      clientId: map['clientId'] as String?,
      clientName: rawClientName == null || rawClientName.isEmpty
          ? null
          : rawClientName,
      clientPhone: rawClientPhone == null || rawClientPhone.isEmpty
          ? null
          : rawClientPhone,
      supplier: rawSupplier == null || rawSupplier.isEmpty ? null : rawSupplier,
      notes: rawNotes == null || rawNotes.isEmpty ? null : rawNotes,
      createdAt: _readDate(map['createdAt']),
      voidedAt: _readOptionalDate(map['voidedAt']),
      voidReason: rawVoidReason == null || rawVoidReason.isEmpty
          ? null
          : rawVoidReason,
    );
  }

  Map<String, dynamic> toMap() => {
    'type': type.wireValue,
    'status': status.name,
    'invoiceDate': Timestamp.fromDate(invoiceDate.toUtc()),
    'items': items.map((e) => e.toMap()).toList(),
    'returnedItems': returnedItems.map((e) => e.toMap()).toList(),
    'itemsTotalCents': itemsTotalCents,
    'returnedTotalCents': returnedTotalCents,
    'grossTotalCents': grossTotalCents,
    'discountCents': discountCents,
    'finalTotalCents': finalTotalCents,
    'paymentMethod': paymentMethod?.wireValue,
    'clientId': clientId,
    'clientName': clientName,
    'clientPhone': clientPhone,
    'supplier': supplier,
    'notes': notes,
    'createdAt': Timestamp.fromDate(createdAt.toUtc()),
    'voidedAt': voidedAt == null ? null : Timestamp.fromDate(voidedAt!.toUtc()),
    'voidReason': voidReason,
  };

  ShopInvoiceModel copyWith({
    ShopInvoiceType? type,
    ShopInvoiceStatus? status,
    DateTime? invoiceDate,
    List<ShopInvoiceLineModel>? items,
    List<ShopInvoiceLineModel>? returnedItems,
    int? itemsTotalCents,
    int? returnedTotalCents,
    int? grossTotalCents,
    int? discountCents,
    int? finalTotalCents,
    ShopPaymentMethod? Function()? paymentMethod,
    String? Function()? clientId,
    String? Function()? clientName,
    String? Function()? clientPhone,
    String? Function()? supplier,
    String? Function()? notes,
    DateTime? createdAt,
    DateTime? Function()? voidedAt,
    String? Function()? voidReason,
  }) => ShopInvoiceModel(
    id: id,
    type: type ?? this.type,
    status: status ?? this.status,
    invoiceDate: invoiceDate ?? this.invoiceDate,
    items: items ?? this.items,
    returnedItems: returnedItems ?? this.returnedItems,
    itemsTotalCents: itemsTotalCents ?? this.itemsTotalCents,
    returnedTotalCents: returnedTotalCents ?? this.returnedTotalCents,
    grossTotalCents: grossTotalCents ?? this.grossTotalCents,
    discountCents: discountCents ?? this.discountCents,
    finalTotalCents: finalTotalCents ?? this.finalTotalCents,
    paymentMethod: paymentMethod != null ? paymentMethod() : this.paymentMethod,
    clientId: clientId != null ? clientId() : this.clientId,
    clientName: clientName != null ? clientName() : this.clientName,
    clientPhone: clientPhone != null ? clientPhone() : this.clientPhone,
    supplier: supplier != null ? supplier() : this.supplier,
    notes: notes != null ? notes() : this.notes,
    createdAt: createdAt ?? this.createdAt,
    voidedAt: voidedAt != null ? voidedAt() : this.voidedAt,
    voidReason: voidReason != null ? voidReason() : this.voidReason,
  );
}

List<ShopInvoiceLineModel> _readLines(Object? raw) {
  if (raw is! List) return const [];
  return raw
      .whereType<Map>()
      .map(
        (item) => ShopInvoiceLineModel.fromMap(Map<String, dynamic>.from(item)),
      )
      .toList();
}

DateTime _readDate(Object? value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
}

DateTime? _readOptionalDate(Object? value) {
  if (value == null) return null;
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}
