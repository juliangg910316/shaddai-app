import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/errors/error_reporting_logic.dart';
import 'package:shaddai/data/repositories/account_repository.dart';
import 'package:shaddai/data/repositories/agenda_functions.dart';
import 'package:shaddai/features/auth/providers/auth_failure.dart';

void main() {
  group('reportsToCrashlytics (RF-11, RF-14)', () {
    test('solo en Android/iOS en modo publicación', () {
      expect(reportsToCrashlytics(isWeb: false, isRelease: true), isTrue);
      expect(reportsToCrashlytics(isWeb: false, isRelease: false), isFalse);
      expect(reportsToCrashlytics(isWeb: true, isRelease: true), isFalse);
      expect(reportsToCrashlytics(isWeb: true, isRelease: false), isFalse);
    });
  });

  group('screenOf (RF-9, RF-10)', () {
    test('el patrón de la ruta, sin la consulta', () {
      expect(screenOf('/capture_phone?next=/booking'), '/capture_phone');
      expect(
        screenOf('/admin/appointments/:id/edit'),
        '/admin/appointments/:id/edit',
      );
      expect(screenOf('/home'), '/home');
      expect(screenOf('/?section=prices'), '/');
    });

    test('sin ruta, la raíz', () {
      expect(screenOf(null), '/');
      expect(screenOf(''), '/');
    });
  });

  group('roleOf (RF-7)', () {
    test('admin, cliente o sin sesión', () {
      expect(roleOf('admin'), 'admin');
      expect(roleOf('cliente'), 'cliente');
      expect(roleOf('otro'), 'cliente');
      expect(roleOf(null), isNull);
    });
  });

  group('reportedMessage (RF-10)', () {
    test('un error externo lleva el tipo y el código, sin el mensaje', () {
      final text = reportedMessage(
        type: 'FirebaseException',
        code: 'unavailable',
        message: 'ana@correo.com no pudo',
        external: true,
      );
      expect(text, 'FirebaseException(unavailable)');
      expect(text, isNot(contains('ana@correo.com')));
    });

    test('un error externo sin código', () {
      expect(
        reportedMessage(type: 'PlatformException', external: true),
        'PlatformException(null)',
      );
    });

    test('un error de Dart lleva el tipo y el mensaje', () {
      expect(
        reportedMessage(
          type: 'StateError',
          message: 'Bad state: sin datos',
          external: false,
        ),
        'StateError: Bad state: sin datos',
      );
    });
  });

  group('isUnexpectedAgendaRejection (RF-4)', () {
    for (final rejection in AgendaRejection.values) {
      test('${rejection.name}: '
          '${rejection == AgendaRejection.failed ? 'se registra' : 'no'}', () {
        expect(
          isUnexpectedAgendaRejection(rejection),
          rejection == AgendaRejection.failed,
        );
      });
    }
  });

  group('isReportableProviderError (RF-3, RF-4)', () {
    test('una Exception o un Error, sí', () {
      expect(isReportableProviderError(Exception('x')), isTrue);
      expect(isReportableProviderError(TimeoutException('x')), isTrue);
      expect(isReportableProviderError(StateError('x')), isTrue);
      expect(isReportableProviderError(TypeError()), isTrue);
    });

    test('los fallos propios de la app, no', () {
      for (final failure in [
        ...AuthFailure.values,
        ...AgendaRejection.values,
        ...AccountDeletionFailure.values,
      ]) {
        expect(isReportableProviderError(failure), isFalse, reason: '$failure');
      }
    });

    test('otro valor cualquiera, no', () {
      expect(isReportableProviderError('texto'), isFalse);
    });
  });

  test('la lógica no importa Flutter ni Firebase', () {
    final source = File('lib/core/errors/error_reporting_logic.dart')
        .readAsStringSync();
    final imports = RegExp(
      r"^import '([^']+)'",
      multiLine: true,
    ).allMatches(source).map((m) => m.group(1)!);
    for (final path in imports) {
      expect(path, isNot(contains('flutter')), reason: path);
      expect(path, isNot(contains('firebase')), reason: path);
      expect(path, isNot(contains('cloud_functions')), reason: path);
      expect(path, isNot(endsWith('agenda_functions.dart')), reason: path);
    }
  });
}
