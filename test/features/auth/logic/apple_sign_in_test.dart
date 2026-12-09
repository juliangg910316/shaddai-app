import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/features/auth/logic/apple_sign_in.dart';

/// «Iniciar sesión con Apple» solo en dispositivos de Apple: la app de iOS y
/// la web desde un iPhone, un iPad o un Mac (spec 013, RF-21, RF-21a,
/// cambio del 2026-12-09).
void main() {
  for (final platform in TargetPlatform.values) {
    final expected =
        platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
    test('${platform.name}: ${expected ? 'con' : 'sin'} Apple', () {
      expect(offersAppleSignIn(platform), expected);
    });
  }
}
