import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/platform/platform_provider.dart';
import 'package:shaddai/core/update/update_required_view.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/recording_link_launcher.dart';

/// La pantalla de actualizar (spec 013, RF-9 a RF-12, RNF-1, RNF-2; plan
/// § 2, § 3, D-9). La app instalada es la versión 1 (`appBuild`).
void main() {
  final app = find.byKey(const Key('app'));
  final update = find.byType(UpdateRequiredView);

  Future<void> resume(WidgetTester tester) async {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
  }

  testWidgets('sin mínima, la app se usa como siempre (RF-10)', (tester) async {
    await pumpApp(tester, fetchMinBuild: () async => null);
    await tester.pumpAndSettle();
    expect(app, findsOneWidget);
    expect(update, findsNothing);
  });

  testWidgets('más antigua que la mínima: la pantalla tapa la app (RF-9)', (
    tester,
  ) async {
    await pumpApp(tester, fetchMinBuild: () async => 2);
    await tester.pumpAndSettle();
    expect(update, findsOneWidget);
    expect(app, findsNothing);
    expect(find.text('Actualiza la app'), findsOneWidget);
    expect(
      find.text(
        'Hay una versión nueva de Studio Shaddai. Actualízala para seguir '
        'reservando.',
      ),
      findsOneWidget,
    );
    expect(find.text('Actualizar'), findsOneWidget);
  });

  testWidgets('en portugués (RF-9, RNF-1)', (tester) async {
    await pumpApp(
      tester,
      stored: {'language': 'pt'},
      fetchMinBuild: () async => 2,
    );
    await tester.pumpAndSettle();
    expect(find.text('Atualize o app'), findsOneWidget);
    expect(
      find.text(
        'Há uma nova versão do Studio Shaddai. Atualize para continuar '
        'agendando.',
      ),
      findsOneWidget,
    );
    expect(find.text('Atualizar'), findsOneWidget);
  });

  testWidgets('"Actualizar" abre Google Play en Android (RF-9)', (
    tester,
  ) async {
    final links = RecordingLinkLauncher();
    await pumpApp(
      tester,
      fetchMinBuild: () async => 2,
      overrides: [links.override],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Actualizar'));
    await tester.pump();
    expect(links.opened.single.host, 'play.google.com');
  });

  testWidgets('"Actualizar" abre la App Store en iOS (RF-9)', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final links = RecordingLinkLauncher();
    await pumpApp(
      tester,
      fetchMinBuild: () async => 2,
      overrides: [links.override],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Actualizar'));
    await tester.pump();
    expect(links.opened.single.host, 'apps.apple.com');
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('si no se puede leer la mínima, la app se usa (RF-10)', (
    tester,
  ) async {
    await pumpApp(tester, fetchMinBuild: () async => throw Exception('red'));
    await tester.pumpAndSettle();
    expect(app, findsOneWidget);
    expect(update, findsNothing);
  });

  testWidgets('al bajar la mínima, volver a primer plano deja usar la app '
      '(RF-11)', (tester) async {
    int? minBuild = 2;
    await pumpApp(tester, fetchMinBuild: () async => minBuild);
    await tester.pumpAndSettle();
    expect(update, findsOneWidget);

    minBuild = 1;
    await resume(tester);
    expect(update, findsNothing);
    expect(app, findsOneWidget);
  });

  testWidgets('al subir la mínima, se comprueba al volver a primer plano '
      '(RF-9)', (tester) async {
    int? minBuild;
    var calls = 0;
    await pumpApp(
      tester,
      fetchMinBuild: () async {
        calls++;
        return minBuild;
      },
    );
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(app, findsOneWidget);

    minBuild = 2;
    await resume(tester);
    expect(calls, 2);
    expect(update, findsOneWidget);
  });

  testWidgets('en Web no se consulta ni se bloquea (RF-12)', (tester) async {
    var calls = 0;
    await pumpApp(
      tester,
      fetchMinBuild: () async {
        calls++;
        return 99;
      },
      overrides: [isWebProvider.overrideWithValue(true)],
    );
    await tester.pumpAndSettle();
    await resume(tester);
    expect(calls, 0);
    expect(app, findsOneWidget);
  });

  for (final dark in [false, true]) {
    final theme = dark ? 'oscuro' : 'claro';

    testWidgets('contraste AA y botón de 48 px en tema $theme (RNF-2)', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpApp(
        tester,
        stored: {'theme': dark ? 'dark' : 'light'},
        fetchMinBuild: () async => 2,
      );
      await tester.pumpAndSettle();
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('con el texto al 200 % en 320 px, sin desbordes, en tema '
        '$theme (RNF-2)', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpApp(
        tester,
        stored: {'theme': dark ? 'dark' : 'light'},
        fetchMinBuild: () async => 2,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.scrollUntilVisible(
        find.text('Actualizar'),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Actualizar').hitTestable(), findsOneWidget);
    });
  }
}
