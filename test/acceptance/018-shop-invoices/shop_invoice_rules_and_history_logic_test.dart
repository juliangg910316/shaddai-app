// Spec 018 — Modelos, lógica pura de facturas, cálculos en céntimos, fechas en
// hora del salón, validaciones de formulario, búsqueda, filtros y resumen
// (CA-3, CA-5, CA-7 a CA-13, CA-16, CA-19 y casos límite).
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/features/shop/logic/shop_invoice_history_logic.dart';
import 'package:shaddai/features/shop/logic/shop_invoice_rules.dart';

/// Martes 10 de noviembre de 2026 a las 11:00 en Curitiba (14:00 UTC).
final _now = DateTime.utc(2026, 11, 10, 14, 0);

ShopProductModel _product({
  required String id,
  required String name,
  required String tagCode,
  int priceCents = 10000,
  int? costCents,
  String size = 'M',
  String color = 'Negro',
  ShopGender gender = ShopGender.female,
  String category = 'Blusas',
  int stock = 5,
  String? supplier,
  bool isActive = true,
  bool hasInvoices = false,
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
  isActive: isActive,
  hasInvoices: hasInvoices,
  createdAt: _now,
  updatedAt: _now,
);

ShopInvoiceLineModel _line({
  required String productId,
  required String name,
  required String tagCode,
  String size = 'M',
  String color = 'Negro',
  int quantity = 1,
  int unitPriceCents = 10000,
}) => ShopInvoiceLineModel(
  productId: productId,
  name: name,
  tagCode: tagCode,
  size: size,
  color: color,
  quantity: quantity,
  unitPriceCents: unitPriceCents,
  lineTotalCents: quantity * unitPriceCents,
);

ShopInvoiceModel _invoice({
  required String id,
  ShopInvoiceType type = ShopInvoiceType.sale,
  ShopInvoiceStatus status = ShopInvoiceStatus.active,
  DateTime? invoiceDate,
  List<ShopInvoiceLineModel>? items,
  List<ShopInvoiceLineModel> returnedItems = const [],
  int? itemsTotalCents,
  int? returnedTotalCents,
  int? grossTotalCents,
  int discountCents = 0,
  int? finalTotalCents,
  ShopPaymentMethod? paymentMethod = ShopPaymentMethod.pix,
  String? clientId,
  String? clientName,
  String? clientPhone,
  String? supplier,
  String? notes,
  DateTime? createdAt,
  DateTime? voidedAt,
  String? voidReason,
}) {
  final actualItems =
      items ?? [_line(productId: 'p1', name: 'Blusa Lino', tagCode: 'ETQ-01')];
  final computedItemsTotal =
      itemsTotalCents ??
      actualItems.fold<int>(0, (sum, line) => sum + line.lineTotalCents);
  final computedReturnedTotal =
      returnedTotalCents ??
      returnedItems.fold<int>(0, (sum, line) => sum + line.lineTotalCents);
  final computedGross =
      grossTotalCents ??
      (type == ShopInvoiceType.exchange
          ? computedItemsTotal - computedReturnedTotal
          : computedItemsTotal);
  final computedFinal = finalTotalCents ?? (computedGross - discountCents);

  return ShopInvoiceModel(
    id: id,
    type: type,
    status: status,
    invoiceDate: invoiceDate ?? _now,
    items: actualItems,
    returnedItems: returnedItems,
    itemsTotalCents: computedItemsTotal,
    returnedTotalCents: computedReturnedTotal,
    grossTotalCents: computedGross,
    discountCents: discountCents,
    finalTotalCents: computedFinal,
    paymentMethod: paymentMethod,
    clientId: clientId,
    clientName: clientName,
    clientPhone: clientPhone,
    supplier: supplier,
    notes: notes,
    createdAt: createdAt ?? _now,
    voidedAt: voidedAt,
    voidReason: voidReason,
  );
}

void main() {
  group('Modelos de facturas y protección de producto (spec 018)', () {
    test('CA-19 (RF-26): ShopProductModel expone hasInvoices con valor por '
        'defecto false, lo lee en fromMap y no lo escribe en toMap', () {
      final base = _product(id: 'p1', name: 'Blusa', tagCode: 'ETQ-01');
      expect(base.hasInvoices, isFalse);

      final withInvoices = base.copyWith(hasInvoices: true);
      expect(withInvoices.hasInvoices, isTrue);
      expect(withInvoices.toMap().containsKey('hasInvoices'), isFalse);

      final parsedTrue = ShopProductModel.fromMap('p1', {
        ...base.toMap(),
        'hasInvoices': true,
      });
      expect(parsedTrue.hasInvoices, isTrue);

      final parsedMissing = ShopProductModel.fromMap('p1', base.toMap());
      expect(parsedMissing.hasInvoices, isFalse);
    });

    test('ShopInvoiceType, ShopInvoiceStatus, ShopPaymentMethod y '
        'ShopInvoiceModel serializan y deserializan correctamente', () {
      expect(ShopInvoiceType.sale.wireValue, 'sale');
      expect(ShopInvoiceType.exchange.wireValue, 'exchange');
      expect(ShopInvoiceType.supplierReturn.wireValue, 'supplier_return');
      expect(ShopInvoiceType.fromWire('sale'), ShopInvoiceType.sale);
      expect(ShopInvoiceType.fromWire('exchange'), ShopInvoiceType.exchange);
      expect(
        ShopInvoiceType.fromWire('supplier_return'),
        ShopInvoiceType.supplierReturn,
      );
      expect(ShopInvoiceType.fromWire('unknown'), isNull);

      expect(ShopInvoiceStatus.fromWire('active'), ShopInvoiceStatus.active);
      expect(ShopInvoiceStatus.fromWire('voided'), ShopInvoiceStatus.voided);
      expect(ShopInvoiceStatus.fromWire('other'), isNull);

      expect(ShopPaymentMethod.pix.wireValue, 'pix');
      expect(ShopPaymentMethod.cash.wireValue, 'cash');
      expect(ShopPaymentMethod.debitCard.wireValue, 'debit_card');
      expect(ShopPaymentMethod.creditCard.wireValue, 'credit_card');
      expect(ShopPaymentMethod.fromWire('pix'), ShopPaymentMethod.pix);
      expect(ShopPaymentMethod.fromWire('cash'), ShopPaymentMethod.cash);
      expect(
        ShopPaymentMethod.fromWire('debit_card'),
        ShopPaymentMethod.debitCard,
      );
      expect(
        ShopPaymentMethod.fromWire('credit_card'),
        ShopPaymentMethod.creditCard,
      );
      expect(ShopPaymentMethod.fromWire('boleto'), isNull);

      final original = _invoice(
        id: 'inv-1',
        type: ShopInvoiceType.exchange,
        items: [
          _line(
            productId: 'p2',
            name: 'Vestido',
            tagCode: 'ETQ-02',
            quantity: 1,
            unitPriceCents: 12000,
          ),
        ],
        returnedItems: [
          _line(
            productId: 'p1',
            name: 'Blusa',
            tagCode: 'ETQ-01',
            quantity: 1,
            unitPriceCents: 8000,
          ),
        ],
        discountCents: 1000,
        paymentMethod: ShopPaymentMethod.creditCard,
        clientId: 'u1',
        clientName: 'Ana Herrera',
        clientPhone: '+55 41 99999-0000',
        notes: 'Troca por talla',
      );
      expect(original.isActive, isTrue);
      expect(original.isVoided, isFalse);

      final roundTrip = ShopInvoiceModel.fromMap(original.id, original.toMap());
      expect(roundTrip.id, original.id);
      expect(roundTrip.type, ShopInvoiceType.exchange);
      expect(roundTrip.status, ShopInvoiceStatus.active);
      expect(roundTrip.items.length, 1);
      expect(roundTrip.returnedItems.length, 1);
      expect(roundTrip.itemsTotalCents, 12000);
      expect(roundTrip.returnedTotalCents, 8000);
      expect(roundTrip.grossTotalCents, 4000);
      expect(roundTrip.discountCents, 1000);
      expect(roundTrip.finalTotalCents, 3000);
      expect(roundTrip.paymentMethod, ShopPaymentMethod.creditCard);
      expect(roundTrip.clientName, 'Ana Herrera');
      expect(roundTrip.notes, 'Troca por talla');

      final voided = original.copyWith(
        status: ShopInvoiceStatus.voided,
        voidedAt: () => _now.add(const Duration(hours: 2)),
        voidReason: () => 'Error de captura',
      );
      expect(voided.isActive, isFalse);
      expect(voided.isVoided, isTrue);
      expect(voided.voidReason, 'Error de captura');
    });
  });

  group(
    'Cálculo de totales en céntimos (CA-7, CA-9, CA-10, CA-11, CA-13, RNF-6)',
    () {
      test('CA-7 (RF-13, RNF-6): Venta calcula subtotal, descuento y precio '
          'final en céntimos exactos y exige método de pago si final > 0', () {
        final totals = computeShopInvoiceTotals(
          type: ShopInvoiceType.sale,
          items: const [
            ShopInvoiceLineCalc(quantity: 2, unitPriceCents: 10000),
          ],
          discountCents: 2000,
        );

        expect(totals.itemsTotalCents, 20000);
        expect(totals.returnedTotalCents, 0);
        expect(totals.grossTotalCents, 20000);
        expect(totals.discountCents, 2000);
        expect(totals.finalTotalCents, 18000);
        expect(totals.requiresPaymentMethod, isTrue);
        expect(totals.exchangeDirection, isNull);
      });

      test(
        'CA-9 (RF-13): Venta con 100 % de descuento deja precio final 0 y no '
        'exige método de pago',
        () {
          final totals = computeShopInvoiceTotals(
            type: ShopInvoiceType.sale,
            items: const [
              ShopInvoiceLineCalc(quantity: 1, unitPriceCents: 9990),
            ],
            discountCents: 9990,
          );

          expect(totals.finalTotalCents, 0);
          expect(totals.requiresPaymentMethod, isFalse);
          expect(totals.exchangeDirection, isNull);
        },
      );

      test('CA-10 (RF-14): Troca a cobrar con descuento calcula dirección '
          'toCollect y exige método de pago', () {
        final totals = computeShopInvoiceTotals(
          type: ShopInvoiceType.exchange,
          items: const [
            ShopInvoiceLineCalc(quantity: 1, unitPriceCents: 12000),
          ],
          returnedItems: const [
            ShopInvoiceLineCalc(quantity: 1, unitPriceCents: 8000),
          ],
          discountCents: 1000,
        );

        expect(totals.returnedTotalCents, 8000);
        expect(totals.itemsTotalCents, 12000);
        expect(totals.grossTotalCents, 4000);
        expect(totals.discountCents, 1000);
        expect(totals.finalTotalCents, 3000);
        expect(totals.requiresPaymentMethod, isTrue);
        expect(totals.exchangeDirection, ShopExchangeDirection.toCollect);
      });

      test('Caso límite (RF-14): Troca con descuento igual a la diferencia '
          'bruta queda sin diferencia (even) y no exige método de pago', () {
        final totals = computeShopInvoiceTotals(
          type: ShopInvoiceType.exchange,
          items: const [
            ShopInvoiceLineCalc(quantity: 1, unitPriceCents: 12000),
          ],
          returnedItems: const [
            ShopInvoiceLineCalc(quantity: 1, unitPriceCents: 8000),
          ],
          discountCents: 4000,
        );

        expect(totals.grossTotalCents, 4000);
        expect(totals.finalTotalCents, 0);
        expect(totals.requiresPaymentMethod, isFalse);
        expect(totals.exchangeDirection, ShopExchangeDirection.even);
      });

      test('CA-11 (RF-14): Troca sin prendas llevadas queda a favor de la '
          'clienta (negativo) y no exige método de pago', () {
        final totals = computeShopInvoiceTotals(
          type: ShopInvoiceType.exchange,
          items: const [],
          returnedItems: const [
            ShopInvoiceLineCalc(quantity: 1, unitPriceCents: 8000),
          ],
        );

        expect(totals.itemsTotalCents, 0);
        expect(totals.returnedTotalCents, 8000);
        expect(totals.grossTotalCents, -8000);
        expect(totals.finalTotalCents, -8000);
        expect(totals.requiresPaymentMethod, isFalse);
        expect(totals.exchangeDirection, ShopExchangeDirection.inClientFavor);
      });

      test(
        'CA-13 (RF-15): Devolución al proveedor nunca exige método de pago y '
        'soporta total R\$ 0,00',
        () {
          final totals = computeShopInvoiceTotals(
            type: ShopInvoiceType.supplierReturn,
            items: const [
              ShopInvoiceLineCalc(quantity: 1, unitPriceCents: 4500),
              ShopInvoiceLineCalc(quantity: 1, unitPriceCents: 0),
            ],
            discountCents: 500,
          );

          expect(totals.itemsTotalCents, 4500);
          expect(totals.finalTotalCents, 4000);
          expect(totals.requiresPaymentMethod, isFalse);
          expect(totals.exchangeDirection, isNull);
        },
      );
    },
  );

  group('Fechas en hora del salón Curitiba (CA-7, CA-8, RF-12)', () {
    test('CA-8 (RF-12): isFutureSalonDay distingue hoy, pasado y futuro según '
        'el calendario de Curitiba (UTC-3)', () {
      // 2026-11-11 01:30 UTC == 2026-11-10 22:30 en Curitiba (todavía día 10).
      final lateNightUtc = DateTime.utc(2026, 11, 11, 1, 30);

      expect(isFutureSalonDay(DateTime(2026, 11, 10), lateNightUtc), isFalse);
      expect(isFutureSalonDay(DateTime(2026, 11, 9), lateNightUtc), isFalse);
      expect(isFutureSalonDay(DateTime(2026, 11, 11), lateNightUtc), isTrue);
    });

    test('CA-7 (RF-12): resolveInvoiceDate conserva la hora actual del salón '
        'para hoy y fija una fecha válida en día pasado', () {
      final todayResolved = resolveInvoiceDate(DateTime(2026, 11, 10), _now);
      expect(todayResolved.toUtc(), _now);

      final pastResolved = resolveInvoiceDate(DateTime(2026, 10, 25), _now);
      expect(pastResolved.isBefore(_now), isTrue);
      // Convertido a Curitiba (UTC-3) corresponde al 25/10/2026.
      final pastCuritiba = pastResolved.toUtc().subtract(
        const Duration(hours: 3),
      );
      expect(pastCuritiba.year, 2026);
      expect(pastCuritiba.month, 10);
      expect(pastCuritiba.day, 25);
    });
  });

  group('Validación de formulario (CA-7 a CA-13, RF-12 a RF-16, RF-19)', () {
    final prodA = _product(
      id: 'pA',
      name: 'Blusa A',
      tagCode: 'ETQ-A',
      priceCents: 10000,
      costCents: 4500,
      stock: 5,
      supplier: 'Atelier Sul',
    );
    final prodB = _product(
      id: 'pB',
      name: 'Vestido B',
      tagCode: 'ETQ-B',
      priceCents: 12000,
      costCents: null,
      stock: 4,
    );
    final prodInactiveFree = _product(
      id: 'pD',
      name: 'Camisa D',
      tagCode: 'ETQ-50',
      priceCents: 8000,
      stock: 0,
      isActive: false,
    );
    final prodActiveSameTag = _product(
      id: 'pE',
      name: 'Otra E',
      tagCode: 'etq-50',
      priceCents: 9000,
      stock: 2,
      isActive: true,
    );

    test('CA-7 (RF-13): Venta válida produce ValidatedShopInvoiceData con '
        'totales y campos limpios', () {
      final result = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.sale,
          invoiceDate: DateTime(2026, 11, 5),
          items: const [ShopInvoiceFormLineInput(productId: 'pA', quantity: 2)],
          discountText: '20,00',
          paymentMethod: ShopPaymentMethod.pix,
          clientName: '  María López  ',
          clientPhone: ' +55 41 99999-1111 ',
          notes: '  Regalo  ',
        ),
        products: [prodA, prodB],
        now: _now,
      );

      expect(result.isValid, isTrue);
      expect(result.data, isNotNull);
      expect(result.data!.discountCents, 2000);
      expect(result.data!.totals.itemsTotalCents, 20000);
      expect(result.data!.totals.finalTotalCents, 18000);
      expect(result.data!.paymentMethod, ShopPaymentMethod.pix);
      expect(result.data!.clientName, 'María López');
      expect(result.data!.clientPhone, '+55 41 99999-1111');
      expect(result.data!.notes, 'Regalo');
    });

    test('CA-8 (RF-12, RF-16): rechaza fecha futura, sin prendas, descuento '
        'inválido/excesivo, falta de método de pago y exceso de stock', () {
      final futureDateRes = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.sale,
          invoiceDate: DateTime(2026, 11, 11),
          items: const [ShopInvoiceFormLineInput(productId: 'pA', quantity: 1)],
          paymentMethod: ShopPaymentMethod.cash,
        ),
        products: [prodA],
        now: _now,
      );
      expect(futureDateRes.isValid, isFalse);
      expect(
        futureDateRes.errors[ShopInvoiceField.invoiceDate],
        ShopInvoiceFieldError.futureDate,
      );

      final emptySale = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.sale,
          invoiceDate: DateTime(2026, 11, 10),
        ),
        products: [prodA],
        now: _now,
      );
      expect(emptySale.isValid, isFalse);
      expect(
        emptySale.errors[ShopInvoiceField.items],
        ShopInvoiceFieldError.required,
      );

      final badDiscountFormat = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.sale,
          invoiceDate: DateTime(2026, 11, 10),
          items: const [ShopInvoiceFormLineInput(productId: 'pA', quantity: 1)],
          discountText: '10,999',
          paymentMethod: ShopPaymentMethod.pix,
        ),
        products: [prodA],
        now: _now,
      );
      expect(badDiscountFormat.isValid, isFalse);
      expect(
        badDiscountFormat.errors[ShopInvoiceField.discount],
        ShopInvoiceFieldError.invalidDiscount,
      );

      final negativeDiscount = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.sale,
          invoiceDate: DateTime(2026, 11, 10),
          items: const [ShopInvoiceFormLineInput(productId: 'pA', quantity: 1)],
          discountText: '-5',
          paymentMethod: ShopPaymentMethod.pix,
        ),
        products: [prodA],
        now: _now,
      );
      expect(negativeDiscount.isValid, isFalse);
      expect(
        negativeDiscount.errors[ShopInvoiceField.discount],
        ShopInvoiceFieldError.invalidDiscount,
      );

      final excessiveDiscount = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.sale,
          invoiceDate: DateTime(2026, 11, 10),
          items: const [ShopInvoiceFormLineInput(productId: 'pA', quantity: 1)],
          discountText: '100,01',
          paymentMethod: ShopPaymentMethod.pix,
        ),
        products: [prodA],
        now: _now,
      );
      expect(excessiveDiscount.isValid, isFalse);
      expect(
        excessiveDiscount.errors[ShopInvoiceField.discount],
        ShopInvoiceFieldError.discountExceedsTotal,
      );

      final missingPayment = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.sale,
          invoiceDate: DateTime(2026, 11, 10),
          items: const [ShopInvoiceFormLineInput(productId: 'pA', quantity: 1)],
        ),
        products: [prodA],
        now: _now,
      );
      expect(missingPayment.isValid, isFalse);
      expect(
        missingPayment.errors[ShopInvoiceField.paymentMethod],
        ShopInvoiceFieldError.required,
      );

      final tooMuchStock = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.sale,
          invoiceDate: DateTime(2026, 11, 10),
          items: const [ShopInvoiceFormLineInput(productId: 'pA', quantity: 6)],
          paymentMethod: ShopPaymentMethod.pix,
        ),
        products: [prodA],
        now: _now,
      );
      expect(tooMuchStock.isValid, isFalse);
      expect(
        tooMuchStock.errors[ShopInvoiceField.items],
        ShopInvoiceFieldError.insufficientStock,
      );
    });

    test('CA-8 (RF-16): rechaza más de 50 líneas, duplicados, producto en '
        'ambas listas de troca, stockOverflow y textos demasiado largos', () {
      final manyProducts = [
        for (var i = 0; i < 51; i++)
          _product(id: 'p$i', name: 'P$i', tagCode: 'T-$i', stock: 5),
      ];
      final overLimit = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.sale,
          invoiceDate: DateTime(2026, 11, 10),
          items: [
            for (var i = 0; i < 51; i++)
              ShopInvoiceFormLineInput(productId: 'p$i', quantity: 1),
          ],
          paymentMethod: ShopPaymentMethod.pix,
        ),
        products: manyProducts,
        now: _now,
      );
      expect(overLimit.isValid, isFalse);
      expect(
        overLimit.errors[ShopInvoiceField.items],
        ShopInvoiceFieldError.tooManyLines,
      );

      final bothLists = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.exchange,
          invoiceDate: DateTime(2026, 11, 10),
          returnedItems: const [
            ShopInvoiceFormLineInput(productId: 'pA', quantity: 1),
          ],
          items: const [ShopInvoiceFormLineInput(productId: 'pA', quantity: 1)],
        ),
        products: [prodA],
        now: _now,
      );
      expect(bothLists.isValid, isFalse);
      expect(
        bothLists.errors.values,
        contains(ShopInvoiceFieldError.productInBothLists),
      );

      final nearMaxStock = _product(
        id: 'pMax',
        name: 'Stock Lleno',
        tagCode: 'ETQ-MAX',
        stock: 99999,
      );
      final overflow = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.exchange,
          invoiceDate: DateTime(2026, 11, 10),
          returnedItems: const [
            ShopInvoiceFormLineInput(productId: 'pMax', quantity: 1),
          ],
        ),
        products: [nearMaxStock],
        now: _now,
      );
      expect(overflow.isValid, isFalse);
      expect(
        overflow.errors[ShopInvoiceField.returnedItems],
        ShopInvoiceFieldError.stockOverflow,
      );

      final longTexts = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.supplierReturn,
          invoiceDate: DateTime(2026, 11, 10),
          items: const [
            ShopInvoiceFormLineInput(
              productId: 'pA',
              quantity: 1,
              unitPriceText: '45.00',
            ),
          ],
          clientName: 'A' * (shopInvoiceMaxClientNameLength + 1),
          clientPhone: '9' * (shopInvoiceMaxClientPhoneLength + 1),
          supplier: 'S' * 101,
          notes: 'N' * 501,
        ),
        products: [prodA],
        now: _now,
      );
      expect(longTexts.isValid, isFalse);
      expect(
        longTexts.errors[ShopInvoiceField.clientName],
        ShopInvoiceFieldError.tooLong,
      );
      expect(
        longTexts.errors[ShopInvoiceField.clientPhone],
        ShopInvoiceFieldError.tooLong,
      );
      expect(
        longTexts.errors[ShopInvoiceField.supplier],
        ShopInvoiceFieldError.tooLong,
      );
      expect(
        longTexts.errors[ShopInvoiceField.notes],
        ShopInvoiceFieldError.tooLong,
      );
    });

    test('CA-9 (RF-13): Venta con 100 % descuento es válida sin método de '
        'pago', () {
      final result = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.sale,
          invoiceDate: DateTime(2026, 11, 10),
          items: const [ShopInvoiceFormLineInput(productId: 'pA', quantity: 1)],
          discountText: '100.00',
        ),
        products: [prodA],
        now: _now,
      );

      expect(result.isValid, isTrue);
      expect(result.data!.totals.finalTotalCents, 0);
      expect(result.data!.paymentMethod, isNull);
    });

    test('CA-11 y CA-12 (RF-14, RF-19): Troca con producto desactivado '
        'acepta código libre y bloquea conflicto con otro producto activo', () {
      final okExchange = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.exchange,
          invoiceDate: DateTime(2026, 11, 10),
          returnedItems: const [
            ShopInvoiceFormLineInput(productId: 'pD', quantity: 1),
          ],
        ),
        products: [prodA, prodInactiveFree],
        now: _now,
      );
      expect(okExchange.isValid, isTrue);
      expect(okExchange.data!.totals.finalTotalCents, -8000);

      final conflictExchange = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.exchange,
          invoiceDate: DateTime(2026, 11, 10),
          returnedItems: const [
            ShopInvoiceFormLineInput(productId: 'pD', quantity: 1),
          ],
        ),
        products: [prodInactiveFree, prodActiveSameTag],
        now: _now,
      );
      expect(conflictExchange.isValid, isFalse);
      expect(
        conflictExchange.errors[ShopInvoiceField.returnedItems],
        ShopInvoiceFieldError.duplicateTagCode,
      );
      expect(conflictExchange.duplicateTagProduct?.id, 'pD');
    });

    test('CA-13 (RF-15): Devolución al proveedor valida precio unitario '
        'editable (>= 0 y <= 999.999,99) y permite R\$ 0,00', () {
      final okReturn = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.supplierReturn,
          invoiceDate: DateTime(2026, 11, 10),
          items: const [
            ShopInvoiceFormLineInput(
              productId: 'pA',
              quantity: 1,
              unitPriceText: '45,00',
            ),
            ShopInvoiceFormLineInput(
              productId: 'pB',
              quantity: 1,
              unitPriceText: '0,00',
            ),
          ],
          supplier: 'Atelier Sul',
          notes: 'Costura defectuosa',
        ),
        products: [prodA, prodB],
        now: _now,
      );
      expect(okReturn.isValid, isTrue);
      expect(okReturn.data!.totals.finalTotalCents, 4500);
      expect(okReturn.data!.items[0].unitPriceCents, 4500);
      expect(okReturn.data!.items[1].unitPriceCents, 0);

      final badPriceReturn = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.supplierReturn,
          invoiceDate: DateTime(2026, 11, 10),
          items: const [
            ShopInvoiceFormLineInput(
              productId: 'pA',
              quantity: 1,
              unitPriceText: '45,00',
            ),
            ShopInvoiceFormLineInput(
              productId: 'pB',
              quantity: 1,
              unitPriceText: '10,999',
            ),
          ],
        ),
        products: [prodA, prodB],
        now: _now,
      );
      expect(badPriceReturn.isValid, isFalse);
      expect(
        badPriceReturn.linePriceErrors['pB'],
        ShopInvoiceFieldError.invalidPrice,
      );
    });

    test('CA-16 (RF-22): isValidVoidReason acepta null/vacío/300 caracteres y '
        'rechaza > 300', () {
      expect(isValidVoidReason(null), isTrue);
      expect(isValidVoidReason(''), isTrue);
      expect(isValidVoidReason('A' * shopInvoiceMaxVoidReasonLength), isTrue);
      expect(
        isValidVoidReason('A' * (shopInvoiceMaxVoidReasonLength + 1)),
        isFalse,
      );
    });
  });

  group('Historial, búsqueda, filtros y resumen (CA-3, CA-5, RF-4, RF-7, RF-8)', () {
    final invSale1 = _invoice(
      id: 's1',
      type: ShopInvoiceType.sale,
      invoiceDate: DateTime.utc(2026, 11, 10, 13, 0),
      createdAt: DateTime.utc(2026, 11, 10, 13, 0),
      items: [
        _line(
          productId: 'p1',
          name: 'Blusa Algodón',
          tagCode: 'ETQ-05',
          unitPriceCents: 10000,
        ),
      ],
      clientName: 'María José',
      clientPhone: '+55 41 98888-7777',
    );
    final invSale2 = _invoice(
      id: 's2',
      type: ShopInvoiceType.sale,
      invoiceDate: DateTime.utc(2026, 11, 10, 13, 0),
      createdAt: DateTime.utc(
        2026,
        11,
        10,
        14,
        0,
      ), // mismo invoiceDate, más nueva
      items: [
        _line(
          productId: 'p2',
          name: 'Falda Midi',
          tagCode: 'ETQ-12',
          unitPriceCents: 5000,
        ),
      ],
      clientName: 'Lucía',
    );
    final invExchange = _invoice(
      id: 'e1',
      type: ShopInvoiceType.exchange,
      invoiceDate: DateTime.utc(
        2026,
        10,
        20,
        15,
        0,
      ), // mes anterior y dentro de 30 días
      createdAt: DateTime.utc(2026, 10, 20, 15, 0),
      items: const [],
      returnedItems: [
        _line(
          productId: 'p3',
          name: 'Camisa Lino',
          tagCode: 'ETQ-20',
          unitPriceCents: 2000,
        ),
      ],
      paymentMethod: null,
      clientName: 'Carla',
    );
    final invSupplier = _invoice(
      id: 'r1',
      type: ShopInvoiceType.supplierReturn,
      invoiceDate: DateTime.utc(
        2026,
        10,
        5,
        15,
        0,
      ), // mes anterior, fuera de últimos 30 días
      createdAt: DateTime.utc(2026, 10, 5, 15, 0),
      items: [
        _line(
          productId: 'p4',
          name: 'Abrigo Invierno',
          tagCode: 'ETQ-99',
          unitPriceCents: 4000,
        ),
      ],
      paymentMethod: null,
      supplier: 'Confecciones Paraná',
    );
    final invVoided = _invoice(
      id: 'v1',
      type: ShopInvoiceType.sale,
      status: ShopInvoiceStatus.voided,
      invoiceDate: DateTime.utc(2026, 11, 9, 15, 0),
      createdAt: DateTime.utc(2026, 11, 9, 15, 0),
      items: [
        _line(
          productId: 'p5',
          name: 'Vestido Rojo',
          tagCode: 'ETQ-77',
          unitPriceCents: 8000,
        ),
      ],
      voidedAt: DateTime.utc(2026, 11, 9, 16, 0),
    );

    final all = [invSale1, invSale2, invExchange, invSupplier, invVoided];

    test('CA-3 (RF-4): resume facturas activas separando ventas/trocas con '
        'signo y devoluciones al proveedor, y excluye anuladas', () {
      final activeFiltered = filterAndSortShopInvoices(
        all,
        const ShopInvoiceHistoryFilter(),
        _now,
      );
      expect(activeFiltered.map((i) => i.id), ['s2', 's1', 'e1', 'r1']);

      final summary = summarizeActiveInvoices(activeFiltered);
      expect(summary.activeCount, 4);
      expect(summary.netSalesAndExchangesCents, 13000); // 10000 + 5000 - 2000
      expect(summary.supplierReturnsCents, 4000);
      expect(summary.supplierReturnsCount, 1);

      // Aunque entren anuladas en la entrada (p. ej. filtro Todas o Anuladas),
      // summarizeActiveInvoices solo cuenta activas.
      final voidedOnly = filterAndSortShopInvoices(
        all,
        const ShopInvoiceHistoryFilter(status: ShopInvoiceStatusFilter.voided),
        _now,
      );
      expect(voidedOnly.map((i) => i.id), ['v1']);
      final voidedSummary = summarizeActiveInvoices(voidedOnly);
      expect(voidedSummary.activeCount, 0);
      expect(voidedSummary.netSalesAndExchangesCents, 0);
      expect(voidedSummary.supplierReturnsCents, 0);
      expect(voidedSummary.supplierReturnsCount, 0);
    });

    test('CA-5 (RF-7, RF-8): búsqueda sin acentos/mayúsculas y filtros '
        'combinados de tipo, estado y período en hora del salón', () {
      // Búsqueda por clienta sin acentos
      final byClient = filterAndSortShopInvoices(
        all,
        const ShopInvoiceHistoryFilter(query: 'maria'),
        _now,
      );
      expect(byClient.map((i) => i.id), ['s1']);

      // Búsqueda por código de etiqueta en minúsculas
      final byTag = filterAndSortShopInvoices(
        all,
        const ShopInvoiceHistoryFilter(query: 'etq-05'),
        _now,
      );
      expect(byTag.map((i) => i.id), ['s1']);

      // Búsqueda por proveedor sin acentos
      final bySupplier = filterAndSortShopInvoices(
        all,
        const ShopInvoiceHistoryFilter(query: 'parana'),
        _now,
      );
      expect(bySupplier.map((i) => i.id), ['r1']);

      // Búsqueda por WhatsApp
      final byPhone = filterAndSortShopInvoices(
        all,
        const ShopInvoiceHistoryFilter(query: '98888-7777'),
        _now,
      );
      expect(byPhone.map((i) => i.id), ['s1']);

      // Búsqueda por prenda en returnedItems
      final byReturnedGarment = filterAndSortShopInvoices(
        all,
        const ShopInvoiceHistoryFilter(query: 'camisa lino'),
        _now,
      );
      expect(byReturnedGarment.map((i) => i.id), ['e1']);

      // Período: este mes (noviembre 2026)
      final thisMonth = filterAndSortShopInvoices(
        all,
        const ShopInvoiceHistoryFilter(
          period: ShopInvoicePeriodFilter.thisMonth,
        ),
        _now,
      );
      expect(thisMonth.map((i) => i.id), ['s2', 's1']);

      // Período: mes anterior (octubre 2026)
      final prevMonth = filterAndSortShopInvoices(
        all,
        const ShopInvoiceHistoryFilter(
          period: ShopInvoicePeriodFilter.previousMonth,
        ),
        _now,
      );
      expect(prevMonth.map((i) => i.id), ['e1', 'r1']);

      // Período: últimos 30 días (hoy 10/11 − 29 días = 12/10 hasta 10/11)
      final last30 = filterAndSortShopInvoices(
        all,
        const ShopInvoiceHistoryFilter(
          period: ShopInvoicePeriodFilter.last30Days,
        ),
        _now,
      );
      expect(last30.map((i) => i.id), ['s2', 's1', 'e1']);

      // Combinación: estado todas + tipo venta + este mes
      final combined = filterAndSortShopInvoices(
        all,
        const ShopInvoiceHistoryFilter(
          status: ShopInvoiceStatusFilter.all,
          type: ShopInvoiceType.sale,
          period: ShopInvoicePeriodFilter.thisMonth,
        ),
        _now,
      );
      expect(combined.map((i) => i.id), ['s2', 's1', 'v1']);

      // copyWith limpia type con () => null y hasActiveFilters refleja estado
      const defaultFilter = ShopInvoiceHistoryFilter();
      expect(defaultFilter.hasActiveFilters, isFalse);
      final withType = defaultFilter.copyWith(
        type: () => ShopInvoiceType.exchange,
      );
      expect(withType.hasActiveFilters, isTrue);
      final cleared = withType.copyWith(type: () => null);
      expect(cleared.type, isNull);
      expect(cleared.hasActiveFilters, isFalse);
    });
  });
}
