import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/repositories/shop_invoice_functions.dart';
import 'package:shaddai/data/repositories/shop_invoice_rejection.dart';
import 'package:shaddai/features/shop/logic/shop_invoice_rules.dart';

Map<String, Object?> _readFixture() =>
    jsonDecode(File('test/fixtures/shop_invoice_cases.json').readAsStringSync())
        as Map<String, Object?>;

ShopProductModel _productFromJson(Map<String, Object?> raw) => ShopProductModel(
  id: raw['id']! as String,
  name: raw['name']! as String,
  tagCode: raw['tagCode']! as String,
  priceCents: raw['priceCents']! as int,
  costCents: raw['costCents'] as int?,
  size: raw['size']! as String,
  color: raw['color']! as String,
  gender: ShopGender.female,
  category: 'Ropa',
  stock: raw['stock']! as int,
  isActive: raw['isActive']! as bool,
  createdAt: DateTime.utc(2026, 12, 1),
  updatedAt: DateTime.utc(2026, 12, 1),
);

String _rejectionWire(ShopInvoiceRejection rejection) => switch (rejection) {
  ShopInvoiceRejection.notAllowed => 'not_allowed',
  ShopInvoiceRejection.invalid => 'invalid',
  ShopInvoiceRejection.productNotFound => 'product_not_found',
  ShopInvoiceRejection.productInactive => 'product_inactive',
  ShopInvoiceRejection.insufficientStock => 'insufficient_stock',
  ShopInvoiceRejection.stockOverflow => 'stock_overflow',
  ShopInvoiceRejection.duplicateTagCode => 'duplicate_tag_code',
  ShopInvoiceRejection.alreadyExists => 'already_exists',
  ShopInvoiceRejection.notFound => 'not_found',
  ShopInvoiceRejection.alreadyVoided => 'already_voided',
  ShopInvoiceRejection.failed => 'failed',
};

void main() {
  final fixture = _readFixture();

  group('totales compartidos (Dart)', () {
    for (final raw
        in (fixture['totals']! as List).cast<Map<String, Object?>>()) {
      test(raw['name']! as String, () {
        final type = ShopInvoiceType.fromWire(raw['type'])!;
        final items = [
          for (final l in (raw['items']! as List).cast<Map<String, Object?>>())
            ShopInvoiceLineCalc(
              quantity: l['quantity']! as int,
              unitPriceCents: l['unitPriceCents']! as int,
            ),
        ];
        final returned = [
          for (final l
              in (raw['returnedItems']! as List).cast<Map<String, Object?>>())
            ShopInvoiceLineCalc(
              quantity: l['quantity']! as int,
              unitPriceCents: l['unitPriceCents']! as int,
            ),
        ];
        final totals = computeShopInvoiceTotals(
          type: type,
          items: items,
          returnedItems: returned,
          discountCents: raw['discountCents']! as int,
        );
        final expected = raw['expected']! as Map<String, Object?>;
        expect(totals.itemsTotalCents, expected['itemsTotalCents']);
        expect(totals.returnedTotalCents, expected['returnedTotalCents']);
        expect(totals.grossTotalCents, expected['grossTotalCents']);
        expect(totals.discountCents, expected['discountCents']);
        expect(totals.finalTotalCents, expected['finalTotalCents']);
        expect(totals.requiresPaymentMethod, expected['requiresPaymentMethod']);
        expect(totals.exchangeDirection?.name, expected['exchangeDirection']);
      });
    }
  });

  group('fechas compartidas (Dart)', () {
    for (final raw
        in (fixture['dates']! as List).cast<Map<String, Object?>>()) {
      test(raw['name']! as String, () {
        final candidate = DateTime.parse(raw['candidate']! as String);
        final now = DateTime.parse(raw['now']! as String);
        final isFuture = isFutureSalonDay(candidate, now);
        expect(isFuture, raw['isFuture']);
        if (!isFuture) {
          expect(
            resolveInvoiceDate(candidate, now).toUtc().toIso8601String(),
            raw['resolved'],
          );
        }
      });
    }
  });

  group('creacion atomica compartida (Dart)', () {
    for (final raw
        in (fixture['create']! as List).cast<Map<String, Object?>>()) {
      test(raw['name']! as String, () {
        final now = DateTime.parse(raw['now']! as String);
        final products = {
          for (final p
              in (raw['products']! as List).cast<Map<String, Object?>>())
            p['id']! as String: _productFromJson(p),
        };
        final req = raw['request']! as Map<String, Object?>;
        final itemsCount = req['itemsCount'] as int?;
        final items = itemsCount != null
            ? List.generate(
                itemsCount,
                (i) => ShopInvoiceLineInput(productId: 'p$i', quantity: 1),
              )
            : [
                for (final l
                    in (req['items']! as List).cast<Map<String, Object?>>())
                  ShopInvoiceLineInput(
                    productId: l['productId']! as String,
                    quantity: l['quantity']! as int,
                    unitPriceCents: l['unitPriceCents'] as int?,
                  ),
              ];
        final returned = [
          for (final l
              in (req['returnedItems']! as List).cast<Map<String, Object?>>())
            ShopInvoiceLineInput(
              productId: l['productId']! as String,
              quantity: l['quantity']! as int,
            ),
        ];

        final evaluation = evaluateInvoiceCreation(
          request: ShopInvoiceCreateRequest(
            id: req['id']! as String,
            type: ShopInvoiceType.fromWire(req['type'])!,
            invoiceDate: DateTime.parse(req['invoiceDate']! as String),
            items: items,
            returnedItems: returned,
            discountCents: req['discountCents']! as int,
            paymentMethod: ShopPaymentMethod.fromWire(req['paymentMethod']),
            clientId: req['clientId'] as String?,
            clientName: req['clientName'] as String?,
            clientPhone: req['clientPhone'] as String?,
            supplier: req['supplier'] as String?,
            notes: req['notes'] as String?,
          ),
          productsById: products,
          now: now,
        );

        final verdict = raw['verdict']! as String;
        if (verdict == 'ok') {
          expect(evaluation.isOk, isTrue);
          final expectedStocks = raw['expectedStocks']! as Map<String, Object?>;
          for (final entry in expectedStocks.entries) {
            expect(evaluation.productUpdates[entry.key]?.stock, entry.value);
          }
          final expectedReactivated =
              (raw['expectedReactivated'] as List?)?.cast<String>() ?? const [];
          for (final id in expectedReactivated) {
            expect(evaluation.productUpdates[id]?.reactivate, isTrue);
          }
          expect(
            evaluation.invoice!.finalTotalCents,
            raw['expectedFinalCents'],
          );
        } else {
          expect(evaluation.isOk, isFalse);
          expect(_rejectionWire(evaluation.rejection!), verdict);
          if (raw.containsKey('errorProductId')) {
            expect(evaluation.productId, raw['errorProductId']);
          }
        }
      });
    }
  });

  group('anulacion atomica compartida (Dart)', () {
    for (final raw in (fixture['void']! as List).cast<Map<String, Object?>>()) {
      test(raw['name']! as String, () {
        final now = DateTime.parse(raw['now']! as String);
        final products = {
          for (final p
              in (raw['products']! as List).cast<Map<String, Object?>>())
            p['id']! as String: _productFromJson(p),
        };
        final invRaw = raw['invoice']! as Map<String, Object?>;
        final invoice = ShopInvoiceModel(
          id: invRaw['id']! as String,
          type: ShopInvoiceType.fromWire(invRaw['type'])!,
          status: ShopInvoiceStatus.fromWire(invRaw['status'])!,
          invoiceDate: now,
          items: [
            for (final l
                in (invRaw['items']! as List).cast<Map<String, Object?>>())
              ShopInvoiceLineModel(
                productId: l['productId']! as String,
                name: 'Prod',
                tagCode: 'ETQ',
                size: 'M',
                color: 'Azul',
                quantity: l['quantity']! as int,
                unitPriceCents: l['unitPriceCents']! as int,
                lineTotalCents:
                    (l['quantity']! as int) * (l['unitPriceCents']! as int),
              ),
          ],
          returnedItems: [
            for (final l
                in (invRaw['returnedItems']! as List)
                    .cast<Map<String, Object?>>())
              ShopInvoiceLineModel(
                productId: l['productId']! as String,
                name: 'Prod',
                tagCode: 'ETQ',
                size: 'M',
                color: 'Azul',
                quantity: l['quantity']! as int,
                unitPriceCents: l['unitPriceCents']! as int,
                lineTotalCents:
                    (l['quantity']! as int) * (l['unitPriceCents']! as int),
              ),
          ],
          itemsTotalCents: 0,
          grossTotalCents: 0,
          finalTotalCents: 0,
          createdAt: now,
        );

        final evaluation = evaluateInvoiceVoid(
          invoice: invoice,
          productsById: products,
          reason: raw['reason'] as String?,
          now: now,
        );

        final verdict = raw['verdict']! as String;
        if (verdict == 'ok') {
          expect(evaluation.isOk, isTrue);
          final expectedStocks = raw['expectedStocks']! as Map<String, Object?>;
          for (final entry in expectedStocks.entries) {
            expect(evaluation.productUpdates[entry.key], entry.value);
          }
        } else {
          expect(evaluation.isOk, isFalse);
          expect(_rejectionWire(evaluation.rejection!), verdict);
          if (raw.containsKey('errorProductId')) {
            expect(evaluation.productId, raw['errorProductId']);
          }
        }
      });
    }
  });
}
