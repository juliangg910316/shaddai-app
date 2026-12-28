// Spec 020 — Contenido en columnas y cambio de tamaño de las listas (CA-11 a
// CA-15 y CA-23).
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shaddai/data/models/closure_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_web_app.dart';
import 'layout_and_menu_test.dart' hide main;

/// Las tarjetas [keys] tal como se leen: por filas, de izquierda a derecha.
({int columns, List<String> order}) _grid(
  WidgetTester tester,
  Iterable<String> keys,
) {
  final cards = [
    for (final key in keys) (key: key, rect: tester.getRect(byKey(key))),
  ]..sort((a, b) => a.rect.top.compareTo(b.rect.top));
  final rows = <List<({String key, Rect rect})>>[];
  for (final card in cards) {
    // Otra fila: empieza donde acaba la primera tarjeta de la anterior.
    if (rows.isEmpty || card.rect.top >= rows.last.first.rect.bottom - 1) {
      rows.add([card]);
    } else {
      rows.last.add(card);
    }
  }
  for (final row in rows) {
    row.sort((a, b) => a.rect.left.compareTo(b.rect.left));
  }
  return (
    columns: rows.map((row) => row.length).reduce(math.max),
    order: [
      for (final row in rows)
        for (final card in row) card.key,
    ],
  );
}

/// Cuántas columnas forman [keys] según dónde empieza cada una.
int _lefts(WidgetTester tester, Iterable<String> keys) =>
    {for (final key in keys) tester.getTopLeft(byKey(key)).dx.round()}.length;

/// Un día con cinco turnos y un cierre, en desorden, y su orden por hora.
PanelData _fullDay() => PanelData(
  appointments: [
    testAppointment(at(16), id: 'a5'),
    testAppointment(at(9), id: 'a1', status: 'waiting_confirmation'),
    testAppointment(at(12), id: 'a3'),
    testAppointment(at(10, minute: 30), id: 'a2'),
    testAppointment(at(15), id: 'a4'),
  ],
  closures: [ClosureModel(id: 'z1', start: at(13), end: at(14))],
);

const _dayOrder = [
  'agenda-appointment-a1',
  'agenda-appointment-a2',
  'agenda-appointment-a3',
  'agenda-closure-z1',
  'agenda-appointment-a4',
  'agenda-appointment-a5',
];

BilingualText _text(String value) => BilingualText(es: value, pt: value);

PriceListModel _prices() => PriceListModel(
  categories: [
    for (var c = 1; c <= 4; c++)
      PriceCategoryModel(
        id: 'cat$c',
        name: _text('Categoría $c'),
        items: [
          for (var i = 1; i <= 3; i++)
            PriceItemModel(
              id: 'c$c-s$i',
              kind: PriceItemKind.service,
              name: _text('Servicio $c.$i'),
              priceCents: 5000,
              durationMinutes: 60,
            ),
        ],
      ),
  ],
  combos: [
    for (var i = 1; i <= 4; i++)
      ComboModel(
        id: 'combo$i',
        name: _text('Combo $i'),
        priceCents: 9000,
        durationMinutes: 90,
      ),
  ],
);

void main() {
  group('CA-11 y CA-13 (RF-11, RF-13): la agenda en columnas', () {
    for (final (width, columns) in [
      (720.0, 2),
      (1024.0, 2),
      (1440.0, 3),
      (2200.0, 3),
    ]) {
      testWidgets(
        'CA-11 (RF-11, RF-13): con ${width.toInt()} px, el día sale en $columns '
        'columnas y por orden de hora',
        (tester) async {
          final data = _fullDay();
          await pumpPanel(
            tester,
            web: true,
            width: width,
            height: 2400,
            data: data,
          );
          final grid = _grid(tester, _dayOrder);
          expect(grid.columns, columns);
          expect(grid.order, _dayOrder);
          for (final key in _dayOrder) {
            expect(
              tester.getSize(byKey(key)).width,
              greaterThanOrEqualTo(280),
              reason: key,
            );
          }
          expectClean(tester, data);
        },
      );
    }

    testWidgets('CA-11 (RF-11): cada tarjeta tiene los mismos datos y botones '
        'que en pantalla pequeña', (tester) async {
      await pumpPanel(
        tester,
        web: true,
        width: 700,
        height: 2400,
        data: _fullDay(),
      );
      expect(menu, findsNothing);
      final small = {
        for (final key in _dayOrder) key: textsIn(tester, byKey(key)),
      };
      await resize(tester, 1440, 2400);
      expect(menu, findsOneWidget);
      for (final key in _dayOrder) {
        expect(textsIn(tester, byKey(key)), small[key], reason: key);
      }
      // «Con sus botones de siempre»: los de un turno activo.
      final active = textsIn(
        tester,
        byKey('agenda-appointment-a2'),
      ).map((text) => text.toLowerCase());
      expect(active, containsAll(['editar', 'cancelar']));
    });

    testWidgets('CA-13 (RF-13): un solo turno en 1440 px ocupa una columna', (
      tester,
    ) async {
      await pumpPanel(
        tester,
        web: true,
        width: 1440,
        data: PanelData(closures: const []),
      );
      expect(content, findsOneWidget);
      final card = tester.getSize(byKey('agenda-appointment-a1')).width;
      expect(card, greaterThanOrEqualTo(280));
      expect(card, lessThanOrEqualTo(tester.getSize(content).width / 3));
    });

    testWidgets('CA-13 (RF-13): con el texto al 200 % en 1024 px, una sola '
        'columna', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpPanel(
        tester,
        web: true,
        width: 1024,
        height: 5000,
        data: _fullDay(),
      );
      expect(menu, findsOneWidget);
      final grid = _grid(tester, _dayOrder);
      expect(grid.columns, 1);
      expect(grid.order, _dayOrder);
    });
  });

  group('CA-12 (RF-12, RF-13): las listas en columnas', () {
    const names = ['Ana', 'Bia', 'Carla', 'Dora', 'Elisa', 'Flor', 'Gabi'];
    PanelData lists() => PanelData(
      // En desorden: el orden lo pone la app.
      clients: [
        for (final (i, name) in names.reversed.indexed)
          client('c$i', '$name Lima'),
      ],
      closures: [
        for (final day in [17, 12, 15, 11, 16, 13, 14])
          ClosureModel(
            id: 'z$day',
            start: at(14, day: day),
            end: at(15, day: day),
          ),
      ],
      products: [
        for (final (i, name) in names.reversed.indexed)
          product('p$i', 'Blusa $name'),
      ],
      invoices: [
        for (final day in [3, 7, 5, 9, 4, 8, 6])
          invoice('inv$day', at(9, day: day)),
      ],
    );

    for (final (name, location, keys) in [
      ('Clientes', '/admin/users', [for (var i = 0; i < 7; i++) 'client-c$i']),
      (
        'Cierres',
        '/admin/closures',
        [for (var day = 11; day <= 17; day++) 'closure-z$day'],
      ),
      (
        'Stock',
        '/admin/shop',
        [for (var i = 0; i < 7; i++) 'shop-product-p$i'],
      ),
      (
        'Facturas',
        '/admin/shop/invoices',
        [for (var day = 3; day <= 9; day++) 'shop-invoice-inv$day'],
      ),
    ]) {
      testWidgets(
        'CA-12 (RF-12, RF-13): $name con 1440 px sale en 3 columnas, con el '
        'mismo orden y datos que en el móvil',
        (tester) async {
          final data = lists();
          await pumpPanel(
            tester,
            web: true,
            location: location,
            width: 700,
            height: 3000,
            data: data,
          );
          final small = _grid(tester, keys);
          expect(small.columns, 1);
          final texts = {
            for (final key in keys) key: textsIn(tester, byKey(key)),
          };

          await resize(tester, 1440, 3000);
          final large = _grid(tester, keys);
          expect(large.columns, 3);
          expect(large.order, small.order);
          for (final key in keys) {
            expect(textsIn(tester, byKey(key)), texts[key], reason: key);
          }
          expectClean(tester, data);
        },
      );
    }

    testWidgets('CA-12 (caso límite): una lista vacía muestra su mensaje '
        'centrado en la zona de contenido, con el menú', (tester) async {
      await pumpPanel(
        tester,
        web: true,
        location: '/admin/users',
        data: PanelData(clients: const []),
      );
      expect(menu, findsOneWidget);
      final message = find.text('No hay clientes registrados.');
      expect(message, findsOneWidget);
      expect(
        tester.getCenter(message).dx,
        closeTo(tester.getCenter(content).dx, 2),
      );
    });
  });

  group('CA-14 (RF-14): los servicios en columnas', () {
    testWidgets(
      'CA-14 (RF-14): con 1440 px, categorías y combos salen en 3 columnas y '
      'cada servicio sigue en su categoría y en su orden',
      (tester) async {
        final data = PanelData(prices: _prices());
        await pumpPanel(
          tester,
          web: true,
          location: '/admin/services',
          width: 1440,
          height: 3000,
          data: data,
        );
        expect(menu, findsOneWidget);
        expect(
          _lefts(tester, [
            for (var c = 1; c <= 4; c++) 'admin-services-category-cat$c',
          ]),
          3,
        );
        expect(
          _lefts(tester, [
            for (var i = 1; i <= 4; i++) 'admin-services-row-combo$i',
          ]),
          3,
        );
        for (var c = 1; c <= 4; c++) {
          final block = byKey('admin-services-category-cat$c');
          var previous = double.negativeInfinity;
          for (var i = 1; i <= 3; i++) {
            final row = find.descendant(
              of: block,
              matching: byKey('admin-services-row-c$c-s$i'),
            );
            expect(row, findsOneWidget, reason: 'c$c-s$i');
            final top = tester.getTopLeft(row).dy;
            expect(top, greaterThan(previous), reason: 'c$c-s$i');
            previous = top;
          }
        }
        expectClean(tester, data);
      },
    );
  });

  group('CA-15 (RF-15): formularios y detalles en dos columnas', () {
    const forms = [
      ('prenda', '/admin/shop/p1/edit'),
      ('factura', '/admin/shop/invoices/new'),
      ('servicio', '/admin/services/category/hands/item/spa'),
      ('horarios', '/admin/settings'),
    ];
    const details = [
      ('detalle de prenda', '/admin/shop/p1'),
      ('detalle de factura', '/admin/shop/invoices/inv1'),
    ];

    for (final (name, location) in [...forms, ...details]) {
      testWidgets(
        'CA-15 (RF-15): $name con 1440 px, dos columnas y ningún campo de más '
        'de 600 px',
        (tester) async {
          final data = PanelData();
          await pumpPanel(
            tester,
            web: true,
            location: location,
            width: 1440,
            height: 2400,
            data: data,
          );
          final first = tester.getTopLeft(byKey('admin-column-first'));
          final second = tester.getTopLeft(byKey('admin-column-second'));
          expect(second.dy, closeTo(first.dy, 1));
          expect(second.dx, greaterThan(first.dx));
          for (final field in find.byType(TextField).evaluate()) {
            expect(field.size!.width, lessThanOrEqualTo(600));
          }
          expectClean(tester, data);
        },
      );

      testWidgets(
        'CA-15 (RF-15): $name con 800 px (contenido de menos de 720 px), un '
        'grupo debajo del otro',
        (tester) async {
          await pumpPanel(
            tester,
            web: true,
            location: location,
            width: 800,
            height: 3500,
          );
          final first = tester.getRect(byKey('admin-column-first'));
          final second = tester.getRect(byKey('admin-column-second'));
          expect(second.top, greaterThanOrEqualTo(first.bottom - 1));
        },
      );
    }

    testWidgets(
      'CA-15 (RF-15): en los demás formularios, ningún campo de texto '
      'supera los 600 px',
      (tester) async {
        await pumpPanel(tester, web: true, width: 1440, height: 2400);
        expect(menu, findsOneWidget);
        for (final location in [
          '/admin/services/category/hands',
          '/admin/services/combo/full-gel',
        ]) {
          webRouter(tester).go(location);
          await settleWeb(tester);
          final fields = find.byType(TextField);
          expect(fields, findsWidgets, reason: location);
          for (final field in fields.evaluate()) {
            expect(field.size!.width, lessThanOrEqualTo(600), reason: location);
          }
        }
      },
    );
  });

  group('CA-23 (RF-20): el cambio de tamaño conserva día y búsqueda', () {
    for (final web in [true, false]) {
      final platform = web ? 'Web' : 'Android';
      testWidgets(
        'CA-23 (RF-20): en $platform se conserva el día de la agenda',
        (tester) async {
          await pumpPanel(tester, web: web);
          await tapKey(tester, 'agenda-next-day');
          final day = textsIn(tester, byKey('agenda-date'));
          expect(day.single, contains('11 de noviembre'));

          for (final (width, height, large) in [
            (800.0, 1280.0, true),
            (400.0, 800.0, false),
            (1280.0, 800.0, true),
          ]) {
            await resize(tester, width, height);
            expect(menu, large ? findsOneWidget : findsNothing);
            expect(textsIn(tester, byKey('agenda-date')), day);
          }
        },
      );

      testWidgets(
        'CA-23 (RF-20): en $platform se conserva la búsqueda del Stock',
        (tester) async {
          await pumpPanel(
            tester,
            web: web,
            location: '/admin/shop',
            data: PanelData(
              products: [product('p1', 'Blusa Lino'), product('p2', 'Falda')],
            ),
          );
          await tester.enterText(byKey('shop-search-field'), 'blusa');
          await settleWeb(tester);

          for (final (width, height, large) in [
            (800.0, 1280.0, true),
            (400.0, 800.0, false),
            (1280.0, 800.0, true),
          ]) {
            await resize(tester, width, height);
            expect(menu, large ? findsOneWidget : findsNothing);
            expect(
              find.descendant(
                of: byKey('shop-search-field'),
                matching: find.text('blusa'),
              ),
              findsOneWidget,
            );
            expect(byKey('shop-product-p2'), findsNothing);
          }
          expect(byKey('shop-product-p1'), findsOneWidget);
        },
      );
    }
  });
}
