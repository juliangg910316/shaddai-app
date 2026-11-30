import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shaddai/core/platform/platform_provider.dart';
import 'package:shaddai/features/home/presentation/google_map_container.dart';
import 'package:shaddai/features/landing/presentation/sections/contact_section.dart';

import '../../helpers/pump_web_app.dart';

/// El mapa del salón en la web (spec 013, RF-4; plan § 2, D-8): en el
/// contacto de la landing, como en Inicio de Android/iOS (spec 003).
void main() {
  final mapInContact = find.descendant(
    of: find.byType(ContactSection),
    matching: find.byKey(const Key('salon-map')),
  );

  for (final (width, layout) in [(1280.0, 'ancha'), (600.0, 'estrecha')]) {
    testWidgets('la landing $layout muestra el mapa en el contacto (RF-4)', (
      tester,
    ) async {
      await pumpWebApp(tester, width: width);
      await tester.scrollUntilVisible(
        mapInContact,
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(mapInContact, findsOneWidget);
      expect(
        find.bySemanticsLabel('Mapa con la ubicación del estudio'),
        findsOneWidget,
      );
    });
  }

  test('en la web, la rueda del ratón mueve la página y no pide la '
      'ubicación de quien la visita', () {
    final web = salonMapBehaviour(web: true);
    expect(web.gestures, WebGestureHandling.cooperative);
    expect(web.myLocation, isFalse);
  });

  test('en Android/iOS, como hasta ahora', () {
    final mobile = salonMapBehaviour(web: false);
    expect(mobile.gestures, isNull);
    expect(mobile.myLocation, isTrue);
  });

  test('el proveedor del mapa le dice si es la web', () {
    for (final web in [true, false]) {
      final container = ProviderContainer(
        overrides: [isWebProvider.overrideWithValue(web)],
      );
      addTearDown(container.dispose);
      final map = container.read(salonMapProvider) as GoogleMapContainer;
      expect(map.web, web);
    }
  });
}
