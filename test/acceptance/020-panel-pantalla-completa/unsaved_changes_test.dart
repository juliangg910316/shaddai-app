// Spec 020 — Cambios sin guardar en los formularios del panel, cambio de
// tamaño con un formulario a medias, cierre con conflictos y guardado en curso
// (CA-16 a CA-22, CA-24 y CA-25).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/browser_history.dart';
import '../../helpers/deposit_fixtures.dart' show ready;
import '../../helpers/pump_web_app.dart';
import 'layout_and_menu_test.dart' hide main;

const _productForm = '/admin/shop/p1/edit';
const _newName = 'Blusa Cambiada';

Finder _field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);

Future<void> _enter(WidgetTester tester, Finder field, String text) async {
  expect(field, findsOneWidget);
  await tester.ensureVisible(field);
  await tester.pump();
  await tester.enterText(field, text);
  await settleWeb(tester);
}

Future<void> _changeName(WidgetTester tester, [String name = _newName]) =>
    _enter(tester, byKey('shop-field-name'), name);

/// Abre la edición de la prenda como la admin: Stock → prenda → editar. Así
/// hay una página detrás a la que volver también en Android.
Future<void> _openProductForm(
  WidgetTester tester, {
  required bool web,
  double width = 1280,
  double height = 800,
  PanelData? data,
}) async {
  await pumpPanel(
    tester,
    web: web,
    width: width,
    height: height,
    location: '/admin/shop',
    data: data,
  );
  await tapKey(tester, 'shop-product-p1');
  await tapKey(tester, 'shop-detail-edit');
}

/// El formulario de la prenda sigue abierto con el nombre [name] escrito.
void _expectProductForm(WidgetTester tester, [String name = _newName]) {
  expect(byKey('shop-form-save'), findsOneWidget);
  expect(
    find.descendant(of: byKey('shop-field-name'), matching: find.text(name)),
    findsOneWidget,
  );
}

/// Elige [time] en la lista de horas del campo [key] de un cierre.
Future<void> _pickTime(WidgetTester tester, String key, String time) async {
  await tester.tap(_dropdown(key));
  await settleWeb(tester);
  await tester.tap(find.text(time).last);
  await settleWeb(tester);
}

Finder _dropdown(String key) => find.descendant(
  of: byKey(key),
  matching: find.byWidgetPredicate((w) => w is DropdownButton),
);

Object? _time(WidgetTester tester, String key) =>
    (tester.widget(_dropdown(key)) as DropdownButton).value;

/// Cada formulario del panel: su dirección y un cambio en él.
final _forms = <(String, String, Future<void> Function(WidgetTester tester))>[
  ('prenda', _productForm, _changeName),
  ('prenda nueva', '/admin/shop/new', (tester) => _changeName(tester, 'Falda')),
  (
    'factura',
    '/admin/shop/invoices/new',
    (tester) => _enter(tester, byKey('shop-invoice-notes'), 'Pedido especial'),
  ),
  (
    'categoría',
    '/admin/services/category/hands',
    (tester) => _enter(tester, _field('Nombre en español'), 'Manos y más'),
  ),
  (
    'servicio',
    '/admin/services/category/hands/item/spa',
    (tester) => _enter(tester, _field('Precio (R\$)'), '61'),
  ),
  (
    'combo',
    '/admin/services/combo/full-gel',
    (tester) => _enter(tester, _field('Nombre en español'), 'Gel Total'),
  ),
  (
    'cierre',
    '/admin/closures/new',
    (tester) => _pickTime(tester, 'closure-field-to', '12:00'),
  ),
  (
    'edición de un turno',
    '/admin/appointments/a1/edit',
    (tester) async {
      final time = find.text('11:30');
      await tester.ensureVisible(time);
      await tester.pump();
      await tester.tap(time);
      await settleWeb(tester);
    },
  ),
  (
    'horarios',
    '/admin/settings',
    (tester) => _enter(tester, _field('Apertura (HH:MM)').first, '07:15'),
  ),
  (
    'horarios (la seña)',
    '/admin/settings',
    (tester) => _enter(tester, byKey('pix-name'), 'Beidis Viera'),
  ),
];

void main() {
  group('CA-16 y CA-17 (RF-16, RF-17): el aviso y «Seguir editando»', () {
    for (final web in [true, false]) {
      final platform = web ? 'Web' : 'Android';
      for (final (name, leave)
          in <(String, Future<void> Function(WidgetTester))>[
            ('otra sección', (tester) => tapSection(tester, 'clients')),
            ('su propia sección', (tester) => tapSection(tester, 'shop')),
            (
              'la salida del panel',
              (tester) => tapKey(tester, 'admin-menu-exit'),
            ),
            (
              'el botón de volver',
              (tester) async {
                await tester.tap(find.byTooltip('Atrás'));
                await settleWeb(tester);
              },
            ),
          ]) {
        testWidgets(
          'CA-16 (RF-16, RF-17): en $platform, con el nombre cambiado, tocar '
          '$name avisa y «Seguir editando» conserva lo escrito',
          (tester) async {
            await _openProductForm(tester, web: web);
            await _changeName(tester);

            await leave(tester);
            expect(unsavedDialog, findsOneWidget);
            Finder inDialog(String text) => find.descendant(
              of: unsavedDialog,
              matching: textIgnoringCase(text),
            );
            expect(inDialog('sin guardar'), findsWidgets);
            expect(inDialog('Seguir editando'), findsOneWidget);
            expect(inDialog('Salir sin guardar'), findsOneWidget);

            await tapKey(tester, 'admin-unsaved-keep');
            expect(unsavedDialog, findsNothing);
            _expectProductForm(tester);
          },
        );
      }
    }

    testWidgets(
      'CA-17 (RF-16, RF-17): en una tableta Android, atrás del sistema '
      'avisa; cerrar el aviso con atrás sigue en el formulario',
      (tester) async {
        await _openProductForm(tester, web: false, width: 800, height: 1280);
        await _changeName(tester);

        await systemBack(tester);
        expect(unsavedDialog, findsOneWidget);
        await systemBack(tester);
        expect(unsavedDialog, findsNothing);
        _expectProductForm(tester);

        // Y con «Salir sin guardar», va a donde llevaba atrás (RF-18).
        await systemBack(tester);
        await tapKey(tester, 'admin-unsaved-discard');
        expect(byKey('shop-form-save'), findsNothing);
        expect(byKey('shop-detail-edit'), findsOneWidget);
      },
    );
  });

  group('CA-18 (RF-18): «Salir sin guardar»', () {
    for (final web in [true, false]) {
      testWidgets(
        'CA-18 (RF-18): en ${web ? 'Web' : 'Android'} llega a Clientes '
        'y la prenda no cambia',
        (tester) async {
          final data = PanelData();
          await _openProductForm(tester, web: web, data: data);
          await _changeName(tester);
          await tapSection(tester, 'clients');
          await tapKey(tester, 'admin-unsaved-discard');

          expect(unsavedDialog, findsNothing);
          expect(byKey('client-c1'), findsOneWidget);
          expectSelected(tester, 'clients');
          expect(data.products.currentProducts.single.name, 'Blusa Lino');

          // Lo descartado no vuelve ni sigue avisando.
          await tapSection(tester, 'shop');
          expect(unsavedDialog, findsNothing);
          expect(byKey('shop-product-p1'), findsOneWidget);
        },
      );
    }

    testWidgets(
      'CA-18 (RF-18): tras tocar la salida en Web, llega a la landing',
      (tester) async {
        await pumpPanel(tester, web: true, location: _productForm);
        await _changeName(tester);
        await tapKey(tester, 'admin-menu-exit');
        await tapKey(tester, 'admin-unsaved-discard');
        expect(webLocation(tester).path, '/');
        expect(menu, findsNothing);
      },
    );
  });

  group('CA-19 (RF-19): sin cambios, sin aviso', () {
    for (final (name, location, _) in _forms) {
      testWidgets('CA-19 (RF-19): $name sin tocar', (tester) async {
        await pumpPanel(tester, web: true, height: 1600, location: location);
        await tapSection(tester, 'clients');
        expect(unsavedDialog, findsNothing);
        expect(byKey('client-c1'), findsOneWidget);
      });
    }

    testWidgets('CA-19 (RF-19): un cambio deshecho a mano', (tester) async {
      await pumpPanel(tester, web: true, location: _productForm);
      await _changeName(tester);
      await _changeName(tester, 'Blusa Lino');
      await tapSection(tester, 'clients');
      expect(unsavedDialog, findsNothing);
      expect(byKey('client-c1'), findsOneWidget);
    });

    testWidgets('CA-19 (RF-19): una prenda recién guardada', (tester) async {
      final data = PanelData();
      await pumpPanel(tester, web: true, location: _productForm, data: data);
      await _changeName(tester);
      await tapKey(tester, 'shop-form-save');
      expect(unsavedDialog, findsNothing);
      expect(data.products.currentProducts.single.name, _newName);
      await tapSection(tester, 'clients');
      expect(unsavedDialog, findsNothing);
      expect(byKey('client-c1'), findsOneWidget);
    });

    testWidgets('CA-19 (RF-19): la seña recién guardada, que sigue abierta', (
      tester,
    ) async {
      final data = PanelData()..config.payment = ready;
      await pumpPanel(
        tester,
        web: true,
        height: 1600,
        location: '/admin/settings',
        data: data,
      );
      await _enter(tester, byKey('deposit-percent'), '40');
      await tapKey(tester, 'deposit-save');
      expect(data.config.updatedPayments.single.depositPercent, 40);
      expect(byKey('deposit-percent'), findsOneWidget);

      await tapSection(tester, 'clients');
      expect(unsavedDialog, findsNothing);
      expect(byKey('client-c1'), findsOneWidget);
    });
  });

  group('CA-20 (RF-16): el aviso en todos los formularios', () {
    for (final web in [true, false]) {
      for (final (name, location, change) in _forms) {
        testWidgets('CA-20 (RF-16): $name en ${web ? 'Web' : 'Android'}', (
          tester,
        ) async {
          await pumpPanel(tester, web: web, height: 1600, location: location);
          await change(tester);
          await tapSection(tester, 'clients');
          expect(unsavedDialog, findsOneWidget);
          expect(byKey('client-c1'), findsNothing);
        });
      }
    }
  });

  group('CA-21 (RF-2, RF-19): en pantalla pequeña no se avisa', () {
    testWidgets('CA-21 (RF-2, RF-19): en un móvil de 400 × 800, atrás sale de '
        'una prenda a medias sin aviso', (tester) async {
      final data = PanelData();
      await _openProductForm(tester, web: false, width: 400, data: data);
      await _changeName(tester);
      await systemBack(tester);
      expect(unsavedDialog, findsNothing);
      expect(byKey('shop-form-save'), findsNothing);
      expect(byKey('shop-detail-edit'), findsOneWidget);
      expect(data.products.currentProducts.single.name, 'Blusa Lino');
    });

    testWidgets('CA-21 (caso límite): al pasar a pantalla pequeña con un '
        'formulario a medias, se conserva y se sale sin aviso', (tester) async {
      await _openProductForm(tester, web: false);
      expect(menu, findsOneWidget);
      await _changeName(tester);
      await resize(tester, 400, 800);
      expect(menu, findsNothing);
      _expectProductForm(tester);

      await systemBack(tester);
      expect(unsavedDialog, findsNothing);
      expect(byKey('shop-detail-edit'), findsOneWidget);
    });
  });

  group('CA-22 (RF-20): el cambio de tamaño conserva lo escrito', () {
    for (final web in [true, false]) {
      for (final (name, location, field, text) in [
        ('prenda', _productForm, byKey('shop-field-name'), _newName),
        (
          'factura',
          '/admin/shop/invoices/new',
          byKey('shop-invoice-notes'),
          'Pedido especial',
        ),
        (
          'categoría',
          '/admin/services/category/hands',
          _field('Nombre en español'),
          'Manos y más',
        ),
        ('horarios', '/admin/settings', byKey('pix-name'), 'Beidis Viera'),
      ]) {
        testWidgets('CA-22 (RF-20): $name en ${web ? 'Web' : 'Android'}', (
          tester,
        ) async {
          await pumpPanel(tester, web: web, location: location);
          await _enter(tester, field, text);
          expect(menu, findsOneWidget);

          for (final (width, height, large) in [
            (800.0, 1280.0, true),
            (400.0, 800.0, false),
            (1280.0, 800.0, true),
          ]) {
            await resize(tester, width, height);
            expect(menu, large ? findsOneWidget : findsNothing);
          }
          expect(
            find.descendant(of: field, matching: find.text(text)),
            findsOneWidget,
          );
          // Sigue siendo un cambio sin guardar.
          await tapSection(tester, 'clients');
          expect(unsavedDialog, findsOneWidget);
        });
      }
    }
  });

  group('CA-24 (caso límite, spec 008): cierre con turnos en conflicto', () {
    for (final web in [true, false]) {
      testWidgets(
        'CA-24: en ${web ? 'Web' : 'Android'}, «Editar» un turno en conflicto no '
        'avisa y al terminar se vuelve al cierre con lo elegido',
        (tester) async {
          await pumpPanel(
            tester,
            web: web,
            height: 1600,
            location: '/admin/closures/new',
          );
          await _pickTime(tester, 'closure-field-to', '12:00');
          final from = _time(tester, 'closure-field-from');
          final to = _time(tester, 'closure-field-to');
          await tester.tap(textIgnoringCase('Guardar').last);
          await settleWeb(tester);

          final conflict = byKey('closure-conflict-a1');
          expect(conflict, findsOneWidget);
          await tester.tap(
            find.descendant(of: conflict, matching: textIgnoringCase('Editar')),
          );
          await settleWeb(tester);
          expect(unsavedDialog, findsNothing);
          expect(byTypeName('BookingForm'), findsOneWidget);

          // Termina sin cambiar nada: vuelve al cierre.
          final cancel = find.text('CANCELAR');
          await tester.ensureVisible(cancel.last);
          await tester.pump();
          await tester.tap(cancel.last);
          await settleWeb(tester);
          expect(unsavedDialog, findsNothing);
          expect(byTypeName('BookingForm'), findsNothing);
          expect(_time(tester, 'closure-field-from'), from);
          expect(_time(tester, 'closure-field-to'), to);

          // El cierre a medias sí avisa al abandonarlo.
          await tapSection(tester, 'clients');
          expect(unsavedDialog, findsOneWidget);
        },
      );
    }
  });

  group('CA-25 (caso límite): guardado en curso y guardado fallido', () {
    testWidgets('CA-25: mientras se guarda, tocar otra sección no sale del '
        'formulario y el guardado termina', (tester) async {
      final data = PanelData();
      final gate = Completer<void>();
      data.products.saveCompleter = gate;
      await pumpPanel(tester, web: true, location: _productForm, data: data);
      await _changeName(tester);
      final save = byKey('shop-form-save');
      await tester.ensureVisible(save);
      await tester.pump();
      await tester.tap(save);
      await tester.pump();

      final clients = byKey('admin-menu-clients');
      expect(clients, findsOneWidget);
      await tester.tap(clients, warnIfMissed: false);
      await settleWeb(tester);
      expect(webLocation(tester).path, _productForm);
      expect(byKey('client-c1'), findsNothing);
      expect(save, findsOneWidget);
      expect(data.products.currentProducts.single.name, 'Blusa Lino');

      gate.complete();
      await settleWeb(tester);
      expect(data.products.currentProducts.single.name, _newName);
      expect(webLocation(tester).path, '/admin/shop/p1');
      expect(unsavedDialog, findsNothing);
      expectClean(tester, data);
    });

    testWidgets('CA-25 (caso límite): si el guardado falla, lo escrito sigue '
        'siendo un cambio sin guardar', (tester) async {
      final data = PanelData();
      data.products.saveError = Exception('sin conexión');
      await pumpPanel(tester, web: true, location: _productForm, data: data);
      await _changeName(tester);
      await tapKey(tester, 'shop-form-save');
      _expectProductForm(tester);

      await tapSection(tester, 'clients');
      expect(unsavedDialog, findsOneWidget);
    });
  });

  group('RF-16 (casos límite): lo que no avisa', () {
    testWidgets('RF-16 (caso límite): atrás del navegador sale sin aviso', (
      tester,
    ) async {
      final history = BrowserHistory()..record(tester);
      await pumpPanel(tester, web: true, location: '/admin/shop/p1');
      await tapKey(tester, 'shop-detail-edit');
      await _changeName(tester);

      await history.goTo(tester, '/admin/shop/p1');
      expect(unsavedDialog, findsNothing);
      expect(webLocation(tester).path, '/admin/shop/p1');
      expect(byKey('shop-form-save'), findsNothing);
      // Todo esto, con el diseño de pantalla grande.
      expect(menu, findsOneWidget);
    });

    testWidgets('RF-16 (caso límite): perder la sesión con un formulario a '
        'medias redirige sin aviso', (tester) async {
      final session = await pumpPanel(
        tester,
        web: true,
        location: _productForm,
      );
      expect(menu, findsOneWidget);
      await _changeName(tester);
      session.signOut();
      await settleWeb(tester);
      expect(unsavedDialog, findsNothing);
      expect(webLocation(tester).path, '/login');
      expect(menu, findsNothing);
    });
  });
}
