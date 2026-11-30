/// La versión mínima de la app (spec 013, RF-9 a RF-12; plan § 3, D-1).
/// Funciones puras, sin Flutter ni Firebase.
library;

/// La versión mínima guardada en `settings/app.minBuild`: un entero de 1 o
/// más. Cualquier otra cosa es "sin mínima" (RF-10).
int? parseMinBuild(Object? raw) => raw is int && raw >= 1 ? raw : null;

/// Si la app [installed] tiene que actualizarse antes de usarse: solo en
/// Android/iOS (RF-12) y si es más antigua que [minBuild] (RF-9, RF-11).
bool mustUpdate({
  required int installed,
  required int? minBuild,
  required bool isWeb,
}) => !isWeb && minBuild != null && installed < minBuild;
