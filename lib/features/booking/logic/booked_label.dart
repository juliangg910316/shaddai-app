/// Lo reservado de un turno en una línea, sin Flutter ni Firebase (spec 014,
/// RF-11).
library;

import '../../../data/models/booked_service_model.dart';

/// Cada servicio o combo de [items], en su orden, en el idioma [language]:
/// el nombre y, con [addons], sus adicionales tras « · » y separados por
/// comas; los elementos, unidos con « + ». Sin elementos, texto vacío.
String bookedItemsLabel(
  List<BookedServiceModel> items,
  String language, {
  bool addons = true,
}) => [
  for (final item in items)
    [
      item.name.of(language),
      if (addons && item.addons.isNotEmpty)
        item.addons.map((addon) => addon.name.of(language)).join(', '),
    ].join(' · '),
].join(' + ');
