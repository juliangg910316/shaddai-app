// Genera los PNG de origen de los iconos de la app (spec 013, RF-6, plan
// D-7): el sello dorado de la marca sobre su verde. Después,
// `dart run flutter_launcher_icons` crea con ellos los iconos de Android,
// iOS y Web. No es un test de la suite (está fuera de test/); se ejecuta a
// mano cuando cambie la marca:
//
//   flutter test tool/generate_app_icon.dart
//   dart run flutter_launcher_icons
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/theme/brand_colors.dart';
import 'package:shaddai/core/widgets/brand_logo.dart';

const _side = 1024.0;

void main() {
  const colors = BrandColors.light;

  Future<void> render(
    WidgetTester tester, {
    required String path,
    required Color? background,
    required double sealSide,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(_side, _side);
    addTearDown(tester.view.reset);

    final key = GlobalKey();
    final svg = await rootBundle.loadString(BrandLogo.asset);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Container(
            width: _side,
            height: _side,
            color: background,
            alignment: Alignment.center,
            child: SvgPicture.string(
              svg,
              width: sealSide,
              height: sealSide,
              colorFilter: ColorFilter.mode(colors.onBrand, BlendMode.srcIn),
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
      File(path)
        ..createSync(recursive: true)
        ..writeAsBytesSync(data!.buffer.asUint8List());
    });
  }

  // Las dos imágenes en un solo test: en un segundo test, el SVG ya
  // cacheado deja colgado el renderizado.
  testWidgets('genera los PNG de origen de los iconos', (tester) async {
    // iOS, Web y el icono clásico de Android: el fondo verde entero.
    await render(
      tester,
      path: 'assets/icon/app_icon.png',
      background: colors.brand,
      sealSide: 720,
    );
    // Android adaptativo: el sello sin fondo y casi a todo el lado, porque
    // la herramienta deja un margen del 16 % y así el círculo cabe justo en
    // la zona segura (66/108 del lado); el fondo lo pone el sistema.
    await render(
      tester,
      path: 'assets/icon/app_icon_foreground.png',
      background: null,
      sealSide: 1000,
    );
  });
}
