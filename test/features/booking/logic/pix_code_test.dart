import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/payment_settings_model.dart';
import 'package:shaddai/features/booking/logic/pix_code.dart';

/// El código «Pix copia e cola» (spec 014, RF-16, RF-17, RNF-3; plan § 3.1).
void main() {
  group('BR Code (RNF-3)', () {
    test('el ejemplo oficial del Banco Central da el mismo código y CRC', () {
      // Manual de Padrões para Iniciação do Pix (BCB): QR estático sin
      // importe, con la clave aleatoria del ejemplo y el txid «***».
      expect(
        pixCopyPaste(
          key: '123e4567-e12b-12d1-a456-426655440000',
          name: 'Fulano de Tal',
          city: 'BRASILIA',
          txid: '***',
        ),
        '00020126580014br.gov.bcb.pix0136123e4567-e12b-12d1-a456-426655440000'
        '5204000053039865802BR5913Fulano de Tal6008BRASILIA62070503***'
        '63041D3D',
      );
    });

    test('con importe: campo 54 con punto y dos decimales', () {
      // CRC calculado aparte con CRC-16/CCITT-FALSE (0x1021, 0xFFFF).
      expect(
        pixCopyPaste(
          key: '12345678000195',
          name: 'Studio Shaddai',
          city: 'Curitiba',
          amountCents: 1650,
          txid: '3f2b9c1e4d5a4b6c8e7f1a2b3',
        ),
        '00020126360014br.gov.bcb.pix011412345678000195520400005303986'
        '540516.505802BR5914Studio Shaddai6008CURITIBA62290525'
        '3f2b9c1e4d5a4b6c8e7f1a2b36304ED6F',
      );
    });

    test('el importe se escribe con dos decimales', () {
      String amount(int cents) {
        final code = pixCopyPaste(
          key: 'k',
          name: 'N',
          city: 'C',
          amountCents: cents,
          txid: '***',
        );
        final at = code.indexOf('5303986') + 7;
        expect(code.substring(at, at + 2), '54');
        final length = int.parse(code.substring(at + 2, at + 4));
        return code.substring(at + 4, at + 4 + length);
      }

      expect(amount(5), '0.05');
      expect(amount(1650), '16.50');
      expect(amount(100000), '1000.00');
    });

    test('nombre y ciudad sin acentos y dentro de sus límites (25 y 15)', () {
      final code = pixCopyPaste(
        key: 'k',
        name: 'Beidis Viera Gonçalves Araújo',
        city: 'São José dos Pinhais',
        txid: '***',
      );
      expect(code, contains('5925Beidis Viera Goncalves Ar'));
      expect(code, contains('6015SAO JOSE DOS PI'));
    });

    test('quita los espacios que quedan al recortar', () {
      final code = pixCopyPaste(
        key: 'k',
        name: 'Ana',
        city: 'Ponta Grossa do Sul',
        txid: '***',
      );
      // «PONTA GROSSA DO» tiene 15 caracteres.
      expect(code, contains('6015PONTA GROSSA DO6'));
    });

    test('pixCrc16 en hexadecimal, en mayúsculas y con 4 cifras', () {
      expect(pixCrc16('123456789'), '29B1');
      expect(pixCrc16(''), 'FFFF');
    });
  });

  group('pixTxid', () {
    test('los primeros 25 caracteres alfanuméricos del id del turno', () {
      expect(
        pixTxid('3f2b9c1e-4d5a-4b6c-8e7f-1a2b3c4d5e6f'),
        '3f2b9c1e4d5a4b6c8e7f1a2b3',
      );
      expect(pixTxid('abc-12'), 'abc12');
    });

    test('sin caracteres alfanuméricos, «***»', () {
      expect(pixTxid(''), '***');
      expect(pixTxid('---'), '***');
    });
  });

  group('normalizePixKey', () {
    test('CNPJ y CPF: solo dígitos', () {
      expect(
        normalizePixKey(PixKeyType.cnpj, '12.345.678/0001-95'),
        '12345678000195',
      );
      expect(normalizePixKey(PixKeyType.cpf, '123.456.789-09'), '12345678909');
    });

    test('teléfono: +55 y los dígitos, sin duplicar el 55', () {
      expect(
        normalizePixKey(PixKeyType.phone, '(41) 99999-9999'),
        '+5541999999999',
      );
      expect(
        normalizePixKey(PixKeyType.phone, '+55 41 99999-9999'),
        '+5541999999999',
      );
      expect(
        normalizePixKey(PixKeyType.phone, '5541999999999'),
        '+5541999999999',
      );
      expect(normalizePixKey(PixKeyType.phone, '4133334444'), '+554133334444');
    });

    test('correo y aleatoria: sin espacios y en minúsculas', () {
      expect(
        normalizePixKey(PixKeyType.email, ' Pix@Salon.COM '),
        'pix@salon.com',
      );
      expect(
        normalizePixKey(
          PixKeyType.random,
          ' 123E4567-E12B-12D1-A456-426655440000 ',
        ),
        '123e4567-e12b-12d1-a456-426655440000',
      );
    });
  });

  group('validaciones del formulario', () {
    test('clave vacía', () {
      for (final type in PixKeyType.values) {
        expect(pixKeyError(type, '  '), PixFieldError.empty, reason: '$type');
      }
    });

    test('claves válidas', () {
      expect(pixKeyError(PixKeyType.cnpj, '12.345.678/0001-95'), isNull);
      expect(pixKeyError(PixKeyType.cpf, '123.456.789-09'), isNull);
      expect(pixKeyError(PixKeyType.phone, '(41) 99999-9999'), isNull);
      expect(pixKeyError(PixKeyType.phone, '(41) 3333-4444'), isNull);
      expect(pixKeyError(PixKeyType.email, 'pix@salon.com.br'), isNull);
      expect(
        pixKeyError(PixKeyType.random, '123e4567-e12b-12d1-a456-426655440000'),
        isNull,
      );
    });

    test('claves inválidas', () {
      expect(
        pixKeyError(PixKeyType.cnpj, '1234567800019'),
        PixFieldError.invalid,
      );
      expect(pixKeyError(PixKeyType.cpf, '1234'), PixFieldError.invalid);
      expect(pixKeyError(PixKeyType.phone, '99999'), PixFieldError.invalid);
      expect(pixKeyError(PixKeyType.email, 'pix'), PixFieldError.invalid);
      expect(pixKeyError(PixKeyType.email, 'pix@salon'), PixFieldError.invalid);
      expect(pixKeyError(PixKeyType.random, 'abc'), PixFieldError.invalid);
    });

    test('correo de más de 77 caracteres', () {
      expect(
        pixKeyError(PixKeyType.email, '${'a' * 70}@salon.com'),
        PixFieldError.tooLong,
      );
    });

    test('nombre: obligatorio y de hasta 25 caracteres sin acentos', () {
      expect(pixNameError(' '), PixFieldError.empty);
      expect(pixNameError('Studio Shaddai'), isNull);
      expect(pixNameError('Ç' * 25), isNull);
      expect(pixNameError('a' * 26), PixFieldError.tooLong);
    });

    test('ciudad: obligatoria y de hasta 15 caracteres sin acentos', () {
      expect(pixCityError(''), PixFieldError.empty);
      expect(pixCityError('Curitiba'), isNull);
      expect(pixCityError('São José do Rio'), isNull);
      expect(pixCityError('São José dos Pinhais'), PixFieldError.tooLong);
    });
  });

  test('la lógica no importa Flutter ni Firebase', () {
    final source = File('lib/features/booking/logic/pix_code.dart')
        .readAsStringSync();
    expect(source, isNot(contains('package:flutter/')));
    expect(source, isNot(contains('firebase')));
  });
}
