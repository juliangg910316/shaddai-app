import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shaddai/core/errors/error_reporting.dart';
import 'package:shaddai/data/error_reporter.dart';

import '../../helpers/fake_error_reporter.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/pump_web_app.dart';

void main() {
  group('errorReporterProvider (RF-11, RF-14, RNF-3)', () {
    test('por defecto es el informador de la consola', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(errorReporterProvider), isA<DebugErrorReporter>());
    });
  });

  group('DebugErrorReporter (RNF-2)', () {
    test('registra sin lanzar', () {
      final reporter = DebugErrorReporter();
      expect(
        () => reporter
          ..record(StateError('x'), StackTrace.current, reason: 'prueba')
          ..record(Exception('y'), null, reason: 'prueba', uncaught: true)
          ..recordFlutterError(FlutterErrorDetails(exception: StateError('z')))
          ..setAccount(uid: 'uid-1', role: 'admin')
          ..setAccount()
          ..setScreen('/home'),
        returnsNormally,
      );
    });
  });

  group('ReportedError', () {
    test('su texto es el del informe', () {
      expect(
        const ReportedError('FirebaseException(unavailable)').toString(),
        'FirebaseException(unavailable)',
      );
    });
  });

  group('reportedErrorOf (RF-10)', () {
    test('un error de Firebase, solo su tipo y su código', () {
      final error = reportedErrorOf(
        FirebaseException(
          plugin: 'firebase_auth',
          code: 'account-exists-with-different-credential',
          message: 'ana@correo.com ya tiene cuenta',
        ),
      );
      expect(
        error.message,
        'FirebaseException(account-exists-with-different-credential)',
      );
    });

    test('un error de la plataforma, solo su tipo y su código', () {
      final error = reportedErrorOf(
        PlatformException(code: 'network_error', message: '+55 41 9999'),
      );
      expect(error.message, 'PlatformException(network_error)');
    });

    test('un error de Google, solo su tipo y su código', () {
      final error = reportedErrorOf(
        const GoogleSignInException(
          code: GoogleSignInExceptionCode.canceled,
          description: 'ana@correo.com',
        ),
      );
      expect(error.message, 'GoogleSignInException(canceled)');
    });

    test('un error de Dart, con su mensaje', () {
      expect(
        reportedErrorOf(StateError('sin datos')).message,
        'StateError: Bad state: sin datos',
      );
    });
  });

  group('los helpers de los tests inyectan el fake (RNF-3)', () {
    testWidgets('pumpApp, por defecto', (tester) async {
      await pumpApp(tester);
      expect(
        appContainer(tester).read(errorReporterProvider),
        isA<FakeErrorReporter>(),
      );
    });

    testWidgets('pumpApp, el que se le pasa', (tester) async {
      final reporter = FakeErrorReporter();
      await pumpApp(tester, errorReporter: reporter);
      expect(appContainer(tester).read(errorReporterProvider), same(reporter));
    });

    testWidgets('pumpWebApp', (tester) async {
      final reporter = FakeErrorReporter();
      await pumpWebApp(tester, errorReporter: reporter);
      expect(appContainer(tester).read(errorReporterProvider), same(reporter));
    });

    testWidgets('pumpMobileApp', (tester) async {
      final reporter = FakeErrorReporter();
      await pumpMobileApp(tester, errorReporter: reporter);
      expect(appContainer(tester).read(errorReporterProvider), same(reporter));
    });

    testWidgets('pumpMobileApp, por defecto', (tester) async {
      await pumpMobileApp(tester);
      expect(
        appContainer(tester).read(errorReporterProvider),
        isA<FakeErrorReporter>(),
      );
    });
  });

  group('FakeErrorReporter', () {
    test('guarda cada llamada', () {
      final reporter = FakeErrorReporter();
      final error = StateError('x');
      reporter
        ..record(error, null, reason: 'motivo', uncaught: true)
        ..recordFlutterError(FlutterErrorDetails(exception: error))
        ..setAccount(uid: 'uid-1', role: 'cliente')
        ..setScreen('/booking');
      expect(reporter.records.single.error, same(error));
      expect(reporter.records.single.reason, 'motivo');
      expect(reporter.records.single.uncaught, isTrue);
      expect(reporter.flutterErrors.single.exception, same(error));
      expect(reporter.account, (uid: 'uid-1', role: 'cliente'));
      expect(reporter.screens, ['/booking']);
    });
  });
}
