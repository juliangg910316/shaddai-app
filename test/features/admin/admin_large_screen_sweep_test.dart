import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/closure_model.dart';
import 'package:shaddai/data/models/deposit_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/models/user_model.dart';
import 'package:shaddai/features/booking/logic/salon_time.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_price_list.dart';
import '../../helpers/fake_shop.dart';
import '../../helpers/fake_shop_invoices.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_web_app.dart';

// Spec 020, T9: repaso de todo el panel en pantalla grande con textos largos,
// en 720, 1000 y 1440 px, ES y PT, claro y oscuro, y el texto al 100 % y al
// 200 % (RNF-1, RNF-4). Nada se desborda ni se corta.

const _longName = 'Maria Fernanda dos Santos Albuquerque de Oliveira';
const _longItem = 'Aplicación de gel con decoración artística personalizada';
final _date = DateTime.utc(2026, 11, 9, 12);

DateTime _at(int hour, {int day = 10}) =>
    fromSalon(DateTime.utc(2026, 11, day, hour));

const _bilingual = BilingualText(es: _longItem, pt: _longItem);

AppointmentModel _appointment(String id, int hour, String status) =>
    AppointmentModel(
      id: id,
      clientId: id == 'a1' ? 'c1' : null,
      clientName: _longName,
      clientPhone: '+55 41 99111-0000',
      startTime: _at(hour),
      endTime: _at(hour + 1),
      status: status,
      createdByAdmin: true,
      createdAt: _date,
      deposit: const DepositModel(percent: 30, cents: 4500, dueCents: 0),
      bookedItems: const [
        BookedServiceModel(
          kind: BookedKind.service,
          id: 'spa',
          name: _bilingual,
          priceCents: 5500,
          durationMinutes: 60,
        ),
        BookedServiceModel(
          kind: BookedKind.combo,
          id: 'full-gel',
          name: _bilingual,
          priceCents: 12000,
          durationMinutes: 0,
        ),
      ],
    );

ShopProductModel _product(String id) => ShopProductModel(
  id: id,
  name: 'Vestido largo de lino con bordados y cinturón trenzado',
  tagCode: 'ETIQUETA-2026-$id-0001',
  priceCents: 1299990,
  costCents: 699990,
  size: 'Talla única ajustable',
  color: 'Verde esmeralda',
  gender: ShopGender.unisex,
  category: 'Vestidos de fiesta',
  stock: 99999,
  supplier: 'Distribuidora de Confecciones del Paraná Ltda.',
  notes: 'Lavar a mano con agua fría y secar a la sombra.',
  images: const [ShopProductImage(url: 'https://x/a.jpg', path: 'a')],
  createdAt: _date,
  updatedAt: _date,
);

ShopInvoiceLineModel _line(String id) => ShopInvoiceLineModel(
  productId: id,
  name: 'Vestido largo de lino con bordados y cinturón trenzado',
  tagCode: 'ETIQUETA-2026-$id-0001',
  size: 'Talla única ajustable',
  color: 'Verde esmeralda',
  quantity: 12,
  unitPriceCents: 1299990,
  lineTotalCents: 15599880,
);

List<ShopInvoiceModel> _invoices() => [
  ShopInvoiceModel(
    id: 'inv1',
    type: ShopInvoiceType.exchange,
    status: ShopInvoiceStatus.voided,
    invoiceDate: _date,
    items: [_line('p1')],
    returnedItems: [_line('p2')],
    itemsTotalCents: 15599880,
    returnedTotalCents: 15599880,
    grossTotalCents: 15599880,
    discountCents: 1599880,
    finalTotalCents: 14000000,
    paymentMethod: ShopPaymentMethod.creditCard,
    clientId: 'c1',
    clientName: _longName,
    clientPhone: '+55 41 99111-0000',
    notes: 'Cambio por otra talla, con la etiqueta puesta.',
    createdAt: _date,
    voidedAt: _date,
    voidReason: 'Se registró dos veces por error en la caja.',
  ),
  ShopInvoiceModel(
    id: 'inv2',
    type: ShopInvoiceType.supplierReturn,
    invoiceDate: _date,
    items: [_line('p1')],
    itemsTotalCents: 15599880,
    grossTotalCents: 15599880,
    finalTotalCents: 15599880,
    supplier: 'Distribuidora de Confecciones del Paraná Ltda.',
    createdAt: _date,
  ),
];

Future<void> _pump(
  WidgetTester tester, {
  required bool web,
  required String language,
  required String theme,
  required double width,
  required double height,
}) async {
  final day = [
    _appointment('a1', 10, 'waiting_confirmation'),
    _appointment('a2', 12, 'confirmed'),
    _appointment('a3', 16, 'cancelled'),
  ];
  final pump = web ? pumpWebApp : pumpMobileApp;
  await pump(
    tester,
    location: '/admin',
    user: testAdmin,
    width: width,
    height: height,
    stored: {'language': language, 'theme': theme},
    userRepository: FakeUserRepository(
      users: [
        testAdmin,
        for (final (i, blocked) in [false, true, false].indexed)
          UserModel(
            uid: 'c${i + 1}',
            email: 'maria.fernanda.albuquerque.$i@example.com',
            displayName: _longName,
            phoneNumber: '+55 41 99111-0000',
            isBlocked: blocked,
          ),
      ],
    ),
    priceListRepository: FakePriceListRepository(stored: testPriceList()),
    shopProductRepository: FakeShopProductRepository(
      initial: [_product('p1'), _product('p2'), _product('p3')],
    ),
    shopInvoiceRepository: FakeShopInvoiceRepository(initial: _invoices()),
    overrides: bookingScheduleOverrides(
      bookings: FakeBookingRepository(active: day)..day = day,
      config: FakeConfigRepository(
        closures: [
          ClosureModel(id: 'z1', start: _at(14), end: _at(15)),
          ClosureModel(id: 'z2', start: _at(0, day: 20), end: _at(0, day: 25)),
        ],
      ),
    ),
  );
}

const _locations = [
  '/admin',
  '/admin/users',
  '/admin/services',
  '/admin/services/category/hands',
  '/admin/services/category/hands/item/spa',
  '/admin/services/combo/full-gel',
  '/admin/closures',
  '/admin/closures/new',
  '/admin/shop',
  '/admin/shop/new',
  '/admin/shop/p1',
  '/admin/shop/p1/edit',
  '/admin/shop/invoices',
  '/admin/shop/invoices/new',
  '/admin/shop/invoices/inv1',
  '/admin/shop/invoices/inv2',
  '/admin/settings',
  '/admin/appointments/a1/edit',
];

/// Los textos que no caben donde están: recortados con puntos suspensivos o
/// más altos que su caja.
List<String> _clippedTexts(WidgetTester tester) => [
  for (final object in tester.allRenderObjects)
    if (object is RenderParagraph && object.hasSize)
      if (object.didExceedMaxLines ||
          object.getMinIntrinsicHeight(object.size.width) >
              object.size.height + 1)
        object.text.toPlainText(),
];

void main() {
  testWidgets('con 480 px de alto, el texto al 200 % y un formulario a medias, '
      'el menú y el aviso no se desbordan', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(
      tester,
      web: false,
      language: 'pt',
      theme: 'light',
      width: 720,
      height: 480,
    );
    for (final location in _locations) {
      webRouter(tester).go(location);
      await settleWeb(tester);
      expect(tester.takeException(), isNull, reason: location);
    }
    webRouter(tester).go('/admin/services/category/hands');
    await settleWeb(tester);
    await tester.enterText(find.byType(TextField).first, _longItem);
    await tester.ensureVisible(
      find.byKey(const ValueKey('admin-menu-clients')),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('admin-menu-clients')));
    await settleWeb(tester);
    expect(find.byKey(const ValueKey('admin-unsaved-dialog')), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(_clippedTexts(tester), isEmpty);
  });

  for (final web in [true, false]) {
    final platform = web ? 'Web' : 'Android';
    for (final language in ['es', 'pt']) {
      for (final theme in ['light', 'dark']) {
        for (final width in [720.0, 1000.0, 1440.0]) {
          for (final scale in [1.0, 2.0]) {
            testWidgets('$platform, $language, $theme, ${width.toInt()} px, '
                '${(scale * 100).toInt()} %', (tester) async {
              tester.platformDispatcher.textScaleFactorTestValue = scale;
              addTearDown(
                tester.platformDispatcher.clearTextScaleFactorTestValue,
              );
              // Alto de sobra: las listas construyen también lo de abajo.
              await _pump(
                tester,
                web: web,
                language: language,
                theme: theme,
                width: width,
                height: 4000,
              );
              final problems = <String>[];
              for (final location in _locations) {
                webRouter(tester).go(location);
                await settleWeb(tester);
                expect(webLocation(tester).path, location);
                final error = tester.takeException();
                if (error != null) problems.add('$location: $error');
                for (final text in _clippedTexts(tester)) {
                  problems.add('$location: cortado «$text»');
                }
              }
              expect(problems, isEmpty, reason: problems.join('\n'));
            });
          }
        }
      }
    }
  }
}
