import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shaddai/features/admin/logic/admin_layout.dart';
import 'package:shaddai/features/admin/presentation/admin_frame.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_web_app.dart';

// Spec 020, T2: el marco del panel, el menú lateral y la navegación.

final _menu = find.byKey(const ValueKey('admin-menu'));

Finder _byKey(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await settleWeb(tester);
}

/// Las direcciones de las páginas abiertas, de abajo arriba.
List<String> _stack(WidgetTester tester) => [
  for (final match in webRouter(
    tester,
  ).routerDelegate.currentConfiguration.matches)
    match.matchedLocation,
];

/// La dirección de la página de arriba, también dentro del `ShellRoute` de Web.
String _top(WidgetTester tester) =>
    webRouter(tester).routerDelegate.currentConfiguration.last.matchedLocation;

void main() {
  testWidgets('sin marco encima, el diseño es el pequeño (plan § 4)', (
    tester,
  ) async {
    late AdminLayout layout;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) {
            layout = AdminLayout.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    expect(layout.mode, AdminMenuMode.none);
    expect(layout.isLarge, isFalse);
    expect(layout.twoColumns, isFalse);
  });

  testWidgets(
    'al cambiar de tamaño se conserva lo escrito en la página (RF-20)',
    (tester) async {
      await pumpWebApp(tester, location: '/admin/shop', user: testAdmin);
      await tester.enterText(_byKey('shop-search-field'), 'lino');

      for (final size in const [
        Size(800, 1280),
        Size(400, 800),
        Size(1280, 800),
      ]) {
        tester.view.physicalSize = size;
        await settleWeb(tester);
        expect(
          _menu,
          size.width < 720 ? findsNothing : findsOneWidget,
          reason: '$size',
        );
        expect(find.text('lino'), findsOneWidget, reason: '$size');
      }
    },
  );

  testWidgets('en pantalla pequeña la Web centra la página a 640 px (RF-2)', (
    tester,
  ) async {
    await pumpWebApp(
      tester,
      location: '/admin/users',
      user: testAdmin,
      width: 700,
    );
    final page = tester.getRect(find.byType(Scaffold).last);
    expect(page.width, 640);
    expect(page.center.dx, 350);
  });

  testWidgets('el «Panel» de Perfil en Web abre /admin con su dirección', (
    tester,
  ) async {
    await pumpWebApp(tester, location: '/profile', user: testAdmin);
    final button = find.byIcon(Icons.admin_panel_settings_outlined);
    await tester.ensureVisible(button);
    await _tap(tester, button);
    expect(webLocation(tester).path, '/admin');
    expect(_menu, findsOneWidget);
    expect(find.byTooltip('Atrás'), findsNothing);
  });

  testWidgets('en pantalla pequeña, el «Panel» de Perfil en Web abre la agenda '
      'encima, con su flecha de volver a Perfil (RF-2)', (tester) async {
    await pumpWebApp(tester, location: '/profile', user: testAdmin, width: 700);
    final button = find.byIcon(Icons.admin_panel_settings_outlined);
    await tester.ensureVisible(button);
    await _tap(tester, button);
    expect(_top(tester), '/admin');

    final back = find.descendant(
      of: _byKey('agenda-header'),
      matching: find.byIcon(Icons.arrow_back),
    );
    await _tap(tester, back);
    expect(_top(tester), '/profile');
    expect(_byKey('agenda-header'), findsNothing);
  });

  testWidgets('en móvil la agenda queda debajo de la sección, también si la '
      'app abrió en otra (RF-5, plan § 3)', (tester) async {
    await pumpMobileApp(
      tester,
      location: '/admin/users',
      user: testAdmin,
      width: 1280,
      height: 800,
    );
    await _tap(tester, _byKey('admin-menu-shop'));
    expect(_stack(tester), ['/admin', '/admin/shop']);

    await _tap(tester, _byKey('admin-menu-closures'));
    expect(_stack(tester), ['/admin', '/admin/closures']);

    await _tap(tester, _byKey('admin-menu-agenda'));
    expect(_stack(tester), ['/admin']);
  });

  testWidgets('en móvil, si la agenda no estaba en la pila, sustituye a la '
      'página de arriba y lo de debajo se conserva (plan § 3)', (tester) async {
    await pumpMobileApp(
      tester,
      location: '/profile',
      user: testAdmin,
      width: 1280,
      height: 800,
    );
    webRouter(tester).push('/admin/users');
    await settleWeb(tester);

    await _tap(tester, _byKey('admin-menu-shop'));
    expect(_stack(tester).skip(1), ['/admin', '/admin/shop']);

    await _tap(tester, _byKey('admin-menu-exit'));
    expect(webLocation(tester).path, '/profile');
  });

  testWidgets('la clienta no tiene menú aunque el panel se esté pintando', (
    tester,
  ) async {
    await pumpMobileApp(
      tester,
      location: '/admin/users',
      user: testClient,
      width: 1280,
      height: 800,
    );
    expect(_menu, findsNothing);
  });

  testWidgets('el menú reducido al 200 % deja solo el icono, con el nombre al '
      'mantener pulsado (RNF-4)', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpWebApp(tester, location: '/admin', user: testAdmin, width: 800);
    final entry = _byKey('admin-menu-closures');
    expect(
      find.descendant(of: entry, matching: find.byType(Text)),
      findsNothing,
    );
    expect(
      find.descendant(of: entry, matching: find.byTooltip('Cierres')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
