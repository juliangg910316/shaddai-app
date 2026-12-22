// Genera web/og-image.png, la vista previa al compartir dshaddai.com (spec
// 013, RF-5): el sello y el nombre del salón sobre el crema de la marca, a
// 1200×630. No es un test de la suite (está fuera de test/); se ejecuta a
// mano cuando cambie la marca:
//
//   flutter test tool/generate_og_image.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/theme/brand_colors.dart';
import 'package:shaddai/core/widgets/brand_logo.dart';

const _size = Size(1200, 630);

void main() {
  testWidgets('genera web/og-image.png', (tester) async {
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
    final key = GlobalKey();
    final svg = await rootBundle.loadString(BrandLogo.asset);

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Container(
            width: _size.width,
            height: _size.height,
            color: colors.background,
            padding: const EdgeInsets.symmetric(horizontal: 96),
            child: Row(
              children: [
                SvgPicture.string(svg, width: 300, height: 300),
                const SizedBox(width: 72),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Studio Shaddai',
                        style: TextStyle(
                          fontFamily: 'Cormorant Garamond',
                          fontSize: 92,
                          fontWeight: FontWeight.w500,
                          height: 1.05,
                          color: colors.inkStrong,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text(
                        'Nail Designer · Curitiba',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 34,
                          fontWeight: FontWeight.w400,
                          letterSpacing: 1.5,
                          color: colors.inkStrong,
                        ),
                      ),
                      const SizedBox(height: 28),
                      Container(width: 120, height: 3, color: colors.accent),
                      const SizedBox(height: 28),
                      Text(
                        'Um tempo para você.',
                        // En Inter: al generar la imagen, Cormorant dibuja
                        // el acento de «ê» fuera de su sitio.
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 34,
                          fontWeight: FontWeight.w300,
                          color: colors.inkStrong,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await tester.pump();

    await tester.runAsync(() async {
      final boundary =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('web/og-image.png').writeAsBytesSync(data!.buffer.asUint8List());
    });
  });
}
