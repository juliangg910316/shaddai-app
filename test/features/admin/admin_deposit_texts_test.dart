import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Los textos de la admin para la seña (spec 014, plan § 6, RNF-1): en
/// español y en portugués, no vacíos.
const _keys = [
  'adminDepositSection',
  'adminDepositHelp',
  'adminDepositPercent',
  'adminDepositPercentError',
  'adminPixKeyType',
  'adminPixKeyTypeCnpj',
  'adminPixKeyTypeCpf',
  'adminPixKeyTypePhone',
  'adminPixKeyTypeEmail',
  'adminPixKeyTypeRandom',
  'adminPixKeyTypeRequired',
  'adminPixKey',
  'adminPixKeyEmpty',
  'adminPixKeyInvalid',
  'adminPixKeyTooLong',
  'adminPixName',
  'adminPixNameEmpty',
  'adminPixCity',
  'adminPixCityEmpty',
  'adminPixTooLong',
  'adminDepositMissingPix',
  'adminDepositSave',
  'adminDepositSaved',
  'adminDepositSaveError',
  'adminClientDeposit',
  'adminClientDepositSwitch',
  'adminClientDepositError',
];

void main() {
  for (final arb in ['app_es.arb', 'app_pt.arb']) {
    test('$arb tiene los textos de la seña de la admin', () {
      final texts = jsonDecode(
        File('lib/l10n/$arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      for (final key in _keys) {
        expect(texts[key], isA<String>(), reason: key);
        expect((texts[key] as String).trim(), isNotEmpty, reason: key);
      }
    });
  }
}
