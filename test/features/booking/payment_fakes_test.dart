import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/payment_settings_model.dart';
import 'package:shaddai/data/models/user_model.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/fake_config.dart';

/// Los fakes de los datos de la seña (spec 014, T8, plan § 4): se comportan
/// como Firestore, para que los tests de pantalla confíen en ellos.
Future<void> flush() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

const ready = PaymentSettingsModel(
  depositPercent: 40,
  pixKeyType: PixKeyType.cnpj,
  pixKey: '12345678000195',
  pixName: 'Studio Shaddai',
  pixCity: 'Curitiba',
);

UserModel ana({bool depositRequired = true}) => UserModel(
  uid: 'ana',
  email: 'ana@example.com',
  displayName: 'Ana',
  depositRequired: depositRequired,
);

void main() {
  group('settings/payment (RF-26 a RF-28)', () {
    test('sin documento: los valores por defecto', () async {
      final config = FakeConfigRepository();
      expect(
        await config.watchPaymentSettings().first,
        const PaymentSettingsModel(),
      );
    });

    test('updatePaymentSettings guarda, registra y llega en vivo', () async {
      final config = FakeConfigRepository();
      final seen = <PaymentSettingsModel>[];
      final sub = config.watchPaymentSettings().listen(seen.add);
      await flush();

      await config.updatePaymentSettings(ready);
      await flush();

      expect(config.updatedPayments, [ready]);
      expect(config.payment, ready);
      expect(seen, [const PaymentSettingsModel(), ready]);
      await sub.cancel();
    });

    test('con saveError lanza y no cambia nada', () async {
      final config = FakeConfigRepository(payment: ready)
        ..saveError = Exception('sin conexión');
      await expectLater(
        config.updatePaymentSettings(const PaymentSettingsModel()),
        throwsException,
      );
      expect(config.updatedPayments, isEmpty);
      expect(await config.watchPaymentSettings().first, ready);
    });

    test('emitPayment cambia lo que llega en vivo', () async {
      final config = FakeConfigRepository();
      final seen = <PaymentSettingsModel>[];
      final sub = config.watchPaymentSettings().listen(seen.add);
      await flush();
      config.emitPayment(ready);
      await flush();
      expect(seen.last, ready);
      await sub.cancel();
    });
  });

  group('la marca de cada clienta (RF-31, RF-32)', () {
    test('setDepositRequired cambia la ficha en la lista y en vivo', () async {
      final users = FakeUserRepository(stored: ana(), users: [ana()]);
      final list = <List<UserModel>>[];
      final live = <UserModel?>[];
      final listSub = users.getAllUsers().listen(list.add);
      final liveSub = users.watchUser('ana').listen(live.add);
      await flush();

      await users.setDepositRequired('ana', false);
      await flush();

      expect(users.depositChanges, [(uid: 'ana', required: false)]);
      expect(list.last.single.depositRequired, isFalse);
      expect(live.last?.depositRequired, isFalse);
      await listSub.cancel();
      await liveSub.cancel();
    });

    test('con error lanza y no cambia nada', () async {
      final users = FakeUserRepository(users: [ana()])
        ..depositError = Exception('sin conexión');
      await expectLater(
        users.setDepositRequired('ana', false),
        throwsException,
      );
      expect(users.depositChanges, isEmpty);
      expect(users.users.single.depositRequired, isTrue);
    });
  });
}
