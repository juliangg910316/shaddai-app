import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shaddai/features/landing/presentation/sections/footer_section.dart';
import 'package:shaddai/features/legal/presentation/legal_link.dart';
import 'package:shaddai/features/legal/presentation/legal_page_view.dart';

import '../../helpers/fake_session.dart';
import '../../helpers/pump_web_app.dart';
import '../../helpers/recording_link_launcher.dart';

/// Los enlaces a la política de privacidad (spec 013, RF-16, RF-17; plan
/// § 3, § 4).
void main() {
  final link = find.byType(LegalLink);

  Future<void> showLink(WidgetTester tester, Finder target) async {
    await tester.scrollUntilVisible(
      target,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  group('Web: lleva a /privacy (RF-16)', () {
    for (final (where, location, user, scope) in [
      ('el pie de la landing', '/', null, find.byType(FooterSection)),
      ('el inicio de sesión', '/login', null, find.byType(Scaffold)),
      ('el perfil', '/profile', testClient, find.byType(Scaffold)),
    ]) {
      testWidgets(where, (tester) async {
        await pumpWebApp(tester, location: location, user: user);
        final target = find.descendant(
          of: scope,
          matching: find.widgetWithText(LegalLink, 'Política de privacidad'),
        );
        await showLink(tester, target.first);
        expect(target, findsOneWidget);
        expect(tester.getSize(target).height, greaterThanOrEqualTo(48));

        await tester.tap(target);
        await tester.pumpAndSettle();
        expect(find.byType(LegalPageView), findsOneWidget);
        final router = GoRouter.of(tester.element(find.byType(LegalPageView)));
        expect(router.state.uri.path, '/privacy');
      });
    }
  });

  group('Android/iOS: abre el navegador en el idioma elegido (RF-17)', () {
    for (final language in ['es', 'pt']) {
      final label = language == 'es'
          ? 'Política de privacidad'
          : 'Política de privacidade';
      for (final (where, location, user) in [
        ('el inicio de sesión', '/login', null),
        ('la invitación de Reservas', '/booking', null),
        ('el perfil', '/profile', testClient),
      ]) {
        testWidgets('$where, en $language', (tester) async {
          final launcher = RecordingLinkLauncher();
          await pumpMobileApp(
            tester,
            location: location,
            user: user,
            stored: {'language': language},
            overrides: [launcher.override],
          );
          final target = find.widgetWithText(LegalLink, label);
          await showLink(tester, target);
          expect(tester.getSize(target).height, greaterThanOrEqualTo(48));

          await tester.tap(target);
          await tester.pumpAndSettle();
          expect(launcher.opened, [
            Uri.parse('https://dshaddai.com/privacy?lang=$language'),
          ]);
          expect(link, findsOneWidget);
        });
      }
    }
  });
}
