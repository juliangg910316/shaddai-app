import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/features/shop/logic/shop_invoice_rules.dart';

ShopProductModel _product({
  String id = 'p1',
  String name = 'Vestido',
  String tagCode = 'ETQ-01',
  int priceCents = 10000,
  int? costCents = 4500,
  int stock = 5,
  bool isActive = true,
}) => ShopProductModel(
  id: id,
  name: name,
  tagCode: tagCode,
  priceCents: priceCents,
  costCents: costCents,
  size: 'M',
  color: 'Azul',
  gender: ShopGender.female,
  category: 'Vestidos',
  stock: stock,
  isActive: isActive,
  createdAt: DateTime.utc(2026, 12, 1),
  updatedAt: DateTime.utc(2026, 12, 1),
);

void main() {
  final now = DateTime.utc(2026, 12, 20, 18, 0); // 15:00 Curitiba

  group('computeShopInvoiceTotals', () {
    test('calcula venta con descuento y exige metodo de pago si > 0', () {
      final totals = computeShopInvoiceTotals(
        type: ShopInvoiceType.sale,
        items: const [ShopInvoiceLineCalc(quantity: 2, unitPriceCents: 10000)],
        discountCents: 2500,
      );
      expect(totals.itemsTotalCents, 20000);
      expect(totals.returnedTotalCents, 0);
      expect(totals.grossTotalCents, 20000);
      expect(totals.discountCents, 2500);
      expect(totals.finalTotalCents, 17500);
      expect(totals.requiresPaymentMethod, isTrue);
      expect(totals.exchangeDirection, isNull);
    });

    test('troca sin llevadas da saldo a favor y no exige pago', () {
      final totals = computeShopInvoiceTotals(
        type: ShopInvoiceType.exchange,
        items: const [],
        returnedItems: const [
          ShopInvoiceLineCalc(quantity: 1, unitPriceCents: 8000),
        ],
        discountCents: 500,
      );
      expect(totals.itemsTotalCents, 0);
      expect(totals.returnedTotalCents, 8000);
      expect(totals.grossTotalCents, -8000);
      expect(totals.discountCents, 0);
      expect(totals.finalTotalCents, -8000);
      expect(totals.requiresPaymentMethod, isFalse);
      expect(totals.exchangeDirection, ShopExchangeDirection.inClientFavor);
    });

    test('devolucion al proveedor nunca exige metodo de pago', () {
      final totals = computeShopInvoiceTotals(
        type: ShopInvoiceType.supplierReturn,
        items: const [ShopInvoiceLineCalc(quantity: 1, unitPriceCents: 4500)],
      );
      expect(totals.finalTotalCents, 4500);
      expect(totals.requiresPaymentMethod, isFalse);
      expect(totals.exchangeDirection, isNull);
    });
  });

  group('fechas en hora del salon', () {
    test('detecta dia futuro en Curitiba respecto a UTC', () {
      final utcLate = DateTime.utc(
        2026,
        12,
        21,
        2,
        0,
      ); // 23:00 del 20 en Curitiba
      final nextCuritibaDay = DateTime.utc(
        2026,
        12,
        21,
        3,
        0,
      ); // 00:00 del 21 en Curitiba
      expect(
        isFutureSalonDay(utcLate, DateTime.utc(2026, 12, 20, 18, 0)),
        isFalse,
      );
      expect(isFutureSalonDay(nextCuritibaDay, utcLate), isTrue);
    });

    test('resolveInvoiceDate conserva hora si es hoy y usa 00:00 Curitiba si es pasado', () {
      expect(resolveInvoiceDate(DateTime.utc(2026, 12, 20, 5, 0), now), now);
      expect(
        resolveInvoiceDate(DateTime.utc(2026, 12, 19, 15, 0), now),
        DateTime.utc(2026, 12, 19, 3, 0),
      );
    });

    test('trata DateTime local a medianoche (showDatePicker) como dia calendario sin retroceder en TZ=UTC', () {
      // 2026-12-20 15:00 Curitiba (18:00 UTC)
      final localToday = DateTime(2026, 12, 20);
      final localPast = DateTime(2026, 12, 19);
      final localTomorrow = DateTime(2026, 12, 21);

      expect(isFutureSalonDay(localToday, now), isFalse);
      expect(isFutureSalonDay(localPast, now), isFalse);
      expect(isFutureSalonDay(localTomorrow, now), isTrue);

      expect(resolveInvoiceDate(localToday, now), now);
      expect(
        resolveInvoiceDate(localPast, now),
        DateTime.utc(2026, 12, 19, 3, 0),
      );
    });
  });

  group('validateShopInvoiceForm', () {
    test('acepta venta valida con coma o punto en descuento', () {
      final p1 = _product(id: 'p1', priceCents: 10000, stock: 5);
      final result = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.sale,
          invoiceDate: now,
          items: const [ShopInvoiceFormLineInput(productId: 'p1', quantity: 2)],
          discountText: '20,50',
          paymentMethod: ShopPaymentMethod.pix,
          clientName: ' Maria ',
          clientPhone: ' 41999990000 ',
          notes: ' Nota interna ',
        ),
        products: [p1],
        now: now,
      );
      expect(result.isValid, isTrue);
      expect(result.data!.discountCents, 2050);
      expect(result.data!.totals.finalTotalCents, 17950);
      expect(result.data!.clientName, 'Maria');
      expect(result.data!.clientPhone, '41999990000');
      expect(result.data!.notes, 'Nota interna');
    });

    test('permite venta con 100% descuento sin metodo de pago', () {
      final p1 = _product(id: 'p1', priceCents: 8000, stock: 2);
      final result = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.sale,
          invoiceDate: now,
          items: const [ShopInvoiceFormLineInput(productId: 'p1', quantity: 1)],
          discountText: '80.00',
        ),
        products: [p1],
        now: now,
      );
      expect(result.isValid, isTrue);
      expect(result.data!.paymentMethod, isNull);
    });

    test(
      'rechaza fecha futura, falta de prendas, descuento mayor y falta de pago',
      () {
        final p1 = _product(id: 'p1', priceCents: 5000, stock: 2);
        final emptyResult = validateShopInvoiceForm(
          ShopInvoiceFormInput(
            type: ShopInvoiceType.sale,
            invoiceDate: now.add(const Duration(days: 1)),
            discountText: '10,999',
          ),
          products: [p1],
          now: now,
        );
        expect(emptyResult.isValid, isFalse);
        expect(
          emptyResult.errors[ShopInvoiceField.invoiceDate],
          ShopInvoiceFieldError.futureDate,
        );
        expect(
          emptyResult.errors[ShopInvoiceField.items],
          ShopInvoiceFieldError.required,
        );
        expect(
          emptyResult.errors[ShopInvoiceField.discount],
          ShopInvoiceFieldError.invalidDiscount,
        );

        final missingPay = validateShopInvoiceForm(
          ShopInvoiceFormInput(
            type: ShopInvoiceType.sale,
            invoiceDate: now,
            items: const [
              ShopInvoiceFormLineInput(productId: 'p1', quantity: 1),
            ],
            discountText: '60,00',
          ),
          products: [p1],
          now: now,
        );
        expect(
          missingPay.errors[ShopInvoiceField.discount],
          ShopInvoiceFieldError.discountExceedsTotal,
        );
        expect(
          missingPay.errors[ShopInvoiceField.paymentMethod],
          ShopInvoiceFieldError.required,
        );
      },
    );

    test('rechaza mas de 50 lineas, producto duplicado y solape en troca', () {
      final products = [
        for (var i = 0; i < 51; i++)
          _product(id: 'p$i', tagCode: 'T$i', stock: 10),
      ];
      final tooMany = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.sale,
          invoiceDate: now,
          items: [
            for (var i = 0; i < 51; i++)
              ShopInvoiceFormLineInput(productId: 'p$i', quantity: 1),
          ],
          paymentMethod: ShopPaymentMethod.cash,
        ),
        products: products,
        now: now,
      );
      expect(
        tooMany.errors[ShopInvoiceField.items],
        ShopInvoiceFieldError.tooManyLines,
      );

      final overlap = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.exchange,
          invoiceDate: now,
          returnedItems: const [
            ShopInvoiceFormLineInput(productId: 'p0', quantity: 1),
          ],
          items: const [ShopInvoiceFormLineInput(productId: 'p0', quantity: 1)],
        ),
        products: products,
        now: now,
      );
      expect(
        overlap.errors[ShopInvoiceField.items],
        ShopInvoiceFieldError.productInBothLists,
      );
    });

    test(
      'en troca bloquea producto desactivado con codigo duplicado activo',
      () {
        final inactive = _product(
          id: 'p-old',
          tagCode: 'ETQ-50',
          stock: 0,
          isActive: false,
        );
        final activeConflict = _product(
          id: 'p-new',
          tagCode: 'etq-50',
          stock: 3,
          isActive: true,
        );
        final result = validateShopInvoiceForm(
          ShopInvoiceFormInput(
            type: ShopInvoiceType.exchange,
            invoiceDate: now,
            returnedItems: const [
              ShopInvoiceFormLineInput(productId: 'p-old', quantity: 1),
            ],
          ),
          products: [inactive, activeConflict],
          now: now,
        );
        expect(result.isValid, isFalse);
        expect(
          result.errors[ShopInvoiceField.returnedItems],
          ShopInvoiceFieldError.duplicateTagCode,
        );
        expect(result.duplicateTagProduct?.id, 'p-old');
      },
    );

    test('en devolucion al proveedor valida precios editables por linea incluso 0,00', () {
      final p1 = _product(id: 'p1', stock: 3);
      final p2 = _product(id: 'p2', tagCode: 'ETQ-02', stock: 2);
      final validZero = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.supplierReturn,
          invoiceDate: now,
          items: const [
            ShopInvoiceFormLineInput(
              productId: 'p1',
              quantity: 1,
              unitPriceText: '0,00',
            ),
            ShopInvoiceFormLineInput(
              productId: 'p2',
              quantity: 1,
              unitPriceText: '30.50',
            ),
          ],
          supplier: 'Proveedor X',
        ),
        products: [p1, p2],
        now: now,
      );
      expect(validZero.isValid, isTrue);
      expect(validZero.data!.totals.finalTotalCents, 3050);

      final invalidPrice = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.supplierReturn,
          invoiceDate: now,
          items: const [
            ShopInvoiceFormLineInput(
              productId: 'p1',
              quantity: 1,
              unitPriceText: '-5',
            ),
          ],
        ),
        products: [p1],
        now: now,
      );
      expect(invalidPrice.isValid, isFalse);
      expect(
        invalidPrice.linePriceErrors['p1'],
        ShopInvoiceFieldError.invalidPrice,
      );
    });

    test(
      'en devolucion al proveedor ignora y deja en null los datos de clienta',
      () {
        final p1 = _product(id: 'p1', stock: 3);
        final result = validateShopInvoiceForm(
          ShopInvoiceFormInput(
            type: ShopInvoiceType.supplierReturn,
            invoiceDate: now,
            items: const [
              ShopInvoiceFormLineInput(
                productId: 'p1',
                quantity: 1,
                unitPriceText: '45,00',
              ),
            ],
            clientId: 'client-123',
            clientName: 'Maria',
            clientPhone: '41999990000',
            supplier: 'Proveedor X',
          ),
          products: [p1],
          now: now,
        );
        expect(result.isValid, isTrue);
        expect(result.data!.clientId, isNull);
        expect(result.data!.clientName, isNull);
        expect(result.data!.clientPhone, isNull);
        expect(result.data!.supplier, 'Proveedor X');
      },
    );

    test('valida longitudes maximas de textos y motivo de anulacion', () {
      final p1 = _product(id: 'p1', stock: 2);
      final longTexts = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.sale,
          invoiceDate: now,
          items: const [ShopInvoiceFormLineInput(productId: 'p1', quantity: 1)],
          paymentMethod: ShopPaymentMethod.pix,
          clientName: 'a' * (shopInvoiceMaxClientNameLength + 1),
          clientPhone: '1' * (shopInvoiceMaxClientPhoneLength + 1),
          notes: 'n' * 501,
        ),
        products: [p1],
        now: now,
      );
      expect(
        longTexts.errors[ShopInvoiceField.clientName],
        ShopInvoiceFieldError.tooLong,
      );
      expect(
        longTexts.errors[ShopInvoiceField.clientPhone],
        ShopInvoiceFieldError.tooLong,
      );
      expect(
        longTexts.errors[ShopInvoiceField.notes],
        ShopInvoiceFieldError.tooLong,
      );

      expect(isValidVoidReason(null), isTrue);
      expect(isValidVoidReason('a' * shopInvoiceMaxVoidReasonLength), isTrue);
      expect(
        isValidVoidReason('a' * (shopInvoiceMaxVoidReasonLength + 1)),
        isFalse,
      );
    });
  });
}
