import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Los textos nuevos de la publicación están en español y portugués (spec
/// 013, RNF-1, RC-1; plan § 7). Cada tarea añade las suyas.
final keys = [
  // T1: la pantalla de actualizar.
  'updateRequiredTitle',
  'updateRequiredBody',
  'updateRequiredAction',
  // T4: el enlace a la política.
  'privacyPolicyLink',
  // T5: Apple, la cuenta ya existe con Google.
  'authUseGoogleAccount',
  // T6: el botón de Apple.
  'appleSignInAction',
  // T7: el nombre en la captura.
  'captureNameLabel',
  'captureNameRequired',
  // T3: las páginas legales.
  'legalLastUpdated',
  'legalReadInOtherLanguage',
  'legalControllerLine',
  'legalPrivacyTitle',
  'legalPrivacyIntro',
  for (final section in [
    'Controller',
    'Data',
    'Purpose',
    'Sharing',
    'Retention',
    'Rights',
    'Contact',
    'Minors',
    'Changes',
  ]) ...['legalPrivacy${section}Title', 'legalPrivacy${section}Body'],
  'legalDeleteTitle',
  'legalDeleteIntro',
  for (final section in [
    'FromApp',
    'Deleted',
    'Kept',
    'WithoutApp',
    'Deadline',
  ]) ...['legalDelete${section}Title', 'legalDelete${section}Body'],
];

Map<String, Object?> readArb(String language) =>
    jsonDecode(File('lib/l10n/app_$language.arb').readAsStringSync())
        as Map<String, Object?>;

void main() {
  for (final language in ['es', 'pt']) {
    test('las claves de la spec 013 están en app_$language.arb', () {
      final arb = readArb(language);
      for (final key in keys) {
        final value = arb[key];
        expect(value, isA<String>(), reason: key);
        expect((value! as String).trim(), isNotEmpty, reason: key);
      }
    });
  }

  test('en español, cada clave tiene su descripción', () {
    final arb = readArb('es');
    for (final key in keys) {
      expect(arb['@$key'], isA<Map<String, Object?>>(), reason: key);
    }
  });
}
