/// Direcciones de las páginas legales, sin Flutter ni Firebase (spec 013,
/// RF-14 a RF-17; plan D-4, D-5).
library;

import '../../../core/preferences/preferences_logic.dart';

/// Las páginas legales de dshaddai.com y su ruta en la web.
enum LegalPage {
  /// Política de privacidad (RF-13).
  privacy('/privacy'),

  /// Cómo borrar la cuenta (RF-14).
  deleteAccount('/delete-account'),

  /// La política de cancelación, con el margen de edición vigente (spec
  /// 014, RF-39).
  cancellationPolicy('/cancellation-policy');

  const LegalPage(this.route);

  final String route;
}

/// La web publicada (spec 013, RF-1).
const legalSiteOrigin = 'https://dshaddai.com';

/// La dirección completa de [page] en el idioma [languageCode], para abrirla
/// en el navegador desde Android/iOS (D-5).
Uri legalPageUri(LegalPage page, String languageCode) =>
    Uri.parse(legalSiteOrigin)
        .replace(path: page.route, queryParameters: {'lang': languageCode});

/// El idioma de `?lang=`: solo `es` y `pt`; cualquier otro valor, `null`
/// (D-5).
AppLanguage? languageFromQuery(String? raw) => switch (raw) {
  'es' => AppLanguage.es,
  'pt' => AppLanguage.pt,
  _ => null,
};
