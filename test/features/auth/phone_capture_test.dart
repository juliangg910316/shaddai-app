import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shaddai/data/models/user_model.dart';
import 'package:shaddai/features/auth/presentation/phone_capture_view.dart';
import 'package:shaddai/features/auth/providers/auth_provider.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/pump_web_app.dart';

/// La captura del WhatsApp al registrarse usa el campo compartido y la
/// validación de la spec 007 (spec 009, RF-26, RF-27, plan D-7).
void main() {
  late FakeUserRepository users;

  setUp(() => users = FakeUserRepository());

  Future<void> pump(
    WidgetTester tester, {
    String language = 'es',
    UserModel? user,
  }) async {
    await pumpApp(
      tester,
      stored: {'language': language},
      home: const PhoneCaptureView(),
      overrides: [
        currentUserProvider.overrideWith(
          (ref) => Stream.value(user ?? testClientWithoutPhone),
        ),
        userRepositoryProvider.overrideWithValue(users),
      ],
    );
    // En la app, el router escucha la ficha; aquí, el test.
    appContainer(tester).listen(currentUserProvider, (_, _) {});
    await tester.pumpAndSettle();
  }

  Future<void> save(WidgetTester tester, String phone) async {
    await tester.enterText(find.byType(TextField), phone);
    await tester.tap(find.text('GUARDAR Y CONTINUAR'));
    await tester.pumpAndSettle();
  }

  for (final invalid in ['abcdefghij', '1234567', '+55 1234567']) {
    testWidgets('"$invalid" no es válido: error junto al campo y no se guarda '
        '(RF-27)', (tester) async {
      await pump(tester);
      await save(tester, invalid);
      expect(users.profileCompletions, isEmpty);
      expect(
        find.text('Escribe un número de WhatsApp válido (de 8 a 15 dígitos).'),
        findsOneWidget,
      );
    });
  }

  testWidgets('el error en portugués', (tester) async {
    await pump(tester, language: 'pt');
    await tester.enterText(find.byType(TextField), '123');
    await tester.tap(find.text('SALVAR E CONTINUAR'));
    await tester.pumpAndSettle();
    expect(
      find.text('Digite um número de WhatsApp válido (de 8 a 15 dígitos).'),
      findsOneWidget,
    );
  });

  testWidgets('uno válido se guarda como hoy, sin error', (tester) async {
    await pump(tester);
    await save(tester, '  +55 41 99999-0000 ');
    expect(users.profileCompletions, [
      (uid: testClientWithoutPhone.uid, phone: '+55 41 99999-0000', name: null),
    ]);
    expect(find.textContaining('válido'), findsNothing);
  });

  testWidgets('al corregirlo, el error desaparece y se guarda', (tester) async {
    await pump(tester);
    await save(tester, 'abc');
    expect(find.textContaining('válido'), findsOneWidget);
    await save(tester, '41 99999-0000');
    expect(find.textContaining('válido'), findsNothing);
    expect(users.profileCompletions.single.phone, '41 99999-0000');
  });

  group('el nombre, si Apple no lo dio (spec 013, RF-23)', () {
    final nameless = testClientWithoutPhone.copyWith(displayName: '');
    final nameField = find.widgetWithText(TextField, 'Tu nombre');

    testWidgets('con nombre, la pantalla queda como hoy: sin campo de '
        'nombre', (tester) async {
      await pump(tester);
      expect(nameField, findsNothing);
      expect(find.byType(TextField), findsOneWidget);
    });

    testWidgets('sin nombre, pide «Tu nombre» antes del WhatsApp', (
      tester,
    ) async {
      await pump(tester, user: nameless);
      expect(nameField, findsOneWidget);
      expect(find.byType(TextField), findsNWidgets(2));
      expect(
        tester.getTopLeft(nameField).dy,
        lessThan(tester.getTopLeft(find.byType(TextField).last).dy),
      );
    });

    testWidgets('en portugués, «Seu nome»', (tester) async {
      await pump(tester, user: nameless, language: 'pt');
      expect(find.widgetWithText(TextField, 'Seu nome'), findsOneWidget);
    });

    testWidgets('es obligatorio: sin él no se guarda y lo dice', (
      tester,
    ) async {
      await pump(tester, user: nameless);
      await tester.enterText(nameField, '   ');
      await tester.enterText(find.byType(TextField).last, '41 99999-0000');
      await tester.tap(find.text('GUARDAR Y CONTINUAR'));
      await tester.pumpAndSettle();
      expect(users.profileCompletions, isEmpty);
      expect(find.text('Escribe tu nombre.'), findsOneWidget);
    });

    testWidgets('guarda el nombre y el WhatsApp juntos, sin espacios de '
        'más', (tester) async {
      await pump(tester, user: nameless);
      await tester.enterText(nameField, '  Bia Souza ');
      await tester.enterText(find.byType(TextField).last, '41 99999-0000');
      await tester.tap(find.text('GUARDAR Y CONTINUAR'));
      await tester.pumpAndSettle();
      expect(users.profileCompletions, [
        (uid: nameless.uid, phone: '41 99999-0000', name: 'Bia Souza'),
      ]);
      expect(find.text('Escribe tu nombre.'), findsNothing);
    });

    testWidgets('si ya tenía WhatsApp, aparece escrito', (tester) async {
      await pump(tester, user: testClient.copyWith(displayName: ''));
      final phone = tester.widget<TextField>(find.byType(TextField).last);
      expect(phone.controller!.text, testClient.phoneNumber);
    });

    for (final (:web, :target) in [
      (web: false, target: '/profile'),
      (web: false, target: '/booking'),
      (web: true, target: '/booking'),
    ]) {
      final platform = web ? 'Web' : 'Android/iOS';
      testWidgets('$platform ($target): sin nombre, a la captura con next, y '
          'después vuelve (RF-23)', (tester) async {
        final user = testClient.copyWith(displayName: '');
        final overrides = [
          if (target == '/booking')
            ...bookingScheduleOverrides(bookings: FakeBookingRepository()),
        ];
        final session = web
            ? await pumpWebApp(
                tester,
                location: target,
                user: user,
                overrides: overrides,
              )
            : await pumpMobileApp(
                tester,
                location: target,
                user: user,
                overrides: overrides,
              );
        await tester.pumpAndSettle();
        expect(find.byType(PhoneCaptureView), findsOneWidget);
        final router = GoRouter.of(
          tester.element(find.byType(PhoneCaptureView)),
        );
        expect(
          router.state.uri.toString(),
          '/capture_phone?next=${Uri.encodeComponent(target)}',
        );

        await tester.enterText(nameField, 'Bia Souza');
        await tester.tap(find.text('GUARDAR Y CONTINUAR'));
        await tester.pumpAndSettle();
        expect(session.user!.displayName, 'Bia Souza');
        expect(find.byType(PhoneCaptureView), findsNothing);
        expect(
          GoRouter.of(tester.element(find.byType(Scaffold).first))
              .state
              .uri
              .path,
          target,
        );
      });
    }
  });

  // En la app, Firestore manda la ficha nueva antes de que termine la
  // escritura: el router sale de la captura y la pantalla ya no está cuando
  // vuelve el guardado (pasó en dshaddai.com, 2026-12-07).
  testWidgets('si la ficha nueva llega antes de que termine el guardado y la '
      'captura se cierra, no falla', (tester) async {
    final session = FakeWebSession(
      testClientWithoutPhone.copyWith(displayName: ''),
    );
    final users = _LiveProfileRepository(session);
    await pumpWebApp(
      tester,
      location: '/booking',
      session: session,
      userRepository: users,
    );
    await tester.pumpAndSettle();
    expect(find.byType(PhoneCaptureView), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Tu nombre'),
      'Bia Souza',
    );
    await tester.enterText(find.byType(TextField).last, '+55 41 99999-0000');
    await tester.tap(find.text('GUARDAR Y CONTINUAR'));
    await tester.pumpAndSettle();
    expect(find.byType(PhoneCaptureView), findsNothing);

    users.finish.complete();
    await tester.pumpAndSettle();
    expect(session.user!.displayName, 'Bia Souza');
  });
}

/// Como Firestore: la ficha nueva llega en vivo (aquí, por la sesión) antes
/// de que la escritura termine, que espera a [finish].
class _LiveProfileRepository extends FakeUserRepository {
  _LiveProfileRepository(this.session);

  final FakeWebSession session;
  final finish = Completer<void>();

  @override
  Future<void> completeProfile(
    String uid, {
    required String phone,
    String? name,
  }) async {
    session.signIn(
      session.user!.copyWith(phoneNumber: phone, displayName: name),
    );
    await finish.future;
  }
}
