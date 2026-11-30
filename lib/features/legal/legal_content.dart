/// Datos de las páginas legales que no se traducen (spec 013, RF-13, RF-14).
/// Los dio la autora el 2026-11-26; si cambian, cambia también
/// [lastUpdated].
abstract final class LegalContent {
  /// Razón social, como figura en el CNPJ (MEI).
  static const companyName = '60.450.826 Beidis Beatriz Viera Figueredo';

  static const cnpj = '60.450.826/0001-84';

  /// Correo para la privacidad y el borrado de la cuenta.
  static const email = 'beidisvierafdo@gmail.com';

  /// WhatsApp para la privacidad y el borrado: el del salón.
  static const whatsappDisplay = '(41) 98771-6330';

  /// Fecha de la versión publicada de las dos páginas.
  static final lastUpdated = DateTime(2026, 11, 26);
}
