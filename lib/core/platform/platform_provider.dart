import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/logic/apple_sign_in.dart';

/// Si la app corre en Web. Las vistas lo leen de aquí en lugar de usar
/// `kIsWeb` directamente, para que los tests puedan simular cada plataforma.
final isWebProvider = Provider<bool>((ref) => kIsWeb);

/// Si se muestra «Iniciar sesión con Apple» (spec 013, RF-21, RF-21a):
/// solo en dispositivos de Apple. Los tests lo sustituyen para probar los
/// dos casos.
final appleSignInAvailableProvider = Provider<bool>(
  (ref) => offersAppleSignIn(defaultTargetPlatform),
);
