/// Quién puede borrar su cuenta y la palabra de confirmación (spec 009,
/// RF-31, RF-32, RF-40; plan D-11). Sin Flutter ni Firebase.
library;

/// Qué ve la persona en "Tu cuenta".
enum AccountDeletionAccess {
  /// La admin: nada (RF-31).
  hidden,

  /// Bloqueada: el aviso de hablar con el salón (RF-40).
  blocked,

  /// "Eliminar mi cuenta".
  allowed,
}

AccountDeletionAccess accountDeletionAccess({
  required String role,
  required bool isBlocked,
}) {
  if (role == 'admin') return AccountDeletionAccess.hidden;
  if (isBlocked) return AccountDeletionAccess.blocked;
  return AccountDeletionAccess.allowed;
}

/// Si [typed] es la palabra de confirmación [word] del idioma activo, sin
/// distinguir mayúsculas ni espacios a los lados (RF-32, D-11).
bool deletionWordMatches(String typed, String word) =>
    typed.trim().toUpperCase() == word.trim().toUpperCase();

/// Qué se hace con el acceso de Apple al borrar la cuenta (spec 013, RF-25;
/// plan D-6, cambio del 2026-11-26).
enum AppleAccessOnDeletion {
  /// No es una cuenta de Apple: como en la spec 009.
  none,

  /// En la app de iOS: volver a entrar con Apple y retirar el acceso antes
  /// de borrar.
  revoke,

  /// En Android o la web, donde Firebase no lo permite: borrar igual y
  /// explicar cómo quitarlo en appleid.apple.com.
  explain,
}

AppleAccessOnDeletion appleAccessOnDeletion({
  required bool appleAccount,
  required bool iosApp,
}) {
  if (!appleAccount) return AppleAccessOnDeletion.none;
  return iosApp ? AppleAccessOnDeletion.revoke : AppleAccessOnDeletion.explain;
}
