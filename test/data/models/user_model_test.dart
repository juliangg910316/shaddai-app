import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/user_model.dart';

/// `fcmToken` queda obsoleto: los dispositivos de la admin van en
/// `users/{uid}/pushDevices` (spec 011, plan D-13, T4).
void main() {
  test('toMap ya no escribe fcmToken', () {
    final user = UserModel(
      uid: 'beidis',
      email: 'beidis@example.com',
      displayName: 'Beidis',
      role: 'admin',
      fcmToken: 'token-antiguo',
    );
    expect(user.toMap().containsKey('fcmToken'), isFalse);
  });

  test('fromMap sigue leyendo las fichas antiguas que lo tienen', () {
    final user = UserModel.fromMap({
      'email': 'ana@example.com',
      'displayName': 'Ana',
      'role': 'cliente',
      'fcmToken': 'token-antiguo',
    }, 'ana');
    expect(user.fcmToken, 'token-antiguo');
    expect(user.displayName, 'Ana');
  });

  test('y las que no lo tienen', () {
    final user = UserModel.fromMap({'email': 'ana@example.com'}, 'ana');
    expect(user.fcmToken, isNull);
  });

  group('la seña al reservar (spec 014, RF-30, plan § 2.2)', () {
    test('sin el campo, activada: las fichas existentes no se migran', () {
      expect(
        UserModel.fromMap({'email': 'ana@example.com'}, 'ana').depositRequired,
        isTrue,
      );
    });

    test('lee false y true; lo que no es bool, activada', () {
      expect(
        UserModel.fromMap({'depositRequired': false}, 'ana').depositRequired,
        isFalse,
      );
      expect(
        UserModel.fromMap({'depositRequired': true}, 'ana').depositRequired,
        isTrue,
      );
      expect(
        UserModel.fromMap({'depositRequired': 'no'}, 'ana').depositRequired,
        isTrue,
      );
    });

    test('toMap no lo escribe: la clienta guarda su ficha sin pisarlo', () {
      final user = UserModel(
        uid: 'ana',
        email: 'ana@example.com',
        displayName: 'Ana',
        depositRequired: false,
      );
      expect(user.toMap().containsKey('depositRequired'), isFalse);
    });

    test('copyWith lo cambia y, si no se pasa, lo conserva', () {
      final user = UserModel(
        uid: 'ana',
        email: 'ana@example.com',
        displayName: 'Ana',
      );
      expect(user.depositRequired, isTrue);
      final off = user.copyWith(depositRequired: false);
      expect(off.depositRequired, isFalse);
      expect(off.copyWith(isBlocked: true).depositRequired, isFalse);
    });
  });
}
