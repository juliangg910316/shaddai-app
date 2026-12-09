import 'package:flutter/foundation.dart';
import 'package:shaddai/data/error_reporter.dart';

/// Un error registrado en el fake.
typedef FakeErrorRecord = ({
  Object error,
  StackTrace? stack,
  String reason,
  bool uncaught,
});

/// Informador de errores en memoria (spec 015, plan § 7): nunca toca
/// Crashlytics. Los helpers de los tests lo ponen por defecto; el test que
/// quiera leerlo lo pasa con `errorReporter:`.
class FakeErrorReporter implements ErrorReporter {
  /// Cada [record], en orden.
  final records = <FakeErrorRecord>[];

  /// Cada [recordFlutterError], en orden.
  final flutterErrors = <FlutterErrorDetails>[];

  /// La última cuenta anotada; `null` si nunca se llamó a [setAccount].
  ({String? uid, String? role})? account;

  /// Cada pantalla anotada, en orden.
  final screens = <String>[];

  /// Los motivos de [records], en orden.
  List<String> get reasons => [for (final r in records) r.reason];

  @override
  void record(
    Object error,
    StackTrace? stack, {
    required String reason,
    bool uncaught = false,
  }) => records.add((
    error: error,
    stack: stack,
    reason: reason,
    uncaught: uncaught,
  ));

  @override
  void recordFlutterError(FlutterErrorDetails details) =>
      flutterErrors.add(details);

  @override
  void setAccount({String? uid, String? role}) =>
      account = (uid: uid, role: role);

  @override
  void setScreen(String screen) => screens.add(screen);
}
