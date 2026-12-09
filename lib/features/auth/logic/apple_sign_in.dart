import 'package:flutter/foundation.dart';

/// Si se ofrece «Iniciar sesión con Apple»: solo en dispositivos de Apple,
/// la app de iOS y la web desde un iPhone, un iPad o un Mac (spec 013,
/// RF-21, RF-21a; cambio del 2026-12-09). En Web, Flutter deduce [platform]
/// del navegador.
bool offersAppleSignIn(TargetPlatform platform) =>
    platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
