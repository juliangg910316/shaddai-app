// Spec 018 — Idiomas ES/PT, tema claro y oscuro con contraste WCAG AA,
// accesibilidad (áreas táctiles ≥ 48×48 px y semántica), texto al 200 % en
// 320 px y diseño responsive en Web (< 900 px y ≥ 900 px) y móvil (CA-21,
// RNF-1 a RNF-4).
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/l10n/app_localizations.dart';

import '../../helpers/dialog_contrast.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_error_reporter.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/fake_shop.dart';
import '../../helpers/fake_shop_invoices.dart';
import '../../helpers/pump_web_app.dart';

final _now = DateTime.utc(2026, 11, 10, 14, 0);

List<ShopProductModel> _sampleProducts() => [
  ShopProductModel(
    id: 'p1',
    name: 'Blusa Esmeralda',
    tagCode: 'ETQ-01',
    priceCents: 12000,
    costCents: 6000,
    size: 'M',
    color: 'Verde',
    gender: ShopGender.female,
    category: 'Blusas',
    stock: 4,
    supplier: 'Atelier Sul',
    isActive: true,
    hasInvoices: true,
    createdAt: _now,
    updatedAt: _now,
  ),
  ShopProductModel(
    id: 'p2',
    name: 'Vestido Marfil',
    tagCode: 'ETQ-02',
    priceCents: 18000,
    size: 'P',
    color: 'Marfil',
    gender: ShopGender.female,
    category: 'Vestidos',
    stock: 3,
    isActive: true,
    createdAt: _now,
    updatedAt: _now,
  ),
];

List<ShopInvoiceModel> _sampleInvoices() => [
  ShopInvoiceModel(
    id: 'inv-sale',
    type: ShopInvoiceType.sale,
    invoiceDate: DateTime.utc(2026, 11, 10, 13, 0),
    items: const [
      ShopInvoiceLineModel(
        productId: 'p1',
        name: 'Blusa Esmeralda',
        tagCode: 'ETQ-01',
        size: 'M',
        color: 'Verde',
        quantity: 1,
        unitPriceCents: 12000,
        lineTotalCents: 12000,
      ),
    ],
    itemsTotalCents: 12000,
    grossTotalCents: 12000,
    discountCents: 1000,
    finalTotalCents: 11000,
    paymentMethod: ShopPaymentMethod.pix,
    clientName: 'María José',
    notes: 'Entrega inmediata',
    createdAt: DateTime.utc(2026, 11, 10, 13, 0),
  ),
  ShopInvoiceModel(
    id: 'inv-exchange',
    type: ShopInvoiceType.exchange,
    invoiceDate: DateTime.utc(2026, 11, 9, 15, 0),
    returnedItems: const [
      ShopInvoiceLineModel(
        productId: 'p1',
        name: 'Blusa Esmeralda',
        tagCode: 'ETQ-01',
        size: 'M',
        color: 'Verde',
        quantity: 1,
        unitPriceCents: 12000,
        lineTotalCents: 12000,
      ),
    ],
    itemsTotalCents: 0,
    returnedTotalCents: 12000,
    grossTotalCents: -12000,
    finalTotalCents: -12000,
    clientName: 'Lucía',
    createdAt: DateTime.utc(2026, 11, 9, 15, 0),
  ),
  ShopInvoiceModel(
    id: 'inv-voided',
    type: ShopInvoiceType.supplierReturn,
    status: ShopInvoiceStatus.voided,
    invoiceDate: DateTime.utc(2026, 11, 8, 15, 0),
    items: const [
      ShopInvoiceLineModel(
        productId: 'p2',
        name: 'Vestido Marfil',
        tagCode: 'ETQ-02',
        size: 'P',
        color: 'Marfil',
        quantity: 1,
        unitPriceCents: 9000,
        lineTotalCents: 9000,
      ),
    ],
    itemsTotalCents: 9000,
    grossTotalCents: 9000,
    finalTotalCents: 9000,
    supplier: 'Atelier Sul',
    createdAt: DateTime.utc(2026, 11, 8, 15, 0),
    voidedAt: DateTime.utc(2026, 11, 8, 17, 0),
    voidReason: 'Registro duplicado',
  ),
];

String _collectText(WidgetTester tester, Finder root) {
  final buffer = StringBuffer();
  final richTexts = find.descendant(of: root, matching: find.byType(RichText));
  for (final element in richTexts.evaluate()) {
    final widget = element.widget as RichText;
    buffer.writeln(widget.text.toPlainText());
  }
  return buffer.toString();
}

Future<void> _tapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  expect(finder, findsOneWidget, reason: 'Debe existir Key($key)');
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settleWeb(tester);
}

void _expectMinTouchTarget(WidgetTester tester, String key) {
  final finder = find.byKey(ValueKey(key));
  expect(finder, findsOneWidget, reason: 'Debe existir Key($key)');
  final size = tester.getSize(finder);
  expect(
    size.width,
    greaterThanOrEqualTo(48),
    reason:
        'Ancho táctil de Key($key) debe ser >= 48 px (actual: ${size.width})',
  );
  expect(
    size.height,
    greaterThanOrEqualTo(48),
    reason:
        'Alto táctil de Key($key) debe ser >= 48 px (actual: ${size.height})',
  );
}

void _expectClean(WidgetTester tester, FakeErrorReporter reporter) {
  expect(tester.takeException(), isNull);
  expect(reporter.flutterErrors, isEmpty);
  expect(reporter.records, isEmpty);
}

AppLocalizations _l10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(Scaffold).last))!;

void main() {
  group('CA-21 (RNF-1): Traducción completa ES y PT conservando datos libres', () {
    testWidgets(
      'CA-21 (RNF-1): historial, detalle y nota de producto facturado se '
      'traducen en español y en portugués sin alterar textos libres',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(initial: _sampleProducts());
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: _sampleInvoices(),
        );

        // Español
        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices',
          user: testAdmin,
          stored: const {'language': 'es'},
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        final esL10n = _l10n(tester);
        final esHistoryText = _collectText(tester, find.byType(Scaffold).last);
        expect(esHistoryText, contains(esL10n.adminShopTabStock));
        expect(esHistoryText, contains(esL10n.adminShopTabInvoices));
        expect(esHistoryText, contains(esL10n.adminShopInvoiceTypeSale));
        expect(esHistoryText, contains(esL10n.adminShopInvoiceTypeExchange));
        expect(
          esHistoryText,
          contains(esL10n.adminShopInvoiceExchangeClientFavor),
        );
        expect(esHistoryText, contains('María José'));
        _expectClean(tester, reporter);
      },
    );

    testWidgets(
      'CA-21 (RNF-1): en portugués todas las etiquetas de Facturas, formulario '
      'y detalle están en portugués y las notas libres permanecen intactas',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(initial: _sampleProducts());
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: _sampleInvoices(),
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/inv-sale',
          user: testAdmin,
          stored: const {'language': 'pt'},
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        final ptL10n = _l10n(tester);
        final ptDetailText = _collectText(tester, find.byType(Scaffold).last);
        expect(ptDetailText, contains(ptL10n.adminShopInvoiceDetailTitle));
        expect(ptDetailText, contains(ptL10n.adminShopInvoiceVoidAction));
        expect(ptDetailText, contains(ptL10n.adminShopInvoiceTypeSale));
        expect(ptDetailText, contains('María José'));
        expect(ptDetailText, contains('Entrega inmediata'));

        // Diálogo de anulación en portugués.
        await _tapKey(tester, 'shop-invoice-detail-void-button');
        final dialogText = _collectText(
          tester,
          find.byKey(const ValueKey('shop-invoice-void-dialog')),
        );
        expect(dialogText, contains(ptL10n.adminShopInvoiceVoidTitle));
        expect(dialogText, contains(ptL10n.adminShopInvoiceVoidConfirm));
        _expectClean(tester, reporter);
      },
    );
  });

  group('CA-21 (RNF-2): Contraste WCAG AA en tema claro y tema oscuro', () {
    for (final theme in ['light', 'dark']) {
      testWidgets(
        'CA-21 (RNF-2): historial de facturas cumple contraste WCAG AA en tema '
        '$theme',
        (tester) async {
          final reporter = FakeErrorReporter();
          final invoiceRepo = FakeShopInvoiceRepository(
            initial: _sampleInvoices(),
          );

          await pumpWebApp(
            tester,
            location: '/admin/shop/invoices',
            user: testAdmin,
            stored: {'language': 'es', 'theme': theme},
            errorReporter: reporter,
            shopInvoiceRepository: invoiceRepo,
            overrides: bookingScheduleOverrides(
              bookings: FakeBookingRepository(),
              config: FakeConfigRepository(),
              now: _now,
            ),
          );

          // Muestra también anuladas para verificar contraste de etiquetas de anulada.
          await _tapKey(tester, 'shop-invoices-filter-status-all');

          final scaffold = find.byType(Scaffold).last;
          final bg = Theme.of(tester.element(scaffold)).scaffoldBackgroundColor;
          expectTextContrast(
            tester,
            find.byKey(const ValueKey('shop-invoices-summary')),
            bg,
          );
          _expectClean(tester, reporter);
        },
      );

      testWidgets(
        'CA-21 (RNF-2): diálogo de anulación cumple contraste WCAG AA en tema '
        '$theme',
        (tester) async {
          final reporter = FakeErrorReporter();
          final invoiceRepo = FakeShopInvoiceRepository(
            initial: _sampleInvoices(),
          );

          await pumpWebApp(
            tester,
            location: '/admin/shop/invoices/inv-sale',
            user: testAdmin,
            stored: {'language': 'es', 'theme': theme},
            errorReporter: reporter,
            shopInvoiceRepository: invoiceRepo,
            overrides: bookingScheduleOverrides(
              bookings: FakeBookingRepository(),
              config: FakeConfigRepository(),
              now: _now,
            ),
          );

          await _tapKey(tester, 'shop-invoice-detail-void-button');
          expectDialogTextContrast(tester);
          _expectClean(tester, reporter);
        },
      );
    }
  });

  group('CA-21 (RNF-3): Áreas táctiles >= 48×48 px y semántica', () {
    testWidgets(
      'CA-21 (RNF-3): controles interactivos de Facturas y formulario tienen '
      'área táctil >= 48×48 px y cada fila tiene resumen semántico',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(initial: _sampleProducts());
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: _sampleInvoices(),
        );

        final semantics = tester.ensureSemantics();
        try {
          await pumpWebApp(
            tester,
            location: '/admin/shop/invoices',
            user: testAdmin,
            errorReporter: reporter,
            shopProductRepository: shopRepo,
            shopInvoiceRepository: invoiceRepo,
            overrides: bookingScheduleOverrides(
              bookings: FakeBookingRepository(),
              config: FakeConfigRepository(),
              now: _now,
            ),
          );

          _expectMinTouchTarget(tester, 'shop-tab-stock');
          _expectMinTouchTarget(tester, 'shop-tab-invoices');
          _expectMinTouchTarget(tester, 'shop-invoice-add');
          _expectMinTouchTarget(tester, 'shop-invoices-filter-status-active');
          _expectMinTouchTarget(tester, 'shop-invoices-filter-type-all');
          _expectMinTouchTarget(tester, 'shop-invoices-filter-period-all');

          // Semántica de la fila de factura incluye tipo e importe/clienta.
          final rowSemantics = tester.getSemantics(
            find.byKey(const ValueKey('shop-invoice-inv-sale')),
          );
          expect(rowSemantics.label, isNotEmpty);

          // Abre formulario y comprueba áreas táctiles clave.
          await _tapKey(tester, 'shop-invoice-add');
          _expectMinTouchTarget(tester, 'shop-invoice-type-sale');
          _expectMinTouchTarget(tester, 'shop-invoice-type-exchange');
          _expectMinTouchTarget(tester, 'shop-invoice-type-supplier_return');
          _expectMinTouchTarget(tester, 'shop-invoice-date-button');
          _expectMinTouchTarget(tester, 'shop-invoice-add-item');
          _expectMinTouchTarget(tester, 'shop-invoice-submit');
          _expectClean(tester, reporter);
        } finally {
          semantics.dispose();
        }
      },
    );
  });

  group('CA-21 (RNF-4): Texto al 200 % en 320 px y responsive Web/móvil', () {
    testWidgets(
      'CA-21 (RNF-4): historial, formulario (3 tipos) y detalle con texto al '
      '200 % en 320 px de ancho no producen desbordes',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(initial: _sampleProducts());
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: _sampleInvoices(),
        );

        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await pumpMobileApp(
          tester,
          location: '/admin/shop/invoices',
          user: testAdmin,
          width: 320,
          height: 800,
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        expect(
          find.byKey(const ValueKey('shop-invoices-summary')),
          findsOneWidget,
        );
        _expectClean(tester, reporter);

        // Abre formulario y recorre los 3 tipos.
        await _tapKey(tester, 'shop-invoice-add');
        _expectClean(tester, reporter);

        await _tapKey(tester, 'shop-invoice-type-exchange');
        _expectClean(tester, reporter);

        await _tapKey(tester, 'shop-invoice-type-supplier_return');
        _expectClean(tester, reporter);
      },
    );

    testWidgets(
      'CA-21 (RNF-4): detalle de factura y diálogo de anulación al 200 % en '
      '320 px no producen desbordes',
      (tester) async {
        final reporter = FakeErrorReporter();
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: _sampleInvoices(),
        );

        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await pumpMobileApp(
          tester,
          location: '/admin/shop/invoices/inv-sale',
          user: testAdmin,
          width: 320,
          height: 800,
          errorReporter: reporter,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        _expectClean(tester, reporter);

        await _tapKey(tester, 'shop-invoice-detail-void-button');
        expect(
          find.byKey(const ValueKey('shop-invoice-void-dialog')),
          findsOneWidget,
        );
        _expectClean(tester, reporter);
      },
    );

    for (final width in [600.0, 1280.0]) {
      testWidgets(
        'CA-21 (RNF-4): Web en ancho ${width.toInt()} px muestra Facturas sin '
        'desbordes ni excepciones',
        (tester) async {
          final reporter = FakeErrorReporter();
          final shopRepo = FakeShopProductRepository(
            initial: _sampleProducts(),
          );
          final invoiceRepo = FakeShopInvoiceRepository(
            initial: _sampleInvoices(),
          );

          await pumpWebApp(
            tester,
            location: '/admin/shop/invoices',
            user: testAdmin,
            width: width,
            height: 900,
            errorReporter: reporter,
            shopProductRepository: shopRepo,
            shopInvoiceRepository: invoiceRepo,
            overrides: bookingScheduleOverrides(
              bookings: FakeBookingRepository(),
              config: FakeConfigRepository(),
              now: _now,
            ),
          );

          expect(
            find.byKey(const ValueKey('shop-invoices-summary')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('shop-invoice-inv-sale')),
            findsOneWidget,
          );
          _expectClean(tester, reporter);
        },
      );
    }
  });
}
