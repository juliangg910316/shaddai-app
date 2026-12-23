import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/features/shop/presentation/admin_shop_invoice_detail_view.dart';
import 'package:shaddai/features/shop/presentation/admin_shop_invoices_tab.dart';

import '../../../helpers/fake_booking.dart';
import '../../../helpers/fake_config.dart';
import '../../../helpers/fake_session.dart';
import '../../../helpers/fake_shop_invoices.dart';
import '../../../helpers/pump_app.dart';
import '../../../helpers/pump_web_app.dart';

final _now = DateTime.utc(2026, 11, 20, 15, 0); // 12:00 Curitiba

ShopInvoiceModel _sale({
  required String id,
  required DateTime invoiceDate,
  required int totalCents,
  String? clientName,
  String? clientPhone,
  String itemName = 'Vestido Lino',
  String tagCode = 'VL-01',
  int quantity = 1,
  ShopPaymentMethod? paymentMethod = ShopPaymentMethod.pix,
  ShopInvoiceStatus status = ShopInvoiceStatus.active,
}) => ShopInvoiceModel(
  id: id,
  type: ShopInvoiceType.sale,
  status: status,
  invoiceDate: invoiceDate,
  items: [
    ShopInvoiceLineModel(
      productId: 'p-$id',
      name: itemName,
      tagCode: tagCode,
      size: 'M',
      color: 'Beige',
      quantity: quantity,
      unitPriceCents: totalCents ~/ quantity,
      lineTotalCents: totalCents,
    ),
  ],
  itemsTotalCents: totalCents,
  grossTotalCents: totalCents,
  finalTotalCents: totalCents,
  paymentMethod: paymentMethod,
  clientName: clientName,
  clientPhone: clientPhone,
  createdAt: invoiceDate,
  voidedAt: status == ShopInvoiceStatus.voided ? invoiceDate : null,
);

ShopInvoiceModel _exchange({
  required String id,
  required DateTime invoiceDate,
  required int returnedCents,
  required int takenCents,
  String? clientName,
  ShopPaymentMethod? paymentMethod,
}) {
  final diff = takenCents - returnedCents;
  return ShopInvoiceModel(
    id: id,
    type: ShopInvoiceType.exchange,
    invoiceDate: invoiceDate,
    returnedItems: [
      ShopInvoiceLineModel(
        productId: 'pr-$id',
        name: 'Blusa Seda',
        tagCode: 'BS-02',
        size: 'P',
        color: 'Blanco',
        quantity: 1,
        unitPriceCents: returnedCents,
        lineTotalCents: returnedCents,
      ),
    ],
    items: takenCents > 0
        ? [
            ShopInvoiceLineModel(
              productId: 'pt-$id',
              name: 'Falda Midi',
              tagCode: 'FM-03',
              size: 'M',
              color: 'Negro',
              quantity: 1,
              unitPriceCents: takenCents,
              lineTotalCents: takenCents,
            ),
          ]
        : const [],
    returnedTotalCents: returnedCents,
    itemsTotalCents: takenCents,
    grossTotalCents: diff,
    finalTotalCents: diff,
    paymentMethod: paymentMethod,
    clientName: clientName,
    createdAt: invoiceDate,
  );
}

ShopInvoiceModel _supplierReturn({
  required String id,
  required DateTime invoiceDate,
  required int totalCents,
  String? supplier,
}) => ShopInvoiceModel(
  id: id,
  type: ShopInvoiceType.supplierReturn,
  invoiceDate: invoiceDate,
  items: [
    ShopInvoiceLineModel(
      productId: 'ps-$id',
      name: 'Camisa Algodón',
      tagCode: 'CA-04',
      size: 'G',
      color: 'Azul',
      quantity: 2,
      unitPriceCents: totalCents ~/ 2,
      lineTotalCents: totalCents,
    ),
  ],
  itemsTotalCents: totalCents,
  grossTotalCents: totalCents,
  finalTotalCents: totalCents,
  supplier: supplier,
  createdAt: invoiceDate,
);

void main() {
  testWidgets(
    'muestra resumen de activas con devoluciones aparte, orden descendente y contenido de tarjetas',
    (tester) async {
      final repo = FakeShopInvoiceRepository(
        initial: [
          _sale(
            id: 's1',
            invoiceDate: DateTime.utc(2026, 11, 18, 12, 0),
            totalCents: 10000,
            clientName: 'María López',
            paymentMethod: ShopPaymentMethod.pix,
          ),
          _sale(
            id: 's2',
            invoiceDate: DateTime.utc(2026, 11, 19, 12, 0),
            totalCents: 5000,
            clientName: 'Ana Silva',
            paymentMethod: ShopPaymentMethod.cash,
          ),
          _exchange(
            id: 'e1',
            invoiceDate: DateTime.utc(2026, 11, 20, 12, 0),
            returnedCents: 6000,
            takenCents: 4000,
            clientName: 'Lucía Costa',
          ),
          _supplierReturn(
            id: 'sr1',
            invoiceDate: DateTime.utc(2026, 11, 17, 12, 0),
            totalCents: 4000,
            supplier: 'Atelier Norte',
          ),
          _sale(
            id: 'v1',
            invoiceDate: DateTime.utc(2026, 11, 20, 14, 0),
            totalCents: 8000,
            clientName: 'Anulada Oculta',
            status: ShopInvoiceStatus.voided,
          ),
        ],
      );

      await pumpApp(
        tester,
        home: const Scaffold(body: AdminShopInvoicesTab()),
        shopInvoiceRepository: repo,
        overrides: bookingScheduleOverrides(
          bookings: FakeBookingRepository(),
          config: FakeConfigRepository(),
          now: _now,
        ),
      );
      await tester.pumpAndSettle();

      final summary = find.byKey(const ValueKey('shop-invoices-summary'));
      expect(summary, findsOneWidget);
      expect(
        find.descendant(
          of: summary,
          matching: find.textContaining('4 facturas'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: summary,
          matching: find.textContaining('R\$ 130,00'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: summary,
          matching: find.textContaining('R\$ 40,00'),
        ),
        findsOneWidget,
      );

      expect(find.byKey(const ValueKey('shop-invoice-e1')), findsOneWidget);
      expect(find.byKey(const ValueKey('shop-invoice-s2')), findsOneWidget);
      expect(find.byKey(const ValueKey('shop-invoice-s1')), findsOneWidget);
      expect(find.byKey(const ValueKey('shop-invoice-sr1')), findsOneWidget);
      expect(find.byKey(const ValueKey('shop-invoice-v1')), findsNothing);

      // Orden descendente: e1 arriba de s2 arriba de s1 arriba de sr1.
      final yE1 = tester
          .getTopLeft(find.byKey(const ValueKey('shop-invoice-e1')))
          .dy;
      final yS2 = tester
          .getTopLeft(find.byKey(const ValueKey('shop-invoice-s2')))
          .dy;
      final yS1 = tester
          .getTopLeft(find.byKey(const ValueKey('shop-invoice-s1')))
          .dy;
      final ySr1 = tester
          .getTopLeft(find.byKey(const ValueKey('shop-invoice-sr1')))
          .dy;
      expect(yE1, lessThan(yS2));
      expect(yS2, lessThan(yS1));
      expect(yS1, lessThan(ySr1));

      // Troca muestra etiqueta "A favor de la clienta" y -R$ 20,00.
      final cardE1 = find.byKey(const ValueKey('shop-invoice-e1'));
      expect(
        find.descendant(
          of: cardE1,
          matching: find.textContaining('A favor de la clienta'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: cardE1,
          matching: find.textContaining('-R\$ 20,00'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'filtros combinados de estado, tipo, período y búsqueda sin acentos + limpiar',
    (tester) async {
      final repo = FakeShopInvoiceRepository(
        initial: [
          _sale(
            id: 'nov-sale',
            invoiceDate: DateTime.utc(2026, 11, 15, 12, 0),
            totalCents: 9000,
            clientName: 'Sofía Ñuñez',
            itemName: 'Vestido Étnico',
            tagCode: 'VE-10',
          ),
          _sale(
            id: 'oct-sale',
            invoiceDate: DateTime.utc(2026, 10, 10, 12, 0),
            totalCents: 7000,
            clientName: 'Clara Dias',
          ),
          _sale(
            id: 'voided-sale',
            invoiceDate: DateTime.utc(2026, 11, 18, 12, 0),
            totalCents: 12000,
            clientName: 'Paula Void',
            status: ShopInvoiceStatus.voided,
          ),
        ],
      );

      await pumpApp(
        tester,
        home: const Scaffold(body: AdminShopInvoicesTab()),
        shopInvoiceRepository: repo,
        overrides: bookingScheduleOverrides(
          bookings: FakeBookingRepository(),
          config: FakeConfigRepository(),
          now: _now,
        ),
      );
      await tester.pumpAndSettle();

      // Filtrar a Anuladas: muestra voided-sale y nota en resumen.
      await tester.tap(
        find.byKey(const ValueKey('shop-invoices-filter-status-voided')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('shop-invoice-voided-sale')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('shop-invoice-nov-sale')), findsNothing);
      final summary = find.byKey(const ValueKey('shop-invoices-summary'));
      expect(
        find.descendant(
          of: summary,
          matching: find.textContaining('0 facturas'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: summary,
          matching: find.textContaining('Las facturas anuladas no suman'),
        ),
        findsOneWidget,
      );

      // Volver a Activas y filtrar por Mes anterior.
      await tester.tap(
        find.byKey(const ValueKey('shop-invoices-filter-status-active')),
      );
      await tester.tap(
        find.byKey(const ValueKey('shop-invoices-filter-period-previousMonth')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('shop-invoice-oct-sale')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('shop-invoice-nov-sale')), findsNothing);

      // Buscar "sofia" sin acento con período Mes anterior -> sin resultados.
      await tester.enterText(
        find.byKey(const ValueKey('shop-invoices-search-field')),
        'sofia',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('shop-invoices-clear-filters')),
        findsOneWidget,
      );

      // Limpiar filtros recupera todo.
      await tester.tap(
        find.byKey(const ValueKey('shop-invoices-clear-filters')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('shop-invoice-nov-sale')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('shop-invoice-oct-sale')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'estado vacío sin facturas activas muestra botón de nueva factura',
    (tester) async {
      final repo = FakeShopInvoiceRepository();

      await pumpApp(
        tester,
        home: const Scaffold(body: AdminShopInvoicesTab()),
        shopInvoiceRepository: repo,
        overrides: bookingScheduleOverrides(
          bookings: FakeBookingRepository(),
          config: FakeConfigRepository(),
          now: _now,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('shop-invoices-empty-add')),
        findsOneWidget,
      );

      // En estado Anuladas sin facturas anuladas, no muestra botón de crear.
      await tester.tap(
        find.byKey(const ValueKey('shop-invoices-filter-status-voided')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('shop-invoices-empty-add')),
        findsNothing,
      );
      expect(find.text('No hay facturas anuladas.'), findsOneWidget);
    },
  );

  testWidgets('error de carga muestra Reintentar y recupera al reintentar', (
    tester,
  ) async {
    var shouldFail = true;
    final repo = _FlakyShopInvoiceRepository(() => shouldFail);

    await pumpApp(
      tester,
      home: const Scaffold(body: AdminShopInvoicesTab()),
      shopInvoiceRepository: repo,
      overrides: bookingScheduleOverrides(
        bookings: FakeBookingRepository(),
        config: FakeConfigRepository(),
        now: _now,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('shop-invoices-retry')), findsOneWidget);
    expect(find.textContaining('boom'), findsNothing);

    shouldFail = false;
    await tester.tap(find.byKey(const ValueKey('shop-invoices-retry')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('shop-invoices-empty-add')),
      findsOneWidget,
    );
  });

  testWidgets('actualización en vivo al crear factura en el repositorio', (
    tester,
  ) async {
    final repo = FakeShopInvoiceRepository();

    await pumpApp(
      tester,
      home: const Scaffold(body: AdminShopInvoicesTab()),
      shopInvoiceRepository: repo,
      overrides: bookingScheduleOverrides(
        bookings: FakeBookingRepository(),
        config: FakeConfigRepository(),
        now: _now,
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('shop-invoices-empty-add')),
      findsOneWidget,
    );

    repo.upsert(
      _sale(
        id: 'live-1',
        invoiceDate: _now,
        totalCents: 15000,
        clientName: 'Carla Live',
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('shop-invoice-live-1')), findsOneWidget);
    expect(find.textContaining('R\$ 150,00'), findsWidgets);
  });

  testWidgets(
    'al pulsar una factura en Web navega a /admin/shop/invoices/:id',
    (tester) async {
      final repo = FakeShopInvoiceRepository(
        initial: [
          _sale(
            id: 'inv-42',
            invoiceDate: _now,
            totalCents: 8500,
            clientName: 'Beatriz',
          ),
        ],
      );

      await pumpWebApp(
        tester,
        location: '/admin/shop/invoices',
        user: testAdmin,
        shopInvoiceRepository: repo,
        overrides: bookingScheduleOverrides(
          bookings: FakeBookingRepository(),
          config: FakeConfigRepository(),
          now: _now,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('shop-invoice-inv-42')));
      await tester.pumpAndSettle();

      expect(find.byType(AdminShopInvoiceDetailView), findsOneWidget);
    },
  );

  testWidgets('sin desbordes con texto al 200% en 320px de ancho', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final repo = FakeShopInvoiceRepository(
      initial: [
        _exchange(
          id: 'ex-1',
          invoiceDate: _now,
          returnedCents: 5000,
          takenCents: 12000,
          clientName: 'Clienta con Nombre Muy Largo para Probar Wrap',
          paymentMethod: ShopPaymentMethod.creditCard,
        ),
        _supplierReturn(
          id: 'sr-1',
          invoiceDate: _now,
          totalCents: 4000,
          supplier: 'Proveedor Largo',
        ),
      ],
    );

    await pumpApp(
      tester,
      home: MediaQuery(
        data: const MediaQueryData(
          size: Size(320, 640),
          textScaler: TextScaler.linear(2.0),
        ),
        child: const Scaffold(body: AdminShopInvoicesTab()),
      ),
      shopInvoiceRepository: repo,
      overrides: bookingScheduleOverrides(
        bookings: FakeBookingRepository(),
        config: FakeConfigRepository(),
        now: _now,
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}

class _FlakyShopInvoiceRepository extends FakeShopInvoiceRepository {
  _FlakyShopInvoiceRepository(this._shouldFail);

  final bool Function() _shouldFail;

  @override
  Stream<List<ShopInvoiceModel>> watchAll() {
    if (_shouldFail()) {
      return Stream<List<ShopInvoiceModel>>.error(
        Exception('boom internal error'),
      );
    }
    return super.watchAll();
  }
}
