import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/features/shop/presentation/admin_shop_product_detail_view.dart';
import 'package:shaddai/features/shop/presentation/admin_shop_product_form_view.dart';
import 'package:shaddai/features/shop/presentation/admin_shop_view.dart';

import '../../../helpers/fake_booking.dart';
import '../../../helpers/fake_config.dart';
import '../../../helpers/fake_session.dart';
import '../../../helpers/fake_shop.dart';
import '../../../helpers/pump_web_app.dart';

void main() {
  setUpAll(loadAppFonts);

  group('Acceso a Tienda / Stock desde el panel de admin (T5)', () {
    testWidgets('en Web la admin navega a /admin/shop al tocar el botón', (
      tester,
    ) async {
      await pumpWebApp(
        tester,
        location: '/admin',
        user: testAdmin,
        shopProductRepository: FakeShopProductRepository(),
        overrides: bookingScheduleOverrides(
          bookings: FakeBookingRepository(),
          config: FakeConfigRepository(),
        ),
      );

      final shopButton = find.byKey(const ValueKey('admin-open-shop'));
      expect(shopButton, findsOneWidget);
      await tester.ensureVisible(shopButton);
      await tester.pump();
      await tester.tap(shopButton);
      await settleWeb(tester);

      expect(
        webRouter(tester)
            .routerDelegate
            .currentConfiguration
            .matches
            .last
            .matchedLocation,
        '/admin/shop',
      );
      expect(find.byType(AdminShopView), findsOneWidget);
    });

    testWidgets('en móvil la admin navega a /admin/shop al tocar el botón', (
      tester,
    ) async {
      await pumpMobileApp(
        tester,
        location: '/admin',
        user: testAdmin,
        shopProductRepository: FakeShopProductRepository(),
        overrides: bookingScheduleOverrides(
          bookings: FakeBookingRepository(),
          config: FakeConfigRepository(),
        ),
      );

      final shopButton = find.byKey(const ValueKey('admin-open-shop'));
      expect(shopButton, findsOneWidget);
      await tester.ensureVisible(shopButton);
      await tester.pump();
      await tester.tap(shopButton);
      await settleWeb(tester);

      expect(
        webRouter(tester)
            .routerDelegate
            .currentConfiguration
            .matches
            .last
            .matchedLocation,
        '/admin/shop',
      );
      expect(find.byType(AdminShopView), findsOneWidget);
    });

    testWidgets(
      'visitante y clienta son redirigidos fuera de /admin/shop en Web',
      (tester) async {
        for (final user in [null, testClient]) {
          for (final route in [
            '/admin/shop',
            '/admin/shop/new',
            '/admin/shop/p1',
            '/admin/shop/p1/edit',
          ]) {
            await pumpWebApp(
              tester,
              location: route,
              user: user,
              shopProductRepository: FakeShopProductRepository(),
              overrides: bookingScheduleOverrides(
                bookings: FakeBookingRepository(),
                config: FakeConfigRepository(),
              ),
            );

            expect(webLocation(tester).path, isNot(startsWith('/admin')));
            expect(find.byType(AdminShopView), findsNothing);
            expect(find.byType(AdminShopProductDetailView), findsNothing);
            expect(find.byType(AdminShopProductFormView), findsNothing);
          }
        }
      },
    );

    testWidgets(
      'las rutas de tienda en Web abren sus vistas correspondientes para admin',
      (tester) async {
        await pumpWebApp(
          tester,
          location: '/admin/shop/new',
          user: testAdmin,
          shopProductRepository: FakeShopProductRepository(),
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );
        expect(find.byType(AdminShopProductFormView), findsOneWidget);

        webRouter(tester).go('/admin/shop/p1');
        await settleWeb(tester);
        expect(find.byType(AdminShopProductDetailView), findsOneWidget);

        webRouter(tester).go('/admin/shop/p1/edit');
        await settleWeb(tester);
        expect(find.byType(AdminShopProductFormView), findsOneWidget);
      },
    );

    testWidgets(
      'en Web las rutas de tienda anidadas bajo /admin permiten volver atrás paso a paso',
      (tester) async {
        await pumpWebApp(
          tester,
          location: '/admin/shop/p1/edit',
          user: testAdmin,
          shopProductRepository: FakeShopProductRepository(),
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        expect(find.byType(AdminShopProductFormView), findsOneWidget);
        expect(webRouter(tester).canPop(), isTrue);
        expect(find.byType(BackButton), findsOneWidget);

        webRouter(tester).pop();
        await settleWeb(tester);
        expect(webLocation(tester).path, '/admin/shop/p1');
        expect(find.byType(AdminShopProductDetailView), findsOneWidget);

        webRouter(tester).pop();
        await settleWeb(tester);
        expect(webLocation(tester).path, '/admin/shop');
        expect(find.byType(AdminShopView), findsOneWidget);

        webRouter(tester).pop();
        await settleWeb(tester);
        expect(webLocation(tester).path, '/admin');
      },
    );

    testWidgets(
      'no regresión de otros botones del panel y sin desborde en 320 px al 200 %',
      (tester) async {
        await loadAppFonts();
        tester.view.physicalSize = const Size(320, 800);
        tester.view.devicePixelRatio = 1.0;
        tester.platformDispatcher.textScaleFactorTestValue = 2.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
          tester.platformDispatcher.clearTextScaleFactorTestValue();
        });

        // Los botones de la cabecera son los de pantalla pequeña (spec 020).
        await pumpWebApp(
          tester,
          location: '/admin',
          user: testAdmin,
          width: 320,
          height: 800,
          shopProductRepository: FakeShopProductRepository(),
          overrides: bookingScheduleOverrides(
            bookings: FakeBookingRepository(),
            config: FakeConfigRepository(),
          ),
        );

        expect(find.byKey(const ValueKey('admin-open-shop')), findsOneWidget);
        expect(find.byIcon(Icons.event_busy_outlined), findsOneWidget);
        expect(find.byIcon(Icons.spa_outlined), findsOneWidget);
        expect(find.byIcon(Icons.group_outlined), findsOneWidget);
        expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
