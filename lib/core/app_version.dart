import 'package:flutter/foundation.dart';

/// La versión de esta app (spec 013, RF-9; plan D-2): el número de
/// compilación de `pubspec.yaml`, el que va tras el `+`. Al subir la versión
/// hay que cambiarlo también aquí; `app_version_test` comprueba que coinciden.
const appBuild = 1;

/// La app en Google Play.
const _playStoreUrl =
    'https://play.google.com/store/apps/details?id=com.juliangg.shaddai';

/// El id de la app en la App Store. Se conoce al crearla en App Store
/// Connect; hasta entonces, el enlace busca la app en la tienda de Brasil
/// (`specs/013-publicacion/release-check.md`).
const appStoreId = '';

/// Dónde se actualiza la app en cada plataforma (RF-9).
Uri storeLinkFor(TargetPlatform platform) => switch (platform) {
  TargetPlatform.iOS || TargetPlatform.macOS =>
    appStoreId.isEmpty
        ? Uri.parse('https://apps.apple.com/br/search?term=Studio%20Shaddai')
        : Uri.parse('https://apps.apple.com/br/app/id$appStoreId'),
  _ => Uri.parse(_playStoreUrl),
};
