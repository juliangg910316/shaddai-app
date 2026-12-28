// Spec 020 — Cuándo se usa el diseño de pantalla grande, menú lateral, salida,
// barra de la web, permisos, accesibilidad y teclado (CA-1 a CA-10, CA-26 a
// CA-28). Las ayudas de este archivo las usan también los otros dos de la spec.
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/data/models/closure_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/data/models/shop_invoice_model.dart';
import 'package:shaddai/data/models/shop_product_model.dart';
import 'package:shaddai/data/models/user_model.dart';
import 'package:shaddai/features/booking/logic/salon_time.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_error_reporter.dart';
import '../../helpers/fake_price_list.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/fake_shop.dart';
import '../../helpers/fake_shop_invoices.dart';
import '../../helpers/pump_web_app.dart';

// ---------------------------------------------------------------------------
// Ayudas
// ---------------------------------------------------------------------------

/// Una sección del menú: su clave, su nombre en español, su dirección y algo
/// que solo se ve en su página principal.
typedef Section = ({String id, String label, String path, String marker});

const sections = <Section>[
  (id: 'agenda', label: 'Agenda', path: '/admin', marker: 'agenda-header'),
  (id: 'clients', label: 'Clientes', path: '/admin/users', marker: 'client-c1'),
  (
    id: 'services',
    label: 'Servicios',
    path: '/admin/services',
    marker: 'admin-services-row-hands',
  ),
  (
    id: 'closures',
    label: 'Cierres',
    path: '/admin/closures',
    marker: 'closure-z1',
  ),
  (
    id: 'shop',
    label: 'Tienda',
    path: '/admin/shop',
    marker: 'shop-search-field',
  ),
  (
    id: 'schedule',
    label: 'Horarios',
    path: '/admin/settings',
    marker: 'deposit-percent',
  ),
];

Section sectionOf(String id) => sections.singleWhere((s) => s.id == id);

Finder byKey(String key) => find.byKey(ValueKey(key));

Finder byTypeName(String name) =>
    find.byWidgetPredicate((w) => w.runtimeType.toString() == name);

final menu = byKey('admin-menu');
final content = byKey('admin-content');
final unsavedDialog = byKey('admin-unsaved-dialog');

/// La hora de pared [hour]:[minute] del salón el día [day] de noviembre.
DateTime at(int hour, {int minute = 0, int day = 10}) =>
    fromSalon(DateTime.utc(2026, 11, day, hour, minute));

ShopProductModel product(String id, String name) => ShopProductModel(
  id: id,
  name: name,
  tagCode: 'ETQ-$id',
  priceCents: 9990,
  size: 'M',
  color: 'Negro',
  gender: ShopGender.female,
  category: 'Blusas',
  stock: 3,
  isActive: true,
  createdAt: bookingTestNow,
  updatedAt: bookingTestNow,
);

ShopInvoiceModel invoice(String id, DateTime date) => ShopInvoiceModel(
  id: id,
  type: ShopInvoiceType.sale,
  invoiceDate: date,
  items: const [
    ShopInvoiceLineModel(
      productId: 'p1',
      name: 'Blusa Lino',
      tagCode: 'ETQ-p1',
      size: 'M',
      color: 'Negro',
      quantity: 1,
      unitPriceCents: 9990,
      lineTotalCents: 9990,
    ),
  ],
  itemsTotalCents: 9990,
  grossTotalCents: 9990,
  finalTotalCents: 9990,
  paymentMethod: ShopPaymentMethod.pix,
  createdAt: date,
);

UserModel client(String uid, String name) => UserModel(
  uid: uid,
  email: '$uid@example.com',
  displayName: name,
  phoneNumber: '+55 41 98888-0000',
);

/// Los datos falsos del panel: por defecto, algo en cada sección.
class PanelData {
  PanelData({
    List<AppointmentModel>? appointments,
    List<ClosureModel>? closures,
    List<UserModel>? clients,
    List<ShopProductModel>? products,
    List<ShopInvoiceModel>? invoices,
    PriceListModel? prices,
  }) : config = FakeConfigRepository(
         closures:
             closures ?? [ClosureModel(id: 'z1', start: at(14), end: at(15))],
       ),
       users = FakeUserRepository(
         users: [
           testAdmin,
           ...(clients ?? [client('c1', 'Carla Lima')]),
         ],
       ),
       products = FakeShopProductRepository(
         initial: products ?? [product('p1', 'Blusa Lino')],
       ),
       invoices = FakeShopInvoiceRepository(
         initial: invoices ?? [invoice('inv1', at(9, day: 9))],
       ),
       prices = FakePriceListRepository(stored: prices ?? testPriceList()) {
    final day = appointments ?? [testAppointment(at(10))];
    bookings = FakeBookingRepository(active: day)..day = day;
  }

  late final FakeBookingRepository bookings;
  final FakeConfigRepository config;
  final FakeUserRepository users;
  final FakeShopProductRepository products;
  final FakeShopInvoiceRepository invoices;
  final FakePriceListRepository prices;
  final reporter = FakeErrorReporter();
}

/// Monta la app real en [location] con la admin (o [user]).
Future<FakeWebSession> pumpPanel(
  WidgetTester tester, {
  required bool web,
  String location = '/admin',
  double width = 1280,
  double height = 800,
  UserModel? user,
  bool signedIn = true,
  PanelData? data,
  Map<String, Object> stored = const {'language': 'es'},
}) {
  final panel = data ?? PanelData();
  final pump = web ? pumpWebApp : pumpMobileApp;
  return pump(
    tester,
    location: location,
    user: signedIn ? (user ?? testAdmin) : null,
    width: width,
    height: height,
    stored: stored,
    userRepository: panel.users,
    priceListRepository: panel.prices,
    shopProductRepository: panel.products,
    shopInvoiceRepository: panel.invoices,
    errorReporter: panel.reporter,
    overrides: bookingScheduleOverrides(
      bookings: panel.bookings,
      config: panel.config,
    ),
  );
}

/// Cambia el espacio de la app (girar, dividir la pantalla, la ventana).
Future<void> resize(WidgetTester tester, double width, double height) async {
  tester.view.physicalSize = Size(width, height);
  await settleWeb(tester);
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final finder = byKey(key);
  expect(finder, findsOneWidget, reason: 'Debe existir Key($key)');
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settleWeb(tester);
}

Future<void> tapSection(WidgetTester tester, String id) =>
    tapKey(tester, 'admin-menu-$id');

/// "Atrás" del sistema en Android.
Future<void> systemBack(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await settleWeb(tester);
}

/// Los textos que se ven dentro de [root], en orden.
List<String> textsIn(WidgetTester tester, Finder root) => [
  for (final element
      in find.descendant(of: root, matching: find.byType(Text)).evaluate())
    (element.widget as Text).data ?? '',
];

Finder textIgnoringCase(String text) =>
    find.textContaining(RegExp(RegExp.escape(text), caseSensitive: false));

void expectClean(WidgetTester tester, PanelData data) {
  expect(tester.takeException(), isNull);
  expect(data.reporter.flutterErrors, isEmpty);
}

/// [id] es la única sección anunciada como seleccionada.
void expectSelected(WidgetTester tester, String id) {
  for (final section in sections) {
    final node = tester.getSemantics(byKey('admin-menu-${section.id}'));
    final selected = isSemantics(isSelected: true);
    expect(
      node,
      section.id == id ? selected : isNot(selected),
      reason: 'Abierta: $id. Entrada: ${section.id}',
    );
  }
}

/// Todo lo que el lector de pantalla dice de [node] y de lo que contiene.
String _spoken(SemanticsNode node) {
  final out = StringBuffer('${node.label} ${node.tooltip} ');
  node.visitChildren((child) {
    out.write(_spoken(child));
    return true;
  });
  return out.toString().trim();
}

/// Si el foco del teclado está en el widget con [key] o dentro de él.
bool _focusIsIn(String key) {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null) return false;
  var inside = context.widget.key == ValueKey(key);
  context.visitAncestorElements((ancestor) {
    if (ancestor.widget.key == ValueKey(key)) inside = true;
    return !inside;
  });
  return inside;
}

const _platforms = [(name: 'Web', web: true), (name: 'Android', web: false)];

void main() {
  group('CA-1 y CA-2 (RF-1, RF-3): menú y contenido a toda la pantalla', () {
    for (final p in _platforms) {
      testWidgets(
        'CA-1 (RF-1, RF-3): en ${p.name} con 1280 × 800 el menú tiene las seis '
        'secciones en orden y, con el contenido, ocupa toda la pantalla',
        (tester) async {
          final data = PanelData();
          await pumpPanel(tester, web: p.web, data: data);

          expect(menu, findsOneWidget);
          expect(content, findsOneWidget);
          final menuRect = tester.getRect(menu);
          final contentRect = tester.getRect(content);
          expect(menuRect.left, 0);
          expect(contentRect.left, closeTo(menuRect.right, 1));
          expect(contentRect.right, 1280);
          for (final rect in [menuRect, contentRect]) {
            expect(rect.top, 0);
            expect(rect.bottom, 800);
          }

          var previous = double.negativeInfinity;
          for (final section in sections) {
            final entry = byKey('admin-menu-${section.id}');
            expect(entry, findsOneWidget);
            expect(textsIn(tester, entry), contains(section.label));
            final top = tester.getTopLeft(entry).dy;
            expect(top, greaterThan(previous), reason: section.label);
            previous = top;
          }
          expect(byKey('agenda-header'), findsOneWidget);
          expectClean(tester, data);
        },
      );
    }

    for (final (width, height) in [(800.0, 1280.0), (1280.0, 800.0)]) {
      testWidgets('CA-2 (RF-1): tableta de ${width.toInt()} × '
          '${height.toInt()} con menú lateral', (tester) async {
        final data = PanelData();
        await pumpPanel(
          tester,
          web: false,
          width: width,
          height: height,
          data: data,
        );
        expect(menu, findsOneWidget);
        expect(tester.getRect(content).right, width);
        expect(tester.getRect(content).bottom, height);
        expectClean(tester, data);
      });
    }

    testWidgets('CA-2 (RF-1, definición de pantalla grande): el alto mínimo es '
        '480 px y el teclado en pantalla no cuenta', (tester) async {
      await pumpPanel(tester, web: false, width: 1000, height: 480);
      expect(menu, findsOneWidget);

      await resize(tester, 1000, 479);
      expect(menu, findsNothing);

      await resize(tester, 1280, 800);
      tester.view.viewInsets = const FakeViewPadding(bottom: 450);
      await settleWeb(tester);
      expect(menu, findsOneWidget);
    });
  });

  group('CA-3 (RF-2): pantalla pequeña, como antes', () {
    for (final p in _platforms) {
      for (final (width, height) in [
        (719.0, 1000.0),
        (400.0, 800.0),
        (900.0, 400.0),
      ]) {
        testWidgets(
          'CA-3 (RF-2): en ${p.name} con ${width.toInt()} × ${height.toInt()} '
          'no hay menú lateral y la agenda conserva sus botones',
          (tester) async {
            await pumpPanel(tester, web: p.web, width: width, height: height);

            expect(menu, findsNothing);
            final header = byKey('agenda-header');
            expect(header, findsOneWidget);
            expect(
              find.descendant(of: header, matching: byKey('admin-open-shop')),
              findsOneWidget,
            );
            for (final label in [
              'Clientes',
              'Servicios',
              'Cierres',
              'Horarios',
            ]) {
              expect(
                find.descendant(of: header, matching: find.byTooltip(label)),
                findsOneWidget,
                reason: label,
              );
            }
            expect(
              byTypeName('WebTopBar'),
              p.web ? findsOneWidget : findsNothing,
            );
          },
        );
      }
    }
  });

  group('CA-4 (RF-4): menú reducido y completo', () {
    for (final (width, reduced) in [
      (720.0, true),
      (999.0, true),
      (1000.0, false),
    ]) {
      testWidgets(
        'CA-4 (RF-4): con ${width.toInt()} px el menú es el '
        '${reduced ? 'reducido (nombre debajo)' : 'completo (nombre al lado)'}',
        (tester) async {
          await pumpPanel(tester, web: true, width: width);

          expect(menu, findsOneWidget);
          expect(tester.getSize(menu).width, reduced ? 96 : 240);
          for (final section in sections) {
            final entry = byKey('admin-menu-${section.id}');
            final icon = tester.getRect(
              find.descendant(of: entry, matching: find.byType(Icon)),
            );
            final label = tester.getRect(
              find.descendant(of: entry, matching: find.text(section.label)),
            );
            if (reduced) {
              expect(
                label.top,
                greaterThanOrEqualTo(icon.bottom - 1),
                reason: section.label,
              );
            } else {
              expect(
                label.left,
                greaterThanOrEqualTo(icon.right),
                reason: section.label,
              );
              expect(
                label.center.dy,
                closeTo(icon.center.dy, 4),
                reason: section.label,
              );
            }
          }
        },
      );
    }
  });

  group('CA-5 y CA-6 (RF-5, RF-6): cambiar de sección y la marcada', () {
    for (final p in _platforms) {
      testWidgets(
        'CA-5 (RF-5, RF-6): en ${p.name}, desde Clientes se abre cada sección '
        'sin pasar por la agenda y queda anunciada como seleccionada',
        (tester) async {
          final data = PanelData();
          await pumpPanel(
            tester,
            web: p.web,
            location: '/admin/users',
            data: data,
          );
          expect(menu, findsOneWidget);
          expectSelected(tester, 'clients');

          final delegate = webRouter(tester).routerDelegate;
          final visited = <String>[];
          void record() => visited.add(delegate.currentConfiguration.uri.path);
          delegate.addListener(record);
          addTearDown(() => delegate.removeListener(record));

          // Primero Tienda, como dice el caso, y luego las seis.
          for (final section in [sectionOf('shop'), ...sections]) {
            visited.clear();
            await tapSection(tester, section.id);

            expect(byKey(section.marker), findsOneWidget);
            expect(menu, findsOneWidget);
            expectSelected(tester, section.id);
            if (p.web) {
              expect(webLocation(tester).path, section.path);
              if (section.id != 'agenda') {
                expect(visited, isNot(contains('/admin')));
              }
            }
            expect(unsavedDialog, findsNothing);
          }
          expectClean(tester, data);
        },
      );
    }

    for (final (location, id) in [
      ('/admin/appointments/a1/edit', 'agenda'),
      ('/admin/shop/invoices/inv1', 'shop'),
      ('/admin/shop/invoices/new', 'shop'),
      ('/admin/services/category/hands', 'services'),
      ('/admin/closures/new', 'closures'),
    ]) {
      testWidgets('CA-6 (RF-6): $location marca ${sectionOf(id).label}', (
        tester,
      ) async {
        await pumpPanel(tester, web: true, location: location);
        expect(menu, findsOneWidget);
        expectSelected(tester, id);
      });
    }

    testWidgets('CA-6 (RF-6): en una tableta, editar un turno desde su tarjeta '
        'sigue marcando Agenda', (tester) async {
      await pumpPanel(tester, web: false);
      expect(menu, findsOneWidget);
      await tester.tap(
        find.descendant(
          of: byKey('agenda-appointment-a1'),
          matching: textIgnoringCase('Editar'),
        ),
      );
      await settleWeb(tester);
      expect(byTypeName('BookingForm'), findsOneWidget);
      expect(menu, findsOneWidget);
      expectSelected(tester, 'agenda');
    });

    testWidgets(
      'CA-5 (caso límite): tocar la sección abierta no cambia nada en '
      'su página principal y, en un detalle, vuelve a ella',
      (tester) async {
        await pumpPanel(tester, web: true, location: '/admin/shop');
        await tapSection(tester, 'shop');
        expect(webLocation(tester).path, '/admin/shop');
        expect(byKey('shop-product-p1'), findsOneWidget);

        await tapKey(tester, 'shop-product-p1');
        expect(webLocation(tester).path, '/admin/shop/p1');
        await tapSection(tester, 'shop');
        expect(webLocation(tester).path, '/admin/shop');
        expect(byKey('shop-search-field'), findsOneWidget);
      },
    );
  });

  group('CA-7 (RF-7): cabecera de la agenda', () {
    for (final p in _platforms) {
      testWidgets(
        'CA-7 (RF-7): en ${p.name} la cabecera no lleva a otras secciones y '
        'conserva flechas, fecha, «Hoy» y contadores',
        (tester) async {
          await pumpPanel(tester, web: p.web);
          expect(menu, findsOneWidget);

          final header = byKey('agenda-header');
          Finder inHeader(Finder f) => find.descendant(of: header, matching: f);
          expect(inHeader(byKey('admin-open-shop')), findsNothing);
          for (final label in [
            'Clientes',
            'Servicios',
            'Cierres',
            'Horarios',
          ]) {
            expect(
              inHeader(find.byTooltip(label)),
              findsNothing,
              reason: label,
            );
          }

          expect(inHeader(find.byTooltip('Día anterior')), findsOneWidget);
          expect(inHeader(byKey('agenda-date')), findsOneWidget);
          expect(inHeader(textIgnoringCase('Turnos del día')), findsOneWidget);
          expect(inHeader(textIgnoringCase('Por confirmar')), findsOneWidget);
          await tapKey(tester, 'agenda-next-day');
          expect(byKey('agenda-today'), findsOneWidget);
        },
      );
    }
  });

  group('CA-8 (RF-8): salida del panel', () {
    testWidgets('CA-8 (RF-8): en Web «Volver al sitio» lleva a la landing', (
      tester,
    ) async {
      await pumpPanel(tester, web: true, location: '/admin/users');
      final exit = byKey('admin-menu-exit');
      expect(exit, findsOneWidget);
      expect(textsIn(tester, exit), contains('Volver al sitio'));
      // Va después de las seis secciones.
      expect(
        tester.getTopLeft(exit).dy,
        greaterThan(tester.getTopLeft(byKey('admin-menu-schedule')).dy),
      );

      await tapKey(tester, 'admin-menu-exit');
      expect(webLocation(tester).path, '/');
      expect(menu, findsNothing);
      expect(byTypeName('LandingPage'), findsOneWidget);
    });

    testWidgets('CA-8 (RF-8): en Android «Volver a la app» lleva a la pantalla '
        'desde la que se abrió, también tras cambiar de sección', (
      tester,
    ) async {
      await pumpPanel(tester, web: false, location: '/profile');
      // Fuera del panel, la app sigue con su barra inferior.
      expect(menu, findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);

      webRouter(tester).push('/admin');
      await settleWeb(tester);
      expect(menu, findsOneWidget);
      await tapSection(tester, 'closures');
      expect(
        textsIn(tester, byKey('admin-menu-exit')),
        contains('Volver a la app'),
      );
      await tapKey(tester, 'admin-menu-exit');

      expect(menu, findsNothing);
      expect(byTypeName('ProfileView'), findsOneWidget);
      expect(webLocation(tester).path, '/profile');
    });

    testWidgets('CA-8 (RF-8): en Android, sin pantalla de origen, la salida '
        'lleva a Inicio', (tester) async {
      await pumpPanel(tester, web: false);
      await tapKey(tester, 'admin-menu-exit');
      expect(menu, findsNothing);
      expect(webLocation(tester).path, '/home');
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets(
      'CA-8 (Navegación): en Android, atrás desde una sección lleva a '
      'la agenda y, desde la agenda, sale del panel',
      (tester) async {
        await pumpPanel(tester, web: false, location: '/profile');
        webRouter(tester).push('/admin');
        await settleWeb(tester);
        await tapSection(tester, 'clients');
        await tapSection(tester, 'shop');
        expect(byKey('shop-search-field'), findsOneWidget);

        await systemBack(tester);
        expect(byKey('agenda-header'), findsOneWidget);
        expectSelected(tester, 'agenda');

        await systemBack(tester);
        expect(menu, findsNothing);
        expect(byTypeName('ProfileView'), findsOneWidget);
      },
    );

    testWidgets('CA-8 (Navegación): las páginas principales no llevan botón de '
        'volver', (tester) async {
      await pumpPanel(tester, web: true);
      for (final section in sections) {
        await tapSection(tester, section.id);
        expect(byKey(section.marker), findsOneWidget);
        expect(
          find.descendant(of: content, matching: find.byTooltip('Atrás')),
          findsNothing,
          reason: section.label,
        );
        expect(
          find.descendant(of: content, matching: find.byType(BackButton)),
          findsNothing,
          reason: section.label,
        );
      }
    });
  });

  group('CA-9 y CA-10 (RF-9, RF-10): la barra superior de la web', () {
    testWidgets(
      'CA-9 (RF-9, RF-10): el panel no lleva la barra; el menú tiene logo, tema '
      'e idioma, que lo cambian; la landing recupera la barra',
      (tester) async {
        await pumpPanel(
          tester,
          web: true,
          stored: const {'language': 'es', 'theme': 'light'},
        );
        expect(menu, findsOneWidget);
        expect(byTypeName('WebTopBar'), findsNothing);
        Finder inMenu(Finder f) => find.descendant(of: menu, matching: f);
        expect(inMenu(byTypeName('BrandLogo')), findsOneWidget);
        expect(inMenu(byTypeName('ThemeMenuButton')), findsOneWidget);
        expect(inMenu(byTypeName('LanguageSwitch')), findsOneWidget);

        expect(inMenu(find.text('Servicios')), findsOneWidget);
        await tester.tap(
          find.descendant(
            of: byTypeName('LanguageSwitch'),
            matching: find.text('PT'),
          ),
        );
        await settleWeb(tester);
        expect(
          Localizations.localeOf(tester.element(content)).languageCode,
          'pt',
        );
        expect(inMenu(find.text('Servicios')), findsNothing);
        expect(textsIn(tester, byKey('admin-menu-exit')), isNotEmpty);
        expect(inMenu(find.text('Volver al sitio')), findsNothing);
        await tester.tap(
          find.descendant(
            of: byTypeName('LanguageSwitch'),
            matching: find.text('ES'),
          ),
        );
        await settleWeb(tester);

        expect(Theme.of(tester.element(content)).brightness, Brightness.light);
        await tester.tap(byTypeName('ThemeMenuButton'));
        await settleWeb(tester);
        await tester.tap(find.text('Oscuro').last);
        await settleWeb(tester);
        expect(Theme.of(tester.element(content)).brightness, Brightness.dark);

        await tapKey(tester, 'admin-menu-exit');
        expect(webLocation(tester).path, '/');
        expect(byTypeName('WebTopBar'), findsOneWidget);
      },
    );

    testWidgets(
      'CA-9 (Plataformas): en Android el menú no lleva tema ni idioma',
      (tester) async {
        await pumpPanel(tester, web: false);
        expect(menu, findsOneWidget);
        expect(byTypeName('ThemeMenuButton'), findsNothing);
        expect(byTypeName('LanguageSwitch'), findsNothing);
      },
    );

    for (final (name, user) in [
      ('una clienta', testClient),
      ('la admin', testAdmin),
    ]) {
      for (final (location, view) in [
        ('/booking', 'BookingForm'),
        ('/profile', 'ProfileView'),
      ]) {
        testWidgets(
          'CA-10 (RF-9): $location de $name en Web con 1280 px conserva la '
          'barra superior y un ancho máximo de 640 px',
          (tester) async {
            await pumpPanel(tester, web: true, location: location, user: user);
            expect(webLocation(tester).path, location);
            expect(menu, findsNothing);
            expect(byTypeName('WebTopBar'), findsOneWidget);
            final rect = tester.getRect(byTypeName(view));
            expect(rect.width, lessThanOrEqualTo(640));
            expect(rect.center.dx, closeTo(640, 1));
          },
        );
      }
    }
  });

  group('CA-26 (caso límite): sin permiso y sin sesión', () {
    testWidgets('CA-26: una clienta en Web va a la landing, sin menú', (
      tester,
    ) async {
      await pumpPanel(tester, web: true, user: testClient);
      expect(webLocation(tester).path, '/');
      expect(menu, findsNothing);
      expect(byKey('agenda-header'), findsNothing);
    });

    testWidgets(
      'CA-26: una visitante en Web va al inicio de sesión, sin menú',
      (tester) async {
        await pumpPanel(tester, web: true, signedIn: false);
        expect(webLocation(tester).path, '/login');
        expect(menu, findsNothing);
        expect(byKey('agenda-header'), findsNothing);
      },
    );

    testWidgets('CA-26: una clienta en una tableta no ve el menú lateral', (
      tester,
    ) async {
      await pumpPanel(tester, web: false, user: testClient);
      expect(menu, findsNothing);
    });
  });

  group('CA-27 (RNF-1 a RNF-4): idiomas, temas, contraste y texto grande', () {
    for (final language in ['es', 'pt']) {
      for (final theme in ['light', 'dark']) {
        for (final width in [720.0, 1000.0, 1440.0]) {
          for (final scale in [1.0, 2.0]) {
            testWidgets(
              'CA-27 (RNF-1 a RNF-4): menú en $language, tema $theme, '
              '${width.toInt()} px y texto al ${(scale * 100).toInt()} %',
              (tester) async {
                tester.platformDispatcher.textScaleFactorTestValue = scale;
                addTearDown(
                  tester.platformDispatcher.clearTextScaleFactorTestValue,
                );
                final data = PanelData();
                await pumpPanel(
                  tester,
                  web: true,
                  width: width,
                  data: data,
                  stored: {'language': language, 'theme': theme},
                );
                expectClean(tester, data);
                expect(menu, findsOneWidget);
                expect(
                  Localizations.localeOf(tester.element(menu)).languageCode,
                  language,
                );
                expect(Theme.of(tester.element(menu)).brightness.name, theme);

                for (final id in [
                  for (final s in sections) 'admin-menu-${s.id}',
                  'admin-menu-exit',
                ]) {
                  final entry = byKey(id);
                  await tester.ensureVisible(entry);
                  await tester.pump();
                  final size = tester.getSize(entry);
                  expect(size.width, greaterThanOrEqualTo(48), reason: id);
                  expect(size.height, greaterThanOrEqualTo(48), reason: id);
                  expect(
                    _spoken(tester.getSemantics(entry)),
                    isNotEmpty,
                    reason: id,
                  );
                }
                await tester.ensureVisible(byKey('admin-menu-agenda'));
                await tester.pump();

                // Con el texto normal, cada entrada enseña su nombre.
                final labels = find.descendant(
                  of: menu,
                  matching: find.byType(Text),
                );
                if (scale == 1) {
                  expect(labels, findsAtLeastNWidgets(sections.length));
                }
                await expectLater(
                  tester,
                  meetsGuideline(
                    CustomMinimumContrastGuideline(
                      finder: labels.hitTestable(),
                    ),
                  ),
                );
                await expectLater(
                  tester,
                  meetsGuideline(
                    CustomMinimumContrastGuideline(
                      finder: find
                          .descendant(of: menu, matching: find.byType(Icon))
                          .hitTestable(),
                      minimumRatio: 3,
                    ),
                  ),
                );
              },
            );
          }
        }
      }
    }

    for (final width in [720.0, 1000.0, 1440.0]) {
      testWidgets(
        'CA-27 (RNF-4): con texto al 200 % y ${width.toInt()} px ninguna página '
        'del panel se desborda',
        (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final data = PanelData();
          await pumpPanel(tester, web: true, width: width, data: data);
          expect(menu, findsOneWidget);
          for (final location in [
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
            '/admin/settings',
            '/admin/appointments/a1/edit',
          ]) {
            webRouter(tester).go(location);
            await settleWeb(tester);
            expect(webLocation(tester).path, location);
            expect(tester.takeException(), isNull, reason: location);
            expect(data.reporter.flutterErrors, isEmpty, reason: location);
          }
        },
      );
    }

    testWidgets('CA-27 (RNF-4): si las entradas no caben de alto, el menú se '
        'desplaza hasta la salida', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final data = PanelData();
      await pumpPanel(tester, web: true, width: 1000, height: 480, data: data);
      expect(menu, findsOneWidget);
      expectClean(tester, data);
      await tapKey(tester, 'admin-menu-exit');
      expect(webLocation(tester).path, '/');
    });
  });

  group('CA-28 (RNF-3): teclado en Web', () {
    for (final section in sections) {
      testWidgets(
        'CA-28 (RNF-3): con el tabulador se llega a ${section.label} y Enter la '
        'abre',
        (tester) async {
          final from = section.id == 'clients' ? 'closures' : 'clients';
          await pumpPanel(tester, web: true, location: sectionOf(from).path);
          expect(menu, findsOneWidget);

          final key = 'admin-menu-${section.id}';
          for (var i = 0; i < 60 && !_focusIsIn(key); i++) {
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
          }
          expect(_focusIsIn(key), isTrue, reason: 'El foco no llega a $key');

          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await settleWeb(tester);
          expect(webLocation(tester).path, section.path);
          expect(byKey(section.marker), findsOneWidget);
        },
      );
    }
  });
}
