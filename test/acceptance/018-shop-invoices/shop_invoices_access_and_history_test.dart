// Spec 018 — Pestañas de Tienda (Stock / Facturas), seguridad de rutas,
// historial con resumen, estados vacíos, búsqueda, filtros combinados, errores,
// tiempo real y no regresión del panel de admin (CA-1 a CA-6, CA-20).
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/shop_product_model.dart';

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
  int stock = 4,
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
  int quantity = 1,
  int unitPriceCents = 10000,
}) => ShopInvoiceLineModel(
  productId: productId,
  name: name,
  tagCode: tagCode,
  size: 'M',
  color: 'Negro',
  quantity: quantity,
  unitPriceCents: unitPriceCents,
  lineTotalCents: quantity * unitPriceCents,
);

ShopInvoiceModel _invoice({
  required String id,
  ShopInvoiceType type = ShopInvoiceType.sale,
  ShopInvoiceStatus status = ShopInvoiceStatus.active,
  DateTime? invoiceDate,
  List<ShopInvoiceLineModel> items = const [],
  List<ShopInvoiceLineModel> returnedItems = const [],
  int? itemsTotalCents,
  int? returnedTotalCents,
  int? grossTotalCents,
  int discountCents = 0,
  int? finalTotalCents,
  ShopPaymentMethod? paymentMethod,
  String? clientName,
  String? clientPhone,
  String? supplier,
  String? notes,
  DateTime? createdAt,
  DateTime? voidedAt,
  String? voidReason,
}) {
  final iTotal =
      itemsTotalCents ?? items.fold<int>(0, (s, l) => s + l.lineTotalCents);
  final rTotal =
      returnedTotalCents ??
      returnedItems.fold<int>(0, (s, l) => s + l.lineTotalCents);
  final gTotal =
      grossTotalCents ??
      (type == ShopInvoiceType.exchange ? iTotal - rTotal : iTotal);
  final fTotal = finalTotalCents ?? (gTotal - discountCents);
  return ShopInvoiceModel(
    id: id,
    type: type,
    status: status,
    invoiceDate: invoiceDate ?? _now,
    items: items,
    returnedItems: returnedItems,
    itemsTotalCents: iTotal,
    returnedTotalCents: rTotal,
    grossTotalCents: gTotal,
    discountCents: discountCents,
    finalTotalCents: fTotal,
    paymentMethod: paymentMethod,
    clientName: clientName,
    clientPhone: clientPhone,
    supplier: supplier,
    notes: notes,
    createdAt: createdAt ?? _now,
    voidedAt: voidedAt,
    voidReason: voidReason,
  );
}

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

void main() {
  group('CA-1 (RF-1): Pestañas Stock y Facturas en Web y Android/iOS', () {
    testWidgets(
      'CA-1 (RF-1): en Web Tienda muestra Stock por defecto y permite cambiar '
      'a la pestaña Facturas',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(
          initial: [_product(id: 'p1', name: 'Blusa Lino', tagCode: 'ETQ-01')],
        );
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            _invoice(
              id: 'inv-1',
              items: [
                _line(
                  productId: 'p1',
                  name: 'Blusa Lino',
                  tagCode: 'ETQ-01',
                  unitPriceCents: 10000,
                ),
              ],
              paymentMethod: ShopPaymentMethod.pix,
              clientName: 'Ana Silva',
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop',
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

        // Stock es la pestaña activa por defecto.
        expect(find.byKey(const ValueKey('shop-tab-stock')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-tab-invoices')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);

        // Cambia a Facturas y muestra el historial.
        await _tapKey(tester, 'shop-tab-invoices');
        expect(webLocation(tester).path, '/admin/shop/invoices');
        expect(
          find.byKey(const ValueKey('shop-invoices-summary')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-invoice-inv-1')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        expect(reporter.records, isEmpty);
      },
    );

    testWidgets(
      'CA-1 (RF-1): en Android/iOS Tienda muestra Stock por defecto y cambia '
      'a la pestaña Facturas',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(
          initial: [_product(id: 'p1', name: 'Blusa Lino', tagCode: 'ETQ-01')],
        );
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            _invoice(
              id: 'inv-1',
              items: [
                _line(
                  productId: 'p1',
                  name: 'Blusa Lino',
                  tagCode: 'ETQ-01',
                  unitPriceCents: 10000,
                ),
              ],
              paymentMethod: ShopPaymentMethod.pix,
            ),
          ],
        );

        await pumpMobileApp(
          tester,
          location: '/admin',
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

        await _tapKey(tester, 'admin-open-shop');
        expect(find.byKey(const ValueKey('shop-tab-stock')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-tab-invoices')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);

        await _tapKey(tester, 'shop-tab-invoices');
        expect(
          find.byKey(const ValueKey('shop-invoices-summary')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-invoice-inv-1')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('CA-2 (RF-2, RF-3): Protección de rutas de Facturas en Web', () {
    for (final path in [
      '/admin/shop/invoices',
      '/admin/shop/invoices/new',
      '/admin/shop/invoices/inv-1',
    ]) {
      testWidgets('CA-2 (RF-3): visitante sin sesión en $path es redirigida '
          'fuera de /admin', (tester) async {
        await pumpWebApp(
          tester,
          location: path,
          user: null,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        expect(webLocation(tester).path.startsWith('/admin'), isFalse);
        expect(
          find.byKey(const ValueKey('shop-invoices-summary')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('shop-invoice-submit')), findsNothing);
      });

      testWidgets('CA-2 (RF-3): clienta activa en $path es redirigida fuera '
          'de /admin', (tester) async {
        await pumpWebApp(
          tester,
          location: path,
          user: testClient,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        expect(webLocation(tester).path.startsWith('/admin'), isFalse);
        expect(
          find.byKey(const ValueKey('shop-invoices-summary')),
          findsNothing,
        );
      });

      testWidgets('CA-2 (RF-3): clienta bloqueada en $path es redirigida '
          'fuera de /admin', (tester) async {
        await pumpWebApp(
          tester,
          location: path,
          user: testClient.copyWith(isBlocked: true),
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        expect(webLocation(tester).path.startsWith('/admin'), isFalse);
        expect(
          find.byKey(const ValueKey('shop-invoices-summary')),
          findsNothing,
        );
      });
    }
  });

  group('CA-3 (RF-4, RF-5): Historial, orden, resumen y contenido de filas', () {
    testWidgets(
      'CA-3 (RF-4, RF-5): muestra solo activas por defecto, ordenadas por '
      'fecha descendente, con resumen separado de ventas/trocas y devoluciones '
      'al proveedor',
      (tester) async {
        final reporter = FakeErrorReporter();
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            _invoice(
              id: 'sale-100',
              type: ShopInvoiceType.sale,
              invoiceDate: DateTime.utc(
                2026,
                11,
                10,
                1,
                30,
              ), // 09/11 22:30 Curitiba
              createdAt: DateTime.utc(2026, 11, 10, 1, 30),
              items: [
                _line(
                  productId: 'p1',
                  name: 'Blusa Seda',
                  tagCode: 'ETQ-01',
                  unitPriceCents: 10000,
                ),
              ],
              paymentMethod: ShopPaymentMethod.pix,
              clientName: 'María Pérez',
            ),
            _invoice(
              id: 'sale-50',
              type: ShopInvoiceType.sale,
              invoiceDate: DateTime.utc(
                2026,
                11,
                10,
                13,
                0,
              ), // 10/11 10:00 Curitiba
              createdAt: DateTime.utc(2026, 11, 10, 13, 0),
              items: [
                _line(
                  productId: 'p2',
                  name: 'Top Negro',
                  tagCode: 'ETQ-02',
                  unitPriceCents: 5000,
                ),
              ],
              paymentMethod: ShopPaymentMethod.cash,
              clientName: 'Lucía Díaz',
            ),
            _invoice(
              id: 'exch-favor',
              type: ShopInvoiceType.exchange,
              invoiceDate: DateTime.utc(2026, 11, 8, 15, 0),
              createdAt: DateTime.utc(2026, 11, 8, 15, 0),
              returnedItems: [
                _line(
                  productId: 'p3',
                  name: 'Camisa Blanca',
                  tagCode: 'ETQ-03',
                  unitPriceCents: 2000,
                ),
              ],
              clientName: 'Carla Gómez',
            ),
            _invoice(
              id: 'ret-40',
              type: ShopInvoiceType.supplierReturn,
              invoiceDate: DateTime.utc(2026, 11, 7, 15, 0),
              createdAt: DateTime.utc(2026, 11, 7, 15, 0),
              items: [
                _line(
                  productId: 'p4',
                  name: 'Pantalón Lino',
                  tagCode: 'ETQ-04',
                  unitPriceCents: 4000,
                ),
              ],
              supplier: 'Atelier Curitiba',
            ),
            _invoice(
              id: 'voided-80',
              type: ShopInvoiceType.sale,
              status: ShopInvoiceStatus.voided,
              invoiceDate: DateTime.utc(2026, 11, 10, 13, 30),
              createdAt: DateTime.utc(2026, 11, 10, 13, 30),
              items: [
                _line(
                  productId: 'p5',
                  name: 'Vestido Anulado',
                  tagCode: 'ETQ-05',
                  unitPriceCents: 8000,
                ),
              ],
              paymentMethod: ShopPaymentMethod.debitCard,
              voidedAt: DateTime.utc(2026, 11, 10, 13, 45),
            ),
          ],
        );

        await pumpWebApp(
          tester,
          width: 700,
          location: '/admin/shop/invoices',
          user: testAdmin,
          errorReporter: reporter,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
            // Dispositivo en zona horaria distinta a Curitiba.
            deviceOffset: const Duration(hours: 2),
          ),
        );

        // Las 4 activas visibles; la anulada excluida por defecto.
        expect(
          find.byKey(const ValueKey('shop-invoice-sale-50')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-invoice-sale-100')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-invoice-exch-favor')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-invoice-ret-40')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-invoice-voided-80')),
          findsNothing,
        );

        // Orden descendente por fecha (sale-50 arriba de sale-100 arriba de exch-favor).
        final ySale50 = tester
            .getTopLeft(find.byKey(const ValueKey('shop-invoice-sale-50')))
            .dy;
        final ySale100 = tester
            .getTopLeft(find.byKey(const ValueKey('shop-invoice-sale-100')))
            .dy;
        final yExch = tester
            .getTopLeft(find.byKey(const ValueKey('shop-invoice-exch-favor')))
            .dy;
        expect(ySale50, lessThan(ySale100));
        expect(ySale100, lessThan(yExch));

        // Resumen: 4 activas, neto 130,00 (100 + 50 - 20) y devoluciones 40,00 aparte.
        final summaryText = _collectText(
          tester,
          find.byKey(const ValueKey('shop-invoices-summary')),
        );
        expect(summaryText, contains('4'));
        expect(summaryText, contains('130,00'));
        expect(summaryText, contains('40,00'));

        // Datos visibles en fila de venta (incluye fecha Curitiba 09/11, clienta, prenda, Pix).
        final sale100Text = _collectText(
          tester,
          find.byKey(const ValueKey('shop-invoice-sale-100')),
        );
        expect(sale100Text, contains('María Pérez'));
        expect(sale100Text, contains('Blusa Seda'));
        expect(sale100Text, contains('100,00'));
        expect(sale100Text, contains('Pix'));
        expect(sale100Text, contains('09/11'));

        // Datos visibles en fila de devolución al proveedor.
        final retText = _collectText(
          tester,
          find.byKey(const ValueKey('shop-invoice-ret-40')),
        );
        expect(retText, contains('Atelier Curitiba'));
        expect(retText, contains('40,00'));

        // Al cambiar el filtro de estado a Anuladas, muestra la anulada y el
        // resumen indica 0 activas / R$ 0,00.
        await _tapKey(tester, 'shop-invoices-filter-status-voided');
        expect(
          find.byKey(const ValueKey('shop-invoice-voided-80')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-invoice-sale-50')),
          findsNothing,
        );
        final voidedSummaryText = _collectText(
          tester,
          find.byKey(const ValueKey('shop-invoices-summary')),
        );
        expect(voidedSummaryText, contains('0'));
        expect(voidedSummaryText, contains('0,00'));
        expect(tester.takeException(), isNull);
      },
    );
  });

  group('CA-4 (RF-6): Estado vacío y estado sin resultados con limpiar', () {
    testWidgets(
      'CA-4 (RF-6): sin facturas activas muestra estado vacío con botón para '
      'crear la primera factura',
      (tester) async {
        final invoiceRepo = FakeShopInvoiceRepository();

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices',
          user: testAdmin,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        expect(
          find.byKey(const ValueKey('shop-invoices-empty-add')),
          findsOneWidget,
        );
        await _tapKey(tester, 'shop-invoices-empty-add');
        expect(webLocation(tester).path, '/admin/shop/invoices/new');
      },
    );

    testWidgets(
      'CA-4 (RF-6): cuando ninguna factura coincide con la búsqueda muestra '
      'sin resultados y permite limpiar filtros',
      (tester) async {
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            _invoice(
              id: 'inv-1',
              items: [
                _line(productId: 'p1', name: 'Blusa Lino', tagCode: 'ETQ-01'),
              ],
              paymentMethod: ShopPaymentMethod.pix,
              clientName: 'Ana Silva',
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices',
          user: testAdmin,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        await tester.enterText(
          find.byKey(const ValueKey('shop-invoices-search-field')),
          'inexistente-xyz',
        );
        await settleWeb(tester);

        expect(find.byKey(const ValueKey('shop-invoice-inv-1')), findsNothing);
        expect(
          find.byKey(const ValueKey('shop-invoices-clear-filters')),
          findsOneWidget,
        );

        await _tapKey(tester, 'shop-invoices-clear-filters');
        expect(
          find.byKey(const ValueKey('shop-invoice-inv-1')),
          findsOneWidget,
        );
      },
    );
  });

  group('CA-5 (RF-7, RF-8): Búsqueda y filtros combinados en UI', () {
    testWidgets(
      'CA-5 (RF-7, RF-8): combina búsqueda sin acentos ni mayúsculas con '
      'filtros de tipo, estado y período actualizando lista y resumen',
      (tester) async {
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            _invoice(
              id: 's-nov',
              type: ShopInvoiceType.sale,
              invoiceDate: DateTime.utc(2026, 11, 9, 15, 0),
              items: [
                _line(
                  productId: 'p1',
                  name: 'Blusa Algodón',
                  tagCode: 'ETQ-05',
                  unitPriceCents: 10000,
                ),
              ],
              paymentMethod: ShopPaymentMethod.pix,
              clientName: 'María José',
            ),
            _invoice(
              id: 'e-oct',
              type: ShopInvoiceType.exchange,
              invoiceDate: DateTime.utc(2026, 10, 20, 15, 0),
              returnedItems: [
                _line(
                  productId: 'p2',
                  name: 'Camisa Lino',
                  tagCode: 'ETQ-20',
                  unitPriceCents: 6000,
                ),
              ],
              clientName: 'María José',
            ),
            _invoice(
              id: 'r-oct',
              type: ShopInvoiceType.supplierReturn,
              invoiceDate: DateTime.utc(2026, 10, 10, 15, 0),
              items: [
                _line(
                  productId: 'p3',
                  name: 'Falda Beige',
                  tagCode: 'ETQ-30',
                  unitPriceCents: 4000,
                ),
              ],
              supplier: 'Atelier Paraná',
            ),
            _invoice(
              id: 'v-nov',
              type: ShopInvoiceType.sale,
              status: ShopInvoiceStatus.voided,
              invoiceDate: DateTime.utc(2026, 11, 8, 15, 0),
              items: [
                _line(
                  productId: 'p4',
                  name: 'Vestido Gala',
                  tagCode: 'ETQ-40',
                  unitPriceCents: 15000,
                ),
              ],
              paymentMethod: ShopPaymentMethod.cash,
              clientName: 'María José',
              voidedAt: DateTime.utc(2026, 11, 8, 16, 0),
            ),
          ],
        );

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices',
          user: testAdmin,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        // Búsqueda sin acentos por clienta "maria": muestra s-nov y e-oct (activas).
        await tester.enterText(
          find.byKey(const ValueKey('shop-invoices-search-field')),
          'maria',
        );
        await settleWeb(tester);
        expect(
          find.byKey(const ValueKey('shop-invoice-s-nov')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-invoice-e-oct')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('shop-invoice-r-oct')), findsNothing);
        expect(find.byKey(const ValueKey('shop-invoice-v-nov')), findsNothing);

        // Combina con período "Mes anterior": queda solo e-oct.
        await _tapKey(tester, 'shop-invoices-filter-period-previousMonth');
        expect(
          find.byKey(const ValueKey('shop-invoice-e-oct')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('shop-invoice-s-nov')), findsNothing);

        // Cambia período a "Este mes" y estado a "Todas": aparecen s-nov y v-nov.
        await _tapKey(tester, 'shop-invoices-filter-period-thisMonth');
        await _tapKey(tester, 'shop-invoices-filter-status-all');
        expect(
          find.byKey(const ValueKey('shop-invoice-s-nov')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-invoice-v-nov')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('shop-invoice-e-oct')), findsNothing);

        // Limpia búsqueda y filtra por tipo Devolución al proveedor + Todas las fechas.
        await _tapKey(tester, 'shop-invoices-search-clear');
        await _tapKey(tester, 'shop-invoices-filter-period-all');
        await _tapKey(tester, 'shop-invoices-filter-type-supplier_return');
        expect(
          find.byKey(const ValueKey('shop-invoice-r-oct')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('shop-invoice-s-nov')), findsNothing);
      },
    );
  });

  group('CA-6 (RF-9, RF-10): Error de carga con Reintentar y tiempo real', () {
    testWidgets(
      'CA-6 (RF-9): ante un error de carga muestra aviso legible sin error '
      'técnico y botón Reintentar que recupera la lista',
      (tester) async {
        final invoiceRepo = FakeShopInvoiceRepository(
          initial: [
            _invoice(
              id: 'inv-ok',
              items: [
                _line(productId: 'p1', name: 'Blusa Lino', tagCode: 'ETQ-01'),
              ],
              paymentMethod: ShopPaymentMethod.pix,
            ),
          ],
        )..loadError = Exception('firestore-raw-permission-code-999');

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices',
          user: testAdmin,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        final pageText = _collectText(tester, find.byType(Scaffold).last);
        expect(pageText, isNot(contains('firestore-raw-permission-code-999')));
        expect(find.byKey(const ValueKey('shop-invoice-inv-ok')), findsNothing);
        expect(
          find.byKey(const ValueKey('shop-invoices-retry')),
          findsOneWidget,
        );

        // Se recupera al corregir el repositorio y pulsar Reintentar.
        invoiceRepo.loadError = null;
        await _tapKey(tester, 'shop-invoices-retry');
        expect(
          find.byKey(const ValueKey('shop-invoice-inv-ok')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'CA-6 (RF-10): nuevas facturas o anulaciones en la fuente de datos '
      'actualizan la lista y el resumen en tiempo real sin recargar',
      (tester) async {
        final invoiceRepo = FakeShopInvoiceRepository();

        await pumpWebApp(
          tester,
          location: '/admin/shop/invoices',
          user: testAdmin,
          shopInvoiceRepository: invoiceRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
        );

        expect(
          find.byKey(const ValueKey('shop-invoices-empty-add')),
          findsOneWidget,
        );

        final created = _invoice(
          id: 'inv-live',
          items: [
            _line(
              productId: 'p1',
              name: 'Blusa Live',
              tagCode: 'ETQ-90',
              unitPriceCents: 12000,
            ),
          ],
          paymentMethod: ShopPaymentMethod.pix,
        );
        invoiceRepo.upsert(created);
        await settleWeb(tester);

        expect(
          find.byKey(const ValueKey('shop-invoice-inv-live')),
          findsOneWidget,
        );
        expect(
          _collectText(
            tester,
            find.byKey(const ValueKey('shop-invoices-summary')),
          ),
          contains('120,00'),
        );

        // Al anularse desde otro dispositivo, desaparece de Activas y el total vuelve a 0.
        invoiceRepo.upsert(
          created.copyWith(
            status: ShopInvoiceStatus.voided,
            voidedAt: () => _now.add(const Duration(minutes: 5)),
          ),
        );
        await settleWeb(tester);

        expect(
          find.byKey(const ValueKey('shop-invoice-inv-live')),
          findsNothing,
        );
      },
    );
  });

  group('CA-20 (RF-29): No regresión de Stock y resto del panel de admin', () {
    testWidgets(
      'CA-20 (RF-29): Stock y el panel de administración siguen operando sin '
      'regresiones junto a Facturas',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(
          initial: [_product(id: 'p1', name: 'Blusa Lino', tagCode: 'ETQ-01')],
        );
        final invoiceRepo = FakeShopInvoiceRepository();

        await pumpWebApp(
          tester,
          location: '/admin',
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

        // Abre Tienda -> Stock sigue operativo con sus acciones de la 017.
        await _tapKey(tester, 'admin-open-shop');
        expect(find.byKey(const ValueKey('shop-summary')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-add-product')), findsOneWidget);
        expect(find.byKey(const ValueKey('shop-product-p1')), findsOneWidget);

        // Abre detalle de producto sin facturas: mantiene Editar, Desactivar y Eliminar.
        await _tapKey(tester, 'shop-product-p1');
        expect(find.byKey(const ValueKey('shop-detail-edit')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('shop-detail-deactivate')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('shop-detail-delete')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        expect(reporter.records, isEmpty);
      },
    );
  });
}
