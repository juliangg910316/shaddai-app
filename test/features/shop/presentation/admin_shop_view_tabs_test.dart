import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/shop_product_model.dart';

import '../../../helpers/fake_booking.dart';
import '../../../helpers/fake_config.dart';
import '../../../helpers/fake_session.dart';
import '../../../helpers/fake_shop.dart';
import '../../../helpers/fake_shop_invoices.dart';
import '../../../helpers/pump_web_app.dart';

final _now = DateTime.utc(2026, 11, 10, 14, 0);

void main() {
  testWidgets(
    'en Web cambia entre pestañas Stock y Facturas con botón + contextual',
    (tester) async {
      final shopRepo = FakeShopProductRepository(
        initial: [
          ShopProductModel(
            id: 'p1',
            name: 'Blusa Lino',
            tagCode: 'ETQ-01',
            priceCents: 10000,
            size: 'M',
            color: 'Negro',
            gender: ShopGender.female,
            category: 'Blusas',
            stock: 4,
            isActive: true,
            createdAt: _now,
            updatedAt: _now,
          ),
        ],
      );
      final invoiceRepo = FakeShopInvoiceRepository(
        initial: [
          ShopInvoiceModel(
            id: 'inv-1',
            type: ShopInvoiceType.sale,
            invoiceDate: _now,
            items: const [
              ShopInvoiceLineModel(
                productId: 'p1',
                name: 'Blusa Lino',
                tagCode: 'ETQ-01',
                size: 'M',
                color: 'Negro',
                quantity: 1,
                unitPriceCents: 10000,
                lineTotalCents: 10000,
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

      await pumpWebApp(
        tester,
        location: '/admin/shop',
        user: testAdmin,
        shopProductRepository: shopRepo,
        shopInvoiceRepository: invoiceRepo,
        overrides: bookingScheduleOverrides(
          bookings: FakeBookingRepository(),
          config: FakeConfigRepository(),
          now: _now,
        ),
      );

      expect(find.byKey(const ValueKey('shop-tab-stock')), findsOneWidget);
      expect(find.byKey(const ValueKey('shop-tab-invoices')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Stock de tienda'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('shop-add-product')), findsOneWidget);
      expect(find.byKey(const ValueKey('shop-invoice-add')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('shop-tab-invoices')));
      await settleWeb(tester);

      expect(webLocation(tester).path, '/admin/shop/invoices');
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Facturas'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Stock de tienda'),
        ),
        findsNothing,
      );
      final addInvoiceBtn = find.byKey(const ValueKey('shop-invoice-add'));
      expect(addInvoiceBtn, findsOneWidget);
      expect(
        find.descendant(
          of: addInvoiceBtn,
          matching: find.text('Nueva factura'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: addInvoiceBtn,
          matching: find.byIcon(Icons.post_add_outlined),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('shop-add-product')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('shop-tab-stock')));
      await settleWeb(tester);

      expect(webLocation(tester).path, '/admin/shop');
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Stock de tienda'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('shop-add-product')), findsOneWidget);
    },
  );

  testWidgets(
    'en móvil estrecho cambia título a Facturas y usa IconButton con post_add_outlined y tooltip',
    (tester) async {
      final shopRepo = FakeShopProductRepository();
      final invoiceRepo = FakeShopInvoiceRepository();

      await pumpMobileApp(
        tester,
        location: '/admin/shop',
        user: testAdmin,
        width: 412,
        shopProductRepository: shopRepo,
        shopInvoiceRepository: invoiceRepo,
        overrides: bookingScheduleOverrides(
          bookings: FakeBookingRepository(),
          config: FakeConfigRepository(),
          now: _now,
        ),
      );

      expect(find.byKey(const ValueKey('shop-tab-stock')), findsOneWidget);
      expect(find.byKey(const ValueKey('shop-tab-invoices')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Stock de tienda'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('shop-add-product')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('shop-tab-invoices')));
      await settleWeb(tester);

      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Facturas'),
        ),
        findsOneWidget,
      );
      final addInvoiceBtn = find.byKey(const ValueKey('shop-invoice-add'));
      expect(addInvoiceBtn, findsOneWidget);
      expect(tester.widget<IconButton>(addInvoiceBtn).tooltip, 'Nueva factura');
      expect(
        find.descendant(
          of: addInvoiceBtn,
          matching: find.byIcon(Icons.post_add_outlined),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: addInvoiceBtn,
          matching: find.text('Nueva factura'),
        ),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('shop-add-product')), findsNothing);
    },
  );

  testWidgets(
    'en ancho >= 480 pero texto escalado al 200% usa IconButton con post_add_outlined y tooltip',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final shopRepo = FakeShopProductRepository();
      final invoiceRepo = FakeShopInvoiceRepository();

      await pumpWebApp(
        tester,
        location: '/admin/shop/invoices',
        user: testAdmin,
        width: 600,
        shopProductRepository: shopRepo,
        shopInvoiceRepository: invoiceRepo,
        overrides: bookingScheduleOverrides(
          bookings: FakeBookingRepository(),
          config: FakeConfigRepository(),
          now: _now,
        ),
      );

      final addInvoiceBtn = find.byKey(const ValueKey('shop-invoice-add'));
      expect(addInvoiceBtn, findsOneWidget);
      expect(tester.widget<IconButton>(addInvoiceBtn).tooltip, 'Nueva factura');
      expect(
        find.descendant(
          of: addInvoiceBtn,
          matching: find.byIcon(Icons.post_add_outlined),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: addInvoiceBtn,
          matching: find.text('Nueva factura'),
        ),
        findsNothing,
      );
    },
  );
}
