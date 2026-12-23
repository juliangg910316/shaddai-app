// Genera los PNG de origen de los iconos de la app (spec 013, RF-6, plan
// D-7): el sello en el verde de la marca sobre blanco (2026-12-03). Después,
// `dart run flutter_launcher_icons` crea con ellos los iconos de Android,
// iOS y Web. También genera las imágenes del splash: en iOS, el sello verde
// (claro) y el dorado (oscuro) sin fondo, a 1x, 2x y 3x; en Android, el
// sello dorado del modo oscuro. No es un test de la suite (está fuera de test/); se
// ejecuta a mano cuando cambie la marca:
//
//   flutter test tool/generate_app_icon.dart
//   dart run flutter_launcher_icons
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/core/theme/brand_colors.dart';
import 'package:shaddai/core/widgets/brand_logo.dart';

const _side = 1024.0;

/// El fondo del icono y del splash.
const _white = Color(0xFFFFFFFF);

/// El lado del sello en el splash de iOS, en puntos.
const _launchSide = 200.0;

void main() {
  const colors = BrandColors.light;

  Future<void> render(
    WidgetTester tester, {
    required String path,
    required Color? background,
    required double sealSide,
    double side = _side,
    Color? seal,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = Size(side, side);
    addTearDown(tester.view.reset);

    final key = GlobalKey();
    final svg = await rootBundle.loadString(BrandLogo.asset);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: Container(
            width: side,
            height: side,
            color: background,
            alignment: Alignment.center,
            child: SvgPicture.string(
              svg,
              width: sealSide,
              height: sealSide,
              colorFilter: ColorFilter.mode(
                seal ?? colors.brand,
                BlendMode.srcIn,
              ),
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
    // iOS, Web y el icono clásico de Android: el fondo blanco entero.
    await render(
      tester,
      path: 'assets/icon/app_icon.png',
      background: _white,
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
    // El splash de iOS: el sello sin fondo, verde en claro y dorado en
    // oscuro; el fondo lo pone LaunchScreen.storyboard.
    for (final (scale, suffix) in [(1, ''), (2, '@2x'), (3, '@3x')]) {
      for (final (name, seal) in [
        ('LaunchImage', colors.brand),
        ('LaunchImageDark', BrandColors.dark.accent),
      ]) {
        await render(
          tester,
          path:
              'ios/Runner/Assets.xcassets/LaunchImage.imageset/'
              '$name$suffix.png',
          background: null,
          side: _launchSide * scale,
          sealSide: _launchSide * scale,
          seal: seal,
        );
      }
    }
    // El splash oscuro de Android: el icono del sistema mide 288 dp y su
    // contenido cabe en un círculo de 192 dp; a xxxhdpi (4x), 1152 px con
    // el sello de 768 px.
    await render(
      tester,
      path: 'android/app/src/main/res/drawable-xxxhdpi/splash_icon_dark.png',
      background: null,
      side: 1152,
      sealSide: 768,
      seal: BrandColors.dark.accent,
    );
  });
}
