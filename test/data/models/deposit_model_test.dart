import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/deposit_model.dart';

/// La seña guardada en el turno (spec 014, plan § 2.1, D-8): lectura
/// tolerante, `null` si no se puede leer.
void main() {
  test('lee percent, cents y dueCents', () {
    expect(
      DepositModel.fromMap({'percent': 30, 'cents': 2400, 'dueCents': 750}),
      const DepositModel(percent: 30, cents: 2400, dueCents: 750),
    );
  });

  test('toMap escribe los tres campos', () {
    expect(
      const DepositModel(percent: 30, cents: 2400, dueCents: 750).toMap(),
      {'percent': 30, 'cents': 2400, 'dueCents': 750},
    );
  });

  test('lo que no es un mapa con enteros válidos se lee como null', () {
    for (final data in <Object?>[
      null,
      'seña',
      42,
      const <String, Object?>{},
      {'percent': 30, 'cents': 2400},
      {'percent': 30, 'cents': 2400, 'dueCents': '750'},
      {'percent': 30, 'cents': 24.5, 'dueCents': 750},
      {'percent': -1, 'cents': 2400, 'dueCents': 750},
      {'percent': 101, 'cents': 2400, 'dueCents': 750},
      {'percent': 30, 'cents': -1, 'dueCents': 750},
      {'percent': 30, 'cents': 2400, 'dueCents': -1},
    ]) {
      expect(DepositModel.fromMap(data), isNull, reason: '$data');
    }
  });
}
