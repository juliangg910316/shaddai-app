// Reglas puras de los informes de errores (spec 015, plan § 3). Sin
// Flutter ni Firebase: el informador de Crashlytics y los controladores
// las usan, y se prueban sin nada de la plataforma.

import '../../data/repositories/agenda_rejection.dart';

/// Si los errores se envían a Crashlytics: solo en Android/iOS y en modo
/// publicación (RF-11, RF-14). En Web, en desarrollo y en los tests quedan
/// en el registro de la consola.
bool reportsToCrashlytics({required bool isWeb, required bool isRelease}) =>
    !isWeb && isRelease;

/// La pantalla que se anota en el informe: el patrón de la ruta, sin la
/// consulta (RF-9). Nunca lleva `?next=` ni otros datos (RF-10). Sin ruta,
/// la raíz.
String screenOf(String? fullPath) {
  if (fullPath == null || fullPath.isEmpty) return '/';
  final path = fullPath.split('?').first;
  return path.isEmpty ? '/' : path;
}

/// El rol que se anota: `admin`, `cliente` para cualquier otra persona con
/// sesión, o `null` sin sesión (RF-7).
String? roleOf(String? role) {
  if (role == null) return null;
  return role == 'admin' ? 'admin' : 'cliente';
}

/// El texto del error que se envía (RF-10).
///
/// Los errores externos (Firebase, la plataforma, Google) pueden llevar en
/// su mensaje datos de la persona: solo se envían su tipo y su código. Los
/// de Dart y de la app llevan su mensaje, porque lo escribe el código.
String reportedMessage({
  required String type,
  String? code,
  String? message,
  required bool external,
}) => external ? '$type($code)' : '$type: $message';

/// Si un rechazo de la agenda es un fallo que se registra: solo `failed`.
/// Los demás son respuestas del negocio (hora ocupada, fuera del margen…),
/// no errores (RF-4).
bool isUnexpectedAgendaRejection(AgendaRejection rejection) =>
    rejection == AgendaRejection.failed;

/// Si el error de un provider se registra: una `Exception` o un `Error`.
/// Los fallos propios de la app (`AuthFailure`, `AgendaRejection`,
/// `AccountDeletionFailure`) son enums y no se registran (RF-4).
bool isReportableProviderError(Object error) =>
    error is Exception || error is Error;
