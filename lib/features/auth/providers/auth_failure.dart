/// Por qué no se pudo iniciar sesión (RF-22).
///
/// El controlador emite este valor, nunca un texto: la vista lo traduce con
/// los `.arb` al idioma activo, y el detalle técnico solo va al log.
enum AuthFailure {
  /// La administradora bloqueó a la clienta.
  blocked,

  /// La persona cerró el diálogo de Google o de Apple sin elegir cuenta. No
  /// se muestra ningún mensaje.
  cancelled,

  /// Entró con Apple y ese correo ya tiene una cuenta con Google: se le pide
  /// que entre con Google, sin crear otra cuenta (spec 013, RF-24).
  useGoogle,

  /// Cualquier otro error de un servicio externo.
  unknown,
}
