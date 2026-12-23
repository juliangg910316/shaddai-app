import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/models/user_model.dart';
import 'package:shaddai/data/repositories/shop_invoice_rejection.dart';
import 'package:shaddai/features/auth/providers/auth_provider.dart';
import 'package:shaddai/features/shop/presentation/admin_shop_invoice_form_view.dart';

import '../../../helpers/fake_auth.dart';
import '../../../helpers/fake_booking.dart';
import '../../../helpers/fake_config.dart';
import '../../../helpers/fake_session.dart';
import '../../../helpers/fake_shop.dart';
import '../../../helpers/fake_shop_invoices.dart';
import '../../../helpers/pump_app.dart';
import '../../../helpers/pump_web_app.dart';

final _now = DateTime.utc(2026, 11, 20, 15, 0); // 12:00 Curitiba

ShopProductModel _product({
  required String id,
  required String name,
  required String tagCode,
  required int priceCents,
  int? costCents,
  int stock = 5,
  String? supplier,
  bool isActive = true,
}) => ShopProductModel(
  id: id,
  name: name,
  tagCode: tagCode,
  category: 'Vestidos',
  size: 'M',
  color: 'Negro',
  gender: ShopGender.female,
  priceCents: priceCents,
  costCents: costCents,
  stock: stock,
  supplier: supplier,
  isActive: isActive,
  createdAt: _now,
  updatedAt: _now,
);

UserModel _user({
  required String uid,
  required String name,
  String role = 'cliente',
  String? phone,
}) => UserModel(
  uid: uid,
  email: '$uid@example.com',
  displayName: name,
  phoneNumber: phone,
  role: role,
);

void main() {
  testWidgets(
    'Venta: selector filtra activos con stock, calcula totales, guarda y vuelve al historial',
    (tester) async {
      final products = FakeShopProductRepository(
        initial: [
          _product(
            id: 'p1',
            name: 'Vestido Aura',
            tagCode: 'VA-01',
            priceCents: 10000,
            stock: 5,
          ),
          _product(
            id: 'p2',
            name: 'Blusa Agotada',
            tagCode: 'BA-02',
            priceCents: 5000,
            stock: 0,
          ),
          _product(
            id: 'p3',
            name: 'Falda Inactiva',
            tagCode: 'FI-03',
            priceCents: 7000,
            stock: 3,
            isActive: false,
          ),
        ],
      );
      final invoices = FakeShopInvoiceRepository();
      final client1 = _user(
        uid: 'c1',
        name: 'Ana Silva',
        phone: '+5541999999999',
      );
      final userRepo = FakeUserRepository(
        stored: client1,
        users: [
          _user(uid: 'admin-1', name: 'Admin', role: 'admin'),
          client1,
        ],
      );

      await pumpApp(
        tester,
        home: const AdminShopInvoiceFormView(),
        shopProductRepository: products,
        shopInvoiceRepository: invoices,
        overrides: [
          ...bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
            now: _now,
          ),
          userRepositoryProvider.overrideWithValue(userRepo),
        ],
      );
      await tester.pumpAndSettle();

      // Abrir selector de prendas: solo debe mostrar p1 (activo con stock > 0).
      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-add-item')),
      );
      await tester.tap(find.byKey(const ValueKey('shop-invoice-add-item')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('shop-invoice-picker-item-p1')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('shop-invoice-picker-item-p2')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('shop-invoice-picker-item-p3')),
        findsNothing,
      );

      await tester.tap(
        find.byKey(const ValueKey('shop-invoice-picker-item-p1')),
      );
      await tester.pumpAndSettle();

      // Aumentar cantidad a 2.
      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-line-inc-p1')),
      );
      await tester.tap(find.byKey(const ValueKey('shop-invoice-line-inc-p1')));
      await tester.pumpAndSettle();

      // Descuento 20,00 -> total 180,00.
      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-discount')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('shop-invoice-discount')),
        '20,00',
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('200,00'), findsWidgets);
      expect(find.textContaining('180,00'), findsWidgets);

      // Método de pago Pix.
      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-payment-pix')),
      );
      await tester.tap(find.byKey(const ValueKey('shop-invoice-payment-pix')));
      await tester.pumpAndSettle();

      // Clienta registrada (sin admin).
      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-client-mode-registered')),
      );
      await tester.tap(
        find.byKey(const ValueKey('shop-invoice-client-mode-registered')),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-client-pick')),
      );
      await tester.tap(find.byKey(const ValueKey('shop-invoice-client-pick')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('shop-invoice-client-option-admin-1')),
        findsNothing,
      );
      await tester.tap(
        find.byKey(const ValueKey('shop-invoice-client-option-c1')),
      );
      await tester.pumpAndSettle();

      // Guardar.
      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-submit')),
      );
      await tester.tap(find.byKey(const ValueKey('shop-invoice-submit')));
      await tester.pumpAndSettle();

      expect(invoices.currentInvoices, hasLength(1));
      final created = invoices.currentInvoices.first;
      expect(created.type, ShopInvoiceType.sale);
      expect(created.finalTotalCents, 18000);
      expect(created.paymentMethod, ShopPaymentMethod.pix);
      expect(created.clientId, 'c1');
      expect(products.currentProducts.first.stock, 3);
    },
  );

  testWidgets('Validaciones de Venta y descuento 100% sin método de pago', (
    tester,
  ) async {
    final products = FakeShopProductRepository(
      initial: [
        _product(
          id: 'p1',
          name: 'Vestido Aura',
          tagCode: 'VA-01',
          priceCents: 10000,
          stock: 5,
        ),
      ],
    );
    final invoices = FakeShopInvoiceRepository();

    await pumpApp(
      tester,
      home: const AdminShopInvoiceFormView(),
      shopProductRepository: products,
      shopInvoiceRepository: invoices,
      overrides: bookingScheduleOverrides(
        bookings: FakeBookingRepository(),
        config: FakeConfigRepository(),
        now: _now,
      ),
    );
    await tester.pumpAndSettle();

    // Guardar sin prendas -> error.
    await tester.ensureVisible(
      find.byKey(const ValueKey('shop-invoice-submit')),
    );
    await tester.tap(find.byKey(const ValueKey('shop-invoice-submit')));
    await tester.pumpAndSettle();
    expect(invoices.currentInvoices, isEmpty);

    // Añadir p1.
    await tester.ensureVisible(
      find.byKey(const ValueKey('shop-invoice-add-item')),
    );
    await tester.tap(find.byKey(const ValueKey('shop-invoice-add-item')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-invoice-picker-item-p1')));
    await tester.pumpAndSettle();

    // Guardar sin método de pago cuando total > 0 -> error.
    await tester.ensureVisible(
      find.byKey(const ValueKey('shop-invoice-submit')),
    );
    await tester.tap(find.byKey(const ValueKey('shop-invoice-submit')));
    await tester.pumpAndSettle();
    expect(invoices.currentInvoices, isEmpty);

    // Descuento 100% (100,00) -> permite guardar sin método de pago.
    await tester.ensureVisible(
      find.byKey(const ValueKey('shop-invoice-discount')),
    );
    await tester.enterText(
      find.byKey(const ValueKey('shop-invoice-discount')),
      '100,00',
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const ValueKey('shop-invoice-submit')),
    );
    await tester.tap(find.byKey(const ValueKey('shop-invoice-submit')));
    await tester.pumpAndSettle();

    expect(invoices.currentInvoices, hasLength(1));
    expect(invoices.currentInvoices.first.finalTotalCents, 0);
    expect(invoices.currentInvoices.first.paymentMethod, isNull);
  });

  testWidgets('Cambio de tipo pide confirmación solo si hay prendas cargadas', (
    tester,
  ) async {
    final products = FakeShopProductRepository(
      initial: [
        _product(
          id: 'p1',
          name: 'Vestido Aura',
          tagCode: 'VA-01',
          priceCents: 10000,
          stock: 5,
        ),
      ],
    );

    await pumpApp(
      tester,
      home: const AdminShopInvoiceFormView(),
      shopProductRepository: products,
      overrides: bookingScheduleOverrides(
        bookings: FakeBookingRepository(),
        config: FakeConfigRepository(),
        now: _now,
      ),
    );
    await tester.pumpAndSettle();

    // Sin prendas: cambia directo.
    await tester.tap(find.byKey(const ValueKey('shop-invoice-type-exchange')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('shop-invoice-switch-type-dialog')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('shop-invoice-add-returned')),
      findsOneWidget,
    );

    // Volver a Venta sin prendas: cambia directo.
    await tester.tap(find.byKey(const ValueKey('shop-invoice-type-sale')));
    await tester.pumpAndSettle();

    // Añadir p1.
    await tester.ensureVisible(
      find.byKey(const ValueKey('shop-invoice-add-item')),
    );
    await tester.tap(find.byKey(const ValueKey('shop-invoice-add-item')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-invoice-picker-item-p1')));
    await tester.pumpAndSettle();

    // Intentar cambiar a Troca -> pide confirmación.
    await tester.ensureVisible(
      find.byKey(const ValueKey('shop-invoice-type-exchange')),
    );
    await tester.tap(find.byKey(const ValueKey('shop-invoice-type-exchange')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('shop-invoice-switch-type-dialog')),
      findsOneWidget,
    );

    await tester.tap(
      find.byKey(const ValueKey('shop-invoice-switch-type-confirm')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('shop-invoice-add-returned')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('shop-invoice-line-inc-p1')),
      findsNothing,
    );
  });

  testWidgets('Cambio de tipo limpia clienta registrada o libre', (
    tester,
  ) async {
    final products = FakeShopProductRepository(
      initial: [
        _product(
          id: 'p1',
          name: 'Vestido Aura',
          tagCode: 'VA-01',
          priceCents: 10000,
          stock: 5,
        ),
      ],
    );
    final client1 = _user(
      uid: 'c1',
      name: 'Ana Silva',
      phone: '+5541999990001',
    );
    final users = FakeUserRepository(stored: client1, users: [client1]);

    await pumpApp(
      tester,
      home: const AdminShopInvoiceFormView(),
      shopProductRepository: products,
      overrides: [
        ...bookingScheduleOverrides(
          bookings: FakeBookingRepository(),
          config: FakeConfigRepository(),
          now: _now,
        ),
        userRepositoryProvider.overrideWithValue(users),
      ],
    );
    await tester.pumpAndSettle();

    // Seleccionar clienta libre y rellenar nombre y teléfono.
    await tester.ensureVisible(
      find.byKey(const ValueKey('shop-invoice-client-mode-free')),
    );
    await tester.tap(
      find.byKey(const ValueKey('shop-invoice-client-mode-free')),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('shop-invoice-client-name')),
      'Maria',
    );
    await tester.enterText(
      find.byKey(const ValueKey('shop-invoice-client-phone')),
      '41999990000',
    );
    await tester.pumpAndSettle();

    // Cambiar a Devolución al proveedor (sin prendas, cambia directo) y volver a Venta.
    await tester.ensureVisible(
      find.byKey(const ValueKey('shop-invoice-type-supplier_return')),
    );
    await tester.tap(
      find.byKey(const ValueKey('shop-invoice-type-supplier_return')),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const ValueKey('shop-invoice-type-sale')),
    );
    await tester.tap(find.byKey(const ValueKey('shop-invoice-type-sale')));
    await tester.pumpAndSettle();

    // Debe haber vuelto a modo sin clienta y campos vacíos.
    expect(
      find.byKey(const ValueKey('shop-invoice-client-name')),
      findsNothing,
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('shop-invoice-client-mode-free')),
    );
    await tester.tap(
      find.byKey(const ValueKey('shop-invoice-client-mode-free')),
    );
    await tester.pumpAndSettle();
    final nameField = tester.widget<TextFormField>(
      find.byKey(const ValueKey('shop-invoice-client-name')),
    );
    final phoneField = tester.widget<TextFormField>(
      find.byKey(const ValueKey('shop-invoice-client-phone')),
    );
    expect(nameField.controller?.text, isEmpty);
    expect(phoneField.controller?.text, isEmpty);

    // También limpiar clienta registrada al cambiar de tipo.
    await tester.tap(
      find.byKey(const ValueKey('shop-invoice-client-mode-registered')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('shop-invoice-client-pick')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const ValueKey('shop-invoice-client-option-c1')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('shop-invoice-client-clear')),
      findsOneWidget,
    );

    await tester.ensureVisible(
      find.byKey(const ValueKey('shop-invoice-type-exchange')),
    );
    await tester.tap(find.byKey(const ValueKey('shop-invoice-type-exchange')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('shop-invoice-client-clear')),
      findsNothing,
    );
  });

  testWidgets(
    'Troca: devueltas incluyen desactivados, sin llevadas es a favor sin pago, y bloquea código duplicado',
    (tester) async {
      final products = FakeShopProductRepository(
        initial: [
          _product(
            id: 'p1',
            name: 'Vestido Aura',
            tagCode: 'VA-01',
            priceCents: 8000,
            stock: 2,
          ),
          _product(
            id: 'p-act',
            name: 'Blusa Activa',
            tagCode: 'DUP-50',
            priceCents: 5000,
            stock: 3,
            isActive: true,
          ),
          _product(
            id: 'p-inact',
            name: 'Blusa Vieja',
            tagCode: 'dup-50',
            priceCents: 5000,
            stock: 0,
            isActive: false,
          ),
        ],
      );
      final invoices = FakeShopInvoiceRepository();

      await pumpApp(
        tester,
        home: const AdminShopInvoiceFormView(),
        shopProductRepository: products,
        shopInvoiceRepository: invoices,
        overrides: bookingScheduleOverrides(
          bookings: FakeBookingRepository(),
          config: FakeConfigRepository(),
          now: _now,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('shop-invoice-type-exchange')),
      );
      await tester.pumpAndSettle();

      // Abrir selector de devueltas: incluye p-inact.
      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-add-returned')),
      );
      await tester.tap(find.byKey(const ValueKey('shop-invoice-add-returned')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('shop-invoice-picker-item-p-inact')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('shop-invoice-picker-item-p-inact')),
      );
      await tester.pumpAndSettle();

      // Intentar guardar con conflicto de código -> no guarda.
      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-submit')),
      );
      await tester.tap(find.byKey(const ValueKey('shop-invoice-submit')));
      await tester.pumpAndSettle();
      expect(invoices.currentInvoices, isEmpty);

      // Quitar p-inact y añadir p1 sin llevadas -> A favor, guarda sin pago.
      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-returned-remove-p-inact')),
      );
      await tester.tap(
        find.byKey(const ValueKey('shop-invoice-returned-remove-p-inact')),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-add-returned')),
      );
      await tester.tap(find.byKey(const ValueKey('shop-invoice-add-returned')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('shop-invoice-picker-item-p1')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('shop-invoice-payment-pix')),
        findsNothing,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-submit')),
      );
      await tester.tap(find.byKey(const ValueKey('shop-invoice-submit')));
      await tester.pumpAndSettle();

      expect(invoices.currentInvoices, hasLength(1));
      expect(invoices.currentInvoices.first.finalTotalCents, -8000);
      expect(products.currentProducts.firstWhere((p) => p.id == 'p1').stock, 3);
    },
  );

  testWidgets(
    'Devolución al proveedor: precarga costo o 0,00, permite editar precio y sugiere proveedor',
    (tester) async {
      final products = FakeShopProductRepository(
        initial: [
          _product(
            id: 'p1',
            name: 'Vestido P1',
            tagCode: 'P-01',
            priceCents: 10000,
            costCents: 4500,
            stock: 3,
            supplier: 'Moda Sul',
          ),
          _product(
            id: 'p2',
            name: 'Blusa P2',
            tagCode: 'P-02',
            priceCents: 8000,
            costCents: null,
            stock: 2,
            supplier: 'Moda Sul',
          ),
        ],
      );
      final invoices = FakeShopInvoiceRepository();

      await pumpApp(
        tester,
        home: const AdminShopInvoiceFormView(),
        shopProductRepository: products,
        shopInvoiceRepository: invoices,
        overrides: bookingScheduleOverrides(
          bookings: FakeBookingRepository(),
          config: FakeConfigRepository(),
          now: _now,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('shop-invoice-type-supplier_return')),
      );
      await tester.pumpAndSettle();

      // Añadir p1 y p2.
      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-add-item')),
      );
      await tester.tap(find.byKey(const ValueKey('shop-invoice-add-item')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('shop-invoice-picker-item-p1')),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-add-item')),
      );
      await tester.tap(find.byKey(const ValueKey('shop-invoice-add-item')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('shop-invoice-picker-item-p2')),
      );
      await tester.pumpAndSettle();

      // Verificar precio precargado y editar p2 a 30,00.
      final p1PriceField = tester.widget<TextFormField>(
        find.byKey(const ValueKey('shop-invoice-line-price-p1')),
      );
      expect(p1PriceField.controller?.text, '45,00');

      final p2PriceField = tester.widget<TextFormField>(
        find.byKey(const ValueKey('shop-invoice-line-price-p2')),
      );
      expect(p2PriceField.controller?.text, '0,00');

      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-line-price-p2')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('shop-invoice-line-price-p2')),
        '30,00',
      );
      await tester.pumpAndSettle();

      // Proveedor sugerido automáticamente.
      final supplierField = tester.widget<TextFormField>(
        find.byKey(const ValueKey('shop-invoice-supplier')),
      );
      expect(supplierField.controller?.text, 'Moda Sul');

      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-submit')),
      );
      await tester.tap(find.byKey(const ValueKey('shop-invoice-submit')));
      await tester.pumpAndSettle();

      expect(invoices.currentInvoices, hasLength(1));
      final created = invoices.currentInvoices.first;
      expect(created.type, ShopInvoiceType.supplierReturn);
      expect(created.finalTotalCents, 7500);
      expect(created.supplier, 'Moda Sul');
    },
  );

  testWidgets(
    'Mientras guarda deshabilita envío y ante rechazo conserva el formulario',
    (tester) async {
      final products = FakeShopProductRepository(
        initial: [
          _product(
            id: 'p1',
            name: 'Vestido Aura',
            tagCode: 'VA-01',
            priceCents: 10000,
            stock: 5,
          ),
        ],
      );
      final completer = Completer<void>();
      final functions = FakeShopInvoiceFunctions(products: products)
        ..createCompleter = completer
        ..createResult = const ShopInvoiceWriteResult.rejected(
          ShopInvoiceRejection.insufficientStock,
          productId: 'p1',
          productName: 'Vestido Aura',
          availableStock: 0,
        );

      await pumpApp(
        tester,
        home: const AdminShopInvoiceFormView(),
        shopProductRepository: products,
        shopInvoiceFunctions: functions,
        overrides: bookingScheduleOverrides(
          bookings: FakeBookingRepository(),
          config: FakeConfigRepository(),
          now: _now,
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-add-item')),
      );
      await tester.tap(find.byKey(const ValueKey('shop-invoice-add-item')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('shop-invoice-picker-item-p1')),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-payment-pix')),
      );
      await tester.tap(find.byKey(const ValueKey('shop-invoice-payment-pix')));
      await tester.pumpAndSettle();

      await tester.ensureVisible(
        find.byKey(const ValueKey('shop-invoice-submit')),
      );
      await tester.tap(find.byKey(const ValueKey('shop-invoice-submit')));
      await tester.pump();

      // Deshabilitado mientras guarda.
      final submitButton = tester.widget<ElevatedButton>(
        find.byKey(const ValueKey('shop-invoice-submit')),
      );
      expect(submitButton.onPressed, isNull);

      completer.complete();
      await tester.pumpAndSettle();

      // Conserva el formulario y la línea p1.
      expect(
        find.byKey(const ValueKey('shop-invoice-line-inc-p1')),
        findsOneWidget,
      );
      expect(find.textContaining('Vestido Aura'), findsWidgets);
    },
  );

  testWidgets(
    'Web 320px con texto al 200% no produce overflow en el formulario',
    (tester) async {
      final products = FakeShopProductRepository(
        initial: [
          _product(
            id: 'p1',
            name: 'Vestido Aura',
            tagCode: 'VA-01',
            priceCents: 10000,
            stock: 5,
          ),
        ],
      );

      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await pumpWebApp(
        tester,
        location: '/admin/shop/invoices/new',
        user: _user(uid: 'admin-1', name: 'Admin', role: 'admin'),
        width: 320,
        height: 800,
        shopProductRepository: products,
        overrides: bookingScheduleOverrides(
          bookings: FakeBookingRepository(),
          config: FakeConfigRepository(),
          now: _now,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    },
  );
}
