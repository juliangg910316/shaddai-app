import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../core/platform/platform_provider.dart';
import '../../../core/theme/brand_colors.dart';

/// Mapa del salón que muestra la app: en Inicio de Android/iOS (spec 003) y
/// en el contacto de la landing web (spec 013, RF-4). Los tests lo
/// sustituyen: la vista de Google Maps no se pinta en ellos.
final salonMapProvider = Provider<Widget>(
  (ref) => GoogleMapContainer(web: ref.watch(isWebProvider)),
);

/// Cómo se comporta el mapa (spec 013, RF-4). En la web, la rueda del ratón
/// desplaza la página y no el mapa (para acercarlo, Ctrl + rueda), y no se
/// pide la ubicación de quien visita la landing.
({bool myLocation, WebGestureHandling? gestures}) salonMapBehaviour({
  required bool web,
}) => web
    ? (myLocation: false, gestures: WebGestureHandling.cooperative)
    : (myLocation: true, gestures: null);

/// Mapa del salón. El mapa en sí es una *excepción de color* de la spec 001:
/// se ve claro también en el tema oscuro. Solo su borde sigue el tema.
class GoogleMapContainer extends StatelessWidget {
  const GoogleMapContainer({super.key, this.web = false});

  /// Si se muestra en la web ([salonMapBehaviour]).
  final bool web;

  /// Alto fijo: el mapa va dentro del scroll del contacto de Inicio
  /// (spec 003, D-7).
  static const height = 220.0;

  @override
  Widget build(BuildContext context) {
    final behaviour = salonMapBehaviour(web: web);
    return Container(
      padding: const EdgeInsets.all(8),
      height: height,
      decoration: BoxDecoration(
        border: Border.all(color: context.brand.hairlineStrong, width: 1),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(10),
          bottomRight: Radius.circular(10),
          topLeft: Radius.circular(10),
        ),
      ),
      child: GoogleMap(
        key: ValueKey('google_map_widget'),
        initialCameraPosition: CameraPosition(
          target: LatLng(-25.4380063, -49.219404),
          zoom: 16,
        ),
        myLocationEnabled: behaviour.myLocation,
        webGestureHandling: behaviour.gestures,
        myLocationButtonEnabled: false,
        mapType: MapType.normal,
        markers: {
          Marker(
            markerId: const MarkerId('selected'),
            position: LatLng(-25.4380063, -49.219404),
            icon: BitmapDescriptor.defaultMarker,
            consumeTapEvents: true,
          ),
        },
      ),
    );
  }
}
