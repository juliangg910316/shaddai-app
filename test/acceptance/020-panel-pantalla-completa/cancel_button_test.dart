// Spec 020 — «Cancelar» de un formulario del panel con y sin cambios (CA-31,
// RF-16 a RF-18).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shaddai/l10n/app_localizations.dart';

import '../../helpers/pump_web_app.dart';
import 'layout_and_menu_test.dart'
    show
        PanelData,
        at,
        byTypeName,
        expectClean,
        menu,
        pumpPanel,
        tapKey,
        unsavedDialog;

/// Un formulario con «Cancelar»: la página desde la que se abre, su dirección,
/// algo que solo se ve en él y un cambio. [text] es lo escrito, si el cambio
/// es en un campo de texto.
typedef _Form = ({
  String name,
  String parent,
  String path,
  Finder marker,
  Future<void> Function(WidgetTester tester) change,
  String? text,
});

final _cancelLabel = lookupAppLocalizations(const Locale('es')).cancelAction;

/// El botón «Cancelar», sin depender de si se pinta en mayúsculas.
final _cancel = find.byWidgetPredicate(
  (w) =>
      w is Text && w.data?.trim().toLowerCase() == _cancelLabel.toLowerCase(),
  description: 'texto «$_cancelLabel»',
);

Finder _field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
  description: 'campo «$label»',
);

_Form _textForm(
  String name,
  String path,
  String label,
  String text, {
  String parent = '/admin/services',
}) => (
  name: name,
  parent: parent,
  path: path,
  marker: _field(label),
  change: (tester) async {
    final field = _field(label);
    expect(field, findsOneWidget);
    await tester.ensureVisible(field);
    await tester.pump();
    await tester.enterText(field, text);
    await settleWeb(tester);
  },
  text: text,
);

final _forms = <_Form>[
  _textForm(
    'categoría',
    '/admin/services/category/hands',
    'Nombre en español',
    'Manos y más',
  ),
  _textForm(
    'servicio',
    '/admin/services/category/hands/item/spa',
    'Precio (R\$)',
    '61',
    parent: '/admin/services/category/hands',
  ),
  _textForm(
    'combo',
    '/admin/services/combo/full-gel',
    'Nombre en español',
    'Gel Total',
  ),
  (
    name: 'edición de un turno',
    parent: '/admin',
    path: '/admin/appointments/a1/edit',
    marker: byTypeName('BookingForm'),
    change: (tester) async {
      final time = find.text('11:30');
      expect(time, findsOneWidget);
      await tester.ensureVisible(time);
      await tester.pump();
      await tester.tap(time);
      await settleWeb(tester);
    },
    text: null,
  ),
];

/// Abre [form] sobre la página de la que sale: con su dirección en Web y
/// apilado en Android, para que haya una página a la que volver.
Future<void> _open(WidgetTester tester, _Form form, {required bool web}) async {
  final router = webRouter(tester);
  if (web) {
    router.go(form.path);
  } else {
    unawaited(router.push(form.path));
  }
  await settleWeb(tester);
  expect(form.marker, findsOneWidget);
}

Future<PanelData> _pumpForm(
  WidgetTester tester,
  _Form form, {
  required bool web,
  double width = 1280,
  double height = 1600,
}) async {
  final data = PanelData();
  await pumpPanel(
    tester,
    web: web,
    width: width,
    height: height,
    location: form.parent,
    data: data,
  );
  await _open(tester, form, web: web);
  return data;
}

Future<void> _tapCancel(WidgetTester tester) async {
  expect(_cancel, findsOneWidget);
  await tester.ensureVisible(_cancel);
  await tester.pump();
  await tester.tap(_cancel);
  await settleWeb(tester);
}

void _expectOpen(WidgetTester tester, _Form form) {
  expect(unsavedDialog, findsNothing);
  expect(form.marker, findsOneWidget);
  final text = form.text;
  if (text != null) {
    expect(
      find.descendant(of: form.marker, matching: find.text(text)),
      findsOneWidget,
    );
  }
}

void _expectLeft(WidgetTester tester, _Form form, {required bool web}) {
  expect(unsavedDialog, findsNothing);
  expect(byTypeName('BookingForm'), findsNothing);
  if (web) {
    final path = webLocation(tester).path;
    expect(path, isNot(form.path));
    expect(path, startsWith('/admin'));
  }
  // El formulario de una categoría y el de un combo comparten el nombre del
  // campo, pero ninguno se abre desde el otro.
  expect(form.marker, findsNothing);
}

/// Nada de lo que hay en el panel se guardó.
void _expectNothingSaved(PanelData data) {
  expect(data.prices.updateCalls, 0);
  expect(data.bookings.adminEdits, isEmpty);
  expect(data.bookings.appointmentById('a1')?.startTime, at(10));
}

void main() {
  for (final web in [true, false]) {
    final platform = web ? 'Web' : 'Android';
    for (final form in _forms) {
      testWidgets(
        'CA-31 (RF-16, RF-17): en $platform, ${form.name} con un cambio, '
        '«Cancelar» avisa y «Seguir editando» conserva el cambio',
        (tester) async {
          final data = await _pumpForm(tester, form, web: web);
          expect(menu, findsOneWidget);
          await form.change(tester);

          await _tapCancel(tester);
          expect(unsavedDialog, findsOneWidget);
          await tapKey(tester, 'admin-unsaved-keep');
          _expectOpen(tester, form);

          // El cambio sigue ahí: «Cancelar» vuelve a avisar.
          await _tapCancel(tester);
          expect(unsavedDialog, findsOneWidget);
          _expectNothingSaved(data);
          expectClean(tester, data);
        },
      );

      testWidgets(
        'CA-31 (RF-16, RF-18): en $platform, ${form.name} con un cambio, '
        '«Cancelar» y «Salir sin guardar» sale sin guardarlo',
        (tester) async {
          final data = await _pumpForm(tester, form, web: web);
          await form.change(tester);

          await _tapCancel(tester);
          expect(unsavedDialog, findsOneWidget);
          await tapKey(tester, 'admin-unsaved-discard');
          _expectLeft(tester, form, web: web);
          expect(menu, findsOneWidget);
          _expectNothingSaved(data);

          // Al volver a abrirlo no queda nada de lo descartado.
          await _open(tester, form, web: web);
          final text = form.text;
          if (text != null) {
            expect(
              find.descendant(of: form.marker, matching: find.text(text)),
              findsNothing,
            );
          }
          await _tapCancel(tester);
          _expectLeft(tester, form, web: web);
          expectClean(tester, data);
        },
      );

      testWidgets(
        'CA-31 (RF-16, RF-19): en $platform, ${form.name} sin cambios, '
        '«Cancelar» sale sin aviso',
        (tester) async {
          final data = await _pumpForm(tester, form, web: web);
          expect(menu, findsOneWidget);
          await _tapCancel(tester);
          _expectLeft(tester, form, web: web);
          _expectNothingSaved(data);
          expectClean(tester, data);
        },
      );
    }
  }

  for (final form in _forms) {
    testWidgets('CA-31 (RF-2, RF-16): en un móvil de 400 × 800, ${form.name} '
        'con un cambio, «Cancelar» sale sin aviso, como antes', (tester) async {
      final data = await _pumpForm(
        tester,
        form,
        web: false,
        width: 400,
        height: 800,
      );
      expect(menu, findsNothing);
      await form.change(tester);
      await _tapCancel(tester);
      _expectLeft(tester, form, web: false);
      _expectNothingSaved(data);
    });
  }
}
