import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/calendar_settings_model.dart';
import 'package:shaddai/data/models/deposit_model.dart';
import 'package:shaddai/features/booking/presentation/booking_view.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';
import 'package:shaddai/features/legal/presentation/cancellation_policy_text.dart';
import 'package:shaddai/features/legal/presentation/legal_page_view.dart';

import '../../helpers/deposit_fixtures.dart';
import '../../helpers/fake_booking.dart';
import '../../helpers/fake_config.dart';
import '../../helpers/fake_session.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/pump_web_app.dart';

/// El texto de la política de cancelación con el margen de edición (spec
/// 014, RF-37 a RF-39; RNF-1).
CalendarSettingsModel withMargin(int minutes) {
  final defaults = CalendarSettingsModel.defaultSettings();
  return CalendarSettingsModel(
    openingHours: defaults.openingHours,
    globalSlotDurationMinutes: defaults.globalSlotDurationMinutes,
    blockedDates: defaults.blockedDates,
    editMarginMinutes: minutes,
  );
}

const esLines = [
  'Nuestra política de reservas:',
  'El horario se confirma después del pago de la seña.',
  'Las cancelaciones y los cambios de horario deben solicitarse con al '
      'menos 24 horas de antelación.',
  'En caso de inasistencia, cancelación o cambio de horario con menos de '
      '24 horas, la seña podrá retenerse, según las condiciones informadas '
      'previamente y la legislación aplicable.',
  'Para las solicitudes hechas dentro del plazo, el importe podrá '
      'devolverse o usarse en una nueva reserva, según lo que elija la '
      'clienta.',
  'Se respetarán las situaciones excepcionales y los derechos legales de '
      'cancelación.',
  'Esta medida no es solo una cuestión de dinero. Es una cuestión de '
      'respeto, compromiso y valoración de un trabajo que empieza mucho '
      'antes de que te sientes a mi mesa.',
  'Así como respeto tu tiempo, te agradezco que respetes el mío. 💚',
];

const ptLines = [
  'Nossa política de agendamento:',
  'O horário é confirmado após o pagamento do sinal.',
  'Cancelamentos e remarcações devem ser solicitados com pelo menos 24 '
      'horas de antecedência.',
  'Em caso de falta, cancelamento ou remarcação com menos de 24 horas, o '
      'sinal poderá ser retido, conforme as condições previamente '
      'informadas e a legislação aplicável.',
  'Para solicitações feitas dentro do prazo, o valor poderá ser devolvido '
      'ou utilizado em um novo agendamento, conforme a escolha da cliente.',
  'Situações excepcionais e direitos legais de cancelamento serão '
      'respeitados.',
  'Essa medida não é apenas sobre um valor financeiro. É sobre respeito, '
      'compromisso e valorização de um trabalho que começa muito antes de '
      'você se sentar à minha mesa.',
  'Assim como respeito o seu tempo, agradeço por respeitar o meu. 💚',
];

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required int margin,
    String language = 'es',
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 2400);
    addTearDown(tester.view.reset);
    await pumpApp(
      tester,
      stored: {'language': language},
      home: const Scaffold(
        body: SingleChildScrollView(child: CancellationPolicyText()),
      ),
      overrides: [
        calendarSettingsProvider.overrideWith(
          (ref) => Stream.value(withMargin(margin)),
        ),
      ],
    );
    await tester.pumpAndSettle();
  }

  testWidgets('en español, el texto de la autora (RF-37, RF-38)', (
    tester,
  ) async {
    await pump(tester, margin: 1440);
    for (final line in esLines) {
      expect(find.text(line), findsOneWidget, reason: line);
    }
  });

  testWidgets('en portugués, el original (RF-37, RF-38)', (tester) async {
    await pump(tester, margin: 1440, language: 'pt');
    for (final line in ptLines) {
      expect(find.text(line), findsOneWidget, reason: line);
    }
  });

  for (final (margin, language, expected) in [
    (60, 'es', 'al menos 1 hora de antelación'),
    (90, 'es', 'al menos 1 hora y 30 minutos de antelación'),
    (30, 'es', 'al menos 30 minutos de antelación'),
    (1, 'es', 'al menos 1 minuto de antelación'),
    (90, 'pt', 'pelo menos 1 hora e 30 minutos de antecedência'),
  ]) {
    testWidgets('margen $margin en $language: «$expected» (RF-38a)', (
      tester,
    ) async {
      await pump(tester, margin: margin, language: language);
      expect(find.textContaining(expected), findsOneWidget);
    });
  }

  testWidgets('con margen 0, sin las frases del plazo (RF-38b)', (
    tester,
  ) async {
    await pump(tester, margin: 0);
    expect(find.text(esLines[1]), findsOneWidget);
    expect(find.textContaining('antelación'), findsNothing);
    expect(find.textContaining('con menos de'), findsNothing);
    expect(find.text(esLines[4]), findsOneWidget);
  });

  group('al cancelar (RF-37)', () {
    Future<void> openCancel(WidgetTester tester, DepositModel? deposit) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 2400);
      addTearDown(tester.view.reset);
      await pumpApp(
        tester,
        stored: {'language': 'es'},
        home: const BookingView(),
        overrides: bookingDataOverrides(
          bookings: FakeBookingRepository(mine: [active(deposit: deposit)]),
          config: FakeConfigRepository(payment: ready),
          settings: withMargin(60),
        ),
      );
      await tester.pumpAndSettle();
      final cancel = find.text('CANCELAR TURNO');
      await tester.ensureVisible(cancel);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
    }

    Finder inDialog(Finder finder) =>
        find.descendant(of: find.byType(AlertDialog), matching: finder);

    testWidgets('un turno con seña muestra la política', (tester) async {
      await openCancel(
        tester,
        const DepositModel(percent: 30, cents: 1650, dueCents: 1650),
      );
      expect(inDialog(find.byType(CancellationPolicyText)), findsOneWidget);
      expect(inDialog(find.text(esLines[0])), findsOneWidget);
    });

    testWidgets('uno sin seña, no', (tester) async {
      await openCancel(tester, null);
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(inDialog(find.byType(CancellationPolicyText)), findsNothing);
    });
  });

  group('en la web (RF-39)', () {
    Finder inPage(Finder finder) =>
        find.descendant(of: find.byType(LegalPageView), matching: finder);

    testWidgets('/cancellation-policy sin sesión, con el margen vigente', (
      tester,
    ) async {
      await pumpWebApp(
        tester,
        location: '/cancellation-policy',
        stored: {'language': 'es'},
        overrides: [
          configRepositoryProvider.overrideWithValue(
            FakeConfigRepository(settings: withMargin(1440)),
          ),
        ],
      );
      expect(inPage(find.text('Política de cancelación')), findsOneWidget);
      for (final line in esLines) {
        expect(inPage(find.text(line)), findsOneWidget, reason: line);
      }
    });

    testWidgets('la privacidad la enlaza', (tester) async {
      await pumpWebApp(
        tester,
        location: '/privacy',
        stored: {'language': 'es'},
        overrides: [
          configRepositoryProvider.overrideWithValue(
            FakeConfigRepository(settings: withMargin(60)),
          ),
        ],
      );
      final link = inPage(
        find.widgetWithText(TextButton, 'Política de cancelación'),
      );
      await tester.scrollUntilVisible(
        link,
        300,
        scrollable: inPage(find.byType(Scrollable)).first,
      );
      await tester.tap(link);
      await tester.pumpAndSettle();
      expect(inPage(find.text(esLines[1])), findsOneWidget);
    });

    for (final theme in ['light', 'dark']) {
      testWidgets('contraste AA en tema $theme (RNF-2)', (tester) async {
        final semantics = tester.ensureSemantics();
        await pumpWebApp(
          tester,
          location: '/cancellation-policy',
          stored: {'language': 'es', 'theme': theme},
          overrides: [
            configRepositoryProvider.overrideWithValue(
              FakeConfigRepository(settings: withMargin(60)),
            ),
          ],
        );
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        semantics.dispose();
      });
    }
  });
}
