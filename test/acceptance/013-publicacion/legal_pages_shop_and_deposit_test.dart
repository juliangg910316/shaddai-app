import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:shaddai/l10n/app_localizations.dart';

import '../../helpers/pump_web_app.dart';

// Spec 013, cambio del 2026-12-28: la política de privacidad y la página de
// borrado cuentan también la seña de los turnos y las ventas de la tienda.
// Los textos literales son los del plan, § 11.

const _privacy = '/privacy';
const _deleteAccount = '/delete-account';

typedef _Texts = ({
  String deposit,
  String shopData,
  String shopPurpose,
  String shopRetention,
  String keptAppointments,
  String keptPurchases,
  String askDeletion,
  String date,
});

const _texts = <String, _Texts>{
  'es': (
    deposit: 'la seña, si la hay,',
    shopData:
        '• Si compras ropa en el salón y registramos la venta a tu nombre: '
        'las prendas, el precio, la fecha, la forma de pago, las notas de la '
        'venta y, si los anotamos, tu nombre y tu WhatsApp. Puede ocurrir '
        'aunque no tengas cuenta.',
    shopPurpose:
        '• Registrar las ventas, los cambios y las devoluciones de la tienda.',
    shopRetention:
        'Las ventas de la tienda se conservan, con el nombre y el WhatsApp '
        'que tengan, como registro de ventas del salón, también si eliminas '
        'tu cuenta.',
    keptAppointments:
        '• Tus turnos pasados y cancelados, con tu nombre y tu WhatsApp y sin '
        'tu foto, como registro de la agenda del salón.',
    keptPurchases:
        '• Las compras de la tienda registradas a tu nombre, como registro de '
        'ventas del salón.',
    askDeletion: 'Si quieres que también se borren, escríbenos.',
    date: '28 de diciembre de 2026',
  ),
  'pt': (
    deposit: 'sinal, se houver,',
    shopData:
        '• Se você comprar roupas no salão e registrarmos a venda em seu '
        'nome: as peças, o preço, a data, a forma de pagamento, as '
        'observações da venda e, se os anotarmos, seu nome e seu WhatsApp. '
        'Isso pode acontecer mesmo que você não tenha conta.',
    shopPurpose: '• Registrar as vendas, as trocas e as devoluções da loja.',
    shopRetention:
        'As vendas da loja são mantidas, com o nome e o WhatsApp que tiverem, '
        'como registro de vendas do salão, mesmo que você exclua sua conta.',
    keptAppointments:
        '• Seus horários passados e cancelados, com seu nome e seu WhatsApp e '
        'sem sua foto, como registro da agenda do salão.',
    keptPurchases:
        '• As compras da loja registradas em seu nome, como registro de '
        'vendas do salão.',
    askDeletion: 'Se quiser que eles também sejam apagados, escreva para nós.',
    date: '28 de dezembro de 2026',
  ),
};

/// Abre [page] en la web sin sesión, con el idioma [language] guardado.
Future<void> _open(WidgetTester tester, String page, String language) async {
  await pumpWebApp(tester, location: page, stored: {'language': language});
  expect(
    webLocation(tester).path,
    page,
    reason: 'la página legal se ve sin iniciar sesión',
  );
  final l10n = lookupAppLocalizations(Locale(language));
  expect(
    find.textContaining(l10n.legalLastUpdated('').trim()),
    findsOneWidget,
    reason: 'la página está montada y en el idioma elegido',
  );
}

void main() {
  for (final MapEntry(key: language, value: texts) in _texts.entries) {
    final lang = language.toUpperCase();

    group('CA-1 (RF-13): política de privacidad en $lang', () {
      testWidgets('CA-1 (RF-13): dice que se guarda la seña de los turnos '
          '($lang)', (tester) async {
        await _open(tester, _privacy, language);

        expect(find.textContaining(texts.deposit), findsOneWidget);
      });

      testWidgets('CA-1 (RF-13): dice que se guardan las ventas de la tienda a '
          'su nombre, también sin cuenta ($lang)', (tester) async {
        await _open(tester, _privacy, language);

        expect(find.textContaining(texts.shopData), findsOneWidget);
      });

      testWidgets('CA-1 (RF-13): dice para qué se guardan las ventas ($lang)', (
        tester,
      ) async {
        await _open(tester, _privacy, language);

        expect(find.textContaining(texts.shopPurpose), findsOneWidget);
      });

      testWidgets('CA-1 (RF-13): dice que las ventas se conservan aunque '
          'elimine su cuenta ($lang)', (tester) async {
        await _open(tester, _privacy, language);

        expect(find.textContaining(texts.shopRetention), findsOneWidget);
      });
    });

    testWidgets('CA-2 (RF-14): la página de borrado dice que se conservan los '
        'turnos y las compras, y que puede pedir que se borren ($lang)', (
      tester,
    ) async {
      await _open(tester, _deleteAccount, language);

      expect(find.textContaining(texts.keptAppointments), findsOneWidget);
      expect(find.textContaining(texts.keptPurchases), findsOneWidget);
      expect(find.textContaining(texts.askDeletion), findsOneWidget);
    });

    for (final page in [_privacy, _deleteAccount]) {
      testWidgets('CA-3 (RF-13, RF-14): $page muestra el 28 de diciembre de '
          '2026 como última actualización ($lang)', (tester) async {
        await _open(tester, page, language);

        final date = DateFormat.yMMMMd(language).format(DateTime(2026, 12, 28));
        expect(date, texts.date);
        final l10n = lookupAppLocalizations(Locale(language));
        expect(find.text(l10n.legalLastUpdated(date)), findsOneWidget);
      });
    }
  }
}
