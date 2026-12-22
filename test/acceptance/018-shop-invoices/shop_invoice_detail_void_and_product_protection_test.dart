// Spec 018 — Detalle de factura (solo lectura e instantánea), anulación
// atómica de Venta y Troca (éxito, stock insuficiente, ya anulada, progreso y
// error) y protección de borrado de productos con historial (CA-15 a CA-19).
import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/repositories/shop_invoice_rejection.dart';
import 'package:shaddai/data/repositories/shop_product_repository.dart';
import 'package:shaddai/features/shop/providers/shop_provider.dart';
import 'package:shaddai/l10n/app_localizations.dart';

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
  int stock = 3,
  bool isActive = true,
  bool hasInvoices = false,
}) => ShopProductModel(
  id: id,
  name: name,
  tagCode: tagCode,
  priceCents: priceCents,
  size: 'M',
  color: 'Negro',
  gender: ShopGender.female,
  category: 'Blusas',
  stock: stock,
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
  String color = 'Esmeralda',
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

AppLocalizations _l10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(Scaffold).last))!;

void main() {
  group('CA-15 (RF-21): Detalle de solo lectura e instantánea inmutable', () {
    testWidgets(
      'CA-15 (RF-21): conserva la instantánea original aunque el producto se '
      'edite después en Stock y muestra fechas en hora del salón sin botones '
      'de editar ni eliminar',
      (tester) async {
        final reporter = FakeErrorReporter();
        // Producto ya fue editado en Stock con otro nombre y otro precio.
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'p1',
              name: 'Blusa Renombrada Hoy',
              tagCode: 'ETQ-NUEVO',
              priceCents: 25000,
              stock: 3,
              hasInvoices: true,
            ),
          ],
        );
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            ShopInvoiceModel(
              id: 'inv-snap',
              type: ShopInvoiceType.sale,
              invoiceDate: DateTime.utc(
                2026,
                11,
                10,
                1,
                30,
              ), // 09/11 22:30 Curitiba
              items: [
                _line(
                  productId: 'p1',
                  name: 'Blusa Original',
                  tagCode: 'ETQ-ORIG',
                  quantity: 2,
                  unitPriceCents: 10000,
                ),
              ],
              itemsTotalCents: 20000,
              grossTotalCents: 20000,
              discountCents: 2000,
              finalTotalCents: 18000,
              paymentMethod: ShopPaymentMethod.pix,
              clientName: 'María López',
              clientPhone: '+55 41 99999-1111',
              notes: 'Entregada en salón',
              createdAt: DateTime.utc(
                2026,
                11,
                10,
                15,
                45,
              ), // 10/11 12:45 Curitiba
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/inv-snap',
          user: testAdmin,
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
            deviceOffset: const Duration(hours: 2),
          ),
        );

        final detailText = _collectText(tester, find.byType(Scaffold).last);
        // Instantánea original, no los datos editados del producto.
        expect(detailText, contains('Blusa Original'));
        expect(detailText, contains('ETQ-ORIG'));
        expect(detailText, isNot(contains('Blusa Renombrada Hoy')));
        expect(detailText, contains('200,00'));
        expect(detailText, contains('20,00'));
        expect(detailText, contains('180,00'));
        expect(detailText, contains('María López'));
        expect(detailText, contains('Pix'));
        expect(detailText, contains('Entregada en salón'));
        // Fechas en hora de Curitiba (UTC-3).
        expect(detailText, contains('09/11'));
        expect(detailText, contains('12:45'));

        // Solo lectura: tiene anular, pero nunca editar ni eliminar.
        expect(
          find.byKey(const ValueKey('shop-invoice-detail-void-button')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('shop-detail-edit')), findsNothing);
        expect(find.byKey(const ValueKey('shop-detail-delete')), findsNothing);
        expect(tester.takeException(), isNull);
        expect(reporter.records, isEmpty);
      },
    );
  });

  group('CA-16 (RF-22, RF-23, RF-25): Anular Venta y revertir stock', () {
    testWidgets(
      'CA-16 (RF-22, RF-23): cancelar el diálogo no cambia nada; confirmar '
      'con motivo marca Anulada, oculta el botón de anular y revierte el '
      'stock de A de 3 a 5',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pA',
              name: 'Blusa A',
              tagCode: 'ETQ-A',
              stock: 3,
              hasInvoices: true,
            ),
          ],
        );
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            ShopInvoiceModel(
              id: 'inv-sale',
              type: ShopInvoiceType.sale,
              invoiceDate: _now,
              items: [
                _line(
                  productId: 'pA',
                  name: 'Blusa A',
                  tagCode: 'ETQ-A',
                  quantity: 2,
                  unitPriceCents: 10000,
                ),
              ],
              itemsTotalCents: 20000,
              grossTotalCents: 20000,
              finalTotalCents: 20000,
              paymentMethod: ShopPaymentMethod.cash,
              createdAt: _now,
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/inv-sale',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        // Abre diálogo y cancela: no cambia nada.
        await _tapKey(tester, 'shop-invoice-detail-void-button');
        expect(
          find.byKey(const ValueKey('shop-invoice-void-dialog')),
          findsOneWidget,
        );
        final cancelLabel = MaterialLocalizations.of(
          tester.element(
            find.byKey(const ValueKey('shop-invoice-void-dialog')),
          ),
        ).cancelButtonLabel;
        await tester.tap(find.text(cancelLabel));
        await settleWeb(tester);

        expect(shopRepo.currentProducts.single.stock, 3);
        expect(invoiceRepo.currentInvoices.single.isActive, isTrue);

        // Vuelve a abrir, escribe motivo y confirma.
        await _tapKey(tester, 'shop-invoice-detail-void-button');
        await tester.enterText(
          find.byKey(const ValueKey('shop-invoice-void-reason')),
          'Clienta canceló la compra',
        );
        await tester.pump();
        await _tapKey(tester, 'shop-invoice-void-confirm');

        // Stock vuelve atómicamente a 5 y factura pasa a Anulada.
        expect(shopRepo.currentProducts.single.stock, 5);
        final voided = invoiceRepo.currentInvoices.single;
        expect(voided.isVoided, isTrue);
        expect(voided.voidReason, 'Clienta canceló la compra');
        expect(voided.voidedAt, isNotNull);

        // El detalle muestra el motivo y oculta el botón de anular.
        expect(
          find.byKey(const ValueKey('shop-invoice-detail-void-button')),
          findsNothing,
        );
        expect(
          _collectText(tester, find.byType(Scaffold).last),
          contains('Clienta canceló la compra'),
        );
      },
    );

    testWidgets(
      'CA-16 (RF-25): mientras anula muestra indicador de progreso y si hay '
      'error mantiene la factura activa y muestra aviso legible',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pA',
              name: 'Blusa A',
              tagCode: 'ETQ-A',
              stock: 3,
              hasInvoices: true,
            ),
          ],
        );
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            ShopInvoiceModel(
              id: 'inv-err',
              type: ShopInvoiceType.sale,
              invoiceDate: _now,
              items: [
                _line(
                  productId: 'pA',
                  name: 'Blusa A',
                  tagCode: 'ETQ-A',
                  quantity: 1,
                ),
              ],
              itemsTotalCents: 10000,
              grossTotalCents: 10000,
              finalTotalCents: 10000,
              paymentMethod: ShopPaymentMethod.pix,
              createdAt: _now,
            ),
          ],
        );
        final gate = Completer<void>();
        final functions =
            FakeShopInvoiceFunctions(
                products: shopRepo,
                invoices: invoiceRepo,
                now: () => _now,
              )
              ..voidCompleter = gate
              ..voidResult = const ShopInvoiceWriteResult.rejected(
                ShopInvoiceRejection.failed,
              );

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/inv-err',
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
        await _tapKey(tester, 'shop-invoice-detail-void-button');
        final confirm = find.byKey(const ValueKey('shop-invoice-void-confirm'));
        await tester.tap(confirm);
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsWidgets);

        gate.complete();
        await settleWeb(tester);

        expect(invoiceRepo.currentInvoices.single.isActive, isTrue);
        expect(
          find.byKey(const ValueKey('shop-invoice-detail-void-button')),
          findsOneWidget,
        );
        expect(
          _collectText(tester, find.byType(Scaffold).last),
          contains(l10n.adminShopInvoiceVoidError),
        );
      },
    );
  });

  group('CA-17 y CA-18 (RF-23, RF-24): Anular Troca (exitosa y bloqueada) '
      'y factura ya anulada', () {
    testWidgets(
      'CA-17 (RF-23): anular una Troca con stock suficiente revierte ambos '
      'productos (A: 2->1, B: 3->4)',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pA',
              name: 'Blusa A',
              tagCode: 'ETQ-A',
              stock: 2,
              hasInvoices: true,
            ),
            _product(
              id: 'pB',
              name: 'Vestido B',
              tagCode: 'ETQ-B',
              stock: 3,
              hasInvoices: true,
            ),
          ],
        );
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            ShopInvoiceModel(
              id: 'inv-exch-ok',
              type: ShopInvoiceType.exchange,
              invoiceDate: _now,
              returnedItems: [
                _line(
                  productId: 'pA',
                  name: 'Blusa A',
                  tagCode: 'ETQ-A',
                  quantity: 1,
                  unitPriceCents: 8000,
                ),
              ],
              items: [
                _line(
                  productId: 'pB',
                  name: 'Vestido B',
                  tagCode: 'ETQ-B',
                  quantity: 1,
                  unitPriceCents: 12000,
                ),
              ],
              itemsTotalCents: 12000,
              returnedTotalCents: 8000,
              grossTotalCents: 4000,
              finalTotalCents: 4000,
              paymentMethod: ShopPaymentMethod.pix,
              createdAt: _now,
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/inv-exch-ok',
          user: testAdmin,
          shopProductRepository: shopRepo,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        await _tapKey(tester, 'shop-invoice-detail-void-button');
        await _tapKey(tester, 'shop-invoice-void-confirm');

        expect(
          shopRepo.currentProducts.singleWhere((p) => p.id == 'pA').stock,
          1,
        );
        expect(
          shopRepo.currentProducts.singleWhere((p) => p.id == 'pB').stock,
          4,
        );
        expect(invoiceRepo.currentInvoices.single.isVoided, isTrue);
      },
    );

    testWidgets(
      'CA-17 (RF-24): anular una Troca cuando A tiene stock 0 es impedido, '
      'no cambia ningún stock, la factura sigue activa y avisa por A',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pA',
              name: 'Blusa A',
              tagCode: 'ETQ-A',
              stock: 0,
              hasInvoices: true,
            ),
            _product(
              id: 'pB',
              name: 'Vestido B',
              tagCode: 'ETQ-B',
              stock: 3,
              hasInvoices: true,
            ),
          ],
        );
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            ShopInvoiceModel(
              id: 'inv-exch-blocked',
              type: ShopInvoiceType.exchange,
              invoiceDate: _now,
              returnedItems: [
                _line(
                  productId: 'pA',
                  name: 'Blusa A',
                  tagCode: 'ETQ-A',
                  quantity: 1,
                  unitPriceCents: 8000,
                ),
              ],
              items: [
                _line(
                  productId: 'pB',
                  name: 'Vestido B',
                  tagCode: 'ETQ-B',
                  quantity: 1,
                  unitPriceCents: 12000,
                ),
              ],
              itemsTotalCents: 12000,
              returnedTotalCents: 8000,
              grossTotalCents: 4000,
              finalTotalCents: 4000,
              paymentMethod: ShopPaymentMethod.pix,
              createdAt: _now,
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/inv-exch-blocked',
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
        await _tapKey(tester, 'shop-invoice-detail-void-button');
        await _tapKey(tester, 'shop-invoice-void-confirm');

        expect(
          shopRepo.currentProducts.singleWhere((p) => p.id == 'pA').stock,
          0,
        );
        expect(
          shopRepo.currentProducts.singleWhere((p) => p.id == 'pB').stock,
          3,
        );
        expect(invoiceRepo.currentInvoices.single.isActive, isTrue);
        expect(
          _collectText(tester, find.byType(Scaffold).last),
          contains(
            l10n.adminShopInvoiceErrorVoidInsufficientStock('Blusa A', 0),
          ),
        );
      },
    );

    testWidgets(
      'CA-18 (RF-23): si la factura ya fue anulada en otro dispositivo, '
      'muestra aviso informativo sin alterar stock',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pA',
              name: 'Blusa A',
              tagCode: 'ETQ-A',
              stock: 5,
              hasInvoices: true,
            ),
          ],
        );
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            ShopInvoiceModel(
              id: 'inv-already',
              type: ShopInvoiceType.sale,
              invoiceDate: _now,
              items: [
                _line(
                  productId: 'pA',
                  name: 'Blusa A',
                  tagCode: 'ETQ-A',
                  quantity: 2,
                ),
              ],
              itemsTotalCents: 20000,
              grossTotalCents: 20000,
              finalTotalCents: 20000,
              paymentMethod: ShopPaymentMethod.pix,
              createdAt: _now,
            ),
          ],
        );
        final functions =
            FakeShopInvoiceFunctions(
                products: shopRepo,
                invoices: invoiceRepo,
                now: () => _now,
              )
              ..voidResult = const ShopInvoiceWriteResult.rejected(
                ShopInvoiceRejection.alreadyVoided,
              );

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices/inv-already',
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
        await _tapKey(tester, 'shop-invoice-detail-void-button');
        await _tapKey(tester, 'shop-invoice-void-confirm');

        expect(shopRepo.currentProducts.single.stock, 5);
        expect(
          _collectText(tester, find.byType(Scaffold).last),
          contains(l10n.adminShopInvoiceErrorAlreadyVoided),
        );
      },
    );
  });

  group('CA-19 (RF-26, RF-27, RF-28): Protección de borrado de productos con '
      'facturas', () {
    testWidgets(
      'CA-19 (RF-27): producto X con facturas (activo) oculta Eliminar, '
      'mantiene Desactivar y muestra nota de historial',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pX',
              name: 'Blusa Facturada',
              tagCode: 'ETQ-X',
              isActive: true,
              hasInvoices: true,
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/pX',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        expect(find.byKey(const ValueKey('shop-detail-delete')), findsNothing);
        expect(
          find.byKey(const ValueKey('shop-detail-deactivate')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-detail-has-invoices-note')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'CA-19 (RF-27): producto X con facturas (desactivado) oculta Eliminar, '
      'mantiene Reactivar y muestra nota de historial',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pX',
              name: 'Blusa Archivada Facturada',
              tagCode: 'ETQ-X2',
              isActive: false,
              hasInvoices: true,
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/pX',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        expect(find.byKey(const ValueKey('shop-detail-delete')), findsNothing);
        expect(
          find.byKey(const ValueKey('shop-detail-reactivate')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-detail-has-invoices-note')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'CA-19 (RF-27): producto Y sin facturas conserva Eliminar como en la 017',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pY',
              name: 'Blusa Nueva',
              tagCode: 'ETQ-Y',
              hasInvoices: false,
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/pY',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        expect(
          find.byKey(const ValueKey('shop-detail-delete')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-detail-has-invoices-note')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'CA-19 (RF-26, RF-28): si por concurrencia el servidor rechaza el '
      'borrado con ShopProductInUseException, shopActions devuelve inUse y la '
      'UI avisa que debe desactivarlo sin borrar el producto',
      (tester) async {
        final shopRepo = FakeShopProductRepository(
          initial: [
            _product(
              id: 'pY',
              name: 'Blusa Concurrente',
              tagCode: 'ETQ-CONC',
              hasInvoices: false,
            ),
          ],
        )..inUseError = const ShopProductInUseException();

        // Verifica el estado tipado de ShopActionResult.inUse().
        const inUseResult = ShopActionResult.inUse();
        expect(inUseResult.isInUse, isTrue);
        expect(inUseResult.status, ShopActionStatus.inUse);

        // Y en la UI: al confirmar Eliminar muestra aviso de uso y conserva pY.
        await pumpWebApp(
          tester,
          location: '/admin/shop/pY',
          user: testAdmin,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        final l10n = _l10n(tester);
        await _tapKey(tester, 'shop-detail-delete');
        await _tapKey(tester, 'shop-delete-confirm');

        expect(shopRepo.currentProducts, hasLength(1));
        expect(
          _collectText(tester, find.byType(Scaffold).last),
          contains(l10n.adminShopDeleteInUseError),
        );
      },
    );
  });
}
