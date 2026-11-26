import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/user_model.dart';
import 'package:shaddai/features/auth/logic/profile_completion.dart';

/// Qué le falta a una ficha para usar la app (spec 013, RF-22, RF-23; plan
/// § 2).
void main() {
  final complete = UserModel(
    uid: 'u1',
    email: 'ana@example.com',
    displayName: 'Ana Herrera',
    phoneNumber: '+55 41 99999-0000',
  );

  group('needsName', () {
    test('vacío o solo espacios: le falta (RF-23)', () {
      for (final name in ['', '   ', '\t']) {
        expect(needsName(complete.copyWith(displayName: name)), isTrue);
      }
    });

    test('con nombre, no', () {
      expect(needsName(complete), isFalse);
    });
  });

  group('isProfileComplete', () {
    test('con WhatsApp y nombre', () {
      expect(isProfileComplete(complete), isTrue);
    });

    test('sin WhatsApp, no (como hasta ahora)', () {
      expect(isProfileComplete(complete.copyWith(phoneNumber: '')), isFalse);
      expect(
        isProfileComplete(
          UserModel(uid: 'u1', email: 'a@b.c', displayName: 'Ana'),
        ),
        isFalse,
      );
    });

    test('sin nombre, no (RF-23)', () {
      expect(isProfileComplete(complete.copyWith(displayName: ' ')), isFalse);
    });
  });

  test('needsProfileCompletion: sin ficha no se redirige; con ficha, si está '
      'incompleta', () {
    expect(needsProfileCompletion(null), isFalse);
    expect(needsProfileCompletion(complete), isFalse);
    expect(needsProfileCompletion(complete.copyWith(displayName: '')), isTrue);
  });
}
