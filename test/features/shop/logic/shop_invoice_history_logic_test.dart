import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/features/shop/logic/shop_invoice_history_logic.dart';

ShopInvoiceModel _invoice({
  required String id,
  ShopInvoiceType type = ShopInvoiceType.sale,
  ShopInvoiceStatus status = ShopInvoiceStatus.active,
  required DateTime invoiceDate,
  DateTime? createdAt,
  int finalTotalCents = 10000,
  String? clientName,
  String? clientPhone,
  String? supplier,
  List<ShopInvoiceLineModel> items = const [],
  List<ShopInvoiceLineModel> returnedItems = const [],
}) => ShopInvoiceModel(
  id: id,
  type: type,
  status: status,
  invoiceDate: invoiceDate,
  items: items,
  returnedItems: returnedItems,
  itemsTotalCents: finalTotalCents,
  grossTotalCents: finalTotalCents,
  finalTotalCents: finalTotalCents,
  clientName: clientName,
  clientPhone: clientPhone,
  supplier: supplier,
  createdAt: createdAt ?? invoiceDate,
);

ShopInvoiceLineModel _line({
  String productId = 'p1',
  String name = 'Vestido',
  String tagCode = 'ETQ-01',
}) => ShopInvoiceLineModel(
  productId: productId,
  name: name,
  tagCode: tagCode,
  size: 'M',
  color: 'Azul',
  quantity: 1,
  unitPriceCents: 10000,
  lineTotalCents: 10000,
);

void main() {
  // 2026-12-20 15:00 Curitiba
  final now = DateTime.utc(2026, 12, 20, 18, 0);

  group('summarizeActiveInvoices', () {
    test(
      'suma ventas y trocas con signo y separa devoluciones al proveedor',
      () {
        final summary = summarizeActiveInvoices([
          _invoice(
            id: '1',
            type: ShopInvoiceType.sale,
            invoiceDate: now,
            finalTotalCents: 10000,
          ),
          _invoice(
            id: '2',
            type: ShopInvoiceType.sale,
            invoiceDate: now,
            finalTotalCents: 5000,
          ),
          _invoice(
            id: '3',
            type: ShopInvoiceType.exchange,
            invoiceDate: now,
            finalTotalCents: -2000,
          ),
          _invoice(
            id: '4',
            type: ShopInvoiceType.supplierReturn,
            invoiceDate: now,
            finalTotalCents: 4000,
          ),
          _invoice(
            id: '5',
            type: ShopInvoiceType.sale,
            status: ShopInvoiceStatus.voided,
            invoiceDate: now,
            finalTotalCents: 8000,
          ),
        ]);

        expect(summary.activeCount, 4);
        expect(summary.netSalesAndExchangesCents, 13000);
        expect(summary.supplierReturnsCents, 4000);
        expect(summary.supplierReturnsCount, 1);
      },
    );
  });

  group('filterAndSortShopInvoices', () {
    final invoices = [
      _invoice(
        id: 'sale-this-month',
        type: ShopInvoiceType.sale,
        invoiceDate: DateTime.utc(2026, 12, 10, 15, 0),
        createdAt: DateTime.utc(2026, 12, 10, 15, 0),
        clientName: 'María José',
        clientPhone: '41999990001',
        items: [_line(name: 'Blusa Verano', tagCode: 'ETQ-05')],
      ),
      _invoice(
        id: 'exchange-last-30',
        type: ShopInvoiceType.exchange,
        invoiceDate: DateTime.utc(
          2026,
          11,
          21,
          3,
          0,
        ), // 21 nov 00:00 Curitiba (hoy - 29 dias)
        createdAt: DateTime.utc(2026, 11, 21, 3, 0),
        clientName: 'Ana',
        returnedItems: [_line(name: 'Falda', tagCode: 'ETQ-99')],
      ),
      _invoice(
        id: 'supplier-prev-month',
        type: ShopInvoiceType.supplierReturn,
        invoiceDate: DateTime.utc(2026, 11, 5, 15, 0),
        supplier: 'Moda Sul',
        items: [_line(name: 'Camisa', tagCode: 'ETQ-12')],
      ),
      _invoice(
        id: 'voided-same-day-newer',
        type: ShopInvoiceType.sale,
        status: ShopInvoiceStatus.voided,
        invoiceDate: DateTime.utc(2026, 12, 10, 15, 0),
        createdAt: DateTime.utc(2026, 12, 10, 16, 0),
        clientName: 'Carla',
      ),
    ];

    test('por defecto filtra activas y ordena por fecha descendente', () {
      final result = filterAndSortShopInvoices(
        invoices,
        const ShopInvoiceHistoryFilter(),
        now,
      );
      expect(result.map((e) => e.id).toList(), [
        'sale-this-month',
        'exchange-last-30',
        'supplier-prev-month',
      ]);
    });

    test('filtra por estado all y desempata por createdAt descendente', () {
      final result = filterAndSortShopInvoices(
        invoices,
        const ShopInvoiceHistoryFilter(status: ShopInvoiceStatusFilter.all),
        now,
      );
      expect(result.first.id, 'voided-same-day-newer');
      expect(result[1].id, 'sale-this-month');
    });

    test('filtra por periodo thisMonth, previousMonth y last30Days en hora del salon', () {
      final thisMonth = filterAndSortShopInvoices(
        invoices,
        const ShopInvoiceHistoryFilter(
          period: ShopInvoicePeriodFilter.thisMonth,
        ),
        now,
      );
      expect(thisMonth.map((e) => e.id).toList(), ['sale-this-month']);

      final prevMonth = filterAndSortShopInvoices(
        invoices,
        const ShopInvoiceHistoryFilter(
          period: ShopInvoicePeriodFilter.previousMonth,
        ),
        now,
      );
      expect(prevMonth.map((e) => e.id).toList(), [
        'exchange-last-30',
        'supplier-prev-month',
      ]);

      final last30 = filterAndSortShopInvoices(
        invoices,
        const ShopInvoiceHistoryFilter(
          period: ShopInvoicePeriodFilter.last30Days,
        ),
        now,
      );
      expect(last30.map((e) => e.id).toList(), [
        'sale-this-month',
        'exchange-last-30',
      ]);
    });

    test(
      'busca sin acentos ni mayusculas en clienta, proveedor, prenda y codigo',
      () {
        expect(
          filterAndSortShopInvoices(
            invoices,
            const ShopInvoiceHistoryFilter(query: 'maria'),
            now,
          ).map((e) => e.id),
          ['sale-this-month'],
        );
        expect(
          filterAndSortShopInvoices(
            invoices,
            const ShopInvoiceHistoryFilter(query: 'etq-05'),
            now,
          ).map((e) => e.id),
          ['sale-this-month'],
        );
        expect(
          filterAndSortShopInvoices(
            invoices,
            const ShopInvoiceHistoryFilter(query: 'falda'),
            now,
          ).map((e) => e.id),
          ['exchange-last-30'],
        );
        expect(
          filterAndSortShopInvoices(
            invoices,
            const ShopInvoiceHistoryFilter(query: 'moda sul'),
            now,
          ).map((e) => e.id),
          ['supplier-prev-month'],
        );
      },
    );
  });

  test('formatSignedPrice formatea reales con y sin signo', () {
    expect(formatSignedPrice(0), 'R\$ 0');
    expect(formatSignedPrice(13050), 'R\$ 130,50');
    expect(formatSignedPrice(-2000), '-R\$ 20');
  });
}
