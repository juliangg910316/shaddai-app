import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shaddai/data/models/closure_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/user_model.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_price_list.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/fake_shop_invoices.dart';
import '../../helpers/pump_web_app.dart';

// Spec 020, T4: las listas del panel en pantalla grande.

Finder _byKey(String key) => find.byKey(ValueKey(key));

UserModel _client(String uid) => UserModel(
  uid: uid,
  email: '$uid@example.com',
  displayName: 'Clienta $uid',
  phoneNumber: '+55 41 98888-0000',
);

Future<void> _pump(
  WidgetTester tester,
  String location, {
  double width = 1440,
  List<UserModel> clients = const [],
  List<ClosureModel> closures = const [],
  List<ShopInvoiceModel> invoices = const [],
  FakePriceListRepository? prices,
}) => pumpWebApp(
  tester,
  location: location,
  user: testAdmin,
  width: width,
  height: 2000,
  userRepository: FakeUserRepository(users: [testAdmin, ...clients]),
  priceListRepository:
      prices ?? FakePriceListRepository(stored: testPriceList()),
  shopInvoiceRepository: FakeShopInvoiceRepository(initial: invoices),
  overrides: bookingScheduleOverrides(
    bookings: FakeBookingRepository(),
    config: FakeConfigRepository(closures: closures),
  ),
);

Future<void> _resize(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 2000);
  await settleWeb(tester);
}

void main() {
  testWidgets('clientes: en 1024 px, dos columnas en orden de izquierda a '
      'derecha; en 700 px, una debajo de otra (RF-12, RF-13)', (tester) async {
    await _pump(
      tester,
      '/admin/users',
      width: 1024,
      clients: [for (var i = 1; i <= 3; i++) _client('c$i')],
    );
    final rects = [
      for (var i = 1; i <= 3; i++) tester.getRect(_byKey('client-c$i')),
    ];
    expect(rects[1].top, rects[0].top);
    expect(rects[1].left, greaterThan(rects[0].right));
    expect(rects[2].top, greaterThan(rects[0].bottom));
    expect(rects[2].left, rects[0].left);
    expect(rects[2].width, rects[0].width);

    await _resize(tester, 700);
    final first = tester.getRect(_byKey('client-c1'));
    final second = tester.getRect(_byKey('client-c2'));
    expect(second.left, first.left);
    expect(second.top, first.bottom + 12);
  });

  testWidgets('cierres: la lista vacía sale centrada en la zona de contenido '
      '(caso límite)', (tester) async {
    await _pump(tester, '/admin/closures');
    final message = find.textContaining('No hay cierres');
    expect(tester.widget<Text>(message).textAlign, TextAlign.center);
  });

  testWidgets('servicios: cada categoría es un bloque; en pantalla pequeña '
      'se ven como antes (RF-2, RF-14)', (tester) async {
    await _pump(tester, '/admin/services');
    final blocks = [
      for (final category in testPriceList().categories)
        tester.getRect(_byKey('admin-services-category-${category.id}')),
    ];
    expect(blocks[1].top, blocks[0].top);
    expect(blocks[1].left, greaterThan(blocks[0].right));

    await _resize(tester, 700);
    final first = testPriceList().categories[0].id;
    final second = testPriceList().categories[1].id;
    expect(
      tester.getRect(_byKey('admin-services-category-$second')).top,
      tester.getRect(_byKey('admin-services-category-$first')).bottom,
    );
  });

  testWidgets('servicios: sin lista, el aviso sale centrado (caso límite)', (
    tester,
  ) async {
    await _pump(
      tester,
      '/admin/services',
      prices: FakePriceListRepository(stored: const PriceListModel()),
    );
    final button = find.byType(ElevatedButton);
    final text = find.ancestor(of: button, matching: find.byType(Column)).first;
    expect(
      tester.getCenter(text).dx,
      closeTo(tester.getCenter(_byKey('admin-content')).dx, 2),
    );
  });

  testWidgets('tienda: sin ancho máximo en pantalla grande, y la búsqueda de '
      'facturas se conserva al cambiar de tamaño (RF-12, RF-20)', (
    tester,
  ) async {
    await _pump(tester, '/admin/shop/invoices');
    final search = _byKey('shop-invoices-search-field');
    expect(tester.getSize(search).width, greaterThan(960));

    await tester.enterText(search, 'lima');
    await settleWeb(tester);
    for (final width in [800.0, 400.0, 1440.0]) {
      await _resize(tester, width);
      expect(
        find.descendant(of: search, matching: find.text('lima')),
        findsOneWidget,
      );
    }
  });
}
