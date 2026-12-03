import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/deposit_model.dart';
import 'package:shaddai/data/models/payment_settings_model.dart';
import 'package:shaddai/features/booking/logic/bookable_catalog.dart';
import 'package:shaddai/features/booking/logic/deposit.dart';

/// Los casos compartidos de la seña (spec 014, RNF-4, plan D-4) pasados por
/// las funciones puras de la app. El servidor pasa los mismos en
/// `functions/test/deposit_cases.test.ts`: si los dos dan lo mismo, la seña
/// que la app anuncia antes de agendar es la que guarda el servidor.
Map<String, Object?> _readCases() =>
    jsonDecode(File('test/fixtures/deposit_cases.json').readAsStringSync())
        as Map<String, Object?>;

List<Map<String, Object?>> _list(Object? value) => [
  for (final item in value! as List) Map<String, Object?>.from(item as Map),
];

PaymentSettingsModel _settings(Object? data) =>
    PaymentSettingsModel.fromMap(Map<String, dynamic>.from(data! as Map));

DepositModel? _deposit(Object? data) => data == null
    ? null
    : DepositModel(
        percent: (data as Map)['percent'] as int,
        cents: data['cents'] as int,
        dueCents: data['dueCents'] as int,
      );

void main() {
  final cases = _readCases();

  group('total de lo reservado (RF-4)', () {
    for (final c in _list(cases['totals'])) {
      test(c['name']! as String, () {
        final items = readBookedItems({'bookedItems': c['items']});
        expect(totalOfItems(items).cents, c['cents']);
      });
    }
  });

  group('depositCents: redondeo al céntimo, mitad hacia arriba', () {
    for (final c in _list(cases['depositCents'])) {
      test(c['name']! as String, () {
        expect(
          depositCents(c['totalCents']! as int, c['percent']! as int),
          c['cents'],
        );
      });
    }
  });

  group('lectura de settings/payment (RF-26 a RF-28)', () {
    for (final c in _list(cases['settings'])) {
      test(c['name']! as String, () {
        final settings = _settings(c['data']);
        expect(settings.depositPercent, c['percent']);
        expect(settings.pixReady, c['pixReady']);
      });
    }
  });

  group('seña al reservar (RF-14, RF-15, RF-18, RF-21, RF-28)', () {
    for (final c in _list(cases['newDeposit'])) {
      test(c['name']! as String, () {
        final settings = _settings(c['settings']);
        final admin = c['admin']! as bool;
        final clientRequired = c['clientRequired']! as bool;
        final expected = _deposit(c['deposit']);
        expect(
          newDeposit(
            admin: admin,
            clientRequired: clientRequired,
            settings: settings,
            totalCents: c['totalCents']! as int,
          ),
          expected,
        );
        if (expected != null) {
          expect(
            depositApplies(
              admin: admin,
              clientRequired: clientRequired,
              settings: settings,
            ),
            isTrue,
          );
        }
      });
    }
  });

  group('seña al editar (RF-22 a RF-25)', () {
    for (final c in _list(cases['editDeposit'])) {
      test(c['name']! as String, () {
        final change = editDeposit(
          current: _deposit(c['current']),
          newTotalCents: c['newTotalCents']! as int,
          pixReady: c['pixReady']! as bool,
        );
        final result = c['result'] as Map?;
        if (result == null) {
          expect(change, isNull);
        } else {
          expect(change?.deposit, _deposit(result['deposit']));
          expect(change?.chargeCents, result['chargeCents']);
        }
      });
    }
  });

  test('depositApplies: no admin, marca, porcentaje > 0 y Pix completo', () {
    final ready = PaymentSettingsModel.fromMap({
      'depositPercent': 30,
      'pixKeyType': 'cnpj',
      'pixKey': '12345678000195',
      'pixName': 'Studio Shaddai',
      'pixCity': 'Curitiba',
    });
    bool applies({
      bool admin = false,
      bool clientRequired = true,
      PaymentSettingsModel? settings,
    }) => depositApplies(
      admin: admin,
      clientRequired: clientRequired,
      settings: settings ?? ready,
    );

    expect(applies(), isTrue);
    expect(applies(admin: true), isFalse);
    expect(applies(clientRequired: false), isFalse);
    expect(
      applies(
        settings: PaymentSettingsModel.fromMap({
          ...ready.toMap(),
          'depositPercent': 0,
        }),
      ),
      isFalse,
    );
    expect(
      applies(settings: PaymentSettingsModel.fromMap({'depositPercent': 30})),
      isFalse,
    );
  });
}
