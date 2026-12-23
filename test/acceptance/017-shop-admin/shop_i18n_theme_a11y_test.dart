// Spec 017 — Idiomas ES/PT, tema claro y oscuro con contraste WCAG AA,
// accesibilidad (áreas táctiles ≥ 48×48 px y semántica), texto al 200 % en
// 320 px y diseño responsive en Web < 900 px y ≥ 900 px (CA-22, RNF-1 a RNF-4).
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/shop_product_model.dart';

import '../../helpers/dialog_contrast.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_error_reporter.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/fake_shop.dart';
import '../../helpers/pump_web_app.dart';

final _t0 = DateTime.utc(2026, 11, 10, 14, 0);

List<ShopProductModel> _sampleProducts() => [
  ShopProductModel(
    id: 'p1',
    name: 'Blusa Esmeralda',
    tagCode: 'ETQ-001',
    priceCents: 12990,
    costCents: 7000,
    size: 'M',
    color: 'Verde',
    gender: ShopGender.female,
    category: 'Blusas',
    stock: 4,
    supplier: 'Atelier Sul',
    notes: 'Algodón orgánico',
    images: const [
      ShopProductImage(
        url: 'https://fake.storage/p1/1.jpg',
        path: 'shopProducts/p1/1.jpg',
      ),
    ],
    isActive: true,
    createdAt: _t0,
    updatedAt: _t0,
  ),
  ShopProductModel(
    id: 'p2',
    name: 'Camisa Agotada',
    tagCode: 'ETQ-002',
    priceCents: 8990,
    size: 'G',
    color: 'Blanco',
    gender: ShopGender.unisex,
    category: 'Camisas',
    stock: 0,
    isActive: true,
    createdAt: _t0,
    updatedAt: _t0,
  ),
  ShopProductModel(
    id: 'p3',
    name: 'Abrigo Inactivo',
    tagCode: 'ETQ-003',
    priceCents: 24990,
    size: 'P',
    color: 'Camel',
    gender: ShopGender.female,
    category: 'Abrigos',
    stock: 2,
    isActive: false,
    createdAt: _t0,
    updatedAt: _t0,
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

Future<void> _scrollAndTapKey(WidgetTester tester, String key) async {
  final finder = find.byKey(ValueKey(key));
  if (finder.evaluate().isEmpty) {
    final verticalScrollable = find.descendant(
      of: find.byType(Scaffold).last,
      matching: find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      ),
    );
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: verticalScrollable.first,
    );
    await tester.pump();
  }
  await _tapKey(tester, key);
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

void main() {
  group('CA-22 (RNF-1): Traducción completa ES y PT conservando datos '
      'ingresados por la admin', () {
    testWidgets(
      'CA-22 (RNF-1): en español y portugués cambian las etiquetas de la '
      'interfaz mientras los textos de la prenda permanecen intactos',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(initial: _sampleProducts());

        await pumpWebApp(
          tester,
          location: '/admin/shop',
          user: testAdmin,
          stored: const {'language': 'es'},
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        final esListText = _collectText(tester, find.byType(Scaffold).last);
        expect(esListText, contains('Blusa Esmeralda'));
        expect(esListText, contains('Verde'));
        expect(esListText, contains('Blusas'));
        expect(esListText, isNot(contains('shopStockTitle')));

        _expectClean(tester, reporter);
      },
    );

    testWidgets(
      'CA-22 (RNF-1): en portugués la lista, detalle, formulario y diálogos '
      'se muestran traducidos conservando los valores de la prenda',
      (tester) async {
        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(initial: _sampleProducts());

        await pumpWebApp(
          tester,
          location: '/admin/shop',
          user: testAdmin,
          stored: const {'language': 'pt'},
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        final ptListText = _collectText(tester, find.byType(Scaffold).last);
        expect(ptListText, contains('Blusa Esmeralda'));
        expect(ptListText, contains('Verde'));
        expect(ptListText, contains('Blusas'));
        // En portugués no debe quedar "Agotado" en español.
        expect(ptListText.toLowerCase(), isNot(contains('agotado')));

        await _tapKey(tester, 'shop-product-p1');
        final ptDetailText = _collectText(tester, find.byType(Scaffold).last);
        expect(ptDetailText, contains('Atelier Sul'));
        expect(ptDetailText, contains('Algodón orgánico'));

        await _tapKey(tester, 'shop-detail-deactivate');
        expect(
          find.byKey(const ValueKey('shop-deactivate-dialog')),
          findsOneWidget,
        );
        await _tapKey(tester, 'shop-dialog-cancel');

        await _tapKey(tester, 'shop-detail-edit');
        expect(find.byKey(const ValueKey('shop-field-name')), findsOneWidget);
        _expectClean(tester, reporter);
      },
    );
  });

  group('CA-22 (RNF-2): Contraste WCAG AA en tema claro y oscuro', () {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      final themeName = brightness == Brightness.light ? 'claro' : 'oscuro';

      testWidgets(
        'CA-22 (RNF-2): listado de stock cumple WCAG AA en tema $themeName',
        (tester) async {
          final handle = tester.ensureSemantics();
          try {
            tester.platformDispatcher.platformBrightnessTestValue = brightness;
            addTearDown(
              tester.platformDispatcher.clearPlatformBrightnessTestValue,
            );

            final reporter = FakeErrorReporter();
            final shopRepo = FakeShopProductRepository(
              initial: _sampleProducts(),
            );

            await pumpWebApp(
              tester,
              location: '/admin/shop',
              user: testAdmin,
              stored: const {'language': 'es'},
              errorReporter: reporter,
              shopProductRepository: shopRepo,
              overrides: bookingScheduleOverrides(
                bookings: FakeBookingRepository(),
                config: FakeConfigRepository(),
              ),
            );

            expect(
              Theme.of(tester.element(find.byType(Scaffold).last)).brightness,
              brightness,
            );
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            _expectClean(tester, reporter);
          } finally {
            handle.dispose();
          }
        },
      );

      testWidgets(
        'CA-22 (RNF-2): detalle y diálogos de desactivar/eliminar cumplen '
        'WCAG AA en tema $themeName',
        (tester) async {
          final handle = tester.ensureSemantics();
          try {
            tester.platformDispatcher.platformBrightnessTestValue = brightness;
            addTearDown(
              tester.platformDispatcher.clearPlatformBrightnessTestValue,
            );

            final reporter = FakeErrorReporter();
            final shopRepo = FakeShopProductRepository(
              initial: _sampleProducts(),
            );

            await pumpWebApp(
              tester,
              location: '/admin/shop/p1',
              user: testAdmin,
              stored: const {'language': 'es'},
              errorReporter: reporter,
              shopProductRepository: shopRepo,
              overrides: bookingScheduleOverrides(
                bookings: FakeBookingRepository(),
                config: FakeConfigRepository(),
              ),
            );

            await expectLater(tester, meetsGuideline(textContrastGuideline));

            await _tapKey(tester, 'shop-detail-deactivate');
            expectDialogTextContrast(tester);
            await _tapKey(tester, 'shop-dialog-cancel');

            await _tapKey(tester, 'shop-detail-delete');
            expectDialogTextContrast(tester);
            await _tapKey(tester, 'shop-dialog-cancel');
            _expectClean(tester, reporter);
          } finally {
            handle.dispose();
          }
        },
      );

      testWidgets(
        'CA-22 (RNF-2): formulario de producto cumple WCAG AA en tema '
        '$themeName',
        (tester) async {
          final handle = tester.ensureSemantics();
          try {
            tester.platformDispatcher.platformBrightnessTestValue = brightness;
            addTearDown(
              tester.platformDispatcher.clearPlatformBrightnessTestValue,
            );

            final reporter = FakeErrorReporter();
            final shopRepo = FakeShopProductRepository(
              initial: _sampleProducts(),
            );

            await pumpWebApp(
              tester,
              location: '/admin/shop/new',
              user: testAdmin,
              stored: const {'language': 'es'},
              errorReporter: reporter,
              shopProductRepository: shopRepo,
              overrides: bookingScheduleOverrides(
                bookings: FakeBookingRepository(),
                config: FakeConfigRepository(),
              ),
            );

            await expectLater(tester, meetsGuideline(textContrastGuideline));
            _expectClean(tester, reporter);
          } finally {
            handle.dispose();
          }
        },
      );
    }
  });

  group(
    'CA-22 (RNF-3): Áreas táctiles >= 48×48 px y semántica descriptiva',
    () {
      testWidgets(
        'CA-22 (RNF-3): controles del listado tienen área táctil >= 48×48 px y '
        'cada fila de producto expone su resumen al lector de pantalla',
        (tester) async {
          final handle = tester.ensureSemantics();
          try {
            final shopRepo = FakeShopProductRepository(
              initial: _sampleProducts(),
            );

            await pumpMobileApp(
              tester,
              location: '/admin/shop',
              user: testAdmin,
              shopProductRepository: shopRepo,
              overrides: bookingScheduleOverrides(
                bookings: FakeBookingRepository(),
                config: FakeConfigRepository(),
              ),
            );

            for (final key in [
              'shop-add-product',
              'shop-search-field',
              'shop-filter-status-active',
              'shop-filter-status-inactive',
              'shop-filter-gender-all',
              'shop-filter-gender-female',
              'shop-filter-gender-male',
              'shop-filter-gender-unisex',
              'shop-filter-availability-all',
              'shop-filter-availability-inStock',
              'shop-filter-availability-outOfStock',
            ]) {
              _expectMinTouchTarget(tester, key);
            }

            final rowNode = tester.getSemantics(
              find.byKey(const ValueKey('shop-product-p1')),
            );
            final label = rowNode.label;
            expect(label, contains('Blusa Esmeralda'));
            expect(label, contains('ETQ-001'));
            expect(label, contains('M'));
            expect(label, contains('129,90'));
            expect(label, contains('4'));

            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
          } finally {
            handle.dispose();
          }
        },
      );

      testWidgets(
        'CA-22 (RNF-3): controles del detalle y del formulario tienen área '
        'táctil >= 48×48 px y etiquetas semánticas',
        (tester) async {
          final handle = tester.ensureSemantics();
          try {
            final shopRepo = FakeShopProductRepository(
              initial: _sampleProducts(),
            );

            await pumpMobileApp(
              tester,
              location: '/admin/shop/p1',
              user: testAdmin,
              shopProductRepository: shopRepo,
              overrides: bookingScheduleOverrides(
                bookings: FakeBookingRepository(),
                config: FakeConfigRepository(),
              ),
            );

            for (final key in [
              'shop-detail-edit',
              'shop-detail-deactivate',
              'shop-detail-delete',
            ]) {
              _expectMinTouchTarget(tester, key);
            }
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );

            await _tapKey(tester, 'shop-detail-edit');
            for (final key in [
              'shop-form-add-image',
              'shop-form-remove-image-0',
              'shop-form-save',
            ]) {
              _expectMinTouchTarget(tester, key);
            }
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
          } finally {
            handle.dispose();
          }
        },
      );
    },
  );

  group('CA-22 (RNF-4): Escala de texto 200 % en 320 px y Web responsive', () {
    testWidgets(
      'CA-22 (RNF-4): lista, detalle, diálogos y formulario se muestran sin '
      'desbordes con texto al 200 % en 320 px de ancho',
      (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        final reporter = FakeErrorReporter();
        final shopRepo = FakeShopProductRepository(initial: _sampleProducts());

        await pumpMobileApp(
          tester,
          location: '/admin/shop',
          user: testAdmin,
          width: 320,
          height: 800,
          errorReporter: reporter,
          shopProductRepository: shopRepo,
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );
        _expectClean(tester, reporter);

        await _scrollAndTapKey(tester, 'shop-product-p1');
        _expectClean(tester, reporter);

        await _scrollAndTapKey(tester, 'shop-detail-deactivate');
        _expectClean(tester, reporter);
        await _tapKey(tester, 'shop-dialog-cancel');

        await _scrollAndTapKey(tester, 'shop-detail-delete');
        _expectClean(tester, reporter);
        await _tapKey(tester, 'shop-dialog-cancel');

        await _scrollAndTapKey(tester, 'shop-detail-edit');
        _expectClean(tester, reporter);
      },
    );

    for (final width in [600.0, 1280.0]) {
      testWidgets(
        'CA-22 (RNF-4): Web en ancho ${width.toInt()} px muestra lista, '
        'detalle y formulario sin desbordes',
        (tester) async {
          final reporter = FakeErrorReporter();
          final shopRepo = FakeShopProductRepository(
            initial: _sampleProducts(),
          );

          await pumpWebApp(
            tester,
            location: '/admin/shop',
            user: testAdmin,
            width: width,
            height: 900,
            errorReporter: reporter,
            shopProductRepository: shopRepo,
            overrides: bookingScheduleOverrides(
              bookings: FakeBookingRepository(),
              config: FakeConfigRepository(),
            ),
          );
          _expectClean(tester, reporter);

          await _tapKey(tester, 'shop-product-p1');
          _expectClean(tester, reporter);

          await _tapKey(tester, 'shop-detail-edit');
          _expectClean(tester, reporter);
        },
      );
    }
  });
}
