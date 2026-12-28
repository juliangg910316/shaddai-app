import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shaddai/features/admin/logic/admin_layout.dart';
import 'package:shaddai/features/admin/presentation/admin_columns.dart';
import 'package:shaddai/features/admin/presentation/admin_frame.dart';

// Spec 020, T3: las rejillas y las dos columnas del panel.

Finder _byKey(String key) => find.byKey(ValueKey(key));

/// Monta [child] en una zona de contenido de [width] px.
Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  required double width,
  AdminMenuMode mode = AdminMenuMode.full,
  double textScale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 2000);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(
          size: Size(width, 2000),
          textScaler: TextScaler.linear(textScale),
        ),
        child: AdminLayout(
          mode: mode,
          contentWidth: width,
          child: Scaffold(body: child),
        ),
      ),
    ),
  );
}

/// Tarjetas de alturas distintas.
List<Widget> _cards(int count) => [
  for (var i = 0; i < count; i++)
    SizedBox(key: ValueKey('card-$i'), height: 40.0 + 30 * (i % 3)),
];

Rect _rect(WidgetTester tester, int i) => tester.getRect(_byKey('card-$i'));

final _grids = <String, Widget Function(List<Widget>)>{
  'AdminCardGrid': (cards) =>
      SingleChildScrollView(child: AdminCardGrid(children: cards)),
  'SliverAdminCardGrid': (cards) => CustomScrollView(
    slivers: [
      SliverAdminCardGrid(
        itemCount: cards.length,
        itemBuilder: (_, i) => cards[i],
      ),
    ],
  ),
};

void main() {
  for (final MapEntry(key: name, value: grid) in _grids.entries) {
    group(name, () {
      testWidgets('filas de alturas libres, alineadas arriba y en orden', (
        tester,
      ) async {
        await _pump(tester, grid(_cards(5)), width: 900);

        final rects = [for (var i = 0; i < 5; i++) _rect(tester, i)];
        // 3 columnas de (900 - 24) / 3.
        for (final rect in rects) {
          expect(rect.width, closeTo(292, 0.1));
        }
        expect(rects[1].top, rects[0].top);
        expect(rects[2].top, rects[0].top);
        expect(rects[1].left, rects[0].right + 12);
        expect(rects[2].left, rects[1].right + 12);
        expect([for (final r in rects.take(3)) r.height], [40, 70, 100]);
        // La fila siguiente empieza bajo la más alta.
        expect(rects[3].top, rects[2].bottom + 12);
        expect(rects[3].left, rects[0].left);
        expect(rects[4].left, rects[1].left);
      });

      testWidgets('una sola tarjeta ocupa una columna', (tester) async {
        await _pump(tester, grid(_cards(1)), width: 900);
        expect(_rect(tester, 0).width, closeTo(292, 0.1));
        expect(_rect(tester, 0).left, 0);
      });

      testWidgets('con el texto al 200 % caben menos', (tester) async {
        await _pump(tester, grid(_cards(3)), width: 900, textScale: 2);
        expect(_rect(tester, 0).width, 900);
        expect(_rect(tester, 1).top, _rect(tester, 0).bottom + 12);
      });

      testWidgets('en pantalla pequeña, una columna aunque quepan dos', (
        tester,
      ) async {
        await _pump(
          tester,
          grid(_cards(3)),
          width: 640,
          mode: AdminMenuMode.none,
        );
        for (var i = 0; i < 3; i++) {
          expect(_rect(tester, i).width, 640);
        }
      });
    });
  }

  group('AdminTwoColumns', () {
    Widget columns() => const SingleChildScrollView(
      child: AdminTwoColumns(
        gap: 16,
        first: [TextField(key: ValueKey('a'))],
        second: [TextField(key: ValueKey('b'))],
        footer: [SizedBox(key: ValueKey('footer'), height: 48)],
      ),
    );

    testWidgets('con 720 px de contenido o más, dos columnas y el pie debajo', (
      tester,
    ) async {
      await _pump(tester, columns(), width: 1440);
      final first = tester.getRect(_byKey('admin-column-first'));
      final second = tester.getRect(_byKey('admin-column-second'));
      expect(second.top, first.top);
      expect(second.left, greaterThan(first.right));
      expect(first.width, 600);
      expect(second.width, 600);
      expect(
        tester.getRect(_byKey('footer')).top,
        greaterThanOrEqualTo(first.bottom),
      );

      await _pump(tester, columns(), width: 720);
      final narrowFirst = tester.getRect(_byKey('admin-column-first'));
      expect(
        tester.getRect(_byKey('admin-column-second')).top,
        narrowFirst.top,
      );
    });

    testWidgets('en una columna de pantalla grande, 600 px como máximo', (
      tester,
    ) async {
      await _pump(tester, columns(), width: 700);
      final first = tester.getRect(_byKey('admin-column-first'));
      final second = tester.getRect(_byKey('admin-column-second'));
      expect(second.top, first.bottom + 16);
      expect(second.left, first.left);
      expect(first.width, 600);
      expect(first.center.dx, 350);
      expect(tester.getSize(_byKey('footer')).width, 600);
    });

    testWidgets('en pantalla pequeña, seguidos y a todo el ancho', (
      tester,
    ) async {
      await _pump(tester, columns(), width: 660, mode: AdminMenuMode.none);
      final first = tester.getRect(_byKey('admin-column-first'));
      expect(first.width, 660);
      expect(
        tester.getRect(_byKey('admin-column-second')).top,
        first.bottom + 16,
      );
      expect(tester.getSize(_byKey('footer')).width, 660);
    });

    testWidgets('al recolocarse, los campos conservan lo escrito', (
      tester,
    ) async {
      await _pump(tester, columns(), width: 1440);
      await tester.enterText(_byKey('a'), 'uno');
      await tester.enterText(_byKey('b'), 'dos');

      for (final (width, mode) in [
        (700.0, AdminMenuMode.compact),
        (400.0, AdminMenuMode.none),
        (1440.0, AdminMenuMode.full),
      ]) {
        await _pump(tester, columns(), width: width, mode: mode);
        expect(find.text('uno'), findsOneWidget, reason: '$width');
        expect(find.text('dos'), findsOneWidget, reason: '$width');
      }
    });
  });
}
