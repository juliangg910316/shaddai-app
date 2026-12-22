import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/features/shop/presentation/admin_shop_invoice_detail_view.dart';
import 'package:shaddai/l10n/app_localizations.dart';

import '../../../helpers/fake_error_reporter.dart';
import '../../../helpers/fake_shop.dart';
import '../../../helpers/fake_shop_invoices.dart';
import '../../../helpers/pump_app.dart';

ShopInvoiceLineModel _line({
  String productId = 'p1',
  String name = 'Vestido Original',
  String tagCode = 'ETQ-01',
  String size = 'M',
  String color = 'Azul',
  int quantity = 2,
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

ShopProductModel _product({
  String id = 'p1',
  String name = 'Vestido Actualizado',
  String tagCode = 'ETQ-01',
  int priceCents = 15000,
  int stock = 3,
  bool isActive = true,
  bool hasInvoices = true,
}) => ShopProductModel(
  id: id,
  name: name,
  tagCode: tagCode,
  priceCents: priceCents,
  size: 'M',
  color: 'Azul',
  gender: ShopGender.female,
  category: 'Vestidos',
  stock: stock,
  isActive: isActive,
  hasInvoices: hasInvoices,
  createdAt: DateTime.utc(2026, 11, 1, 12, 0),
  updatedAt: DateTime.utc(2026, 11, 1, 12, 0),
);

GoRouter _detailRouter({String initialId = 'inv-1'}) => GoRouter(
  initialLocation: '/admin/shop/invoices/$initialId',
  routes: [
    GoRoute(
      path: '/admin/shop/invoices',
      builder: (context, state) =>
          const Scaffold(body: Text('route-invoices-list')),
    ),
    GoRoute(
      path: '/admin/shop/invoices/:invoiceId',
      builder: (context, state) => AdminShopInvoiceDetailView(
        invoiceId: state.pathParameters['invoiceId']!,
      ),
    ),
  ],
);

void main() {
  group('AdminShopInvoiceDetailView (T8)', () {
    testWidgets(
      'muestra instantáneas de venta en solo lectura y fechas en hora del salón',
      (tester) async {
        final shopRepo = FakeShopProductRepository(initial: [_product()]);
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            ShopInvoiceModel(
              id: 'inv-1',
              type: ShopInvoiceType.sale,
              // 2026-11-09 15:45 UTC -> 09/11/2026 12:45 Curitiba (UTC-3).
              invoiceDate: DateTime.utc(2026, 11, 9, 15, 45),
              items: [_line()],
              itemsTotalCents: 20000,
              grossTotalCents: 20000,
              discountCents: 2000,
              finalTotalCents: 18000,
              paymentMethod: ShopPaymentMethod.pix,
              clientName: 'María López',
              clientPhone: '+55 41 99999-0000',
              notes: 'Entregada en salón',
              // 2026-11-10 01:15 UTC -> 09/11/2026 22:15 Curitiba (UTC-3).
              createdAt: DateTime.utc(2026, 11, 10, 1, 15),
            ),
          ],
        );

        await pumpApp(
          tester,
          router: _detailRouter(),
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Vestido Original'), findsOneWidget);
        expect(find.textContaining('ETQ-01'), findsOneWidget);
        expect(find.textContaining('Vestido Actualizado'), findsNothing);
        expect(find.textContaining('200,00'), findsWidgets);
        expect(find.textContaining('20,00'), findsOneWidget);
        expect(find.textContaining('180,00'), findsOneWidget);
        expect(find.textContaining('María López'), findsOneWidget);
        expect(find.textContaining('+55 41 99999-0000'), findsOneWidget);
        expect(find.textContaining('Pix'), findsOneWidget);
        expect(find.textContaining('Entregada en salón'), findsOneWidget);
        expect(find.textContaining('09/11/2026 12:45'), findsOneWidget);
        expect(find.textContaining('09/11/2026 22:15'), findsOneWidget);

        expect(find.byKey(const ValueKey('shop-detail-edit')), findsNothing);
        expect(find.byKey(const ValueKey('shop-detail-delete')), findsNothing);
        expect(
          find.byKey(const ValueKey('shop-invoice-detail-void-button')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'muestra troca sin llevadas con total devuelto y saldo a favor de la clienta',
      (tester) async {
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            ShopInvoiceModel(
              id: 'inv-ex',
              type: ShopInvoiceType.exchange,
              invoiceDate: DateTime.utc(2026, 11, 9, 15, 0),
              returnedItems: [
                _line(
                  name: 'Falda Plisada',
                  tagCode: 'ETQ-F',
                  quantity: 1,
                  unitPriceCents: 8000,
                ),
              ],
              itemsTotalCents: 0,
              returnedTotalCents: 8000,
              grossTotalCents: -8000,
              finalTotalCents: -8000,
              createdAt: DateTime.utc(2026, 11, 9, 15, 0),
            ),
          ],
        );

        await pumpApp(
          tester,
          router: _detailRouter(initialId: 'inv-ex'),
          shopInvoiceRepository: invoiceRepo,
        );
        await tester.pumpAndSettle();

        final l10n = await AppLocalizations.delegate.load(const Locale('es'));
        expect(find.textContaining('Falda Plisada'), findsOneWidget);
        expect(find.text(l10n.adminShopInvoiceNoTakenItems), findsOneWidget);
        expect(
          find.textContaining(l10n.adminShopInvoiceExchangeClientFavor),
          findsOneWidget,
        );
        expect(find.textContaining('-R\$ 80,00'), findsWidgets);
      },
    );

    testWidgets(
      'muestra fecha y motivo de anulación y oculta el botón de anular en factura anulada',
      (tester) async {
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            ShopInvoiceModel(
              id: 'inv-void',
              type: ShopInvoiceType.supplierReturn,
              status: ShopInvoiceStatus.voided,
              invoiceDate: DateTime.utc(2026, 11, 9, 15, 0),
              items: [_line(quantity: 1, unitPriceCents: 5000)],
              itemsTotalCents: 5000,
              grossTotalCents: 5000,
              finalTotalCents: 5000,
              supplier: 'Atelier Sul',
              createdAt: DateTime.utc(2026, 11, 9, 15, 0),
              voidedAt: DateTime.utc(2026, 11, 10, 14, 30),
              voidReason: 'Error de carga',
            ),
          ],
        );

        await pumpApp(
          tester,
          router: _detailRouter(initialId: 'inv-void'),
          shopInvoiceRepository: invoiceRepo,
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Atelier Sul'), findsOneWidget);
        expect(find.textContaining('10/11/2026 11:30'), findsOneWidget);
        expect(find.textContaining('Error de carga'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('shop-invoice-detail-void-button')),
          findsNothing,
        );
      },
    );

    testWidgets('muestra aviso y botón reintentar cuando falla la carga', (
      tester,
    ) async {
      final invoiceRepo = FakeShopInvoiceRepository()
        ..loadError = StateError('network');

      await pumpApp(
        tester,
        router: _detailRouter(),
        shopInvoiceRepository: invoiceRepo,
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('shop-invoice-detail-retry')),
        findsOneWidget,
      );

      invoiceRepo.loadError = null;
      invoiceRepo.emit([
        ShopInvoiceModel(
          id: 'inv-1',
          type: ShopInvoiceType.sale,
          invoiceDate: DateTime.utc(2026, 11, 9, 15, 0),
          items: [_line()],
          itemsTotalCents: 20000,
          grossTotalCents: 20000,
          finalTotalCents: 20000,
          paymentMethod: ShopPaymentMethod.cash,
          createdAt: DateTime.utc(2026, 11, 9, 15, 0),
        ),
      ]);

      await tester.tap(find.byKey(const ValueKey('shop-invoice-detail-retry')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Vestido Original'), findsOneWidget);
    });

    testWidgets('muestra aviso cuando la factura no existe', (tester) async {
      final invoiceRepo = FakeShopInvoiceRepository(initial: const []);

      await pumpApp(
        tester,
        router: _detailRouter(initialId: 'missing'),
        shopInvoiceRepository: invoiceRepo,
      );
      await tester.pumpAndSettle();

      final l10n = await AppLocalizations.delegate.load(const Locale('es'));
      expect(find.text(l10n.adminShopInvoiceDetailNotFound), findsOneWidget);
    });

    testWidgets(
      'anular factura: cancelar no cambia nada; confirmar muestra progreso, '
      'anula y revierte stock',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(
          initial: [_product(stock: 3)],
        );
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            ShopInvoiceModel(
              id: 'inv-1',
              type: ShopInvoiceType.sale,
              invoiceDate: DateTime.utc(2026, 11, 9, 15, 0),
              items: [_line(quantity: 2)],
              itemsTotalCents: 20000,
              grossTotalCents: 20000,
              finalTotalCents: 20000,
              paymentMethod: ShopPaymentMethod.cash,
              createdAt: DateTime.utc(2026, 11, 9, 15, 0),
            ),
          ],
        );
        final slowFunctions = FakeShopInvoiceFunctions(
          products: shopRepo,
          invoices: invoiceRepo,
        )..voidCompleter = Completer<void>();

        await pumpApp(
          tester,
          router: _detailRouter(),
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          shopInvoiceFunctions: slowFunctions,
        );
        await tester.pumpAndSettle();

        final voidButton = find.byKey(
          const ValueKey('shop-invoice-detail-void-button'),
        );
        await tester.ensureVisible(voidButton);
        await tester.tap(voidButton);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('shop-invoice-void-dialog')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('shop-dialog-cancel')));
        await tester.pumpAndSettle();

        expect(shopRepo.currentProducts.single.stock, 3);
        expect(invoiceRepo.currentInvoices.single.isActive, isTrue);

        await tester.ensureVisible(voidButton);
        await tester.tap(voidButton);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('shop-invoice-void-reason')),
          'Cambio de opinión',
        );
        await tester.tap(
          find.byKey(const ValueKey('shop-invoice-void-confirm')),
        );
        await tester.pump();
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        slowFunctions.voidCompleter!.complete();
        await tester.pumpAndSettle();

        expect(shopRepo.currentProducts.single.stock, 5);
        expect(invoiceRepo.currentInvoices.single.isVoided, isTrue);
        expect(
          invoiceRepo.currentInvoices.single.voidReason,
          'Cambio de opinión',
        );
        expect(
          find.byKey(const ValueKey('shop-invoice-detail-void-button')),
          findsNothing,
        );
        expect(reporter.records, isEmpty);
      },
    );

    testWidgets(
      'muestra rechazo por stock insuficiente al anular troca sin reportar error técnico',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(
          initial: [_product(id: 'pA', name: 'Blusa A', stock: 0)],
        );
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            ShopInvoiceModel(
              id: 'inv-ex',
              type: ShopInvoiceType.exchange,
              invoiceDate: DateTime.utc(2026, 11, 9, 15, 0),
              returnedItems: [
                _line(
                  productId: 'pA',
                  name: 'Blusa A',
                  tagCode: 'ETQ-A',
                  quantity: 1,
                ),
              ],
              itemsTotalCents: 0,
              returnedTotalCents: 10000,
              grossTotalCents: -10000,
              finalTotalCents: -10000,
              createdAt: DateTime.utc(2026, 11, 9, 15, 0),
            ),
          ],
        );
        final functions = FakeShopInvoiceFunctions(
          products: shopRepo,
          invoices: invoiceRepo,
        );

        await pumpApp(
          tester,
          router: _detailRouter(initialId: 'inv-ex'),
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          shopInvoiceFunctions: functions,
        );
        await tester.pumpAndSettle();

        final voidButton = find.byKey(
          const ValueKey('shop-invoice-detail-void-button'),
        );
        await tester.ensureVisible(voidButton);
        await tester.tap(voidButton);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('shop-invoice-void-confirm')),
        );
        await tester.pumpAndSettle();

        final l10n = await AppLocalizations.delegate.load(const Locale('es'));
        expect(
          find.text(
            l10n.adminShopInvoiceErrorVoidInsufficientStock('Blusa A', 0),
          ),
          findsAtLeastNWidgets(1),
        );
        expect(invoiceRepo.currentInvoices.single.isActive, isTrue);
        expect(reporter.records, isEmpty);
      },
    );
  });
}
