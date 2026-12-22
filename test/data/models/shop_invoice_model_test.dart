import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';

void main() {
  group('Enums de ShopInvoice', () {
    test('ShopInvoiceType.fromWire y wireValue', () {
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
      expect(ShopInvoiceType.fromWire(null), isNull);
    });

    test('ShopInvoiceStatus.fromWire', () {
      expect(ShopInvoiceStatus.fromWire('active'), ShopInvoiceStatus.active);
      expect(ShopInvoiceStatus.fromWire('voided'), ShopInvoiceStatus.voided);
      expect(ShopInvoiceStatus.fromWire('other'), isNull);
      expect(ShopInvoiceStatus.fromWire(null), isNull);
    });

    test('ShopPaymentMethod.fromWire y wireValue', () {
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
      expect(ShopPaymentMethod.fromWire(null), isNull);
    });
  });

  group('ShopInvoiceLineModel', () {
    test('toMap y fromMap conservan todos los campos', () {
      const line = ShopInvoiceLineModel(
        productId: 'p1',
        name: 'Vestido Lino',
        tagCode: 'AB-12',
        size: 'M',
        color: 'Beige',
        quantity: 2,
        unitPriceCents: 18990,
        lineTotalCents: 37980,
      );

      final map = line.toMap();
      expect(map, {
        'productId': 'p1',
        'name': 'Vestido Lino',
        'tagCode': 'AB-12',
        'size': 'M',
        'color': 'Beige',
        'quantity': 2,
        'unitPriceCents': 18990,
        'lineTotalCents': 37980,
      });

      final parsed = ShopInvoiceLineModel.fromMap(map);
      expect(parsed.productId, 'p1');
      expect(parsed.name, 'Vestido Lino');
      expect(parsed.tagCode, 'AB-12');
      expect(parsed.size, 'M');
      expect(parsed.color, 'Beige');
      expect(parsed.quantity, 2);
      expect(parsed.unitPriceCents, 18990);
      expect(parsed.lineTotalCents, 37980);
    });
  });

  group('ShopInvoiceModel', () {
    final invoiceDate = DateTime.utc(2026, 12, 20, 15, 0);
    final createdAt = DateTime.utc(2026, 12, 20, 15, 5);
    final voidedAt = DateTime.utc(2026, 12, 20, 16, 0);

    const itemLine = ShopInvoiceLineModel(
      productId: 'p1',
      name: 'Vestido Lino',
      tagCode: 'AB-12',
      size: 'M',
      color: 'Beige',
      quantity: 1,
      unitPriceCents: 18990,
      lineTotalCents: 18990,
    );

    const returnedLine = ShopInvoiceLineModel(
      productId: 'p2',
      name: 'Blusa Seda',
      tagCode: 'BS-01',
      size: 'P',
      color: 'Blanco',
      quantity: 1,
      unitPriceCents: 10000,
      lineTotalCents: 10000,
    );

    test('toMap y fromMap serializan y deserializan todos los campos', () {
      final invoice = ShopInvoiceModel(
        id: 'inv-1',
        type: ShopInvoiceType.exchange,
        status: ShopInvoiceStatus.voided,
        invoiceDate: invoiceDate,
        items: const [itemLine],
        returnedItems: const [returnedLine],
        itemsTotalCents: 18990,
        returnedTotalCents: 10000,
        grossTotalCents: 8990,
        discountCents: 990,
        finalTotalCents: 8000,
        paymentMethod: ShopPaymentMethod.pix,
        clientId: 'u1',
        clientName: 'Ana Paula',
        clientPhone: '+5541999999999',
        supplier: null,
        notes: 'Troca por talla',
        createdAt: createdAt,
        voidedAt: voidedAt,
        voidReason: 'Error de cobro',
      );

      expect(invoice.isActive, isFalse);
      expect(invoice.isVoided, isTrue);

      final map = invoice.toMap();
      expect(map['type'], 'exchange');
      expect(map['status'], 'voided');
      expect(map['paymentMethod'], 'pix');
      expect(map['itemsTotalCents'], 18990);
      expect(map['returnedTotalCents'], 10000);
      expect(map['grossTotalCents'], 8990);
      expect(map['discountCents'], 990);
      expect(map['finalTotalCents'], 8000);

      final parsed = ShopInvoiceModel.fromMap('inv-1', {
        ...map,
        'invoiceDate': Timestamp.fromDate(invoiceDate),
        'createdAt': Timestamp.fromDate(createdAt),
        'voidedAt': Timestamp.fromDate(voidedAt),
      });

      expect(parsed.id, 'inv-1');
      expect(parsed.type, ShopInvoiceType.exchange);
      expect(parsed.status, ShopInvoiceStatus.voided);
      expect(parsed.isVoided, isTrue);
      expect(parsed.invoiceDate.isAtSameMomentAs(invoiceDate), isTrue);
      expect(parsed.items, hasLength(1));
      expect(parsed.items.first.productId, 'p1');
      expect(parsed.returnedItems, hasLength(1));
      expect(parsed.returnedItems.first.productId, 'p2');
      expect(parsed.itemsTotalCents, 18990);
      expect(parsed.returnedTotalCents, 10000);
      expect(parsed.grossTotalCents, 8990);
      expect(parsed.discountCents, 990);
      expect(parsed.finalTotalCents, 8000);
      expect(parsed.paymentMethod, ShopPaymentMethod.pix);
      expect(parsed.clientId, 'u1');
      expect(parsed.clientName, 'Ana Paula');
      expect(parsed.clientPhone, '+5541999999999');
      expect(parsed.supplier, isNull);
      expect(parsed.notes, 'Troca por talla');
      expect(parsed.createdAt.isAtSameMomentAs(createdAt), isTrue);
      expect(parsed.voidedAt?.isAtSameMomentAs(voidedAt), isTrue);
      expect(parsed.voidReason, 'Error de cobro');
    });

    test('fromMap tolera opcionales ausentes y copyWith actualiza estado', () {
      final parsed = ShopInvoiceModel.fromMap('inv-2', {
        'type': 'sale',
        'invoiceDate': invoiceDate,
        'items': [itemLine.toMap()],
        'itemsTotalCents': 18990,
        'grossTotalCents': 18990,
        'finalTotalCents': 18990,
        'createdAt': createdAt,
      });

      expect(parsed.status, ShopInvoiceStatus.active);
      expect(parsed.isActive, isTrue);
      expect(parsed.returnedItems, isEmpty);
      expect(parsed.returnedTotalCents, 0);
      expect(parsed.discountCents, 0);
      expect(parsed.paymentMethod, isNull);
      expect(parsed.voidedAt, isNull);
      expect(parsed.voidReason, isNull);

      final voided = parsed.copyWith(
        status: ShopInvoiceStatus.voided,
        voidedAt: () => voidedAt,
        voidReason: () => 'Anulada',
      );
      expect(voided.isVoided, isTrue);
      expect(voided.voidedAt, voidedAt);
      expect(voided.voidReason, 'Anulada');
    });
  });
}
