# Tareas 015 — Informes de errores (Crashlytics)
Estado: aprobada

Spec: `spec.md` (aprobada). Plan: `plan.md` (aprobado el 2026-12-08). Cada tarea: tests primero (rojo), código (verde), `dart format lib test tool` sin cambios, `flutter analyze` sin avisos y `flutter test` en verde.

- [x] **T1. Dependencia y configuración nativa.** RF-1, RF-6 (plan § 0 A-1, A-2; § 2 «Plataformas»)
  - `flutter pub add firebase_crashlytics:6.1.0`. Android: el plugin `com.google.firebase.crashlytics` (3.0.x) en `settings.gradle.kts` y `app/build.gradle.kts`. iOS: la fase «Crashlytics dSYM» en `project.pbxproj` con el guion de Swift Package Manager del ejemplo del plugin y sus archivos de entrada.
  - Tests: ninguno nuevo (no hay comportamiento). La suite entera sigue en verde.
  - Hecho cuando: `flutter build appbundle --release` y `flutter build ios --release --no-codesign` compilan; la fase aparece en Xcode después de «Embed Frameworks»; `firebase_crashlytics` no cambia la versión de ningún otro plugin de Firebase en `pubspec.lock`.
  - Hecha (2026-12-08): `firebase_crashlytics` 6.1.0 (el `pubspec.lock` solo añade este paquete y su interfaz); plugin de Gradle **3.0.8** (compila con AGP 9.0.1); fase «Crashlytics dSYM» al final de las del target Runner (tras «Embed Frameworks»), con el guion de SPM: busca `firebase-ios-sdk/Crashlytics/run` en `SourcePackages` de Xcode o en `build/ios/SourcePackages`, y falla la compilación si no lo encuentra.

- [x] **T2. Lógica pura.** RF-4, RF-7, RF-9, RF-10, RF-11, RF-14 (plan § 3)
  - Tests: `test/core/errors/error_reporting_logic_test.dart`:
    - `reportsToCrashlytics`: solo `isWeb: false, isRelease: true` da `true`;
    - `screenOf`: el patrón sin consulta (`/capture_phone?next=/booking` → `/capture_phone`), `null` o vacío → `/`;
    - `roleOf`: `admin` → `'admin'`, `cliente` u otro → `'cliente'`, sin sesión → `null`;
    - `reportedMessage`: un error externo da `Tipo(código)` sin el mensaje; uno de Dart, `Tipo: mensaje`;
    - `isUnexpectedAgendaRejection`: solo `failed`, recorriendo todos los valores del enum;
    - `isReportableProviderError`: una `Exception` o un `Error` sí; cada valor de `AuthFailure`, `AgendaRejection` y `AccountDeletionFailure`, no.
  - Hecho cuando: `lib/core/errors/error_reporting_logic.dart` sin imports de Flutter ni Firebase y los tests en verde.
  - Hecha (2026-12-09): 30 tests, uno de ellos comprueba que el archivo no importa Flutter ni Firebase. El enum `AgendaRejection` pasa a `lib/data/repositories/agenda_rejection.dart` (sin imports), y `agenda_functions.dart` lo reexporta: ningún otro import cambia.

- [x] **T3. El informador y su provider.** RF-5, RF-10, RF-11, RF-14, RNF-2, RNF-3 (plan § 2 `lib/data/error_reporter.dart`, `errorReporterProvider`)
  - `ErrorReporter`, `DebugErrorReporter`, `CrashlyticsErrorReporter` (con `reportedMessage`, claves `kind`, `reason`, `role` y `screen`, y cada llamada en `try/catch`), `ReportedError`. `errorReporterProvider` en `lib/core/errors/error_reporting.dart`.
  - Fake: `test/helpers/fake_error_reporter.dart`. `pumpApp`, `pumpWebApp` y `pumpMobileApp` lo inyectan por defecto, con el parámetro `errorReporter:`.
  - Tests:
    - el `errorReporterProvider` por defecto es un `DebugErrorReporter`;
    - `DebugErrorReporter.record` no lanza;
    - los tres pump exponen el fake inyectado.
  - Hecho cuando: ningún test crea `CrashlyticsErrorReporter`; `grep firebase_crashlytics lib/` solo da `lib/data/error_reporter.dart` y `main.dart`.
  - Hecha (2026-12-09): 13 tests. El paso de un error a su texto es `reportedErrorOf` (en `error_reporter.dart`, con tests: Firebase, plataforma y Google solo con tipo y código). Los errores de Flutter van por `recordError` con el error saneado, no por `recordFlutterError` de Crashlytics, que mandaría el original. Cada llamada a Crashlytics va en `_safely` (síncrono y asíncrono). `main.dart` aún no lo usa (T4).

- [x] **T4. Errores no controlados, streams que fallan y `main`.** RF-2, RF-3, RF-11 (plan § 2 `installErrorHandlers`, `ErrorReportingObserver`, `main.dart`; § 4.1; D-3, D-4, D-5)
  - Tests:
    - `test/core/errors/error_handlers_test.dart`, que restaura los manejadores al terminar:
      - `installErrorHandlers(fake)`, luego `FlutterError.reportError(...)` → un `recordFlutterError`;
      - `PlatformDispatcher.instance.onError!(e, st)` → `record(uncaught: true)` y devuelve `true`.
    - `error_reporting_observer_test.dart`:
      - un `StreamProvider` que emite un `StateError`, escuchado y reconstruido varias veces → un solo registro con `provider:<nombre>`;
      - un provider en `AsyncError(AuthFailure.cancelled)` → ninguno.
  - `main.dart`: elige el informador con `reportsToCrashlytics(isWeb: kIsWeb, isRelease: kReleaseMode)`, activa o desactiva la recogida, instala los manejadores, y pasa el informador a `ProviderScope` (`overrides`, `observers`) y a `PreferencesRepository`/`PushRepository`.
  - Hecho cuando: los tests en verde y `flutter run` (desarrollo) muestra los errores en la consola como antes.
  - Hecha (2026-12-09): 6 tests. `startErrorReporter` (en `lib/data/error_reporter.dart`, porque toca Firebase) activa la recogida solo en Android/iOS en publicación, la desactiva en desarrollo y, si Crashlytics falla, deja el de la consola. El motivo del observador es `provider:<name>` o, sin nombre, el tipo del provider (los de la app no tienen `name`). Pasar el informador a `PreferencesRepository`/`PushRepository` en `main.dart` queda para T6, que añade ese parámetro. Falta comprobar a mano con `flutter run` que los errores se ven en la consola.

- [x] **T5. Cuenta, rol y pantalla.** RF-7, RF-8, RF-9, RNF-1 (plan § 2 `ErrorContextSync`, § 4.3, D-6)
  - Tests: `test/core/errors/error_context_sync_test.dart` con `pumpMobileApp` y el fake:
    - con una clienta → `setAccount(uid, 'cliente')`; con la admin → `'admin'`; al cerrar la sesión → `setAccount(null, null)`;
    - abrir `/booking` → `setScreen('/booking')`; la edición de la admin de un turno → `'/admin/appointments/:id/edit'`, sin el id; `/capture_phone?next=…` → `'/capture_phone'`;
    - en Web (`pumpWebApp`), igual;
    - la pantalla se ve igual con `ErrorContextSync` que sin él (mismos widgets visibles).
  - Hecho cuando: `ErrorContextSync` en el `builder` de `MaterialApp.router`, por fuera de `AppUpdateGate`, y los tests en verde.
  - Hecha (2026-12-09): 11 tests. go_router deja fuera de `fullPath` las páginas abiertas con `push` (`ImperativeRouteMatch`): para la edición de la admin en Android/iOS se toma el `fullPath` de esa página. La pantalla solo se anota cuando cambia; la cuenta, cuando `currentUserProvider` tiene valor (no mientras carga ni con error).

- [x] **T6. Errores controlados en `lib/data/`.** RF-3, RF-4, RF-10 (plan § 2 repositorios, § 4.2, § 4.4 primeras filas)
  - `AgendaFunctions`, `AccountRepository`, `AuthRepository`, `PushRepository` y `PreferencesRepository` reciben `ErrorReporter` (opcional, `DebugErrorReporter` por defecto). `agendaFunctionsProvider`, `accountRepositoryProvider` y `authRepositoryProvider` les pasan `ref.watch(errorReporterProvider)`.
  - Tests, en los tests de cada repositorio (con su doble de Firebase o de `SharedPreferences`):
    - `AgendaFunctions` con una respuesta `failed` o un error que no es `HttpsError` → un registro; con `slotTaken`, `outsideMargin`, `blocked`, `changed` y `conflicts` → ninguno;
    - `AccountRepository` con `failed` → registra; con `blocked` o `notAllowed` → no;
    - `AuthRepository` con un error de Google → registra; con la cancelación → no;
    - `PushRepository` y `PreferencesRepository` con el almacenamiento fallando → registran.
  - Hecho cuando: los tests en verde y no queda en esos archivos ningún `debugPrint` de un error que no pase por el informador.
  - Hecha (2026-12-09): 16 tests (uno nuevo, `test/data/auth_repository_test.dart`, con un `GoogleSignIn` falso). Los rechazos del negocio de la agenda que la tarea nombraba `outsideMargin` no existen en el enum: se prueban `slotTaken`, `notEditable`, `blocked`, `changed` y `conflicts`, y además `notAllowed` e `invalid`, que tampoco se registran. Los `debugPrint` que quedan son de lo que no se registra: rechazos, la cancelación de Google y `deadline-exceeded`, que sale como `TimeoutException` hacia el controlador (T7). `pushRepositoryProvider` también recibe el informador, y `main.dart` lo pasa a `PreferencesRepository` y `PushRepository` (lo que quedó de T4).

- [x] **T7. Errores controlados de la clienta, la sesión y `core/`.** RF-3, RF-4 (§ 4.4: `auth_provider`, los cinco de `booking/providers`, `whatsapp_change_provider`, `account_deletion_provider`, `app_update_provider`, `external_links`)
  - Tests, en los tests de cada controlador, con el repositorio falso fallando (`saveError`, `updateError`…) y el fake inyectado:
    - un registro con el motivo de ese sitio;
    - `AuthController` con `AuthFailure.cancelled`/`useGoogle` → ninguno; retirar Apple cancelado → ninguno;
    - un enlace que no abre sin excepción → ninguno.
  - Hecho cuando: los tests en verde; los `catch` llevan `(error, stack)`.
  - Hecha (2026-12-09): 13 tests en `test/features/errors/caught_errors_test.dart` (sesión, WhatsApp, Apple al borrar, versión mínima, enlaces: sus tests están repartidos y montados de formas distintas, así que van juntos con `ProviderContainer`) y comprobaciones en los cinco tests de reservas (su `ProviderContainer` lleva el fake). `AuthController` y `externalLinkLauncher` reciben `errorReporter:`. El motivo del enlace no lleva la dirección (puede llevar un WhatsApp, RF-10). Solo queda el `debugPrint` de un enlace que no abre sin excepción (RF-4).

- [x] **T8. Errores controlados de la admin.** RF-3 (§ 4.4: `admin_provider`, `admin_clients_provider`, `admin_appointment_actions_provider`, `admin_closures_provider`, `admin_services_provider`, `admin_push_provider`, `admin_settings_view`)
  - Tests: en los tests de cada controlador, un fallo de su repositorio → un registro con su motivo; un cierre que choca con turnos (`conflicts`) → ninguno.
  - Hecho cuando: los tests en verde; `grep -rn "debugPrint(" lib` solo deja los de § 4.4 marcados «no» (vistas con observador, `main.dart`, `firestore_cache.dart`, enlace sin app) y los que ahora escribe el propio informador.
  - Hecha (2026-12-09): 18 sitios (`admin_provider` ×1, `admin_clients_provider` ×3, `admin_appointment_actions_provider` ×2, `admin_closures_provider` ×3, `admin_services_provider` ×3, `admin_push_provider` ×4, `admin_settings_view` ×1). Tests: los cierres, los avisos push y el margen en sus tests (un choque, también el que responde el servidor, no se registra); la seña, las clientas, cancelar/confirmar y la lista de precios en `test/features/errors/admin_caught_errors_test.dart`. `AdminDepositSettingsController` y `AdminServicesController` reciben `errorReporter:`. Quedan `debugPrint` solo en lo marcado «no» en § 4.4, en los rechazos y cancelaciones de `lib/data/` (T6) y en el informador.

- [x] **T9. Política de privacidad.** RF-15 (plan § 7)
  - Tests: `legal_page_test`: `/privacy` en ES contiene «informes de errores», «Firebase Crashlytics» y «90 días»; en PT, «relatórios de erros», «Firebase Crashlytics» y «90 dias»; la fecha de actualización es la nueva.
  - Cambiar `legalPrivacyDataBody`, `legalPrivacyPurposeBody`, `legalPrivacySharingBody` y `legalPrivacyRetentionBody` en `app_es.arb` y `app_pt.arb` (editando el texto, sin reescribir el archivo), `LegalContent.lastUpdated` y `flutter gen-l10n`.
  - Hecho cuando: los tests en verde y las cuatro secciones se leen bien en las dos lenguas.
  - Hecha (2026-12-09): 3 tests en `legal_page_test` (la página construye las secciones al desplazarse: el test baja hasta cada una). Además de lo del plan, la base legal dice «para evitar abusos y corregir errores, el interés legítimo» y Google (Firebase) «envía los avisos y recibe los informes de errores de las apps (Firebase Crashlytics)». Fecha: 9 de diciembre de 2026. Hay que volver a subir la web para que `/privacy` la muestre.

- [x] **T10. Pasos manuales y documentación.** RF-1, RF-5, RF-6, RF-12 (plan § 10)
  - Crear `specs/015-crashlytics/release-check.md`:
    - activar Crashlytics en la consola;
    - la prueba de un cierre, un error no controlado y uno controlado en las versiones de Play y TestFlight, también sin red;
    - comprobar que con `flutter run` no llega nada.
  - Añadir a `specs/013-publicacion/release-check.md` § 8: los registros de fallos y el diagnóstico en «Seguridad de los datos» de Play y «Crash Data» en App Privacy.
  - `CLAUDE.md` (sección «Error reports (spec 015)»: el informador, el fake de los pump y la regla de RF-4), `docs/ESPECIFICACION.md` y `MEMORY.md`.
  - Tests: ninguno nuevo.
  - Hecho cuando: los documentos al día y la suite entera en verde.
  - Hecha (2026-12-09): `release-check.md` con la activación, la prueba en publicación (punto temporal en `main.dart` que no se publica, `flutter run --release` o las versiones de prueba de las tiendas), sin red, sin sesión y en desarrollo; § 8 de la 013 con «Seguridad de los datos» y App Privacy; `CLAUDE.md` (sección «Error reports» y el fake en los pump) y `docs/ESPECIFICACION.md`.
