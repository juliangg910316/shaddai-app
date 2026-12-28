import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shaddai/data/models/calendar_settings_model.dart';

import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/fake_shop.dart';
import '../../helpers/fake_shop_invoices.dart';
import '../../helpers/pump_web_app.dart';

// Spec 020, T11: volver a la agenda en pantalla pequeña (RF-21).

final _toAgenda = find.byKey(const ValueKey('admin-back-to-agenda'));
final _menu = find.byKey(const ValueKey('admin-menu'));
final _agenda = find.byKey(const ValueKey('agenda-header'));

const _sections = [
  '/admin/users',
  '/admin/services',
  '/admin/closures',
  '/admin/shop',
  '/admin/shop/invoices',
  '/admin/settings',
];

/// En Web estas cuelgan de `/admin`: siempre tienen la agenda debajo.
const _nestedOnWeb = ['/admin/closures', '/admin/shop', '/admin/shop/invoices'];

String _top(WidgetTester tester) =>
    webRouter(tester).routerDelegate.currentConfiguration.last.matchedLocation;

Future<void> _pump(
  WidgetTester tester, {
  required bool web,
  String location = '/admin',
  double width = 700,
  Stream<CalendarSettingsModel> Function()? settingsStream,
}) => (web ? pumpWebApp : pumpMobileApp)(
  tester,
  location: location,
  user: testAdmin,
  width: width,
  height: 800,
  shopProductRepository: FakeShopProductRepository(),
  shopInvoiceRepository: FakeShopInvoiceRepository(),
  overrides: bookingScheduleOverrides(
    bookings: FakeBookingRepository(),
    config: FakeConfigRepository(),
    settingsStream: settingsStream,
  ),
);

Future<void> _tapBack(WidgetTester tester) async {
  await tester.tap(find.byType(BackButton));
  await settleWeb(tester);
}

void main() {
  for (final web in [true, false]) {
    final platform = web ? 'Web' : 'Android';

    group(platform, () {
      for (final section in _sections) {
        final keyed = !(web && _nestedOnWeb.contains(section));

        testWidgets('$section sin página debajo vuelve a la agenda', (
          tester,
        ) async {
          await _pump(tester, web: web, location: section);
          expect(find.byType(BackButton), findsOneWidget);
          expect(_toAgenda, keyed ? findsOneWidget : findsNothing);

          await _tapBack(tester);
          // En Web, Facturas cuelga de Stock: la flecha vuelve a él.
          if (web && section == '/admin/shop/invoices') {
            expect(_top(tester), '/admin/shop');
            await _tapBack(tester);
          }
          expect(_agenda, findsOneWidget);
          expect(_top(tester), '/admin');
        });

        testWidgets('$section con página debajo conserva la flecha normal', (
          tester,
        ) async {
          await _pump(tester, web: web);
          unawaited(webRouter(tester).push(section));
          await settleWeb(tester);

          expect(find.byType(BackButton), findsOneWidget);
          expect(_toAgenda, findsNothing);
          await _tapBack(tester);
          expect(_agenda, findsOneWidget);
        });
      }

      testWidgets('de pantalla grande a pequeña y vuelta', (tester) async {
        await _pump(tester, web: web, location: '/admin/users', width: 1280);
        expect(_menu, findsOneWidget);
        expect(find.byType(BackButton), findsNothing);

        tester.view.physicalSize = const Size(700, 800);
        await settleWeb(tester);
        expect(_toAgenda, findsOneWidget);

        tester.view.physicalSize = const Size(1280, 800);
        await settleWeb(tester);
        expect(_menu, findsOneWidget);
        expect(find.byType(BackButton), findsNothing);
      });

      testWidgets('Horarios cargando lleva el botón', (tester) async {
        final never = StreamController<CalendarSettingsModel>();
        addTearDown(never.close);
        await _pump(
          tester,
          web: web,
          location: '/admin/users',
          settingsStream: () => never.stream,
        );
        webRouter(tester).go('/admin/settings');
        // El indicador de carga no deja asentar la app.
        await tester.pump();
        await tester.pump();

        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(_toAgenda, findsOneWidget);
      });

      testWidgets('Horarios con error lleva el botón', (tester) async {
        await _pump(
          tester,
          web: web,
          location: '/admin/settings',
          settingsStream: () => Stream.error(Exception('sin calendario')),
        );

        expect(find.byKey(const ValueKey('deposit-percent')), findsNothing);
        expect(_toAgenda, findsOneWidget);
        await _tapBack(tester);
        expect(_agenda, findsOneWidget);
      });
    });
  }
}
