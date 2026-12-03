// La política de cancelación con el margen de edición como plazo (spec 014,
// RF-38, RF-38a, RF-38b). Sin Flutter ni Firebase: qué frases lleva y cómo
// se parte el margen; los textos los ponen las vistas desde los `.arb`.

/// Las frases de la lista de la política, en su orden.
enum PolicyLine {
  /// El horario se confirma con el pago de la seña.
  confirmed,

  /// Cancelar o cambiar con al menos {margen} de antelación.
  deadline,

  /// Con menos de {margen}, la seña puede retenerse.
  late,

  /// Dentro del plazo, se devuelve o se usa en otra reserva.
  refund,

  /// Se respetan las excepciones y los derechos legales.
  exceptional,
}

/// Las frases que se muestran: sin las dos del plazo si el margen es 0
/// (RF-38b).
List<PolicyLine> policyLines({required int marginMinutes}) => [
  PolicyLine.confirmed,
  if (marginMinutes > 0) ...[PolicyLine.deadline, PolicyLine.late],
  PolicyLine.refund,
  PolicyLine.exceptional,
];

/// El margen en horas y minutos (RF-38a): 90 → 1 h y 30 min; 1440 → 24 h.
({int hours, int minutes}) policyMargin(int marginMinutes) =>
    (hours: marginMinutes ~/ 60, minutes: marginMinutes % 60);
