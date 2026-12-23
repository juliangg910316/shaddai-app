import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shaddai/core/errors/error_context_sync.dart';
import 'package:shaddai/core/errors/error_reporting.dart';
import 'package:shaddai/core/router/app_router.dart';
import 'package:shaddai/data/models/user_model.dart';
import 'package:shaddai/features/auth/providers/auth_provider.dart';

import '../../helpers/fake_error_reporter.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/pump_web_app.dart';

void main() {
  group('la cuenta (RF-7, RF-8)', () {
    testWidgets('una clienta', (tester) async {
      final reporter = FakeErrorReporter();
      await pumpMobileApp(
        tester,
        location: '/booking',
        user: testClient,
        errorReporter: reporter,
      );
      await tester.pumpAndSettle();

      expect(reporter.account, (uid: 'u1', role: 'cliente'));
    });

    testWidgets('la admin', (tester) async {
      final reporter = FakeErrorReporter();
      await pumpMobileApp(tester, user: testAdmin, errorReporter: reporter);
      await tester.pumpAndSettle();

      expect(reporter.account, (uid: 'u1', role: 'admin'));
    });

    testWidgets('al cerrar la sesión, ninguna', (tester) async {
      final reporter = FakeErrorReporter();
      final session = await pumpMobileApp(
        tester,
        user: testClient,
        errorReporter: reporter,
      );
      await tester.pumpAndSettle();
      expect(reporter.account?.uid, 'u1');

      session.signOut();
      await tester.pumpAndSettle();

      expect(reporter.account, (uid: null, role: null));
    });

    testWidgets('sin sesión desde el principio', (tester) async {
      final reporter = FakeErrorReporter();
      await pumpMobileApp(tester, errorReporter: reporter);
      await tester.pumpAndSettle();

      expect(reporter.account, (uid: null, role: null));
    });
  });

  group('la pantalla (RF-9, D-6)', () {
    testWidgets('una pestaña', (tester) async {
      final reporter = FakeErrorReporter();
      await pumpMobileApp(
        tester,
        location: '/booking',
        user: testClient,
        errorReporter: reporter,
      );
      await tester.pumpAndSettle();

      expect(reporter.screens.last, '/booking');
    });

    testWidgets('al cambiar de pestaña', (tester) async {
      final reporter = FakeErrorReporter();
      await pumpMobileApp(tester, user: testClient, errorReporter: reporter);
      await tester.pumpAndSettle();
      expect(reporter.screens.last, '/home');

      await tester.tap(find.text('Perfil').last);
      await tester.pumpAndSettle();

      expect(reporter.screens.last, '/profile');
    });

    testWidgets('la captura del WhatsApp, sin ?next=', (tester) async {
      final reporter = FakeErrorReporter();
      await pumpMobileApp(
        tester,
        location: '/capture_phone?next=/booking',
        user: UserModel(
          uid: 'u2',
          email: 'bea@example.com',
          displayName: 'Bea',
        ),
        errorReporter: reporter,
      );
      await tester.pumpAndSettle();

      expect(reporter.screens.last, '/capture_phone');
      expect(reporter.screens, everyElement(isNot(contains('next'))));
    });

    testWidgets('la edición de la admin abierta con push, sin el id', (
      tester,
    ) async {
      final reporter = FakeErrorReporter();
      final router = GoRouter(
        initialLocation: '/admin',
        routes: [
          GoRoute(path: '/admin', builder: (_, _) => const Text('agenda')),
          GoRoute(
            path: '/admin/appointments/:id/edit',
            builder: (_, _) => const Text('edición'),
          ),
        ],
      );
      await pumpApp(
        tester,
        router: router,
        overrides: sessionOverrides(user: testAdmin),
        errorReporter: reporter,
      );
      await tester.pumpAndSettle();
      expect(reporter.screens.last, '/admin');

      router.push('/admin/appointments/t1/edit');
      await tester.pumpAndSettle();
      expect(reporter.screens.last, '/admin/appointments/:id/edit');

      router.pop();
      await tester.pumpAndSettle();
      expect(reporter.screens.last, '/admin');
      expect(reporter.screens, everyElement(isNot(contains('t1'))));
    });
  });

  group('en Web, igual (RF-7, RF-9)', () {
    testWidgets('la cuenta y la pantalla', (tester) async {
      final reporter = FakeErrorReporter();
      await pumpWebApp(
        tester,
        location: '/booking',
        user: testClient,
        errorReporter: reporter,
      );
      await tester.pumpAndSettle();

      expect(reporter.account, (uid: 'u1', role: 'cliente'));
      expect(reporter.screens.last, '/booking');
    });

    testWidgets('la landing con una sección, sin la consulta', (tester) async {
      final reporter = FakeErrorReporter();
      await pumpWebApp(
        tester,
        location: '/?section=prices',
        errorReporter: reporter,
      );
      await tester.pumpAndSettle();

      expect(reporter.screens.last, '/');
      expect(reporter.account, (uid: null, role: null));
    });
  });

  testWidgets('no pinta nada propio (RNF-1)', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          errorReporterProvider.overrideWithValue(FakeErrorReporter()),
          currentUserProvider.overrideWith((ref) => Stream.value(null)),
          goRouterProvider.overrideWithValue(
            GoRouter(
              routes: [GoRoute(path: '/', builder: (_, _) => const Text('x'))],
            ),
          ),
        ],
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: ErrorContextSync(child: Text('contenido')),
        ),
      ),
    );

    expect(find.text('contenido'), findsOneWidget);
    expect(
      tester.renderObject(find.byType(ErrorContextSync)),
      same(tester.renderObject(find.text('contenido'))),
    );
  });
}
