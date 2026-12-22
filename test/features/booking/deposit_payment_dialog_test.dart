import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/deposit_model.dart';
import 'package:shaddai/data/models/payment_settings_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/features/booking/logic/pix_code.dart';
import 'package:shaddai/features/booking/logic/salon_time.dart';
import 'package:shaddai/features/booking/presentation/deposit_payment_dialog.dart';
import 'package:shaddai/features/booking/presentation/pix_qr.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';
import 'package:shaddai/features/legal/presentation/cancellation_policy_text.dart';

import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/pump_app.dart';

/// Los datos de pago de un turno con seña (spec 014, RF-16, RF-17, RF-22;
/// RNF-2, RNF-3).
const ready = PaymentSettingsModel(
  depositPercent: 30,
  pixKeyType: PixKeyType.cnpj,
  pixKey: '12345678000195',
  pixName: 'Studio Shaddai',
  pixCity: 'Curitiba',
);

/// El turno del jueves 12/11/2026 de 10:00 a 12:45 (hora del salón): el spa
/// con decoración y el gel corto; R$ 215 en total.
DepositPaymentData data({
  DepositModel deposit = const DepositModel(
    percent: 30,
    cents: 6450,
    dueCents: 6450,
  ),
  bool difference = false,
}) => DepositPaymentData(
  appointmentId: 'a1b2-c3d4',
  start: fromSalon(DateTime.utc(2026, 11, 12, 10)),
  end: fromSalon(DateTime.utc(2026, 11, 12, 12, 45)),
  items: const [
    BookedServiceModel(
      kind: BookedKind.service,
      id: 'spa',
      name: BilingualText(es: 'Spa de manos', pt: 'Spa das mãos'),
      priceCents: 5500,
      durationMinutes: 45,
      addons: [
        BookedAddonModel(
          id: 'deco',
          name: BilingualText(es: 'Decoración', pt: 'Decoração'),
          priceCents: 1000,
        ),
      ],
    ),
    BookedServiceModel(
      kind: BookedKind.service,
      id: 'gel-short',
      name: BilingualText(es: 'Corto', pt: 'Curto'),
      priceCents: 15000,
      durationMinutes: 120,
    ),
  ],
  deposit: deposit,
  difference: difference,
);

Finder inDialog(Finder finder) =>
    find.descendant(of: find.byType(AlertDialog), matching: finder);

void main() {
  Future<void> open(
    WidgetTester tester, {
    DepositPaymentData? payment,
    String language = 'es',
    String theme = 'light',
    Size size = const Size(800, 2400),
    double textScale = 1,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(
      tester,
      stored: {'language': language, 'theme': theme},
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              onPressed: () => showDepositPayment(context, payment ?? data()),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
      overrides: [
        configRepositoryProvider.overrideWithValue(
          FakeConfigRepository(payment: ready),
        ),
        bookingRepositoryProvider.overrideWithValue(FakeBookingRepository()),
      ],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  final code = pixCopyPaste(
    key: '12345678000195',
    name: 'Studio Shaddai',
    city: 'Curitiba',
    amountCents: 6450,
    txid: pixTxid('a1b2-c3d4'),
  );

  testWidgets('los detalles del turno y el importe (RF-16)', (tester) async {
    await open(tester);
    expect(inDialog(find.text('Datos de pago')), findsOneWidget);
    expect(
      inDialog(find.text('Jueves, 12 de noviembre de 2026')),
      findsOneWidget,
    );
    expect(inDialog(find.textContaining('10:00')), findsOneWidget);
    expect(inDialog(find.textContaining('12:45')), findsOneWidget);
    expect(inDialog(find.text('Spa de manos')), findsOneWidget);
    expect(inDialog(find.text('Decoración · +R\$ 10')), findsOneWidget);
    expect(inDialog(find.text('Corto')), findsOneWidget);
    expect(inDialog(find.text('R\$ 215')), findsOneWidget);
    expect(inDialog(find.text('Seña: R\$ 64,50')), findsOneWidget);
  });

  testWidgets('el QR lleva el código Pix con el importe y se anuncia '
      '(RF-16, RNF-2, RNF-3)', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(tester.widget<PixQr>(find.byType(PixQr)).code, code);
    expect(find.bySemanticsLabel('QR de Pix por R\$ 64,50'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('con la política de cancelación (RF-37)', (tester) async {
    await open(tester);
    expect(inDialog(find.byType(CancellationPolicyText)), findsOneWidget);
    expect(
      inDialog(find.text('Nuestra política de reservas:')),
      findsOneWidget,
    );
  });

  testWidgets('copiar el código Pix lo copia y avisa (RF-17)', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await open(tester);
    final copy = find.text('Copiar código Pix');
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pump();

    expect(copied, code);
    expect(find.text('Código copiado'), findsOneWidget);
  });

  testWidgets('tras una edición que sube, solo la diferencia (RF-22)', (
    tester,
  ) async {
    await open(
      tester,
      payment: data(
        deposit: const DepositModel(percent: 30, cents: 6450, dueCents: 4500),
        difference: true,
      ),
    );
    expect(
      inDialog(find.text('Diferencia de la seña: R\$ 45')),
      findsOneWidget,
    );
    expect(
      tester.widget<PixQr>(find.byType(PixQr)).code,
      contains('540545.00'),
    );
  });

  testWidgets('en portugués', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester, language: 'pt');
    expect(inDialog(find.text('Dados de pagamento')), findsOneWidget);
    expect(inDialog(find.text('Sinal: R\$ 64,50')), findsOneWidget);
    expect(inDialog(find.text('Copiar código Pix')), findsOneWidget);
    expect(find.bySemanticsLabel('QR do Pix de R\$ 64,50'), findsOneWidget);
    semantics.dispose();
  });

  for (final theme in ['light', 'dark']) {
    testWidgets('accesibilidad en tema $theme (RNF-2)', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester, theme: theme);
      for (final guideline in [
        textContrastGuideline,
        androidTapTargetGuideline,
        labeledTapTargetGuideline,
      ]) {
        await expectLater(tester, meetsGuideline(guideline));
      }
      semantics.dispose();
    });

    testWidgets('texto al 200 % en 320 px, tema $theme (RNF-2)', (
      tester,
    ) async {
      await open(
        tester,
        theme: theme,
        size: const Size(320, 640),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);
      final copy = find.text('Copiar código Pix');
      await tester.ensureVisible(copy);
      await tester.pumpAndSettle();
      expect(copy.hitTestable(), findsOneWidget);
    });
  }
}
