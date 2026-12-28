import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/repositories/shop_image_repository.dart';
import 'package:shaddai/features/admin/presentation/admin_unsaved.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';

import '../../../helpers/fake_shop.dart';
import '../../../helpers/fake_shop_invoices.dart';
import '../../../helpers/pump_web_app.dart';

// Spec 020, T6: la prenda, la factura y sus detalles en pantalla grande
// (RF-15 a RF-20).

final _dialog = find.byKey(const ValueKey('admin-unsaved-dialog'));
final _first = find.byKey(const ValueKey('admin-column-first'));
final _second = find.byKey(const ValueKey('admin-column-second'));

Finder _byKey(String key) => find.byKey(ValueKey(key));

final _date = DateTime.utc(2026, 11, 9, 12);

ShopProductModel _product() => ShopProductModel(
  id: 'p1',
  name: 'Blusa Lino',
  tagCode: 'ETQ-1',
  priceCents: 9990,
  size: 'M',
  color: 'Negro',
  gender: ShopGender.female,
  category: 'Blusas',
  stock: 3,
  images: const [
    ShopProductImage(url: 'https://x/a.jpg', path: 'a'),
    ShopProductImage(url: 'https://x/b.jpg', path: 'b'),
  ],
  createdAt: _date,
  updatedAt: _date,
);

ShopInvoiceModel _invoice() => ShopInvoiceModel(
  id: 'inv1',
  type: ShopInvoiceType.sale,
  invoiceDate: _date,
  items: const [
    ShopInvoiceLineModel(
      productId: 'p1',
      name: 'Blusa Lino',
      tagCode: 'ETQ-1',
      size: 'M',
      color: 'Negro',
      quantity: 1,
      unitPriceCents: 9990,
      lineTotalCents: 9990,
    ),
  ],
  itemsTotalCents: 9990,
  grossTotalCents: 9990,
  finalTotalCents: 9990,
  paymentMethod: ShopPaymentMethod.pix,
  createdAt: _date,
);

Future<void> _pump(
  WidgetTester tester,
  String location, {
  double width = 1440,
  FakeShopInvoiceFunctions? invoiceFunctions,
  DateTime? now,
}) async {
  await pumpWebApp(
    tester,
    location: location,
    user: testAdmin,
    width: width,
    height: 3000,
    shopProductRepository: FakeShopProductRepository(initial: [_product()]),
    shopImagePicker: FakeShopImagePicker(
      galleryResult: [
        PendingShopImage(
          fileName: 'c.jpg',
          mimeType: 'image/jpeg',
          bytes: Uint8List.fromList([1, 2, 3]),
        ),
      ],
    ),
    shopInvoiceRepository: FakeShopInvoiceRepository(initial: [_invoice()]),
    shopInvoiceFunctions: invoiceFunctions,
    overrides: [if (now != null) clockProvider.overrideWithValue(() => now)],
  );
}

/// Abre el calendario de la factura, elige [day] y acepta.
Future<void> _pickDay(WidgetTester tester, int day) async {
  await _tap(tester, 'shop-invoice-date-button');
  await tester.tap(find.text('$day'));
  await tester.pump();
  final ok = MaterialLocalizations.of(
    tester.element(find.byType(DatePickerDialog)),
  ).okButtonLabel;
  await tester.tap(find.text(ok));
  await settleWeb(tester);
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_byKey(key));
  await tester.pump();
  await tester.tap(_byKey(key));
  await settleWeb(tester);
}

Future<void> _resize(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 3000);
  await settleWeb(tester);
}

/// Si el formulario tiene cambios sin guardar, sin salir de él.
bool _dirty(WidgetTester tester) =>
    tester.state<AdminFormGuardState>(find.byType(AdminFormGuard)).hasChanges;

Future<void> _addLine(WidgetTester tester) async {
  await _tap(tester, 'shop-invoice-add-item');
  await _tap(tester, 'shop-invoice-picker-item-p1');
}

void main() {
  group('la prenda con imágenes (RF-16, RF-19)', () {
    const edit = '/admin/shop/p1/edit';

    testWidgets('recién abierta no hay cambios', (tester) async {
      await _pump(tester, edit);
      expect(_dirty(tester), isFalse);
    });

    testWidgets('cambiar la portada avisa y deshacerlo no', (tester) async {
      await _pump(tester, edit);
      await _tap(tester, 'shop-form-make-cover-1');
      expect(_dirty(tester), isTrue);
      await _tap(tester, 'shop-form-make-cover-1');
      expect(_dirty(tester), isFalse);
    });

    testWidgets('quitar una imagen avisa', (tester) async {
      await _pump(tester, edit);
      await _tap(tester, 'shop-form-remove-image-1');
      expect(_dirty(tester), isTrue);
    });

    testWidgets('añadir una imagen avisa y quitarla no', (tester) async {
      await _pump(tester, edit);
      await _tap(tester, 'shop-form-add-image');
      expect(_dirty(tester), isTrue);
      await _tap(tester, 'shop-form-remove-image-2');
      expect(_dirty(tester), isFalse);
    });

    testWidgets('el género cuenta', (tester) async {
      await _pump(tester, edit);
      await _tap(tester, 'shop-field-gender-male');
      expect(_dirty(tester), isTrue);
    });
  });

  group('las líneas de la factura (RF-16, RF-19)', () {
    const create = '/admin/shop/invoices/new';

    testWidgets('sin tocar no avisa; una línea avisa y quitarla no', (
      tester,
    ) async {
      await _pump(tester, create);
      expect(_dirty(tester), isFalse);
      await _addLine(tester);
      expect(_dirty(tester), isTrue);
      await _tap(tester, 'shop-invoice-line-remove-p1');
      expect(_dirty(tester), isFalse);
    });

    testWidgets('la cantidad cuenta', (tester) async {
      await _pump(tester, create);
      await _addLine(tester);
      await _tap(tester, 'shop-invoice-line-inc-p1');
      expect(_dirty(tester), isTrue);
    });

    testWidgets('el tipo, el pago y la clienta cuentan', (tester) async {
      await _pump(tester, create);
      await _tap(tester, 'shop-invoice-type-exchange');
      expect(_dirty(tester), isTrue);
      await _tap(tester, 'shop-invoice-type-sale');
      expect(_dirty(tester), isFalse);
      await _tap(tester, 'shop-invoice-client-mode-free');
      expect(_dirty(tester), isTrue);
      await _tap(tester, 'shop-invoice-client-mode-none');
      await _tap(tester, 'shop-invoice-payment-pix');
      expect(_dirty(tester), isTrue);
    });
  });

  group('la fecha de la factura (RF-19)', () {
    const create = '/admin/shop/invoices/new';
    // 10 de noviembre, a mediodía en Curitiba.
    final now = DateTime.utc(2026, 11, 10, 15);

    testWidgets('aceptar el mismo día no es un cambio', (tester) async {
      await _pump(tester, create, now: now);
      await _pickDay(tester, 10);
      expect(_dirty(tester), isFalse);
    });

    testWidgets('cambiarlo avisa; volver al original, no', (tester) async {
      await _pump(tester, create, now: now);
      await _pickDay(tester, 5);
      expect(_dirty(tester), isTrue);
      await _pickDay(tester, 10);
      expect(_dirty(tester), isFalse);
    });

    for (final (day, sent) in [
      (null, now),
      (10, now),
      (5, DateTime.utc(2026, 11, 5, 3)),
    ]) {
      testWidgets('la fecha enviada al elegir ${day ?? 'nada'} es $sent', (
        tester,
      ) async {
        final functions = FakeShopInvoiceFunctions(now: () => now);
        await _pump(tester, create, now: now, invoiceFunctions: functions);
        if (day != null) await _pickDay(tester, day);
        await _addLine(tester);
        await _tap(tester, 'shop-invoice-payment-pix');
        await _tap(tester, 'shop-invoice-submit');
        expect(functions.createdCalls.single.invoiceDate, sent);
      });
    }
  });

  testWidgets('con una línea puesta, el menú avisa (RF-16)', (tester) async {
    await _pump(tester, '/admin/shop/invoices/new');
    await _addLine(tester);
    await _tap(tester, 'admin-menu-clients');
    expect(_dialog, findsOneWidget);
  });

  group('dos columnas (RF-15)', () {
    for (final location in [
      '/admin/shop/new',
      '/admin/shop/p1/edit',
      '/admin/shop/invoices/new',
      '/admin/shop/p1',
      '/admin/shop/invoices/inv1',
    ]) {
      testWidgets('$location: dos columnas de 600 px como mucho', (
        tester,
      ) async {
        await _pump(tester, location, width: 1920);
        final first = tester.getRect(_first);
        final second = tester.getRect(_second);
        expect(second.top, first.top);
        expect(second.left, greaterThan(first.right));
        expect(first.width, 600);
        expect(second.width, 600);
      });
    }

    testWidgets('la prenda: las fotos, en la primera columna; en una, donde '
        'antes, y lo escrito se conserva (RF-2, RF-20)', (tester) async {
      await _pump(tester, '/admin/shop/p1/edit');
      final images = _byKey('shop-form-add-image');
      expect(find.descendant(of: _first, matching: images), findsOneWidget);
      await tester.enterText(_byKey('shop-field-notes'), 'Lavar a mano');

      await _resize(tester, 700);
      expect(find.descendant(of: _second, matching: images), findsOneWidget);
      expect(
        tester.getTopLeft(images).dy,
        greaterThan(tester.getBottomLeft(_byKey('shop-field-notes')).dy),
      );
      expect(find.text('Lavar a mano'), findsOneWidget);

      await _resize(tester, 1440);
      expect(find.text('Lavar a mano'), findsOneWidget);
    });
  });
}
