import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/repositories/shop_invoice_functions.dart';
import 'package:shaddai/data/repositories/shop_product_repository.dart';
import 'package:shaddai/features/shop/providers/shop_invoice_provider.dart';
import 'package:shaddai/features/shop/providers/shop_provider.dart';

import '../../helpers/fake_shop.dart';
import '../../helpers/fake_shop_invoices.dart';

void main() {
  final now = DateTime.utc(2026, 12, 20, 15, 0);

  ShopProductModel product({
    String id = 'p1',
    int stock = 5,
    bool hasInvoices = false,
  }) => ShopProductModel(
    id: id,
    name: 'Vestido Lino',
    tagCode: 'AB-12',
    priceCents: 15000,
    size: 'M',
    color: 'Beige',
    gender: ShopGender.female,
    category: 'Vestidos',
    stock: stock,
    hasInvoices: hasInvoices,
    createdAt: now,
    updatedAt: now,
  );

  ShopInvoiceModel invoice({String id = 'inv-1'}) => ShopInvoiceModel(
    id: id,
    type: ShopInvoiceType.sale,
    invoiceDate: now,
    items: const [
      ShopInvoiceLineModel(
        productId: 'p1',
        name: 'Vestido Lino',
        tagCode: 'AB-12',
        size: 'M',
        color: 'Beige',
        quantity: 1,
        unitPriceCents: 15000,
        lineTotalCents: 15000,
      ),
    ],
    itemsTotalCents: 15000,
    grossTotalCents: 15000,
    finalTotalCents: 15000,
    paymentMethod: ShopPaymentMethod.pix,
    createdAt: now,
  );

  group('FakeShopProductRepository con hasInvoices', () {
    test(
      'delete lanza ShopProductInUseException si hasInvoices es true',
      () async {
        final repo = FakeShopProductRepository(
          initial: [product(id: 'p1', hasInvoices: true)],
        );

        await expectLater(
          () => repo.delete('p1'),
          throwsA(isA<ShopProductInUseException>()),
        );
        expect(repo.currentProducts, hasLength(1));
      },
    );

    test('delete elimina el producto si hasInvoices es false', () async {
      final repo = FakeShopProductRepository(
        initial: [product(id: 'p1', hasInvoices: false)],
      );

      await repo.delete('p1');
      expect(repo.currentProducts, isEmpty);
    });

    test(
      'applyServerProductUpdate actualiza stock, isActive y hasInvoices',
      () async {
        final repo = FakeShopProductRepository(
          initial: [product(id: 'p1', stock: 5, hasInvoices: false)],
        );

        repo.applyServerProductUpdate(
          'p1',
          stock: 3,
          hasInvoices: true,
          updatedAt: now,
        );

        final updated = await repo.fetchById('p1');
        expect(updated?.stock, 3);
        expect(updated?.hasInvoices, isTrue);
      },
    );
  });

  group('FakeShopInvoiceRepository y FakeShopInvoiceFunctions', () {
    test(
      'watchAll, watchById, fetchById y upsert funcionan en memoria',
      () async {
        final repo = FakeShopInvoiceRepository();
        expect(await repo.fetchById('inv-1'), isNull);

        final inv = invoice();
        repo.upsert(inv);

        expect((await repo.fetchById('inv-1'))?.id, 'inv-1');
        expect(await repo.watchAll().first, hasLength(1));
        expect((await repo.watchById('inv-1').first)?.id, 'inv-1');
      },
    );

    test('FakeShopInvoiceFunctions registra llamadas y respeta resultado configurado', () async {
      final container = ProviderContainer(
        overrides: [
          shopProductRepositoryProvider.overrideWithValue(
            FakeShopProductRepository(initial: [product()]),
          ),
          shopInvoiceRepositoryProvider.overrideWithValue(
            FakeShopInvoiceRepository(),
          ),
          shopInvoiceFunctionsProvider.overrideWith(
            FakeShopInvoiceFunctions.linked,
          ),
        ],
      );
      addTearDown(container.dispose);

      final fn = container.read(
        shopInvoiceFunctionsProvider,
      ) as FakeShopInvoiceFunctions;
      fn.createResult = const ShopInvoiceWriteResult.rejected(
        ShopInvoiceRejection.insufficientStock,
        productId: 'p1',
        productName: 'Vestido Lino',
        availableStock: 0,
      );

      final res = await fn.createInvoice(
        ShopInvoiceCreateRequest(
          id: 'inv-1',
          type: ShopInvoiceType.sale,
          invoiceDate: now,
          items: const [ShopInvoiceLineInput(productId: 'p1', quantity: 1)],
          paymentMethod: ShopPaymentMethod.pix,
        ),
      );

      expect(res.isOk, isFalse);
      expect(res.rejection, ShopInvoiceRejection.insufficientStock);
      expect(fn.createdCalls, hasLength(1));
    });

    test('FakeShopInvoiceFunctions.linked ejecuta creación y anulación atómica sobre los fakes', () async {
      final productsRepo = FakeShopProductRepository(
        initial: [
          product(id: 'p1', stock: 5, hasInvoices: false),
          product(
            id: 'p2',
            stock: 0,
            hasInvoices: false,
          ).copyWith(isActive: false, tagCode: 'CD-99'),
        ],
      );
      final invoicesRepo = FakeShopInvoiceRepository();
      final container = ProviderContainer(
        overrides: [
          shopProductRepositoryProvider.overrideWithValue(productsRepo),
          shopInvoiceRepositoryProvider.overrideWithValue(invoicesRepo),
          shopInvoiceFunctionsProvider.overrideWith(
            FakeShopInvoiceFunctions.linked,
          ),
        ],
      );
      addTearDown(container.dispose);

      final fn = container.read(shopInvoiceFunctionsProvider);

      // 1. Venta exitosa descuenta stock y marca hasInvoices
      final saleRes = await fn.createInvoice(
        ShopInvoiceCreateRequest(
          id: 'inv-sale',
          type: ShopInvoiceType.sale,
          invoiceDate: now,
          items: const [ShopInvoiceLineInput(productId: 'p1', quantity: 2)],
          paymentMethod: ShopPaymentMethod.pix,
        ),
      );
      expect(saleRes.isOk, isTrue);
      expect((await productsRepo.fetchById('p1'))?.stock, 3);
      expect((await productsRepo.fetchById('p1'))?.hasInvoices, isTrue);
      expect((await invoicesRepo.fetchById('inv-sale'))?.isActive, isTrue);

      // 2. Troca con reactivación de producto desactivado
      final exchangeRes = await fn.createInvoice(
        ShopInvoiceCreateRequest(
          id: 'inv-ex',
          type: ShopInvoiceType.exchange,
          invoiceDate: now,
          returnedItems: const [
            ShopInvoiceLineInput(productId: 'p2', quantity: 1),
          ],
        ),
      );
      expect(exchangeRes.isOk, isTrue);
      expect((await productsRepo.fetchById('p2'))?.stock, 1);
      expect((await productsRepo.fetchById('p2'))?.isActive, isTrue);
      expect((await productsRepo.fetchById('p2'))?.hasInvoices, isTrue);

      // 3. Anulación de venta revierte stock y marca voided
      final voidRes = await fn.voidInvoice(
        id: 'inv-sale',
        reason: 'Equivocación',
      );
      expect(voidRes.isOk, isTrue);
      expect((await productsRepo.fetchById('p1'))?.stock, 5);
      final voided = await invoicesRepo.fetchById('inv-sale');
      expect(voided?.isVoided, isTrue);
      expect(voided?.voidReason, 'Equivocación');

      // 4. Doble anulación rechazada
      final doubleVoid = await fn.voidInvoice(id: 'inv-sale');
      expect(doubleVoid.isOk, isFalse);
      expect(doubleVoid.rejection, ShopInvoiceRejection.alreadyVoided);
    });
  });
}
