import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shaddai/core/preferences/preferences_logic.dart';
import 'package:shaddai/features/legal/legal_content.dart';
import 'package:shaddai/features/legal/logic/legal_links.dart';
import 'package:shaddai/features/legal/presentation/legal_page_view.dart';
import 'package:shaddai/features/preferences/providers/preferences_provider.dart';
import 'package:shaddai/l10n/app_localizations.dart';

import '../../helpers/pump_web_app.dart';

/// Las páginas legales de la web (spec 013, RF-13 a RF-15, RNF-1, RNF-2;
/// plan § 3, D-4, D-5). Siempre sin sesión.
void main() {
  Finder inPage(Finder finder) =>
      find.descendant(of: find.byType(LegalPageView), matching: finder);

  // La política de cancelación lee el margen y tiene sus propios tests
  // (spec 014, `cancellation_policy_text_test`).
  final pages = [
    for (final page in LegalPage.values)
      if (page != LegalPage.cancellationPolicy) page,
  ];

  for (final page in pages) {
    for (final language in AppLanguage.values) {
      testWidgets('${page.route} en ${language.name}, sin sesión: todas sus '
          'secciones y los datos del salón (RF-13, RF-14, RF-15)', (
        tester,
      ) async {
        await pumpWebApp(
          tester,
          location: page.route,
          stored: {'language': language.name},
        );
        final l10n = lookupAppLocalizations(Locale(language.name));

        expect(inPage(find.text(legalPageTitle(l10n, page))), findsOneWidget);
        final sections = legalSections(l10n, page);
        expect(sections, isNotEmpty);
        for (final (title, body) in sections) {
          expect(inPage(find.text(title)), findsOneWidget, reason: title);
          expect(inPage(find.text(body)), findsOneWidget, reason: title);
        }
        for (final data in [
          LegalContent.companyName,
          LegalContent.cnpj,
          LegalContent.email,
          LegalContent.whatsappDisplay,
        ]) {
          expect(inPage(find.textContaining(data)), findsWidgets, reason: data);
        }
      });
    }
  }

  testWidgets('la política tiene las secciones que pide RF-13', (tester) async {
    final l10n = lookupAppLocalizations(const Locale('es'));
    final titles = [
      for (final (title, _) in legalSections(l10n, LegalPage.privacy)) title,
    ];
    expect(titles, [
      l10n.legalPrivacyControllerTitle,
      l10n.legalPrivacyDataTitle,
      l10n.legalPrivacyPurposeTitle,
      l10n.legalPrivacySharingTitle,
      l10n.legalPrivacyRetentionTitle,
      l10n.legalPrivacyRightsTitle,
      l10n.legalPrivacyContactTitle,
      l10n.legalPrivacyMinorsTitle,
      l10n.legalPrivacyChangesTitle,
    ]);
  });

  testWidgets('cada página enlaza con la otra', (tester) async {
    await pumpWebApp(tester, location: '/privacy');
    final l10n = lookupAppLocalizations(const Locale('es'));
    final toDelete = inPage(
      find.widgetWithText(TextButton, l10n.legalDeleteTitle),
    );
    await tester.scrollUntilVisible(
      toDelete,
      300,
      scrollable: inPage(find.byType(Scrollable)).first,
    );
    await tester.tap(toDelete);
    await tester.pumpAndSettle();
    expect(find.byType(LegalPageView), findsOneWidget);
    expect(inPage(find.text(l10n.legalDeleteFromAppTitle)), findsOneWidget);

    final toPrivacy = inPage(
      find.widgetWithText(TextButton, l10n.legalPrivacyTitle),
    );
    await tester.scrollUntilVisible(
      toPrivacy,
      300,
      scrollable: inPage(find.byType(Scrollable)).first,
    );
    await tester.tap(toPrivacy);
    await tester.pumpAndSettle();
    expect(inPage(find.text(l10n.legalPrivacyDataTitle)), findsOneWidget);
  });

  testWidgets('?lang=pt la abre en portugués y lo guarda (D-5)', (
    tester,
  ) async {
    await pumpWebApp(tester, location: '/privacy?lang=pt');
    await tester.pumpAndSettle();
    final pt = lookupAppLocalizations(const Locale('pt'));
    expect(inPage(find.text(pt.legalPrivacyTitle)), findsOneWidget);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(LegalPageView)),
    );
    expect(container.read(languagePreferenceProvider), AppLanguage.pt);
  });

  testWidgets('?lang con otro valor no cambia el idioma', (tester) async {
    await pumpWebApp(tester, location: '/delete-account?lang=en');
    await tester.pumpAndSettle();
    final es = lookupAppLocalizations(const Locale('es'));
    expect(inPage(find.text(es.legalDeleteTitle)), findsOneWidget);
  });

  testWidgets('«Ler em português» y «Leer en español» cambian el idioma '
      '(RF-15)', (tester) async {
    await pumpWebApp(tester, location: '/privacy');
    final es = lookupAppLocalizations(const Locale('es'));
    final pt = lookupAppLocalizations(const Locale('pt'));

    await tester.tap(inPage(find.text(es.legalReadInOtherLanguage)));
    await tester.pumpAndSettle();
    expect(inPage(find.text(pt.legalPrivacyTitle)), findsOneWidget);

    await tester.tap(inPage(find.text(pt.legalReadInOtherLanguage)));
    await tester.pumpAndSettle();
    expect(inPage(find.text(es.legalPrivacyTitle)), findsOneWidget);
  });

  for (final dark in [false, true]) {
    final theme = dark ? 'oscuro' : 'claro';
    for (final page in pages) {
      testWidgets('${page.route}: contraste AA y enlaces de 48 px en tema '
          '$theme (RNF-2)', (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpWebApp(
          tester,
          location: page.route,
          stored: {'language': 'es', 'theme': dark ? 'dark' : 'light'},
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        semantics.dispose();
      });
    }

    testWidgets('con el texto al 200 % en 320 px, sin desbordes, en tema '
        '$theme (RNF-2)', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpWebApp(
        tester,
        location: '/privacy',
        width: 320,
        height: 640,
        stored: {'language': 'pt', 'theme': dark ? 'dark' : 'light'},
      );
      expect(tester.takeException(), isNull);
      final pt = lookupAppLocalizations(const Locale('pt'));
      final link = inPage(find.widgetWithText(TextButton, pt.legalDeleteTitle));
      await tester.scrollUntilVisible(
        link,
        300,
        scrollable: inPage(find.byType(Scrollable)).first,
      );
      expect(link.hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  group('los informes de errores en la política (spec 015, RF-15)', () {
    for (final (language, words) in [
      ('es', ['informes de errores', 'Firebase Crashlytics', '90 días']),
      ('pt', ['relatórios de erros', 'Firebase Crashlytics', '90 dias']),
    ]) {
      testWidgets('/privacy en $language', (tester) async {
        await pumpWebApp(tester, location: '/privacy?lang=$language');
        await tester.pumpAndSettle();
        final l10n = lookupAppLocalizations(Locale(language));
        // Lo que se envía, por qué (y su base legal), quién y cuánto tiempo.
        expect(l10n.legalPrivacyDataBody, contains(words[0]));
        expect(l10n.legalPrivacyPurposeBody, contains('art. 7'));
        expect(l10n.legalPrivacySharingBody, contains(words[1]));
        expect(l10n.legalPrivacyRetentionBody, contains(words[2]));
        // Y la página los muestra, con la fecha nueva.
        final scrollable = inPage(find.byType(Scrollable)).first;
        for (final text in [
          DateFormat.yMMMMd(language).format(DateTime(2026, 12, 28)),
          l10n.legalPrivacyDataBody,
          l10n.legalPrivacyPurposeBody,
          l10n.legalPrivacySharingBody,
          l10n.legalPrivacyRetentionBody,
        ]) {
          await tester.scrollUntilVisible(
            inPage(find.textContaining(text)),
            300,
            scrollable: scrollable,
          );
          expect(inPage(find.textContaining(text)), findsOneWidget);
        }
      });
    }

    test('la fecha de actualización es la del cambio', () {
      expect(LegalContent.lastUpdated, DateTime(2026, 12, 28));
    });
  });
}
