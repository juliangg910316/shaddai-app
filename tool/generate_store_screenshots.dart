// Genera las capturas de las fichas de las tiendas (spec 013, RF-18): la app
// real de Android/iOS con datos de ejemplo (la clienta ficticia de los tests,
// la lista de precios inicial de la landing y ningún dato de Firebase), en
// portugués y en español. No es un test de la suite (está fuera de test/); se
// ejecuta a mano cuando cambie la interfaz:
//
//   flutter test tool/generate_store_screenshots.dart
//
// Deja los PNG en build/store_screenshots/<tienda>/<idioma>/ (build/ no entra
// en git):
// - android: 1080×1920 (9:16), lo que pide Google Play para teléfonos;
// - ios: 1320×2868, el iPhone de 6,9" que pide la App Store.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shaddai/data/models/booked_service_model.dart';
import 'package:shaddai/data/models/price_list_model.dart';
import 'package:shaddai/features/booking/logic/bookable_catalog.dart';
import 'package:shaddai/features/booking/logic/free_slots.dart';
import 'package:shaddai/features/booking/presentation/booking_summary.dart';
import 'package:shaddai/features/booking/presentation/booking_view.dart';
import 'package:shaddai/features/booking/presentation/deposit_payment_dialog.dart';
import 'package:shaddai/features/booking/providers/booking_provider.dart';

import '../test/helpers/deposit_fixtures.dart';
import '../test/helpers/fake_booking.dart';
import '../test/helpers/fake_config.dart';
import '../test/helpers/fake_price_list.dart';
import '../test/helpers/fake_session.dart';
import '../test/helpers/pump_app.dart';
import '../test/helpers/pump_web_app.dart';

/// Un teléfono de las capturas: su tamaño en puntos, la escala hasta los
/// píxeles que pide la tienda y las barras del sistema.
class _Device {
  const _Device(this.name, this.size, this.scale, this.top, this.bottom);

  final String name;
  final Size size;
  final double scale;
  final double top;
  final double bottom;
}

const _devices = [
  _Device('android', Size(1080 / 2.625, 1920 / 2.625), 2.625, 24, 0),
  _Device('ios', Size(440, 956), 3, 62, 34),
];

/// El día y la hora elegidos en la reserva: miércoles 11/11/2026 a las 14:00
/// en Curitiba ("ahora" es el martes 10 a las 7:00, [bookingTestNow]).
final _day = DateTime.utc(2026, 11, 11);
final _slot = FreeSlot(
  start: DateTime.utc(2026, 11, 11, 14),
  coverageMinutes: 240,
);

/// El servicio de la lista inicial cuyo nombre en portugués contiene [text].
BookableRef _service(PriceListModel list, String text) {
  for (final category in list.categories) {
    for (final item in category.items) {
      if (item.name.pt.contains(text)) {
        return BookableRef(BookedKind.service, item.id);
      }
    }
  }
  throw StateError('No hay ningún servicio con «$text»');
}

/// Carga la fuente de los iconos de Material desde el SDK: los tests no la
/// tienen y pintan un cuadrado en lugar de cada icono. `flutter_tester` vive en
/// `bin/cache/artifacts/engine/<plataforma>/`, junto a `material_fonts/`.
Future<void> _loadIconFont() async {
  final artifacts = File(Platform.resolvedExecutable).parent.parent.parent;
  final font = File(
    '${artifacts.path}/material_fonts/MaterialIcons-Regular.otf',
  );
  final bytes = font.readAsBytesSync();
  await (FontLoader(
    'MaterialIcons',
  )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
}

/// Pinta una barra de estado sencilla (9:41, cobertura, wifi y batería) en la
/// franja de arriba de [image]. La franja toma el color de la pantalla justo
/// debajo, en el borde izquierdo (el fondo, o el velo de un diálogo), y el
/// texto es oscuro o claro según ese color.
Future<ui.Image> _withStatusBar(ui.Image image, _Device device) async {
  final scale = device.scale;
  final barHeight = device.top * scale;
  final pixels = (await image.toByteData())!;
  final offset = ((barHeight.ceil() + 2) * image.width + 2) * 4;
  final background = Color.fromARGB(
    255,
    pixels.getUint8(offset),
    pixels.getUint8(offset + 1),
    pixels.getUint8(offset + 2),
  );
  final color = background.computeLuminance() > 0.3
      ? const Color(0xFF201F18)
      : const Color(0xFFF5F1E8);

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawImage(image, Offset.zero, Paint());
  // El fondo de la barra, para que no se vea el contenido que pasa por debajo.
  canvas.drawRect(
    Rect.fromLTWH(0, 0, image.width.toDouble(), barHeight),
    Paint()..color = background,
  );
  final textSize = (device.name == 'ios' ? 17.0 : 14.0) * scale;
  final iconSize = (device.name == 'ios' ? 18.0 : 16.0) * scale;
  final side = (device.name == 'ios' ? 36.0 : 16.0) * scale;

  final time = TextPainter(
    text: TextSpan(
      text: '9:41',
      style: TextStyle(
        fontFamily: 'Inter',
        fontSize: textSize,
        fontWeight: FontWeight.w600,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  time.paint(canvas, Offset(side, (barHeight - time.height) / 2));

  var x = image.width - side;
  for (final icon in [
    Icons.battery_full,
    Icons.wifi,
    Icons.signal_cellular_alt,
  ]) {
    final painter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: 'MaterialIcons',
          fontSize: iconSize,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    x -= painter.width;
    painter.paint(canvas, Offset(x, (barHeight - painter.height) / 2));
    x -= 4 * scale;
  }
  return recorder.endRecording().toImage(image.width, image.height);
}

/// Guarda la pantalla entera, a la escala de [device], en [path].
Future<void> _capture(WidgetTester tester, _Device device, String path) async {
  // Las fotos de la landing y el sello se decodifican fuera del reloj falso
  // del test.
  await tester.runAsync(() async {
    for (final element in find.byType(Image).evaluate()) {
      await precacheImage((element.widget as Image).image, element);
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));

  await tester.runAsync(() async {
    final view = tester.binding.renderViews.first;
    final layer = view.debugLayer! as OffsetLayer;
    final screen = await layer.toImage(
      Offset.zero & view.size,
      pixelRatio: device.scale,
    );
    final image = await _withStatusBar(screen, device);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File(path)
      ..createSync(recursive: true)
      ..writeAsBytesSync(data!.buffer.asUint8List());
  });
}

void main() {
  for (final device in _devices) {
    for (final language in ['pt', 'es']) {
      final dir = 'build/store_screenshots/${device.name}/$language';

      Future<void> pump(
        WidgetTester tester,
        String location, {
        String theme = 'light',
        FakeBookingRepository? bookings,
      }) async {
        await pumpMobileApp(
          tester,
          location: location,
          user: testClient,
          stored: {'language': language, 'theme': theme},
          width: device.size.width,
          height: device.size.height,
          appointments: null,
          overrides: bookingScheduleOverrides(
            bookings: bookings ?? FakeBookingRepository(),
            config: FakeConfigRepository(payment: ready),
          ),
        );
        tester.view.padding = FakeViewPadding(
          top: device.top,
          bottom: device.bottom,
        );
        await settleWeb(tester);
      }

      group('${device.name} $language', () {
        setUpAll(_loadIconFont);

        testWidgets('01 inicio', (tester) async {
          await pump(tester, '/home');
          await _capture(tester, device, '$dir/01-inicio.png');
        });

        testWidgets('02 servicios', (tester) async {
          await pump(tester, '/services');
          await _capture(tester, device, '$dir/02-servicios.png');
        });

        testWidgets('03 reservar', (tester) async {
          await pump(tester, '/booking');
          final list = initialTestPriceList();
          final controller = appContainer(tester)
              .read(bookingSelectionProvider.notifier);
          controller
            ..toggleItem(_service(list, 'Esmaltação em gel · mãos'))
            ..toggleItem(_service(list, 'Pedicure tradicional'))
            ..selectDay(_day)
            ..selectSlot(_slot);
          await settleWeb(tester);
          // Baja hasta el resumen, con los servicios elegidos encima.
          // La lista es perezosa: el resumen solo existe cerca de la pantalla.
          await tester.scrollUntilVisible(
            find.byType(BookingSummary),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.ensureVisible(find.byType(BookingSummary));
          await settleWeb(tester);
          await _capture(tester, device, '$dir/03-reservar.png');
        });

        testWidgets('04 pago de la seña', (tester) async {
          await pump(tester, '/booking');
          final context = tester.element(find.byType(BookingView));
          showDepositPayment(context, DepositPaymentData.of(active()));
          await settleWeb(tester);
          expect(find.byType(DepositPaymentDialog), findsOneWidget);
          await _capture(tester, device, '$dir/04-pago.png');
        });

        testWidgets('05 perfil', (tester) async {
          await pump(
            tester,
            '/profile',
            bookings: FakeBookingRepository(mine: [active()]),
          );
          await _capture(tester, device, '$dir/05-perfil.png');
        });

        testWidgets('06 inicio oscuro', (tester) async {
          await pump(tester, '/home', theme: 'dark');
          await _capture(tester, device, '$dir/06-inicio-oscuro.png');
        });
      });
    }
  }
}
