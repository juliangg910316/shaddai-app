/// Lo reservado en un turno: una copia del servicio o combo y de sus
/// adicionales tal como estaban al reservar (spec 005, RF-27, RF-28; plan
/// § 2). No cambia aunque la admin edite o borre después la lista de precios.
///
/// La lectura es tolerante, como la de la lista de precios (constitución,
/// principio 5): un campo que falta toma su valor por defecto y un adicional
/// que no se puede leer se omite.
library;

import 'price_list_model.dart';

/// Si lo reservado es un servicio o un combo.
enum BookedKind {
  service,
  combo;

  /// Un valor desconocido o ausente se lee como servicio.
  static BookedKind fromName(Object? value) =>
      value == 'combo' ? combo : service;
}

/// Un precio válido en céntimos: un entero ≥ 0 (también guardado como
/// decimal sin parte fraccionaria).
int? _readCents(Object? value) {
  if (value is! num || value < 0 || value != value.roundToDouble()) return null;
  return value.toInt();
}

int _readDuration(Object? value) {
  if (value is num && value > 0 && value == value.roundToDouble()) {
    return value.toInt();
  }
  return defaultDurationMinutes;
}

String _readId(Object? value) => value is String ? value : '';

/// Un adicional reservado.
class BookedAddonModel {
  const BookedAddonModel({
    required this.id,
    required this.name,
    required this.priceCents,
  });

  final String id;
  final BilingualText name;
  final int priceCents;

  /// `null` si no tiene nombre en ningún idioma o un precio válido.
  static BookedAddonModel? fromMap(Object? data) {
    if (data is! Map) return null;
    final name = BilingualText.fromMap(data['name']);
    final priceCents = _readCents(data['priceCents']);
    if (name.isEmpty || priceCents == null) return null;
    return BookedAddonModel(
      id: _readId(data['id']),
      name: name,
      priceCents: priceCents,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name.toMap(),
    'priceCents': priceCents,
  };

  // Igualdad por valor, para saber si el turno cambió (spec 006, RF-12).
  @override
  bool operator ==(Object other) =>
      other is BookedAddonModel &&
      other.id == id &&
      _sameName(other.name, name) &&
      other.priceCents == priceCents;

  @override
  int get hashCode => Object.hash(id, name.es, name.pt, priceCents);
}

bool _sameName(BilingualText a, BilingualText b) =>
    a.es == b.es && a.pt == b.pt;

bool _sameAddons(List<BookedAddonModel> a, List<BookedAddonModel> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// El servicio o combo reservado, con sus adicionales.
class BookedServiceModel {
  const BookedServiceModel({
    required this.kind,
    required this.id,
    required this.name,
    required this.priceCents,
    this.priceFrom = false,
    required this.durationMinutes,
    this.addons = const [],
  });

  final BookedKind kind;

  /// Id en la lista de precios, solo como referencia.
  final String id;
  final BilingualText name;

  /// Precio en céntimos de real.
  final int priceCents;

  /// Precio "desde". Siempre `false` en un combo.
  final bool priceFrom;
  final int durationMinutes;

  /// Vacío en un combo.
  final List<BookedAddonModel> addons;

  /// El precio del servicio más el de sus adicionales.
  int get totalCents =>
      addons.fold(priceCents, (total, addon) => total + addon.priceCents);

  /// `null` si no es un mapa o no tiene nombre en ningún idioma. Los
  /// adicionales que no se pueden leer se omiten.
  static BookedServiceModel? fromMap(Object? data) {
    if (data is! Map) return null;
    final name = BilingualText.fromMap(data['name']);
    if (name.isEmpty) return null;

    final rawAddons = data['addons'];
    return BookedServiceModel(
      kind: BookedKind.fromName(data['kind']),
      id: _readId(data['id']),
      name: name,
      priceCents: _readCents(data['priceCents']) ?? 0,
      priceFrom: data['priceFrom'] == true,
      durationMinutes: _readDuration(data['durationMinutes']),
      addons: [
        if (rawAddons is List)
          for (final raw in rawAddons) ?BookedAddonModel.fromMap(raw),
      ],
    );
  }

  Map<String, dynamic> toMap() => {
    'kind': kind.name,
    'id': id,
    'name': name.toMap(),
    'priceCents': priceCents,
    'priceFrom': priceFrom,
    'durationMinutes': durationMinutes,
    'addons': [for (final addon in addons) addon.toMap()],
  };

  // Igualdad por valor, para saber si el turno cambió (spec 006, RF-12).
  @override
  bool operator ==(Object other) =>
      other is BookedServiceModel &&
      other.kind == kind &&
      other.id == id &&
      _sameName(other.name, name) &&
      other.priceCents == priceCents &&
      other.priceFrom == priceFrom &&
      other.durationMinutes == durationMinutes &&
      _sameAddons(other.addons, addons);

  @override
  int get hashCode => Object.hash(
    kind,
    id,
    name.es,
    name.pt,
    priceCents,
    priceFrom,
    durationMinutes,
    Object.hashAll(addons),
  );
}

/// Si [a] y [b] tienen los mismos elementos, en el mismo orden y por valor
/// (spec 014, RF-10): para saber si lo reservado de un turno cambió.
bool sameBookedItems(List<BookedServiceModel> a, List<BookedServiceModel> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Lo reservado de un turno (spec 014, RF-10): la lista `bookedItems`; sin
/// ella (o si no es una lista), el `booked` antiguo como lista de uno; sin
/// nada, vacía (turnos anteriores a la spec 005). Lo que no se puede leer se
/// omite.
List<BookedServiceModel> readBookedItems(Map<String, dynamic> data) {
  final items = data['bookedItems'];
  if (items is List) {
    return [for (final raw in items) ?BookedServiceModel.fromMap(raw)];
  }
  return [?BookedServiceModel.fromMap(data['booked'])];
}
