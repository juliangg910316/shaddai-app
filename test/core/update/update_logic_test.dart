import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/update/update_logic.dart';

/// La versión mínima (spec 013, RF-9 a RF-12; plan § 2, § 3, D-1).
void main() {
  group('parseMinBuild', () {
    test('un entero de 1 o más es la versión mínima', () {
      expect(parseMinBuild(1), 1);
      expect(parseMinBuild(42), 42);
    });

    test('cualquier otra cosa es "sin mínima" (RF-10)', () {
      for (final raw in <Object?>[null, 0, -3, 2.5, 3.0, '5', true, <int>[]]) {
        expect(parseMinBuild(raw), isNull, reason: '$raw');
      }
    });
  });

  group('mustUpdate', () {
    test('más antigua que la mínima: hay que actualizar (RF-9)', () {
      expect(mustUpdate(installed: 3, minBuild: 4, isWeb: false), isTrue);
    });

    test('igual o más nueva: se usa la app (RF-11)', () {
      expect(mustUpdate(installed: 4, minBuild: 4, isWeb: false), isFalse);
      expect(mustUpdate(installed: 5, minBuild: 4, isWeb: false), isFalse);
    });

    test('sin mínima: se usa la app (RF-10)', () {
      expect(mustUpdate(installed: 1, minBuild: null, isWeb: false), isFalse);
    });

    test('en Web nunca (RF-12)', () {
      expect(mustUpdate(installed: 1, minBuild: 99, isWeb: true), isFalse);
    });
  });
}
