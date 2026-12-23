// Genera la imagen destacada de Google Play (spec 013, RF-18): 1024×500, el
// sello verde y el nombre del salón sobre el crema de la marca, con la foto de
// Beidis a la derecha, en portugués y en español. No es un test de la suite
// (está fuera de test/); se ejecuta a mano cuando cambie la marca:
//
//   flutter test tool/generate_feature_graphic.dart
//
// Deja build/store_screenshots/android/<idioma>/feature-graphic.png. Play no
// acepta PNG con transparencia: se guarda en RGB, sin canal alfa.
import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/theme/brand_colors.dart';
import 'package:shaddai/core/widgets/brand_logo.dart';

const _size = Size(1024, 500);
const _photo = 'assets/images/landing/profile.jpeg';

/// Los textos de cada idioma: la frase de la marca y la línea de debajo.
const _texts = {
  'pt': ('Um tempo para você.', 'Nail Designer · Curitiba'),
  'es': ('Un tiempo para ti.', 'Nail Designer · Curitiba'),
};

void main() {
  testWidgets('genera la imagen destacada de Google Play', (tester) async {
    for (final (family, asset) in [
      ('Inter', 'assets/fonts/Inter-Variable.ttf'),
      ('Cormorant Garamond', 'assets/fonts/CormorantGaramond-Variable.ttf'),
    ]) {
      await (FontLoader(family)..addFont(rootBundle.load(asset))).load();
    }
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = _size;
    addTearDown(tester.view.reset);

    const colors = BrandColors.light;
    final svg = await rootBundle.loadString(BrandLogo.asset);

    // Las dos imágenes en un solo test: en un segundo test, el SVG ya
    // cacheado deja colgado el renderizado (igual que en generate_app_icon).
    for (final MapEntry(key: language, value: (script, line))
        in _texts.entries) {
      final key = GlobalKey();
      await tester.pumpWidget(
        Directionality(
          textDirection: TextDirection.ltr,
          child: RepaintBoundary(
            key: key,
            child: Container(
              width: _size.width,
              height: _size.height,
              color: colors.background,
              child: Row(
                children: [
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 56),
                      child: Row(
                        children: [
                          SvgPicture.string(
                            svg,
                            width: 170,
                            height: 170,
                            colorFilter: ColorFilter.mode(
                              colors.brand,
                              BlendMode.srcIn,
                            ),
                          ),
                          const SizedBox(width: 36),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Studio\nShaddai',
                                  style: TextStyle(
                                    fontFamily: 'Cormorant Garamond',
                                    fontSize: 64,
                                    fontWeight: FontWeight.w500,
                                    height: 1.0,
                                    color: colors.inkStrong,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                Container(
                                  width: 72,
                                  height: 2,
                                  color: colors.accent,
                                ),
                                const SizedBox(height: 18),
                                Text(
                                  script,
                                  style: TextStyle(
                                    fontFamily: 'Cormorant Garamond',
                                    fontSize: 30,
                                    fontStyle: FontStyle.italic,
                                    color: colors.accentText,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  line,
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 17,
                                    letterSpacing: 1.2,
                                    color: colors.inkMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 400,
                    height: _size.height,
                    child: Image.asset(
                      _photo,
                      fit: BoxFit.cover,
                      alignment: const Alignment(0, -0.35),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      // La foto y el SVG se decodifican fuera del reloj falso del test.
      await tester.runAsync(() async {
        await precacheImage(
          const AssetImage(_photo),
          tester.element(find.byType(Image)),
        );
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pump();

      await tester.runAsync(() async {
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await boundary.toImage();
        final rgba = await image.toByteData();
        File('build/store_screenshots/android/$language/feature-graphic.png')
          ..createSync(recursive: true)
          ..writeAsBytesSync(_rgbPng(rgba!, image.width, image.height));
      });
    }
  });
}

/// Un PNG RGB de 8 bits (tipo de color 2, sin alfa) con los píxeles [rgba].
Uint8List _rgbPng(ByteData rgba, int width, int height) {
  final raw = BytesBuilder();
  for (var y = 0; y < height; y++) {
    raw.addByte(0); // Sin filtro en la fila.
    for (var x = 0; x < width; x++) {
      final i = (y * width + x) * 4;
      raw
        ..addByte(rgba.getUint8(i))
        ..addByte(rgba.getUint8(i + 1))
        ..addByte(rgba.getUint8(i + 2));
    }
  }
  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // Bits por canal.
    ..setUint8(9, 2); // RGB.
  return (BytesBuilder()
        ..add(const [137, 80, 78, 71, 13, 10, 26, 10])
        ..add(_chunk('IHDR', header.buffer.asUint8List()))
        ..add(_chunk('IDAT', ZLibEncoder().convert(raw.takeBytes())))
        ..add(_chunk('IEND', const [])))
      .takeBytes();
}

/// Un bloque PNG: longitud, tipo, datos y CRC-32 del tipo y los datos.
List<int> _chunk(String type, List<int> data) {
  final body = [...type.codeUnits, ...data];
  final length = ByteData(4)..setUint32(0, data.length);
  final crc = ByteData(4)..setUint32(0, _crc32(body));
  return [...length.buffer.asUint8List(), ...body, ...crc.buffer.asUint8List()];
}

int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var k = 0; k < 8; k++) {
      crc = (crc & 1) != 0 ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}
