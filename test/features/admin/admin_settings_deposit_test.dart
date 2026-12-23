import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/payment_settings_model.dart';
import 'package:shaddai/features/admin/presentation/admin_settings_view.dart';
import 'package:shaddai/features/auth/providers/auth_provider.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';

import '../../helpers/fake_auth.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/pump_app.dart';

/// La sección «Seña» de los ajustes del calendario (spec 014, RF-26 a
/// RF-28, RF-33; RNF-2).
void main() {
  late FakeConfigRepository config;

  const ready = PaymentSettingsModel(
    depositPercent: 30,
    pixKeyType: PixKeyType.cnpj,
    pixKey: '12345678000195',
    pixName: 'Studio Shaddai',
    pixCity: 'Curitiba',
  );

  Future<void> open(
    WidgetTester tester, {
    PaymentSettingsModel payment = const PaymentSettingsModel(),
    String language = 'es',
    String theme = 'light',
  }) async {
    config = FakeConfigRepository(payment: payment);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 2400);
    addTearDown(tester.view.reset);
    await pumpApp(
      tester,
      stored: {'language': language, 'theme': theme},
      home: const AdminSettingsView(),
      overrides: [
        configRepositoryProvider.overrideWithValue(config),
        bookingRepositoryProvider.overrideWithValue(FakeBookingRepository()),
        userRepositoryProvider.overrideWithValue(FakeUserRepository()),
      ],
    );
    await tester.pumpAndSettle();
  }

  final percent = find.byKey(const ValueKey('deposit-percent'));
  final keyType = find.byKey(const ValueKey('pix-key-type'));
  final key = find.byKey(const ValueKey('pix-key'));
  final name = find.byKey(const ValueKey('pix-name'));
  final city = find.byKey(const ValueKey('pix-city'));
  final save = find.byKey(const ValueKey('deposit-save'));
  const missingPix =
      'Faltan los datos de Pix: hasta completarlos no se pide seña a nadie.';

  Future<void> enter(WidgetTester tester, Finder field, String text) async {
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    await tester.pump();
  }

  Future<void> chooseType(WidgetTester tester, String option) async {
    await tester.ensureVisible(keyType);
    await tester.tap(keyType);
    await tester.pumpAndSettle();
    await tester.tap(find.text(option).last);
    await tester.pumpAndSettle();
  }

  Future<void> tapSave(WidgetTester tester) async {
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
  }

  String fieldText(WidgetTester tester, Finder field) => tester
      .widget<TextField>(
        find.descendant(of: field, matching: find.byType(TextField)),
      )
      .controller!
      .text;

  testWidgets('sin documento: 30 %, campos vacíos y el aviso de que faltan '
      'los datos de Pix (RF-26, RF-28)', (tester) async {
    await open(tester);
    expect(find.text('Seña'), findsOneWidget);
    expect(fieldText(tester, percent), '30');
    expect(fieldText(tester, key), '');
    expect(fieldText(tester, name), '');
    expect(fieldText(tester, city), '');
    expect(find.text(missingPix), findsOneWidget);
  });

  testWidgets('muestra lo guardado y, con los datos de Pix, sin aviso '
      '(RF-27, RF-28)', (tester) async {
    await open(tester, payment: ready);
    expect(fieldText(tester, key), '12345678000195');
    expect(fieldText(tester, name), 'Studio Shaddai');
    expect(fieldText(tester, city), 'Curitiba');
    expect(
      find.descendant(of: keyType, matching: find.text('CNPJ')),
      findsOneWidget,
    );
    expect(find.text(missingPix), findsNothing);
  });

  testWidgets('con el porcentaje en 0, sin aviso aunque falte Pix (RF-28)', (
    tester,
  ) async {
    await open(tester, payment: const PaymentSettingsModel(depositPercent: 0));
    expect(find.text(missingPix), findsNothing);
  });

  testWidgets('el porcentaje es un entero de 0 a 100 (RF-26)', (tester) async {
    await open(tester);
    for (final value in ['101', '-1', '2.5', 'abc', '']) {
      await enter(tester, percent, value);
      await tapSave(tester);
      expect(
        find.text('Escribe un número entero de 0 a 100.'),
        findsOneWidget,
        reason: value,
      );
    }
    expect(config.updatedPayments, isEmpty);
  });

  testWidgets('guarda el porcentaje, el tipo y la clave normalizada, el '
      'beneficiario y la ciudad (RF-26, RF-27)', (tester) async {
    await open(tester);
    await enter(tester, percent, '40');
    await chooseType(tester, 'CNPJ');
    await enter(tester, key, '12.345.678/0001-95');
    await enter(tester, name, ' Studio Shaddai ');
    await enter(tester, city, 'Curitiba');
    await tapSave(tester);

    expect(config.updatedPayments, [
      const PaymentSettingsModel(
        depositPercent: 40,
        pixKeyType: PixKeyType.cnpj,
        pixKey: '12345678000195',
        pixName: 'Studio Shaddai',
        pixCity: 'Curitiba',
      ),
    ]);
    expect(find.text('Seña guardada.'), findsOneWidget);
    expect(find.text(missingPix), findsNothing);
  });

  testWidgets('los cinco tipos de clave', (tester) async {
    await open(tester);
    await tester.ensureVisible(keyType);
    await tester.tap(keyType);
    await tester.pumpAndSettle();
    for (final option in [
      'CNPJ',
      'CPF',
      'Teléfono',
      'Correo',
      'Clave aleatoria',
    ]) {
      expect(find.text(option), findsWidgets, reason: option);
    }
  });

  testWidgets('sin datos de Pix se puede guardar solo el porcentaje', (
    tester,
  ) async {
    await open(tester);
    await enter(tester, percent, '0');
    await tapSave(tester);
    expect(config.updatedPayments, [
      const PaymentSettingsModel(depositPercent: 0),
    ]);
  });

  testWidgets('con algún dato de Pix, los demás son obligatorios y válidos '
      '(RF-27)', (tester) async {
    await open(tester);
    await enter(tester, key, '4199-9999');
    await tapSave(tester);
    expect(find.text('Elige el tipo de clave.'), findsOneWidget);
    expect(find.text('Escribe el nombre del beneficiario.'), findsOneWidget);
    expect(find.text('Escribe la ciudad.'), findsOneWidget);

    await chooseType(tester, 'CPF');
    await enter(tester, name, 'Beidis Viera Gonçalves Araújo');
    await enter(tester, city, 'São José dos Pinhais');
    await tapSave(tester);
    expect(
      find.text('La clave no tiene el formato de ese tipo.'),
      findsOneWidget,
    );
    expect(find.text('Como mucho 25 caracteres.'), findsOneWidget);
    expect(find.text('Como mucho 15 caracteres.'), findsOneWidget);
    expect(config.updatedPayments, isEmpty);
  });

  testWidgets('si no se puede guardar, lo dice', (tester) async {
    await open(tester, payment: ready);
    config.saveError = Exception('sin red');
    await tapSave(tester);
    expect(
      find.text('No se pudo guardar la seña. Inténtalo de nuevo.'),
      findsOneWidget,
    );
  });

  testWidgets('en portugués', (tester) async {
    await open(tester, language: 'pt');
    expect(find.text('Sinal'), findsOneWidget);
    expect(
      find.text(
        'Faltam os dados do Pix: até completá-los, não se pede sinal a '
        'ninguém.',
      ),
      findsOneWidget,
    );
  });

  for (final theme in ['light', 'dark']) {
    testWidgets('accesibilidad en tema $theme (RNF-2)', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, theme: theme);
      await tester.ensureVisible(save);
      await tester.pumpAndSettle();
      for (final guideline in [
        textContrastGuideline,
        androidTapTargetGuideline,
        labeledTapTargetGuideline,
      ]) {
        await expectLater(tester, meetsGuideline(guideline));
      }
      semantics.dispose();
    });
  }
}
