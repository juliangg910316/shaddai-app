import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/appointment_model.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/deposit_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';

void main() {
  final start = DateTime.utc(2026, 11, 10, 12);
  final end = DateTime.utc(2026, 11, 10, 12, 45);
  final created = DateTime.utc(2026, 11, 3, 18);

  const booked = BookedServiceModel(
    kind: BookedKind.service,
    id: 's1',
    name: BilingualText(es: 'Manicura', pt: 'Manicure'),
    priceCents: 3000,
    durationMinutes: 45,
    addons: [
      BookedAddonModel(
        id: 'a1',
        name: BilingualText(es: 'Decoración', pt: 'Decoração'),
        priceCents: 1500,
      ),
    ],
  );

  const pedicure = BookedServiceModel(
    kind: BookedKind.combo,
    id: 'c1',
    name: BilingualText(es: 'Spa de pies', pt: 'Spa dos pés'),
    priceCents: 7000,
    durationMinutes: 90,
  );

  AppointmentModel appointment({
    List<BookedServiceModel> bookedItems = const [],
  }) => AppointmentModel(
    id: 'ap1',
    clientId: 'u1',
    clientName: 'Ana',
    clientPhone: '+55 41 99999-0000',
    clientPhotoUrl: 'https://example.com/ana.png',
    startTime: start,
    endTime: end,
    status: 'waiting_confirmation',
    createdAt: created,
    bookedItems: bookedItems,
  );

  test('ida y vuelta con lo reservado (spec 005, RF-27)', () {
    final map = appointment(bookedItems: [booked]).toMap();
    expect(map['startTime'], start);
    expect(map['endTime'], end);
    expect(map['createdAt'], created);
    // Como escriben las funciones desde la spec 014: la lista, sin booked.
    expect(map['bookedItems'], [booked.toMap()]);
    expect(map.containsKey('booked'), isFalse);

    final read = AppointmentModel.fromMap(map, 'ap1');
    expect(read.id, 'ap1');
    expect(read.clientId, 'u1');
    expect(read.clientName, 'Ana');
    expect(read.clientPhone, '+55 41 99999-0000');
    expect(read.clientPhotoUrl, 'https://example.com/ana.png');
    expect(read.startTime, start);
    expect(read.endTime, end);
    expect(read.createdAt, created);
    expect(read.status, 'waiting_confirmation');
    expect(read.bookedItems, [booked]);
  });

  test('lee bookedItems con varios elementos, en orden (spec 014, RF-10)', () {
    final map = {
      ...appointment().toMap(),
      'bookedItems': [booked.toMap(), pedicure.toMap()],
    };
    expect(AppointmentModel.fromMap(map, 'ap1').bookedItems, [
      booked,
      pedicure,
    ]);
  });

  test('un turno antiguo con un solo booked se lee como lista de uno '
      '(spec 014, RF-10)', () {
    final map = {...appointment().toMap(), 'booked': booked.toMap()};
    expect(AppointmentModel.fromMap(map, 'ap1').bookedItems, [booked]);
  });

  test('bookedItems manda sobre el booked antiguo', () {
    final map = {
      ...appointment().toMap(),
      'booked': booked.toMap(),
      'bookedItems': [pedicure.toMap()],
    };
    expect(AppointmentModel.fromMap(map, 'ap1').bookedItems, [pedicure]);
  });

  test('un turno sin lo reservado se lee con la lista vacía (spec 005, '
      'RF-51)', () {
    final map = appointment().toMap();
    expect(map.containsKey('bookedItems'), isFalse);
    expect(map.containsKey('booked'), isFalse);
    expect(AppointmentModel.fromMap(map, 'ap1').bookedItems, isEmpty);
  });

  test('lo reservado que no se puede leer se omite', () {
    expect(
      AppointmentModel.fromMap({
        ...appointment().toMap(),
        'booked': 'texto',
      }, 'ap1').bookedItems,
      isEmpty,
    );
    expect(
      AppointmentModel.fromMap({
        ...appointment().toMap(),
        'bookedItems': ['texto', booked.toMap(), 3],
      }, 'ap1').bookedItems,
      [booked],
    );
    // Una lista que no es lista vuelve al booked antiguo.
    expect(
      AppointmentModel.fromMap({
        ...appointment().toMap(),
        'bookedItems': 'texto',
        'booked': booked.toMap(),
      }, 'ap1').bookedItems,
      [booked],
    );
  });

  test('el total y la duración suman todos los elementos (spec 014, RF-4)', () {
    final read = appointment(bookedItems: [booked, pedicure]);
    expect(read.totalCents, 3000 + 1500 + 7000);
    expect(read.bookedMinutes, 45 + 90);
    expect(appointment().totalCents, 0);
    expect(appointment().bookedMinutes, 0);
  });

  test('sameBookedItems compara en orden y por valor', () {
    expect(sameBookedItems([booked, pedicure], [booked, pedicure]), isTrue);
    expect(sameBookedItems([booked, pedicure], [pedicure, booked]), isFalse);
    expect(sameBookedItems([booked], [booked, pedicure]), isFalse);
    expect(sameBookedItems(const [], const []), isTrue);
  });

  test('los campos que faltan toman su valor por defecto', () {
    final read = AppointmentModel.fromMap({
      'startTime': start,
      'endTime': end,
    }, 'ap1');
    expect(read.clientId, isNull);
    expect(read.hasAccount, isFalse);
    expect(read.createdByAdmin, isFalse);
    expect(read.clientName, '');
    expect(read.clientPhone, '');
    expect(read.clientPhotoUrl, isNull);
    expect(read.status, 'waiting_confirmation');
    expect(read.createdAt, DateTime.fromMillisecondsSinceEpoch(0, isUtc: true));
  });

  group('persona sin cuenta y turno de la admin (spec 007, RF-19)', () {
    test('clientId nulo, vacío o que falta se lee como null', () {
      for (final data in <Map<String, dynamic>>[
        {'clientId': null},
        {'clientId': ''},
        {},
      ]) {
        final read = AppointmentModel.fromMap(data, 'ap1');
        expect(read.clientId, isNull, reason: '$data');
        expect(read.hasAccount, isFalse, reason: '$data');
      }
    });

    test('con clientId tiene cuenta', () {
      final read = AppointmentModel.fromMap({'clientId': 'u1'}, 'ap1');
      expect(read.clientId, 'u1');
      expect(read.hasAccount, isTrue);
    });

    test('createdByAdmin se lee; si falta o no es bool, false', () {
      expect(
        AppointmentModel.fromMap({
          'createdByAdmin': true,
        }, 'ap1').createdByAdmin,
        isTrue,
      );
      expect(
        AppointmentModel.fromMap({
          'createdByAdmin': 'sí',
        }, 'ap1').createdByAdmin,
        isFalse,
      );
      expect(appointment().createdByAdmin, isFalse);
    });

    test('toMap escribe clientId null de forma explícita y createdByAdmin', () {
      final guest = AppointmentModel(
        id: 'ap2',
        clientId: null,
        clientName: 'Rosa',
        clientPhone: '41 99999-1111',
        startTime: start,
        endTime: end,
        status: 'confirmed',
        createdAt: created,
        createdByAdmin: true,
        bookedItems: [booked],
      );
      final map = guest.toMap();
      expect(map.containsKey('clientId'), isTrue);
      expect(map['clientId'], isNull);
      expect(map['createdByAdmin'], isTrue);
      expect(map['clientPhotoUrl'], isNull);

      final read = AppointmentModel.fromMap(map, 'ap2');
      expect(read.hasAccount, isFalse);
      expect(read.createdByAdmin, isTrue);
      expect(read.clientName, 'Rosa');
      expect(read.status, 'confirmed');
    });

    test('el turno de la clienta escribe createdByAdmin: false', () {
      expect(appointment().toMap()['createdByAdmin'], isFalse);
    });
  });

  group('quién canceló y cuenta eliminada (spec 009, D-1, D-2)', () {
    test("cancelledBy: 'client' se lee como cancelado por la clienta", () {
      final read = AppointmentModel.fromMap({
        'status': 'cancelled',
        'cancelledBy': 'client',
      }, 'ap1');
      expect(read.cancelledByClient, isTrue);
    });

    test('sin cancelledBy o con otro valor, lo canceló el salón (RF-20)', () {
      for (final data in <Map<String, dynamic>>[
        {'status': 'cancelled'},
        {'status': 'cancelled', 'cancelledBy': null},
        {'status': 'cancelled', 'cancelledBy': 'admin'},
        {'status': 'cancelled', 'cancelledBy': true},
      ]) {
        expect(
          AppointmentModel.fromMap(data, 'ap1').cancelledByClient,
          isFalse,
          reason: '$data',
        );
      }
    });

    test('accountDeleted se lee; si falta o no es true, false (RF-35)', () {
      expect(
        AppointmentModel.fromMap({
          'accountDeleted': true,
        }, 'ap1').accountDeleted,
        isTrue,
      );
      for (final data in <Map<String, dynamic>>[
        {},
        {'accountDeleted': false},
        {'accountDeleted': 'sí'},
      ]) {
        expect(
          AppointmentModel.fromMap(data, 'ap1').accountDeleted,
          isFalse,
          reason: '$data',
        );
      }
    });

    test('un turno de una cuenta eliminada conserva nombre y WhatsApp', () {
      final read = AppointmentModel.fromMap({
        'clientId': 'u1',
        'clientName': 'Ana',
        'clientPhone': '41 99999-0000',
        'clientPhotoUrl': null,
        'accountDeleted': true,
        'status': 'cancelled',
        'cancelledBy': 'client',
      }, 'ap1');
      expect(read.clientName, 'Ana');
      expect(read.clientPhone, '41 99999-0000');
      expect(read.clientPhotoUrl, isNull);
      expect(read.hasAccount, isTrue);
      expect(read.accountDeleted, isTrue);
      expect(read.cancelledByClient, isTrue);
    });

    test('toMap no escribe cancelledBy ni accountDeleted', () {
      final map = AppointmentModel(
        id: 'ap1',
        clientId: 'u1',
        clientName: 'Ana',
        clientPhone: '41 99999-0000',
        startTime: start,
        endTime: end,
        status: 'cancelled',
        createdAt: created,
        cancelledByClient: true,
        accountDeleted: true,
      ).toMap();
      expect(map.containsKey('cancelledBy'), isFalse);
      expect(map.containsKey('accountDeleted'), isFalse);
    });

    test('un turno nuevo no está cancelado por la clienta ni eliminado', () {
      expect(appointment().cancelledByClient, isFalse);
      expect(appointment().accountDeleted, isFalse);
    });

    test('un turno antiguo sin lo reservado sigue leyéndose (RF-44)', () {
      final read = AppointmentModel.fromMap({
        'clientId': 'u1',
        'startTime': start,
        'endTime': end,
        'status': 'confirmed',
      }, 'ap1');
      expect(read.bookedItems, isEmpty);
      expect(read.cancelledByClient, isFalse);
      expect(read.accountDeleted, isFalse);
    });
  });

  group('la seña (spec 014, plan § 2.1, D-8)', () {
    test('lee deposit', () {
      final read = AppointmentModel.fromMap({
        'clientId': 'u1',
        'startTime': start,
        'endTime': end,
        'status': 'waiting_confirmation',
        'deposit': {'percent': 30, 'cents': 2400, 'dueCents': 750},
      }, 'ap1');
      expect(
        read.deposit,
        const DepositModel(percent: 30, cents: 2400, dueCents: 750),
      );
    });

    test('sin deposit, o ilegible, el turno no tiene seña', () {
      for (final deposit in <Object?>[
        null,
        'x',
        {'percent': 30},
      ]) {
        final read = AppointmentModel.fromMap({
          'clientId': 'u1',
          'startTime': start,
          'endTime': end,
          'status': 'confirmed',
          'deposit': ?deposit,
        }, 'ap1');
        expect(read.deposit, isNull, reason: '$deposit');
      }
    });

    test('toMap escribe deposit solo si hay seña', () {
      expect(
        AppointmentModel(
          id: 'ap1',
          clientId: 'u1',
          clientName: 'Ana',
          clientPhone: '+5541999999999',
          startTime: start,
          endTime: end,
          status: 'waiting_confirmation',
          createdAt: created,
          deposit: const DepositModel(percent: 30, cents: 2400, dueCents: 2400),
        ).toMap()['deposit'],
        {'percent': 30, 'cents': 2400, 'dueCents': 2400},
      );
      expect(
        AppointmentModel(
          id: 'ap1',
          clientId: 'u1',
          clientName: 'Ana',
          clientPhone: '+5541999999999',
          startTime: start,
          endTime: end,
          status: 'confirmed',
          createdAt: created,
        ).toMap().containsKey('deposit'),
        isFalse,
      );
    });
  });

  test('el modelo no importa Firebase (plan, D-6)', () {
    final source = File('lib/data/models/appointment_model.dart')
        .readAsStringSync();
    expect(source, isNot(contains('cloud_firestore')));
  });
}
