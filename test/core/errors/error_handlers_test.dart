import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/errors/error_reporting.dart';

import '../../helpers/fake_error_reporter.dart';

void main() {
  // Cada test deja los manejadores como estaban: el marco de los tests usa
  // los suyos.
  late FlutterExceptionHandler? flutterHandler;
  late ErrorCallback? platformHandler;
  late FlutterExceptionHandler presentError;

  setUp(() {
    flutterHandler = FlutterError.onError;
    platformHandler = PlatformDispatcher.instance.onError;
    presentError = FlutterError.presentError;
    // Sin volcar el error de prueba en la consola.
    FlutterError.presentError = (_) {};
  });

  tearDown(() {
    FlutterError.onError = flutterHandler;
    PlatformDispatcher.instance.onError = platformHandler;
    FlutterError.presentError = presentError;
  });

  test('un error de Flutter se registra (RF-2)', () {
    final reporter = FakeErrorReporter();
    installErrorHandlers(reporter);
    final details = FlutterErrorDetails(exception: StateError('al pintar'));

    FlutterError.reportError(details);

    expect(reporter.flutterErrors, [same(details)]);
    expect(reporter.records, isEmpty);
  });

  test('un error de Flutter se sigue mostrando en la consola', () {
    final shown = <FlutterErrorDetails>[];
    FlutterError.presentError = shown.add;
    installErrorHandlers(FakeErrorReporter());
    final details = FlutterErrorDetails(exception: StateError('al pintar'));

    FlutterError.reportError(details);

    expect(shown, [same(details)]);
  });

  test('un error asíncrono no controlado se registra y la app sigue '
      '(RF-2, D-3)', () {
    final reporter = FakeErrorReporter();
    installErrorHandlers(reporter);
    final error = StateError('en un Future');
    final stack = StackTrace.current;

    final handled = PlatformDispatcher.instance.onError!(error, stack);

    expect(handled, isTrue);
    final record = reporter.records.single;
    expect(record.error, same(error));
    expect(record.stack, same(stack));
    expect(record.uncaught, isTrue);
    expect(record.reason, 'no controlado');
  });
}
