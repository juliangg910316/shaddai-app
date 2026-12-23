// Spec 018 — Formulario de Nueva factura: Venta, Troca (con y sin prendas
// llevadas, reactivación de producto desactivado y conflicto de etiqueta),
// Devolución al proveedor, cambio de tipo, validaciones, concurrencia y estado
// de guardado (CA-7 a CA-14).
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/models/user_model.dart';
import 'package:shaddai/data/repositories/shop_invoice_rejection.dart';
import 'package:shaddai/l10n/app_localizations.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_error_reporter.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/fake_shop.dart';
import '../../helpers/fake_shop_invoices.dart';
import '../../helpers/pump_web_app.dart';

/// Martes 10 de noviembre de 2026 a las 11:00 en Curitiba (14:00 UTC).
final _now = DateTime.utc(2026, 11, 10, 14, 0);

ShopProductModel _product({
  required String id,
  required String name,
  required String tagCode,
  int priceCents = 10000,
  int? costCents,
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
  size: 'M',
  color: 'Negro',
  gender: ShopGender.female,
  category: 'Blusas',
  stock: stock,
  supplier: supplier,
  isActive: isActive,
  hasInvoices: hasInvoices,
  createdAt: _now,
  updatedAt: _now,
);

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

Future<void> _enterTextByKey(
  WidgetTester tester,
  String key,
  String text,
) async {
  final finder = find.byKey(ValueKey(key));
  expect(finder, findsOneWidget, reason: 'Debe existir Key($key)');
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.enterText(finder, text);
  await settleWeb(tester);
}

AppLocalizations _l10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(Scaffold).last))!;

void main() {
  group('CA-7 (RF-11, RF-12, RF-13, RF-17, RF-20): Venta completa y cambio '
      'de tipo', () {
    testWidgets(
      'CA-7 (RF-11, RF-12, RF-13, RF-17, RF-20): crea una Venta de 2 unidades '
      'con descuento, Pix, clienta registrada y fecha pasada; descuenta stock '
      'atómicamente y vuelve al historial',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pA',
              name: 'Blusa Esmeralda',
              tagCode: 'ETQ-A',
              priceCents: 10000,
              stock: 5,
            ),
          ],
        );
        final invoiceRepo = FakeShopInvoiceRepository();
        final userRepo = FakeUserRepository(
          users: [
            testAdmin,
            UserModel(
              uid: 'client-1',
              email: 'carla@example.com',
              displayName: 'Carla Mendoza',
              phoneNumber: '+55 41 98888-1234',
              role: 'cliente',
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/new',
          user: testAdmin,
          userRepository: userRepo,
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        // Selecciona fecha pasada válida (día 5 de noviembre de 2026).
        await _tapKey(tester, 'shop-invoice-date-button');
        expect(find.byType(DatePickerDialog), findsOneWidget);
        await tester.tap(find.text('5').last);
        await tester.pump();
        final okLabel = MaterialLocalizations.of(
          tester.element(find.byType(DatePickerDialog)),
        ).okButtonLabel;
        await tester.tap(find.text(okLabel));
        await settleWeb(tester);

        // Añade producto A y sube cantidad a 2.
        await _tapKey(tester, 'shop-invoice-add-item');
        await _tapKey(tester, 'shop-invoice-picker-item-pA');
        await _tapKey(tester, 'shop-invoice-line-inc-pA');

        // Aplica descuento R$ 20,00.
        await _enterTextByKey(tester, 'shop-invoice-discount', '20,00');

        // Verifica subtotal R$ 200,00 y precio final R$ 180,00 en vivo.
        final totalsText = _collectText(
          tester,
          find.byKey(const ValueKey('shop-invoice-totals')),
        );
        expect(totalsText, contains('200,00'));
        expect(totalsText, contains('180,00'));

        // Selecciona método de pago Pix y clienta registrada (sin admins).
        await _tapKey(tester, 'shop-invoice-payment-pix');
        await _tapKey(tester, 'shop-invoice-client-mode-registered');
        await _tapKey(tester, 'shop-invoice-client-pick');
        expect(
          find.byKey(ValueKey('shop-invoice-client-option-${testAdmin.uid}')),
          findsNothing,
        );
        await _tapKey(tester, 'shop-invoice-client-option-client-1');

        // Guarda la factura.
        await _tapKey(tester, 'shop-invoice-submit');

        // Stock baja atómicamente de 5 a 3 y producto queda marcado hasInvoices.
        final updatedA = shopRepo.currentProducts.singleWhere(
          (p) => p.id == 'pA',
        );
        expect(updatedA.stock, 3);
        expect(updatedA.hasInvoices, isTrue);

        // Factura guardada con instantánea y totales exactos.
        expect(invoiceRepo.currentInvoices, hasLength(1));
        final saved = invoiceRepo.currentInvoices.single;
        expect(saved.type, ShopInvoiceType.sale);
        expect(saved.items.single.quantity, 2);
        expect(saved.itemsTotalCents, 20000);
        expect(saved.discountCents, 2000);
        expect(saved.finalTotalCents, 18000);
        expect(saved.paymentMethod, ShopPaymentMethod.pix);
        expect(saved.clientId, 'client-1');
        expect(saved.clientName, 'Carla Mendoza');

        // Regresa al historial y muestra la factura nueva.
        expect(webLocation(tester).path, '/admin/shop/invoices');
        expect(
          find.byKey(ValueKey('shop-invoice-${saved.id}')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        expect(reporter.records, isEmpty);
      },
    );

    testWidgets(
      'CA-7 (RF-11): cambiar de tipo sin prendas cambia directo; con prendas '
      'pide confirmación y al confirmar reinicia las líneas',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(id: 'pA', name: 'Blusa A', tagCode: 'ETQ-A', stock: 3),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/new',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        // Sin prendas: cambia directo a Troca sin diálogo.
        await _tapKey(tester, 'shop-invoice-type-exchange');
        expect(
          find.byKey(const ValueKey('shop-invoice-switch-type-dialog')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('shop-invoice-add-returned')),
          findsOneWidget,
        );

        // Vuelve a Venta sin prendas y añade una prenda.
        await _tapKey(tester, 'shop-invoice-type-sale');
        await _tapKey(tester, 'shop-invoice-add-item');
        await _tapKey(tester, 'shop-invoice-picker-item-pA');
        expect(
          find.byKey(const ValueKey('shop-invoice-line-inc-pA')),
          findsOneWidget,
        );

        // Al cambiar de tipo con prenda añadida, pide confirmación.
        await _tapKey(tester, 'shop-invoice-type-exchange');
        expect(
          find.byKey(const ValueKey('shop-invoice-switch-type-dialog')),
          findsOneWidget,
        );
        await _tapKey(tester, 'shop-invoice-switch-type-confirm');

        // Reinicia las líneas del tipo anterior.
        expect(
          find.byKey(const ValueKey('shop-invoice-line-inc-pA')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('shop-invoice-add-returned')),
          findsOneWidget,
        );
      },
    );
  });

  group('CA-8 y CA-9 (RF-13, RF-16): Validaciones de formulario y 100 % '
      'descuento', () {
    testWidgets(
      'CA-8 (RF-13, RF-16): impide guardar sin prendas, con descuento '
      'inválido/excesivo o sin método de pago; el selector de Venta oculta '
      'productos agotados o inactivos',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pActive',
              name: 'Blusa Activa',
              tagCode: 'ETQ-1',
              priceCents: 10000,
              stock: 2,
            ),
            _product(
              id: 'pZero',
              name: 'Blusa Agotada',
              tagCode: 'ETQ-2',
              stock: 0,
            ),
            _product(
              id: 'pInactive',
              name: 'Blusa Inactiva',
              tagCode: 'ETQ-3',
              stock: 5,
              isActive: false,
            ),
          ],
        );
        final invoiceRepo = FakeShopInvoiceRepository();
        final functions = FakeShopInvoiceFunctions(
          products: shopRepo,
          invoices: invoiceRepo,
          now: () => _now,
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/new',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          shopInvoiceFunctions: functions,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        final l10n = _l10n(tester);

        // Intento 1: sin prendas.
        await _tapKey(tester, 'shop-invoice-submit');
        expect(functions.createdCalls, isEmpty);
        expect(
          _collectText(tester, find.byType(Scaffold).last),
          contains(l10n.adminShopInvoiceErrorItemsRequired),
        );

        // Selector de Venta solo muestra activos con stock > 0.
        await _tapKey(tester, 'shop-invoice-add-item');
        expect(
          find.byKey(const ValueKey('shop-invoice-picker-item-pActive')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-invoice-picker-item-pZero')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('shop-invoice-picker-item-pInactive')),
          findsNothing,
        );
        await _tapKey(tester, 'shop-invoice-picker-item-pActive');

        // Intento 2: formato de descuento inválido ("10,999") y sin método de pago.
        await _enterTextByKey(tester, 'shop-invoice-discount', '10,999');
        await _tapKey(tester, 'shop-invoice-submit');
        expect(functions.createdCalls, isEmpty);
        final invalidDiscText = _collectText(
          tester,
          find.byType(Scaffold).last,
        );
        expect(
          invalidDiscText,
          contains(l10n.adminShopInvoiceErrorInvalidDiscount),
        );
        expect(
          invalidDiscText,
          contains(l10n.adminShopInvoiceErrorPaymentRequired),
        );

        // Intento 3: descuento mayor que subtotal (150,00 > 100,00).
        await _enterTextByKey(tester, 'shop-invoice-discount', '150,00');
        await _tapKey(tester, 'shop-invoice-payment-pix');
        await _tapKey(tester, 'shop-invoice-submit');
        expect(functions.createdCalls, isEmpty);
        expect(
          _collectText(tester, find.byType(Scaffold).last),
          contains(l10n.adminShopInvoiceErrorDiscountExceedsTotal),
        );
      },
    );

    testWidgets(
      'CA-9 (RF-13): Venta con 100 % de descuento (precio final R\$ 0,00) se '
      'guarda sin método de pago',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pA',
              name: 'Blusa Cortesía',
              tagCode: 'ETQ-FREE',
              priceCents: 10000,
              stock: 3,
            ),
          ],
        );
        final invoiceRepo = FakeShopInvoiceRepository();

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/new',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        await _tapKey(tester, 'shop-invoice-add-item');
        await _tapKey(tester, 'shop-invoice-picker-item-pA');
        await _enterTextByKey(tester, 'shop-invoice-discount', '100,00');

        // Guarda sin elegir método de pago.
        await _tapKey(tester, 'shop-invoice-submit');

        expect(invoiceRepo.currentInvoices, hasLength(1));
        expect(invoiceRepo.currentInvoices.single.finalTotalCents, 0);
        expect(invoiceRepo.currentInvoices.single.paymentMethod, isNull);
        expect(shopRepo.currentProducts.single.stock, 2);
      },
    );
  });

  group('CA-10, CA-11 y CA-12 (RF-14, RF-17, RF-19): Troca en todas sus '
      'variantes', () {
    testWidgets(
      'CA-10 (RF-14, RF-17): Troca con prendas devueltas y llevadas, descuento '
      'y tarjeta de crédito actualiza ambos stocks atómicamente',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pA',
              name: 'Blusa A',
              tagCode: 'ETQ-A',
              priceCents: 8000,
              stock: 2,
            ),
            _product(
              id: 'pB',
              name: 'Vestido B',
              tagCode: 'ETQ-B',
              priceCents: 12000,
              stock: 4,
            ),
          ],
        );
        final invoiceRepo = FakeShopInvoiceRepository();

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/new',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        final l10n = _l10n(tester);
        await _tapKey(tester, 'shop-invoice-type-exchange');

        // Devuelve 1 de A.
        await _tapKey(tester, 'shop-invoice-add-returned');
        await _tapKey(tester, 'shop-invoice-picker-item-pA');

        // Se lleva 1 de B (A no debe estar disponible en llevadas).
        await _tapKey(tester, 'shop-invoice-add-item');
        expect(
          find.byKey(const ValueKey('shop-invoice-picker-item-pA')),
          findsNothing,
        );
        await _tapKey(tester, 'shop-invoice-picker-item-pB');

        // Descuento R$ 10,00 y tarjeta de crédito.
        await _enterTextByKey(tester, 'shop-invoice-discount', '10,00');
        final totalsText = _collectText(
          tester,
          find.byKey(const ValueKey('shop-invoice-totals')),
        );
        expect(totalsText, contains('80,00'));
        expect(totalsText, contains('120,00'));
        expect(totalsText, contains('40,00'));
        expect(totalsText, contains('30,00'));
        expect(totalsText, contains(l10n.adminShopInvoiceExchangeToCollect));

        await _tapKey(tester, 'shop-invoice-payment-credit_card');
        await _tapKey(tester, 'shop-invoice-submit');

        expect(
          shopRepo.currentProducts.singleWhere((p) => p.id == 'pA').stock,
          3,
        );
        expect(
          shopRepo.currentProducts.singleWhere((p) => p.id == 'pB').stock,
          3,
        );
        expect(invoiceRepo.currentInvoices, hasLength(1));
        final saved = invoiceRepo.currentInvoices.single;
        expect(saved.type, ShopInvoiceType.exchange);
        expect(saved.finalTotalCents, 3000);
        expect(saved.paymentMethod, ShopPaymentMethod.creditCard);
      },
    );

    testWidgets(
      'CA-11 (RF-14, RF-17): Troca sin llevarse nada muestra saldo A favor de '
      'la clienta, no exige método de pago y suma al stock',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pA',
              name: 'Blusa A',
              tagCode: 'ETQ-A',
              priceCents: 8000,
              stock: 1,
            ),
          ],
        );
        final invoiceRepo = FakeShopInvoiceRepository();

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/new',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        final l10n = _l10n(tester);
        await _tapKey(tester, 'shop-invoice-type-exchange');

        await _tapKey(tester, 'shop-invoice-add-returned');
        await _tapKey(tester, 'shop-invoice-picker-item-pA');

        final totalsText = _collectText(
          tester,
          find.byKey(const ValueKey('shop-invoice-totals')),
        );
        expect(totalsText, contains('80,00'));
        expect(totalsText, contains(l10n.adminShopInvoiceExchangeClientFavor));

        // No requiere método de pago.
        await _tapKey(tester, 'shop-invoice-submit');

        expect(shopRepo.currentProducts.single.stock, 2);
        expect(invoiceRepo.currentInvoices, hasLength(1));
        expect(invoiceRepo.currentInvoices.single.finalTotalCents, -8000);
        expect(invoiceRepo.currentInvoices.single.paymentMethod, isNull);
      },
    );

    testWidgets(
      'CA-12 (RF-14, RF-17): Troca devolviendo producto desactivado con '
      'código libre lo reactiva automáticamente y suma al stock',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pD',
              name: 'Camisa Archivada',
              tagCode: 'ETQ-50',
              priceCents: 9000,
              stock: 0,
              isActive: false,
            ),
          ],
        );
        final invoiceRepo = FakeShopInvoiceRepository();

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/new',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        await _tapKey(tester, 'shop-invoice-type-exchange');
        await _tapKey(tester, 'shop-invoice-add-returned');
        await _tapKey(tester, 'shop-invoice-picker-item-pD');
        await _tapKey(tester, 'shop-invoice-submit');

        final updatedD = shopRepo.currentProducts.singleWhere(
          (p) => p.id == 'pD',
        );
        expect(updatedD.stock, 1);
        expect(updatedD.isActive, isTrue);
        expect(invoiceRepo.currentInvoices, hasLength(1));
      },
    );

    testWidgets(
      'CA-12 (RF-19): Troca devolviendo producto desactivado cuyo código ya '
      'usa otro activo bloquea el guardado, avisa y no cambia ningún stock',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pD',
              name: 'Camisa Archivada',
              tagCode: 'ETQ-50',
              priceCents: 9000,
              stock: 0,
              isActive: false,
            ),
            _product(
              id: 'pActiveConflict',
              name: 'Otra Activa',
              tagCode: 'etq-50',
              priceCents: 9500,
              stock: 3,
              isActive: true,
            ),
          ],
        );
        final invoiceRepo = FakeShopInvoiceRepository();

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/new',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        final l10n = _l10n(tester);
        await _tapKey(tester, 'shop-invoice-type-exchange');
        await _tapKey(tester, 'shop-invoice-add-returned');
        await _tapKey(tester, 'shop-invoice-picker-item-pD');
        await _tapKey(tester, 'shop-invoice-submit');

        expect(invoiceRepo.currentInvoices, isEmpty);
        final prodD = shopRepo.currentProducts.singleWhere((p) => p.id == 'pD');
        expect(prodD.stock, 0);
        expect(prodD.isActive, isFalse);
        expect(
          _collectText(tester, find.byType(Scaffold).last),
          contains(
            l10n.adminShopInvoiceErrorDuplicateTagCode(
              'Camisa Archivada',
              'ETQ-50',
            ),
          ),
        );
      },
    );
  });

  group('CA-13 (RF-15, RF-17): Devolución al proveedor con costo editable', () {
    testWidgets(
      'CA-13 (RF-15, RF-17): precarga costo en P1 y 0,00 en P2, permite editar '
      'precio unitario, no pide pago y descuenta stock guardando proveedor y '
      'motivo',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'p1',
              name: 'Blusa P1',
              tagCode: 'ETQ-P1',
              priceCents: 11000,
              costCents: 4500,
              stock: 3,
              supplier: 'Atelier Sul',
            ),
            _product(
              id: 'p2',
              name: 'Falda P2',
              tagCode: 'ETQ-P2',
              priceCents: 9000,
              costCents: null,
              stock: 2,
              supplier: 'Atelier Sul',
            ),
          ],
        );
        final invoiceRepo = FakeShopInvoiceRepository();

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/new',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        await _tapKey(tester, 'shop-invoice-type-supplier_return');

        // No muestra selector de método de pago.
        expect(
          find.byKey(const ValueKey('shop-invoice-payment-pix')),
          findsNothing,
        );

        await _tapKey(tester, 'shop-invoice-add-item');
        await _tapKey(tester, 'shop-invoice-picker-item-p1');
        await _tapKey(tester, 'shop-invoice-add-item');
        await _tapKey(tester, 'shop-invoice-picker-item-p2');

        // Verifica precarga: P1 -> 45,00 y P2 -> 0,00.
        final p1Field = tester.widget<TextFormField>(
          find.byKey(const ValueKey('shop-invoice-line-price-p1')),
        );
        final p2Field = tester.widget<TextFormField>(
          find.byKey(const ValueKey('shop-invoice-line-price-p2')),
        );
        expect(
          p1Field.controller?.text ?? p1Field.initialValue,
          contains('45'),
        );
        expect(p2Field.controller?.text ?? p2Field.initialValue, contains('0'));

        // Edita precio unitario de P2 a 30,00, completa proveedor y motivo.
        await _enterTextByKey(tester, 'shop-invoice-line-price-p2', '30,00');
        await _enterTextByKey(tester, 'shop-invoice-supplier', 'Atelier Sul');
        await _enterTextByKey(
          tester,
          'shop-invoice-notes',
          'Defecto de costura',
        );

        await _tapKey(tester, 'shop-invoice-submit');

        expect(
          shopRepo.currentProducts.singleWhere((p) => p.id == 'p1').stock,
          2,
        );
        expect(
          shopRepo.currentProducts.singleWhere((p) => p.id == 'p2').stock,
          1,
        );
        expect(invoiceRepo.currentInvoices, hasLength(1));
        final saved = invoiceRepo.currentInvoices.single;
        expect(saved.type, ShopInvoiceType.supplierReturn);
        expect(saved.finalTotalCents, 7500); // 4500 + 3000
        expect(saved.paymentMethod, isNull);
        expect(saved.supplier, 'Atelier Sul');
        expect(saved.notes, 'Defecto de costura');
      },
    );
  });

  group(
    'CA-14 (RF-18, RF-20): Concurrencia, progreso y recuperación de error',
    () {
      testWidgets(
        'CA-14 (RF-18, RF-20): mientras guarda deshabilita envío con progreso; '
        'si el servidor rechaza por stock insuficiente, no guarda nada ni toca '
        'otro stock, mantiene el formulario y avisa qué producto falló',
        (tester) async {
          final shopRepo = FakeShopProductRepository(
            initial: [
              _product(
                id: 'p1',
                name: 'Blusa Uno',
                tagCode: 'ETQ-1',
                priceCents: 10000,
                stock: 5,
              ),
              _product(
                id: 'p2',
                name: 'Vestido Dos',
                tagCode: 'ETQ-2',
                priceCents: 15000,
                stock: 2,
              ),
            ],
          );
          final invoiceRepo = FakeShopInvoiceRepository();
          final gate = Completer<void>();
          final functions =
              FakeShopInvoiceFunctions(
                  products: shopRepo,
                  invoices: invoiceRepo,
                  now: () => _now,
                )
                ..createCompleter = gate
                ..createResult = const ShopInvoiceWriteResult.rejected(
                  ShopInvoiceRejection.insufficientStock,
                  productId: 'p2',
                  productName: 'Vestido Dos',
                  availableStock: 0,
                );

          await pumpWebApp(
            tester,
            location: '/admin/shop/invoices/new',
            user: testAdmin,
            shopProductRepository: shopRepo,
            shopInvoiceRepository: invoiceRepo,
            shopInvoiceFunctions: functions,
            overrides: bookingScheduleOverrides(
              bookings: FakeBookingRepository(),
              config: FakeConfigRepository(),
              now: _now,
            ),
          );

          final l10n = _l10n(tester);

          await _tapKey(tester, 'shop-invoice-add-item');
          await _tapKey(tester, 'shop-invoice-picker-item-p1');
          await _tapKey(tester, 'shop-invoice-add-item');
          await _tapKey(tester, 'shop-invoice-picker-item-p2');
          await _tapKey(tester, 'shop-invoice-payment-pix');
          await _enterTextByKey(
            tester,
            'shop-invoice-notes',
            'Pedido especial',
          );

          // Pulsa guardar sin resolver el gate: debe mostrar progreso y bloquear duplicados.
          final submitFinder = find.byKey(
            const ValueKey('shop-invoice-submit'),
          );
          await tester.ensureVisible(submitFinder);
          await tester.pump();
          await tester.tap(submitFinder);
          await tester.pump();

          expect(find.byType(CircularProgressIndicator), findsWidgets);
          // Segundo tap mientras guarda no dispara otra llamada.
          await tester.tap(submitFinder, warnIfMissed: false);
          await tester.pump();
          expect(functions.createdCalls, hasLength(1));

          // El servidor responde con rechazo por stock insuficiente en p2.
          gate.complete();
          await settleWeb(tester);

          // Permanece en el formulario con sus datos y sin modificar stock ni crear factura.
          expect(webLocation(tester).path, '/admin/shop/invoices/new');
          expect(invoiceRepo.currentInvoices, isEmpty);
          expect(
            shopRepo.currentProducts.singleWhere((p) => p.id == 'p1').stock,
            5,
          );
          expect(
            shopRepo.currentProducts.singleWhere((p) => p.id == 'p2').stock,
            2,
          );
          expect(
            find.byKey(const ValueKey('shop-invoice-line-inc-p1')),
            findsOneWidget,
          );

          // Aviso claro indicando el producto afectado.
          final bodyText = _collectText(tester, find.byType(Scaffold).last);
          expect(
            bodyText,
            contains(
              l10n.adminShopInvoiceErrorInsufficientStock('Vestido Dos', 0),
            ),
          );
        },
      );
    },
  );
}
