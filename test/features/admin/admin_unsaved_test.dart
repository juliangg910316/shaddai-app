import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shaddai/core/platform/platform_provider.dart';
import 'package:shaddai/core/theme/app_theme.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/data/models/push_notice.dart';
import 'package:shaddai/features/admin/logic/admin_section.dart';
import 'package:shaddai/features/admin/presentation/admin_frame.dart';
import 'package:shaddai/features/admin/presentation/admin_unsaved.dart';
import 'package:shaddai/features/auth/providers/auth_provider.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';
import 'package:shaddai/l10n/app_localizations.dart';

import '../../helpers/fake_config.dart';
import '../../helpers/fake_price_list.dart';
import '../../helpers/fake_push.dart';
import '../../helpers/pump_web_app.dart';

// Spec 020, T5: el aviso de cambios sin guardar (RF-16 a RF-19) y las dos
// columnas de categoría, servicio y combo (RF-15).

final _dialog = find.byKey(const ValueKey('admin-unsaved-dialog'));

Finder _byKey(String key) => find.byKey(ValueKey(key));

Finder _field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settleWeb(tester);
}

Future<void> _enter(WidgetTester tester, String label, String text) async {
  await tester.ensureVisible(_field(label));
  await tester.enterText(_field(label), text);
  await settleWeb(tester);
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await settleWeb(tester);
}

const _category = '/admin/services/category/hands';
const _service = '/admin/services/category/hands/item/spa';
const _combo = '/admin/services/combo/full-gel';
const _name = 'Nombre en español';

/// La lista de precios cuya escritura espera a [gate].
class _SlowPriceList extends FakePriceListRepository {
  _SlowPriceList() : super(stored: testPriceList());

  final gate = Completer<void>();

  @override
  Future<void> update(
    PriceListModel Function(PriceListModel current) transform,
  ) async {
    await gate.future;
    return super.update(transform);
  }
}

/// Abre el formulario en [location] desde Servicios, para que haya una página
/// debajo a la que volver.
Future<FakePriceListRepository> _open(
  WidgetTester tester, {
  bool web = false,
  String location = _category,
  double width = 1280,
  FakePriceListRepository? repository,
  FakePushRepository? push,
}) async {
  final prices = repository ?? FakePriceListRepository(stored: testPriceList());
  final pump = web ? pumpWebApp : pumpMobileApp;
  await pump(
    tester,
    location: '/admin/services',
    user: testAdmin,
    width: width,
    height: 800,
    priceListRepository: prices,
    pushRepository: push,
    overrides: [
      configRepositoryProvider.overrideWithValue(FakeConfigRepository()),
    ],
  );
  webRouter(tester).push(location);
  await settleWeb(tester);
  return prices;
}

void main() {
  group('el aviso (RF-16 a RF-19)', () {
    for (final location in [_category, _service, _combo]) {
      testWidgets('$location: con un cambio, el menú avisa', (tester) async {
        await _open(tester, location: location);
        await _enter(tester, _name, 'Otro nombre');
        await _tap(tester, _byKey('admin-menu-clients'));
        expect(_dialog, findsOneWidget);

        await _tap(tester, _byKey('admin-unsaved-keep'));
        expect(_dialog, findsNothing);
        expect(find.text('Otro nombre'), findsOneWidget);
      });

      testWidgets('$location: sin cambios, sale sin avisar', (tester) async {
        await _open(tester, location: location);
        await _tap(tester, _byKey('admin-menu-clients'));
        expect(_dialog, findsNothing);
        expect(_field(_name), findsNothing);
      });
    }

    testWidgets('un cambio deshecho a mano no cuenta (RF-19)', (tester) async {
      await _open(tester);
      await _enter(tester, _name, 'Otro');
      await _enter(tester, _name, 'Manos');
      await _back(tester);
      expect(_dialog, findsNothing);
      expect(_field(_name), findsNothing);
    });

    testWidgets('en un elemento nuevo, lo escrito es un cambio', (
      tester,
    ) async {
      await _open(tester, location: '/admin/services/combo/new');
      await _enter(tester, _name, 'Nuevo');
      await _back(tester);
      expect(_dialog, findsOneWidget);
    });

    testWidgets('el «desde» y la categoría del servicio cuentan', (
      tester,
    ) async {
      await _open(tester, location: _service);
      await _tap(tester, find.byType(CheckboxListTile));
      await _back(tester);
      expect(_dialog, findsOneWidget);
    });

    testWidgets('atrás del sistema avisa y «Salir sin guardar» sale', (
      tester,
    ) async {
      final prices = await _open(tester);
      await _enter(tester, _name, 'Otro');
      await _back(tester);
      expect(_dialog, findsOneWidget);
      await _tap(tester, _byKey('admin-unsaved-discard'));
      expect(_field(_name), findsNothing);
      expect(prices.updateCalls, 0);
    });

    testWidgets('atrás del sistema en la única página avisa', (tester) async {
      await pumpMobileApp(
        tester,
        location: _category,
        user: testAdmin,
        width: 1280,
        height: 800,
        priceListRepository: FakePriceListRepository(stored: testPriceList()),
      );
      await _enter(tester, _name, 'Otro');
      await _back(tester);
      expect(_dialog, findsOneWidget);
    });

    testWidgets('el botón de volver avisa', (tester) async {
      await _open(tester, web: true);
      await _enter(tester, _name, 'Otro');
      await _tap(tester, find.byTooltip('Atrás'));
      expect(_dialog, findsOneWidget);
    });

    testWidgets('«Cancelar» avisa si hay cambios (D-5)', (tester) async {
      await _open(tester);
      await _enter(tester, _name, 'Otro');
      await _tap(tester, find.text('CANCELAR'));
      expect(_dialog, findsOneWidget);
      await _tap(tester, _byKey('admin-unsaved-keep'));
      expect(find.text('Otro'), findsOneWidget);

      await _tap(tester, find.text('CANCELAR'));
      await _tap(tester, _byKey('admin-unsaved-discard'));
      expect(_field(_name), findsNothing);
    });

    testWidgets('después de guardar no avisa (RF-19)', (tester) async {
      final prices = await _open(tester);
      await _enter(tester, _name, 'Otro');
      await _tap(tester, find.text('GUARDAR'));
      expect(_dialog, findsNothing);
      expect(prices.updateCalls, 1);
      await _tap(tester, _byKey('admin-menu-clients'));
      expect(_dialog, findsNothing);
    });

    testWidgets('si el guardado falla, sigue habiendo cambios', (tester) async {
      final prices = FakePriceListRepository(stored: testPriceList())
        ..failNext = Exception('sin conexión');
      await _open(tester, repository: prices);
      await _enter(tester, _name, 'Otro');
      await _tap(tester, find.text('GUARDAR'));
      await _tap(tester, _byKey('admin-menu-clients'));
      expect(_dialog, findsOneWidget);
    });

    testWidgets('mientras se guarda no sale ni avisa', (tester) async {
      final prices = _SlowPriceList();
      await _open(tester, repository: prices);
      await _enter(tester, _name, 'Otro');
      await tester.ensureVisible(find.text('GUARDAR'));
      await tester.pump();
      await tester.tap(find.text('GUARDAR'));
      await tester.pump();

      for (final leave in <Future<void> Function()>[
        () => _tap(tester, _byKey('admin-menu-clients')),
        () => _tap(tester, _byKey('admin-menu-exit')),
        () => _tap(tester, find.text('CANCELAR')),
        () => _back(tester),
      ]) {
        await leave();
        expect(_dialog, findsNothing);
        expect(_field(_name), findsOneWidget);
      }

      prices.gate.complete();
      await settleWeb(tester);
      expect(_field(_name), findsNothing);
      expect(prices.updateCalls, 1);
    });

    testWidgets('en pantalla pequeña no se avisa (RF-2)', (tester) async {
      await _open(tester, width: 412);
      await _enter(tester, _name, 'Otro');
      await _back(tester);
      expect(_dialog, findsNothing);
      expect(_field(_name), findsNothing);
    });

    testWidgets('en pantalla pequeña, «Cancelar» sale como antes', (
      tester,
    ) async {
      await _open(tester, width: 412);
      await _enter(tester, _name, 'Otro');
      await _tap(tester, find.text('CANCELAR'));
      expect(_dialog, findsNothing);
      expect(_field(_name), findsNothing);
    });

    testWidgets('un aviso push abre la agenda encima sin avisar, y al volver '
        'se conserva lo escrito', (tester) async {
      final push = FakePushRepository();
      await _open(tester, push: push);
      await _enter(tester, _name, 'Otro');

      push.openNotice(PushNotice.fromParts(data: {'day': '2026-11-10'}));
      await settleWeb(tester);
      expect(_dialog, findsNothing);
      expect(_byKey('agenda-header'), findsOneWidget);

      await _back(tester);
      expect(_dialog, findsNothing);
      expect(find.text('Otro'), findsOneWidget);
      await _back(tester);
      expect(_dialog, findsOneWidget);
    });
  });

  group('varios formularios en una página (horarios y seña)', () {
    testWidgets('avisa si cualquiera cambió, y markSaved toma la foto nueva', (
      tester,
    ) async {
      var first = 'a';
      var second = 'b';
      final secondKey = GlobalKey<AdminFormGuardState>();
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            isWebProvider.overrideWithValue(false),
            currentUserProvider.overrideWith((ref) => Stream.value(testAdmin)),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            locale: const Locale('es'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (context) => AdminFrame(
                      section: AdminSection.schedule,
                      child: AdminFormGuard(
                        snapshot: () => [first],
                        child: AdminFormGuard(
                          key: secondKey,
                          snapshot: () => [second],
                          child: const Scaffold(body: Text('dentro')),
                        ),
                      ),
                    ),
                  ),
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      );
      await _tap(tester, find.text('abrir'));

      second = 'cambiado';
      await _back(tester);
      expect(_dialog, findsOneWidget);
      await _tap(tester, _byKey('admin-unsaved-keep'));

      secondKey.currentState!.markSaved();
      first = 'cambiado';
      await _back(tester);
      expect(_dialog, findsOneWidget);
      await _tap(tester, _byKey('admin-unsaved-keep'));

      first = 'a';
      await _back(tester);
      expect(_dialog, findsNothing);
      expect(find.text('dentro'), findsNothing);
    });
  });

  group('dos columnas (RF-15)', () {
    for (final location in [_category, _service, _combo]) {
      testWidgets('$location: en 1280 px, dos columnas; en 800, una; en el '
          'móvil, el orden de siempre', (tester) async {
        await _open(tester, location: location);
        Rect column(String name) =>
            tester.getRect(_byKey('admin-column-$name'));
        expect(column('second').top, column('first').top);
        expect(column('second').left, greaterThan(column('first').right));
        for (final field in find.byType(TextField).evaluate()) {
          expect(field.size!.width, lessThanOrEqualTo(600));
        }

        tester.view.physicalSize = const Size(800, 1280);
        await settleWeb(tester);
        expect(column('second').top, column('first').bottom);
        expect(column('first').width, lessThanOrEqualTo(600));

        tester.view.physicalSize = const Size(412, 900);
        await settleWeb(tester);
        expect(column('second').top, column('first').bottom);
      });
    }
  });
}
