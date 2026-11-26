import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/preferences/preferences_logic.dart';
import 'package:shaddai/features/legal/logic/legal_links.dart';

/// Direcciones de las páginas legales (spec 013, RF-14 a RF-17; plan D-4,
/// D-5).
void main() {
  test('cada página tiene su ruta en la web', () {
    expect(LegalPage.privacy.route, '/privacy');
    expect(LegalPage.deleteAccount.route, '/delete-account');
  });

  test('la dirección completa lleva el idioma (D-5)', () {
    expect(
      legalPageUri(LegalPage.privacy, 'pt'),
      Uri.parse('https://dshaddai.com/privacy?lang=pt'),
    );
    expect(
      legalPageUri(LegalPage.deleteAccount, 'es'),
      Uri.parse('https://dshaddai.com/delete-account?lang=es'),
    );
  });

  group('languageFromQuery', () {
    test('es y pt', () {
      expect(languageFromQuery('es'), AppLanguage.es);
      expect(languageFromQuery('pt'), AppLanguage.pt);
    });

    test('cualquier otro valor, vacío o ausente: null', () {
      for (final raw in ['en', 'PT', 'pt-BR', '', ' es', null]) {
        expect(languageFromQuery(raw), isNull, reason: '$raw');
      }
    });
  });
}
