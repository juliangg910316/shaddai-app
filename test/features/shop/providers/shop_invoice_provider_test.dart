import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/errors/error_reporting.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/repositories/shop_invoice_functions.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';
import 'package:shaddai/features/shop/logic/shop_invoice_history_logic.dart';
import 'package:shaddai/features/shop/logic/shop_invoice_rules.dart';
import 'package:shaddai/features/shop/providers/shop_invoice_provider.dart';
import 'package:shaddai/features/shop/providers/shop_provider.dart';

import '../../../helpers/fake_error_reporter.dart';
import '../../../helpers/fake_shop.dart';
import '../../../helpers/fake_shop_invoices.dart';

void main() {
  final fixedNow = DateTime.utc(2026, 12, 18, 15, 0);

  ShopProductModel makeProduct({
    String id = 'p1',
    String name = 'Vestido Lino',
    String tagCode = 'VL-01',
    int priceCents = 10000,
    int? costCents = 5000,
    int stock = 5,
    bool isActive = true,
  }) => ShopProductModel(
    id: id,
    name: name,
    tagCode: tagCode,
    priceCents: priceCents,
    costCents: costCents,
    size: 'M',
    color: 'Beige',
    gender: ShopGender.female,
    category: 'Vestidos',
    stock: stock,
    isActive: isActive,
    createdAt: fixedNow,
    updatedAt: fixedNow,
  );

  ShopInvoiceModel makeInvoice({
    required String id,
    ShopInvoiceType type = ShopInvoiceType.sale,
    ShopInvoiceStatus status = ShopInvoiceStatus.active,
    DateTime? invoiceDate,
    int finalTotalCents = 10000,
    String? clientName,
    String? supplier,
  }) => ShopInvoiceModel(
    id: id,
    type: type,
    status: status,
    invoiceDate: invoiceDate ?? fixedNow,
    items: const [
      ShopInvoiceLineModel(
        productId: 'p1',
        name: 'Vestido Lino',
        tagCode: 'VL-01',
        size: 'M',
        color: 'Beige',
        quantity: 1,
        unitPriceCents: 10000,
        lineTotalCents: 10000,
      ),
    ],
    itemsTotalCents: 10000,
    grossTotalCents: finalTotalCents,
    finalTotalCents: finalTotalCents,
    paymentMethod: type == ShopInvoiceType.supplierReturn
        ? null
        : ShopPaymentMethod.pix,
    clientName: clientName,
    supplier: supplier,
    createdAt: fixedNow,
  );

  ProviderContainer createContainer({
    FakeShopInvoiceRepository? invoiceRepo,
    FakeShopProductRepository? productRepo,
    FakeShopInvoiceFunctions? functions,
    FakeErrorReporter? errorReporter,
  }) {
    final invoices = invoiceRepo ?? FakeShopInvoiceRepository();
    final products = productRepo ?? FakeShopProductRepository();
    final container = ProviderContainer(
      overrides: [
        shopInvoiceRepositoryProvider.overrideWithValue(invoices),
        shopProductRepositoryProvider.overrideWithValue(products),
        if (functions != null)
          shopInvoiceFunctionsProvider.overrideWithValue(functions)
        else
          shopInvoiceFunctionsProvider.overrideWith(
            FakeShopInvoiceFunctions.linked,
          ),
        errorReporterProvider.overrideWithValue(
          errorReporter ?? FakeErrorReporter(),
        ),
        clockProvider.overrideWithValue(() => fixedNow),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  group('Streams, filtros y resumen de facturas', () {
    test(
      'emite facturas en vivo, filtra, ordena y resume solo activas',
      () async {
        final repo = FakeShopInvoiceRepository(
          initial: [
            makeInvoice(
              id: 'inv-1',
              type: ShopInvoiceType.sale,
              invoiceDate: DateTime.utc(2026, 12, 10, 15, 0),
              finalTotalCents: 10000,
              clientName: 'María José',
            ),
            makeInvoice(
              id: 'inv-2',
              type: ShopInvoiceType.exchange,
              invoiceDate: DateTime.utc(2026, 12, 15, 15, 0),
              finalTotalCents: -2000,
              clientName: 'Ana',
            ),
            makeInvoice(
              id: 'inv-3',
              type: ShopInvoiceType.supplierReturn,
              invoiceDate: DateTime.utc(2026, 11, 20, 15, 0),
              finalTotalCents: 4000,
              supplier: 'Atelier Sul',
            ),
            makeInvoice(
              id: 'inv-4',
              type: ShopInvoiceType.sale,
              status: ShopInvoiceStatus.voided,
              invoiceDate: DateTime.utc(2026, 12, 16, 15, 0),
              finalTotalCents: 8000,
            ),
          ],
        );
        final container = createContainer(invoiceRepo: repo);

        final sub = container.listen(shopInvoicesStreamProvider, (_, _) {});
        addTearDown(sub.close);
        await container.read(shopInvoicesStreamProvider.future);

        // Por defecto status = active, ordenado por invoiceDate descendente.
        final initial = container
            .read(filteredShopInvoicesProvider)
            .requireValue;
        expect(initial.map((i) => i.id), ['inv-2', 'inv-1', 'inv-3']);

        expect(
          container.read(shopInvoiceSummaryProvider),
          const ShopInvoiceSummary(
            activeCount: 3,
            netSalesAndExchangesCents: 8000,
            supplierReturnsCents: 4000,
            supplierReturnsCount: 1,
          ),
        );

        final filter = container.read(shopInvoiceFilterProvider.notifier);
        filter.setQuery('maria');
        expect(
          container
              .read(filteredShopInvoicesProvider)
              .requireValue
              .map((i) => i.id),
          ['inv-1'],
        );
        expect(
          container.read(shopInvoiceSummaryProvider),
          const ShopInvoiceSummary(
            activeCount: 1,
            netSalesAndExchangesCents: 10000,
            supplierReturnsCents: 0,
            supplierReturnsCount: 0,
          ),
        );

        filter.reset();
        filter.setStatus(ShopInvoiceStatusFilter.voided);
        expect(
          container
              .read(filteredShopInvoicesProvider)
              .requireValue
              .map((i) => i.id),
          ['inv-4'],
        );
        expect(
          container.read(shopInvoiceSummaryProvider),
          const ShopInvoiceSummary(
            activeCount: 0,
            netSalesAndExchangesCents: 0,
            supplierReturnsCents: 0,
            supplierReturnsCount: 0,
          ),
        );

        filter.reset();
        filter.setType(ShopInvoiceType.supplierReturn);
        filter.setPeriod(ShopInvoicePeriodFilter.previousMonth);
        expect(
          container
              .read(filteredShopInvoicesProvider)
              .requireValue
              .map((i) => i.id),
          ['inv-3'],
        );

        final byIdSub = container.listen(
          shopInvoiceByIdProvider('inv-2'),
          (_, _) {},
        );
        addTearDown(byIdSub.close);
        final byId = await container.read(
          shopInvoiceByIdProvider('inv-2').future,
        );
        expect(byId?.clientName, 'Ana');

        final missingSub = container.listen(
          shopInvoiceByIdProvider('no-existe'),
          (_, _) {},
        );
        addTearDown(missingSub.close);
        expect(
          await container.read(shopInvoiceByIdProvider('no-existe').future),
          isNull,
        );
      },
    );
  });

  group('ShopInvoiceActions', () {
    test('createInvoice delega en ShopInvoiceFunctions y actualiza repos enlazados', () async {
      final productRepo = FakeShopProductRepository(
        initial: [makeProduct(id: 'p1', stock: 5, priceCents: 10000)],
      );
      final invoiceRepo = FakeShopInvoiceRepository();
      final container = createContainer(
        productRepo: productRepo,
        invoiceRepo: invoiceRepo,
      );

      final validated = validateShopInvoiceForm(
        ShopInvoiceFormInput(
          type: ShopInvoiceType.sale,
          invoiceDate: fixedNow,
          items: const [ShopInvoiceFormLineInput(productId: 'p1', quantity: 2)],
          discountText: '20,00',
          paymentMethod: ShopPaymentMethod.pix,
          clientName: 'Ana',
        ),
        products: productRepo.currentProducts,
        now: fixedNow,
      );
      expect(validated.isValid, isTrue);

      final result = await container
          .read(shopInvoiceActionsProvider)
          .createInvoice(validated.data!, invoiceId: 'inv-new');

      expect(result.isOk, isTrue);
      expect(result.id, 'inv-new');
      expect(invoiceRepo.currentInvoices.single.finalTotalCents, 18000);
      expect(productRepo.currentProducts.single.stock, 3);
      expect(productRepo.currentProducts.single.hasInvoices, isTrue);
    });

    test(
      'createInvoice devuelve rechazo de negocio sin reportar a ErrorReporter',
      () async {
        final functions = FakeShopInvoiceFunctions()
          ..createResult = const ShopInvoiceWriteResult.rejected(
            ShopInvoiceRejection.insufficientStock,
            productId: 'p1',
            productName: 'Vestido Lino',
            availableStock: 1,
          );
        final reporter = FakeErrorReporter();
        final container = createContainer(
          functions: functions,
          errorReporter: reporter,
        );

        final result = await container
            .read(shopInvoiceActionsProvider)
            .createInvoice(
              ValidatedShopInvoiceData(
                type: ShopInvoiceType.sale,
                invoiceDate: fixedNow,
                items: const [
                  ShopInvoiceLineInput(productId: 'p1', quantity: 2),
                ],
                returnedItems: const [],
                discountCents: 0,
                paymentMethod: ShopPaymentMethod.pix,
                totals: computeShopInvoiceTotals(
                  type: ShopInvoiceType.sale,
                  items: const [
                    ShopInvoiceLineCalc(quantity: 2, unitPriceCents: 10000),
                  ],
                ),
              ),
              invoiceId: 'inv-fail',
            );

        expect(result.rejection, ShopInvoiceRejection.insufficientStock);
        expect(result.availableStock, 1);
        expect(reporter.records, isEmpty);
      },
    );

    test(
      'createInvoice reporta a ErrorReporter si la llamada lanza una excepción',
      () async {
        final functions = _ThrowingShopInvoiceFunctions();
        final reporter = FakeErrorReporter();
        final container = createContainer(
          functions: functions,
          errorReporter: reporter,
        );

        final result = await container
            .read(shopInvoiceActionsProvider)
            .createInvoice(
              ValidatedShopInvoiceData(
                type: ShopInvoiceType.sale,
                invoiceDate: fixedNow,
                items: const [
                  ShopInvoiceLineInput(productId: 'p1', quantity: 1),
                ],
                returnedItems: const [],
                discountCents: 0,
                paymentMethod: ShopPaymentMethod.cash,
                totals: computeShopInvoiceTotals(
                  type: ShopInvoiceType.sale,
                  items: const [
                    ShopInvoiceLineCalc(quantity: 1, unitPriceCents: 10000),
                  ],
                ),
              ),
              invoiceId: 'inv-err',
            );

        expect(result.rejection, ShopInvoiceRejection.failed);
        expect(reporter.records, hasLength(1));
      },
    );

    test(
      'voidInvoice normaliza motivo vacío, revierte stock y maneja errores',
      () async {
        final productRepo = FakeShopProductRepository(
          initial: [makeProduct(id: 'p1', stock: 3)],
        );
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [makeInvoice(id: 'inv-1')],
        );
        final reporter = FakeErrorReporter();
        final container = createContainer(
          productRepo: productRepo,
          invoiceRepo: invoiceRepo,
          errorReporter: reporter,
        );

        final ok = await container
            .read(shopInvoiceActionsProvider)
            .voidInvoice('inv-1', reason: '   ');
        expect(ok.isOk, isTrue);
        expect(invoiceRepo.currentInvoices.single.isVoided, isTrue);
        expect(invoiceRepo.currentInvoices.single.voidReason, isNull);
        expect(productRepo.currentProducts.single.stock, 4);
        expect(reporter.records, isEmpty);

        // Segunda anulación devuelve alreadyVoided sin reportar error técnico.
        final second = await container
            .read(shopInvoiceActionsProvider)
            .voidInvoice('inv-1', reason: 'Error');
        expect(second.rejection, ShopInvoiceRejection.alreadyVoided);
        expect(reporter.records, isEmpty);
      },
    );

    test(
      'voidInvoice reporta a ErrorReporter si la llamada lanza excepción',
      () async {
        final reporter = FakeErrorReporter();
        final container = createContainer(
          functions: _ThrowingShopInvoiceFunctions(),
          errorReporter: reporter,
        );

        final res = await container
            .read(shopInvoiceActionsProvider)
            .voidInvoice('inv-1', reason: 'Motivo');

        expect(res.rejection, ShopInvoiceRejection.failed);
        expect(reporter.records, hasLength(1));
      },
    );
  });
}

class _ThrowingShopInvoiceFunctions extends FakeShopInvoiceFunctions {
  @override
  Future<ShopInvoiceWriteResult> createInvoice(
    ShopInvoiceCreateRequest request,
  ) => Future.error(Exception('network timeout'));

  @override
  Future<ShopInvoiceWriteResult> voidInvoice({
    required String id,
    String? reason,
  }) => Future.error(Exception('network timeout'));
}
