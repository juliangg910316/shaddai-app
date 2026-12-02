import 'package:shaddai/features/booking/logic/bookable_catalog.dart';
import 'package:shaddai/features/booking/logic/booking_selection.dart';

/// Atajos de los tests para leer lo elegido (spec 014).
extension SelectionRefs on BookingSelection {
  /// Los servicios y combos elegidos, en orden.
  List<BookableRef> get refs => [for (final item in items) item.ref];

  /// Los adicionales marcados de todos los elementos.
  Set<String> get allAddonIds => {for (final item in items) ...item.addonIds};
}
