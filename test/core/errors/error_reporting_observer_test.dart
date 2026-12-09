import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/errors/error_reporting.dart';
import 'package:shaddai/features/auth/providers/auth_failure.dart';

import '../../helpers/fake_error_reporter.dart';

void main() {
  ProviderContainer containerWith(FakeErrorReporter reporter) {
    final container = ProviderContainer(
      observers: [ErrorReportingObserver(reporter)],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('un stream que falla se registra una sola vez (RF-3, D-4)', () async {
    final reporter = FakeErrorReporter();
    final container = containerWith(reporter);
    final failing = StreamProvider<int>(
      (ref) => Stream.error(StateError('sin permiso')),
      name: 'agendaProvider',
    );

    container.listen(failing, (_, _) {});
    await pumpEventQueue();
    // La vista lo vuelve a leer en cada build: no es otro fallo.
    for (var i = 0; i < 3; i++) {
      expect(container.read(failing).hasError, isTrue);
    }
    await pumpEventQueue();

    expect(reporter.reasons, ['provider:agendaProvider']);
    expect(reporter.records.single.error, isA<StateError>());
    expect(reporter.records.single.uncaught, isFalse);
  });

  test('sin nombre, el tipo del provider', () async {
    final reporter = FakeErrorReporter();
    final container = containerWith(reporter);
    final failing = FutureProvider<int>((ref) async => throw StateError('x'));

    container.listen(failing, (_, _) {});
    await pumpEventQueue();

    expect(reporter.reasons.single, startsWith('provider:FutureProvider'));
  });

  test('un fallo propio de la app no se registra (RF-4)', () async {
    final reporter = FakeErrorReporter();
    final container = containerWith(reporter);
    final cancelled = FutureProvider<int>(
      (ref) async => throw AuthFailure.cancelled,
    );

    container.listen(cancelled, (_, _) {});
    await pumpEventQueue();

    expect(container.read(cancelled).error, AuthFailure.cancelled);
    expect(reporter.records, isEmpty);
  });
}
