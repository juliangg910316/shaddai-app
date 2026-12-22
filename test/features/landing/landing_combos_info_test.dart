import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/theme/app_theme.dart';
import 'package:shaddai/features/landing/landing_section.dart';
import 'package:shaddai/features/landing/presentation/landing_page.dart';
import 'package:shaddai/features/landing/presentation/widgets/landing_image.dart';
import 'package:shaddai/l10n/app_localizations.dart';

import '../../helpers/fake_price_list.dart';
import '../../helpers/pump_web_app.dart';

Finder _section(LandingSection section) => find.byWidgetPredicate(
  (widget) => widget is LandingSectionFrame && widget.section == section,
);

Finder _in(LandingSection section, Finder finder) =>
    find.descendant(of: _section(section), matching: finder);

void main() {
  group('combos (RF-3)', () {
    testWidgets('los tres combos con su precio en R\$, en español', (
      tester,
    ) async {
      await pumpWebApp(tester);

      expect(
        _in(LandingSection.combos, find.text('Combos Shaddai')),
        findsOneWidget,
      );
      for (final (price, name) in [
        ('R\$ 60', 'Manos y Pies Tradicional'),
        ('R\$ 120', 'Gel Completo'),
        ('R\$ 165', 'Momento Shaddai'),
      ]) {
        expect(_in(LandingSection.combos, find.text(price)), findsOneWidget);
        expect(_in(LandingSection.combos, find.text(name)), findsOneWidget);
      }
      expect(
        _in(
          LandingSection.combos,
          find.text('Los combos no son acumulables con otras promociones.'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('en portugués cambian los nombres y no los precios', (
      tester,
    ) async {
      await pumpWebApp(tester, stored: {'language': 'pt'});

      expect(
        _in(LandingSection.combos, find.text('Mãos e Pés Tradicional')),
        findsOneWidget,
      );
      for (final price in ['R\$ 60', 'R\$ 120', 'R\$ 165']) {
        expect(_in(LandingSection.combos, find.text(price)), findsOneWidget);
      }
    });
  });

  group('combos desde la base de datos (spec 004)', () {
    testWidgets('solo los visibles, con flecha y anunciados como botón '
        '(RF-3, RF-41, RNF-5)', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpWebApp(
        tester,
        location: '/?section=combos',
        priceListRepository: FakePriceListRepository(stored: testPriceList()),
      );

      expect(
        _in(LandingSection.combos, find.text('Gel Completo')),
        findsOneWidget,
      );
      expect(_in(LandingSection.combos, find.text('R\$ 120')), findsOneWidget);
      expect(
        _in(LandingSection.combos, find.text('Combo oculto')),
        findsNothing,
      );
      expect(
        _in(LandingSection.combos, find.byIcon(Icons.chevron_right)),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Gel Completo, R\$ 120')),
        isSemantics(isButton: true, hasTapAction: true, hint: 'Ver detalle'),
      );
      semantics.dispose();
    });

    testWidgets('sin combos visibles no hay sección de combos (RF-11)', (
      tester,
    ) async {
      final list = testPriceList();
      await pumpWebApp(
        tester,
        priceListRepository: FakePriceListRepository(
          stored: list.copyWith(
            combos: [for (final c in list.combos) c.copyWith(visible: false)],
          ),
        ),
      );

      expect(find.text('Combos Shaddai'), findsNothing);
      expect(find.text('Gel Completo'), findsNothing);
    });

    testWidgets('mientras carga o si falla, la sección de combos no se ve: '
        'el aviso va en la lista de precios', (tester) async {
      final repository = FakePriceListRepository(autoEmit: false);
      await pumpWebApp(tester, priceListRepository: repository);
      expect(find.text('Combos Shaddai'), findsNothing);

      repository.emitError(Exception('unavailable'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Combos Shaddai'), findsNothing);
      expect(find.text('REINTENTAR'), findsOneWidget);
    });
  });

  testWidgets('una imagen que no carga muestra un recuadro con su '
      'descripción (caso límite)', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: SizedBox(
            width: 200,
            height: 260,
            child: LandingImage(
              asset: 'assets/images/landing/no_existe.jpeg',
              description: 'Pies y cuidados especiales',
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.pump();

    expect(find.text('Pies y cuidados especiales'), findsOneWidget);
    expect(find.bySemanticsLabel('Pies y cuidados especiales'), findsOneWidget);
    semantics.dispose();
  });

  group('cómo funciona la atención', () {
    for (final (language, titles) in [
      (
        'es',
        ['Reposición', 'Plazo de mantenimiento', 'Retrasos', 'Cancelaciones'],
      ),
      ('pt', ['Reposição', 'Prazo de manutenção', 'Atrasos', 'Cancelamentos']),
    ]) {
      testWidgets('las cuatro normas en $language (RF-2)', (tester) async {
        await pumpWebApp(tester, stored: {'language': language});

        for (final title in titles) {
          expect(
            _in(LandingSection.info, find.text(title)),
            findsOneWidget,
            reason: title,
          );
        }
      });
    }

    testWidgets('título e introducción en español', (tester) async {
      await pumpWebApp(tester);

      expect(
        _in(LandingSection.info, find.text('Cómo funciona la atención')),
        findsOneWidget,
      );
      expect(
        _in(LandingSection.info, find.text('Tu tiempo también importa ♡')),
        findsOneWidget,
      );
    });
  });

  for (final width in [360.0, 1280.0]) {
    testWidgets('las tres secciones caben a ${width.toInt()} px', (
      tester,
    ) async {
      await pumpWebApp(tester, width: width);

      expect(tester.takeException(), isNull);
    });
  }
}
