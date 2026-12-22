import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/platform/platform_provider.dart';
import 'package:shaddai/features/auth/presentation/widgets/apple_brand_button.dart';
import 'package:shaddai/features/auth/presentation/widgets/google_brand_button.dart';
import 'package:shaddai/features/auth/presentation/widgets/sign_in_controls.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/pump_web_app.dart';

/// Apple espera a [gate] antes de responder: mientras, se está iniciando
/// sesión.
class _GatedAppleAuth extends FakeAuthRepository {
  final gate = Completer<UserCredential?>();

  @override
  Future<UserCredential?> signInWithApple() {
    appleSignIns++;
    return gate.future;
  }
}

/// «Iniciar sesión con Apple» junto a Google (spec 013, RF-21, RNF-2, RNF-6;
/// plan § 2, D-10).
void main() {
  final apple = find.byType(AppleBrandButton);

  Future<void> pump(
    WidgetTester tester, {
    required bool web,
    required String location,
    String language = 'es',
    String theme = 'light',
    FakeAuthRepository? auth,
    bool appleDevice = true,
  }) async {
    final stored = {'language': language, 'theme': theme};
    final overrides = [
      appleSignInAvailableProvider.overrideWithValue(appleDevice),
    ];
    if (web) {
      await pumpWebApp(
        tester,
        location: location,
        stored: stored,
        authRepository: auth,
        overrides: overrides,
      );
    } else {
      await pumpMobileApp(
        tester,
        location: location,
        stored: stored,
        authRepository: auth,
        overrides: overrides,
      );
    }
  }

  for (final web in [true, false]) {
    final platform = web ? 'Web' : 'Android/iOS';
    for (final location in ['/login', '/booking']) {
      testWidgets('$platform, $location: Apple debajo de Google (RF-21)', (
        tester,
      ) async {
        await pump(tester, web: web, location: location);
        expect(find.byType(SignInControls), findsOneWidget);
        expect(apple, findsOneWidget);
        final google = find.byType(GoogleBrandButton);
        expect(
          tester.getTopLeft(apple).dy,
          greaterThan(tester.getBottomLeft(google).dy),
        );
        expect(tester.getSize(apple).height, greaterThanOrEqualTo(44));
      });

      testWidgets('$platform, $location: fuera de un dispositivo de Apple, '
          'solo Google (RF-21a)', (tester) async {
        await pump(tester, web: web, location: location, appleDevice: false);
        expect(find.byType(SignInControls), findsOneWidget);
        expect(apple, findsNothing);
        expect(find.text('Iniciar sesión con Apple'), findsNothing);
        if (!web) expect(find.byType(GoogleBrandButton), findsOneWidget);
      });
    }
  }

  for (final (language, text) in [
    ('es', 'Iniciar sesión con Apple'),
    ('pt', 'Iniciar sessão com a Apple'),
  ]) {
    testWidgets('el texto en $language (RF-21)', (tester) async {
      await pump(tester, web: false, location: '/login', language: language);
      expect(
        find.descendant(of: apple, matching: find.text(text)),
        findsOneWidget,
      );
    });
  }

  for (final (theme, fill, ink) in [
    ('light', Colors.black, Colors.white),
    ('dark', Colors.white, Colors.black),
  ]) {
    testWidgets('tema $theme: fondo y texto según la guía de Apple (RNF-6)', (
      tester,
    ) async {
      await pump(tester, web: true, location: '/login', theme: theme);
      final button = tester.widget<ElevatedButton>(
        find.descendant(of: apple, matching: find.byType(ElevatedButton)),
      );
      expect(button.style!.backgroundColor!.resolve({}), fill);
      final label = tester.widget<Text>(
        find.descendant(of: apple, matching: find.byType(Text)),
      );
      expect(label.style!.color, ink);
    });
  }

  testWidgets('tocarlo inicia sesión con Apple, y mientras tanto la rueda '
      'sustituye a los dos botones (RF-21)', (tester) async {
    final auth = _GatedAppleAuth();
    await pump(tester, web: false, location: '/login', auth: auth);

    await tester.tap(apple);
    await tester.pump();
    expect(auth.appleSignIns, 1);
    expect(apple, findsNothing);
    expect(find.byType(GoogleBrandButton), findsNothing);
    expect(
      find.descendant(
        of: find.byType(SignInControls),
        matching: find.byType(CircularProgressIndicator),
      ),
      findsOneWidget,
    );

    auth.gate.complete(null);
    await tester.pumpAndSettle();
    expect(apple, findsOneWidget);
  });

  for (final theme in ['light', 'dark']) {
    // El contraste de la pantalla entera con el botón lo comprueba
    // `screens_theme_test` (Login, en los dos temas). Aquí, el del botón y
    // el tamaño táctil de todo el login.
    testWidgets('contraste del botón y tamaño táctil en tema $theme (RNF-2)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, web: false, location: '/login', theme: theme);
      final button = tester.widget<ElevatedButton>(
        find.descendant(of: apple, matching: find.byType(ElevatedButton)),
      );
      final fill = button.style!.backgroundColor!.resolve({})!;
      final ink = button.style!.foregroundColor!.resolve({})!;
      final lighter = fill.computeLuminance() > ink.computeLuminance()
          ? fill
          : ink;
      final darker = lighter == fill ? ink : fill;
      final ratio =
          (lighter.computeLuminance() + 0.05) /
          (darker.computeLuminance() + 0.05);
      expect(ratio, greaterThanOrEqualTo(4.5));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('con el texto al 200 % en 320 px, sin desbordes, tema '
        '$theme (RNF-2)', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpMobileApp(
        tester,
        location: '/login',
        width: 320,
        height: 640,
        stored: {'language': 'pt', 'theme': theme},
        overrides: [appleSignInAvailableProvider.overrideWithValue(true)],
      );
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        apple,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(apple.hitTestable(), findsOneWidget);
    });
  }

  test(
    'la app de iOS puede iniciar sesión con Apple (Runner.entitlements)',
    () {
      final entitlements = File('ios/Runner/Runner.entitlements')
          .readAsStringSync();
      expect(
        entitlements,
        matches(
          RegExp(
            r'<key>com\.apple\.developer\.applesignin</key>\s*<array>\s*'
            r'<string>Default</string>\s*</array>',
          ),
        ),
      );
    },
  );
}
