/// La seña de un turno (`appointments/{id}.deposit`, spec 014, plan § 2.1,
/// D-8). Solo la escribe el servidor.
class DepositModel {
  /// El porcentaje usado al reservar; las ediciones lo reutilizan (RF-24).
  final int percent;

  /// La seña total pedida hasta ahora, en céntimos (RF-34, RF-35).
  final int cents;

  /// Lo que pide el último cobro: la seña entera al reservar, la diferencia
  /// tras una edición que la sube (RF-19, RF-22).
  final int dueCents;

  const DepositModel({
    required this.percent,
    required this.cents,
    required this.dueCents,
  });

  /// `null` si no es un mapa con los tres enteros ≥ 0 y el porcentaje ≤ 100:
  /// el turno se lee como sin seña.
  static DepositModel? fromMap(Object? data) {
    if (data is! Map) return null;
    final percent = data['percent'];
    final cents = data['cents'];
    final dueCents = data['dueCents'];
    if (percent is! int || cents is! int || dueCents is! int) return null;
    if (percent < 0 || percent > 100 || cents < 0 || dueCents < 0) return null;
    return DepositModel(percent: percent, cents: cents, dueCents: dueCents);
  }

  Map<String, dynamic> toMap() => {
    'percent': percent,
    'cents': cents,
    'dueCents': dueCents,
  };

  @override
  bool operator ==(Object other) =>
      other is DepositModel &&
      other.percent == percent &&
      other.cents == cents &&
      other.dueCents == dueCents;

  @override
  int get hashCode => Object.hash(percent, cents, dueCents);

  @override
  String toString() =>
      'DepositModel(percent: $percent, cents: $cents, dueCents: $dueCents)';
}
