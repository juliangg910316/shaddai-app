# Plan 015 — Informes de errores (Crashlytics)
Estado: aprobada

Spec: `specs/015-crashlytics/spec.md` (aprobada el 2026-12-08).

## 0. Decisiones del autor que pide este plan
- **A-1. Dependencia nueva `firebase_crashlytics` 6.1.0** (con `firebase_crashlytics_platform_interface` 3.10.0). Es la que resuelve `pub` con los plugins actuales y fija el mismo `firebase-ios-sdk` 13.2.0 que `firebase_core` 5.2.0, `cloud_functions` 7.1.0 y `firebase_messaging` 17.1.0, así que no hay que subir ninguno (MEMORY, «iOS con Swift Package Manager»).
- **A-2. Plugin de Gradle `com.google.firebase.crashlytics`** (Android), para subir los archivos de símbolos de la compilación de publicación. Versión: la 3.0.x más reciente que compile con AGP 9.0.1; se comprueba en T1 con `flutter build appbundle`.
- **A-3. Constitución, principio 1:** añadir **Crashlytics** a la lista de Firebase («Auth, Firestore, Messaging, Functions, Crashlytics»), con la fecha y la spec 015. Cambiarla requiere tu aprobación.

## 1. Qué existe ya
- **Errores atrapados:** unas 30 `catch` en `lib/` que hoy solo hacen `debugPrint` (§ 4.4). La app ya muestra el aviso genérico en todos; solo falta avisar a Crashlytics.
- **Rechazos del negocio separados de los fallos:** `AgendaFunctions._rejection` convierte el `HttpsError` en `AgendaRejection` (`slotTaken`, `outsideMargin`, `blocked`, `changed`…, y `failed` para lo inesperado); `authFailureForCode` da `AuthFailure.cancelled`/`useGoogle`/`unknown`; `AccountRepository` da `AccountDeletionFailure.blocked`/`notAllowed`/`failed`. RF-4 se apoya en eso: solo `failed`/`unknown` son errores.
- **La sesión y el rol:** `currentUserProvider` (`UserModel.uid`, `role`).
- **La pantalla:** `goRouterProvider`; su `routerDelegate.currentConfiguration` tiene `fullPath`, el patrón de la ruta (`/admin/appointments/:id/edit`), sin los ids.
- **iOS:** `DEBUG_INFORMATION_FORMAT = dwarf-with-dsym` ya está en Release y Profile; falta subir los dSYM (RF-6). Las dependencias de iOS van por Swift Package Manager.
- **Nada de Crashlytics** en el código ni en Firebase todavía.

## 2. Capas y archivos

### `lib/data/` (lo único que toca Firebase)
- **`lib/data/error_reporter.dart` (nuevo).**
  - `abstract interface class ErrorReporter` con:
    - `record(Object error, StackTrace? stack, {required String reason, bool uncaught = false})`: un error, no fatal (RF-2, RF-3).
    - `recordFlutterError(FlutterErrorDetails details)`: los del framework (RF-2).
    - `setAccount({String? uid, String? role})` (RF-7, RF-8).
    - `setScreen(String screen)` (RF-9).
  - `CrashlyticsErrorReporter` (Android/iOS en modo publicación): envuelve `FirebaseCrashlytics.instance`. Antes de enviar, sustituye el error por un `ReportedError` con el texto de `reportedMessage` (§ 3), para no mandar el texto de los errores de Firebase o del sistema (RF-10); manda la traza tal cual. `setAccount` → `setUserIdentifier(uid ?? '')` y la clave `role` (`'cliente'`, `'admin'` o `'none'`). `setScreen` → la clave `screen`. Cada informe lleva las claves `kind` (`caught`/`uncaught`) y `reason` (el texto fijo del sitio, en español, sin datos). Escribe además el `debugPrint` que hay hoy. Si una llamada a Crashlytics falla, la ignora (RNF-2).
  - `DebugErrorReporter` (Web, desarrollo y tests): solo `debugPrint`, como hoy (RF-11, RF-14, RNF-3).
  - `ReportedError implements Exception` con el texto, para que Crashlytics agrupe por tipo.
- **`lib/data/repositories/agenda_functions.dart`, `account_repository.dart`, `auth_repository.dart`, `push_repository.dart`, `preferences_repository.dart`:** reciben `ErrorReporter` por constructor (opcional, por defecto `DebugErrorReporter`, como el `FirebaseFirestore` opcional de hoy) y llaman a `record` donde hoy hacen `debugPrint`, salvo los rechazos del negocio (§ 4.4).

### `lib/core/`
- **`lib/core/errors/error_reporting_logic.dart` (nuevo, puro, sin Flutter ni Firebase):** las funciones de § 3.
- **`lib/core/errors/error_reporting.dart` (nuevo):**
  - `errorReporterProvider`: `Provider<ErrorReporter>` que en `main` se sustituye por el real; por defecto `DebugErrorReporter` (los tests nunca llegan a Crashlytics, RNF-3).
  - `installErrorHandlers(ErrorReporter)`: `FlutterError.onError` → `recordFlutterError` (y `FlutterError.presentError`, para que en desarrollo se siga viendo); `PlatformDispatcher.instance.onError` → `record(…, uncaught: true)` y devuelve `true` (la app sigue abierta, RF-2).
  - `ErrorReportingObserver extends ProviderObserver`: en `providerDidFail`, si `isReportableProviderError(error)` (§ 3), `record(error, stack, reason: 'provider:<nombre del provider>')`. Cubre los streams que fallan (agenda, clientas, mis turnos, lista de precios), que hoy solo hacen `debugPrint` en la vista en cada `build` (RF-3).
- **`lib/core/errors/error_context_sync.dart` (nuevo):** `ErrorContextSync`, un `ConsumerStatefulWidget` en el `builder` de `MaterialApp.router`, por fuera de `AppUpdateGate`:
  - `ref.listen(currentUserProvider, fireImmediately: true)` → `setAccount(uid, role)`, o `setAccount()` sin sesión (RF-7, RF-8).
  - escucha `routerDelegate` → `setScreen(screenOf(currentConfiguration.fullPath))` (RF-9).
  - devuelve su hijo sin más (nada visible, RNF-1).

### `main.dart`
```
reporter = (kIsWeb || !kReleaseMode) ? DebugErrorReporter() : CrashlyticsErrorReporter()
si reporter es Crashlytics: setCrashlyticsCollectionEnabled(true)   // en desarrollo, false
installErrorHandlers(reporter)
runApp(ProviderScope(
  overrides: [errorReporterProvider.overrideWithValue(reporter), …, con reporter en PreferencesRepository y PushRepository],
  observers: [ErrorReportingObserver(reporter)],
  …))
```
- Se instala después de `Firebase.initializeApp`. Si falla la inicialización de Firebase, Crashlytics no puede enviar: queda el `debugPrint` de hoy.
- La recogida se activa en código y no en el manifiesto/`Info.plist`. Así, una compilación de desarrollo que antes fue de publicación la vuelve a apagar (`setCrashlyticsCollectionEnabled` persiste).

### `lib/features/` (los sitios que hoy hacen `debugPrint`)
Cada controlador lee `ref.read(errorReporterProvider)` y cambia `debugPrint(...)` por `reporter.record(error, stack, reason: '<el mismo texto de hoy>')`. Los `catch (error)` pasan a `catch (error, stack)`. Lista en § 4.4.

### Proveedores de repositorios
`agendaFunctionsProvider`, `accountRepositoryProvider` y `authRepositoryProvider` pasan `ref.watch(errorReporterProvider)` al constructor.

### Plataformas
- **Android:**
  - `android/settings.gradle.kts`: `id("com.google.firebase.crashlytics") version "3.0.x" apply false`.
  - `android/app/build.gradle.kts`: `id("com.google.firebase.crashlytics")` en `plugins`.
- **iOS:** `ios/Runner.xcodeproj/project.pbxproj`, una fase de compilación «Crashlytics dSYM» después de «Embed Frameworks»:
  - el guion del ejemplo del plugin para Swift Package Manager, que busca `firebase-ios-sdk/Crashlytics/run` en `SourcePackages` (Xcode) o en `build/ios/SourcePackages` (`flutter build ipa`);
  - con los archivos de entrada que pide Crashlytics: el dSYM y el `Info.plist`.

  Esto cubre RF-6.
- **Web:** sin cambios de código: el `DebugErrorReporter` y nada de Crashlytics (RF-14). `firebase_crashlytics` no tiene versión web; el `CrashlyticsErrorReporter` nunca se crea en web.

## 3. Lógica pura (`lib/core/errors/error_reporting_logic.dart`)
- `bool reportsToCrashlytics({required bool isWeb, required bool isRelease})` → `!isWeb && isRelease` (RF-11, RF-14).
- `String screenOf(String? fullPath)` → el patrón sin consulta; vacío o `null` → `'/'`. Nunca la dirección con ids ni `?next=` (RF-9, RF-10).
- `String? roleOf(String? role)` → `'admin'` si es admin, `'cliente'` para cualquier otro rol con sesión, `null` sin sesión (RF-7).
- `String reportedMessage({required String type, String? code, String? message, required bool external})`:
  - `external` (excepciones de Firebase, de la plataforma o de Google: `FirebaseException`, `PlatformException`, `GoogleSignInException`) → `'$type($code)'`, **sin** `message` (RF-10);
  - si no (errores de Dart y de la app: `StateError`, `TypeError`, `FlutterError`, `TimeoutException`) → `'$type: $message'`, porque sus textos los escribe el código, no la persona.
  - El paso de `Object` a estos datos (`error is FirebaseException ? error.code : …`) vive en `CrashlyticsErrorReporter`, que sí conoce los tipos de Firebase.
- `bool isReportableProviderError(Object error)` → `error is Exception || error is Error`, salvo los fallos propios de la app (`AuthFailure`, `AgendaRejection`, `AccountDeletionFailure` son enums y ya no pasan; se listan en el test para que no cambie). Evita contar como error un `AsyncError(AuthFailure.cancelled)` (RF-4).
- `bool isUnexpectedAgendaRejection(AgendaRejection r)` → solo `failed` (RF-4).

## 4. Algoritmo

### 4.1 Un error no controlado (RF-2)
```
FlutterError.onError(details):
  FlutterError.presentError(details)          // en desarrollo, lo de siempre
  reporter.recordFlutterError(details)        // no fatal
PlatformDispatcher.onError(error, stack):
  reporter.record(error, stack, reason: 'no controlado', uncaught: true)
  return true                                 // la app sigue
```
Un cierre nativo (RF-1) lo registra el SDK nativo de Crashlytics sin código de la app.

### 4.2 Un error controlado (RF-3, RF-4)
```
try { … } catch (error, stack) {
  reporter.record(error, stack, reason: 'No se pudo agendar el turno')
  return <el resultado o el aviso de hoy>
}
// En AgendaFunctions:
on FirebaseFunctionsException catch (e, st):
  r = _rejection(e)
  if isUnexpectedAgendaRejection(r): reporter.record(e, st, reason: 'Error en $name')
  return r                                    // slotTaken, outsideMargin… no se registran
```

### 4.3 Contexto (RF-7 a RF-9)
```
al cambiar currentUserProvider:
  user = valor; reporter.setAccount(uid: user?.uid, role: roleOf(user?.role))
al cambiar el router:
  reporter.setScreen(screenOf(currentConfiguration.fullPath))
```

### 4.4 Sitios que pasan de `debugPrint` a `record`

| Sitio | Qué se registra | RF-4: qué no |
| --- | --- | --- |
| `data/repositories/agenda_functions.dart` | `failed` y errores que no son `HttpsError` | `slotTaken`, `outsideMargin`, `blocked`, `changed`, `conflicts`, `activeAppointment`… |
| `data/repositories/account_repository.dart` | `AccountDeletionFailure.failed` | `blocked`, `notAllowed` |
| `data/repositories/auth_repository.dart` | errores de Google que no son cancelación | la persona cierra la ventana (`GoogleSignInExceptionCode.canceled`) |
| `features/auth/providers/auth_provider.dart` | `_fail`, Apple `unknown`, el cierre de sesión que no da de baja el dispositivo | `cancelled`, `useGoogle` |
| `features/booking/providers/` `booking_provider`, `booking_edit_provider`, `booking_cancel_provider`, `admin_booking_provider`, `admin_edit_provider` | la excepción del `catch` | sus rechazos llegan como resultado, no por el `catch` |
| `features/admin/providers/` `admin_provider`, `admin_clients_provider` (×3), `admin_appointment_actions_provider` (×2), `admin_closures_provider` (×3), `admin_services_provider` (×3), `admin_push_provider` (×4) | la excepción del `catch` | — |
| `features/admin/presentation/admin_settings_view.dart` | guardar el margen | — |
| `features/profile/providers/whatsapp_change_provider.dart`, `account_deletion_provider.dart` (retirar Apple) | la excepción | la persona cancela Apple |
| `core/update/app_update_provider.dart` | leer `settings/app` | — |
| `core/platform/external_links.dart` | el error al abrir un enlace | `opened == false` sin excepción (no hay app para abrirlo): solo `debugPrint` |
| `data/repositories/push_repository.dart`, `preferences_repository.dart` | leer o guardar en el dispositivo | — |
| vistas `admin_users_view`, `admin_dashboard_view`, `profile_view`, `price_list_provider` | **no**: su error lo registra el `ErrorReportingObserver` una vez, al fallar el provider; se deja su `debugPrint` | — |
| `main.dart` (Firebase y preferencias al arrancar), `data/firestore_cache.dart` (solo web) | **no**: antes de tener el informador, o solo en web | — |

## 5. Interfaz
- **Android/iOS y Web:** sin pantallas, rutas, guardas ni avisos nuevos (RNF-1, RF-13). `ErrorContextSync` no pinta nada.
- **Providers:** `errorReporterProvider` (nuevo); `agendaFunctionsProvider`, `accountRepositoryProvider` y `authRepositoryProvider` le pasan el informador.
- **Política de privacidad (RF-15):** cambia el texto de cuatro secciones de `/privacy`, más `LegalContent.lastUpdated` = la fecha de la versión. No cambia la estructura de la página.

## 6. Firestore
Sin cambios: ni colecciones, ni campos, ni `firestore.rules`, ni índices.

## 7. Textos (`.arb`, ES y PT): solo la política (RF-15)
Se cambian, no se añaden claves:
- **`legalPrivacyDataBody`:** una viñeta nueva. ES: «• Solo en las apps de Android e iPhone: informes de errores, con datos técnicos del dispositivo (modelo, sistema, versión de la app), la pantalla en la que estabas, qué falló y el identificador interno de tu cuenta, sin tu nombre, correo ni WhatsApp.» La última frase pasa a «No usamos publicidad ni herramientas de análisis de uso».
- **`legalPrivacyPurposeBody`:** «• Encontrar y corregir errores de la app.», con su base legal: interés legítimo (art. 7, IX).
- **`legalPrivacySharingBody`:** Google (Firebase) también «recibe los informes de errores de las apps (Firebase Crashlytics)».
- **`legalPrivacyRetentionBody`:** «Los informes de errores se borran solos a los 90 días.»
- Las mismas cuatro en PT («relatórios de erros», «identificador interno da sua conta»…).

`flutter gen-l10n` después.

## 8. Decisiones (con la alternativa descartada)
- **D-1. Un informador propio (`ErrorReporter`) en `lib/data/`** en lugar de llamar a `FirebaseCrashlytics.instance` desde los controladores. Mantiene la regla de capas (solo `lib/data/` toca Firebase), permite el `DebugErrorReporter` en web, en desarrollo y en tests (RF-11, RF-14, RNF-3), y deja RF-10 en un solo sitio. Descartado: llamadas directas, porque romperían la capa y obligarían a comprobar `kIsWeb`/`kReleaseMode` en cada sitio.
- **D-2. Solo el tipo y el código de los errores externos** (`reportedMessage`). Los mensajes de Firebase y de Google pueden traer un correo (p. ej., `account-exists-with-different-credential`). Descartado: mandar `toString()` y confiar en que nunca traiga datos.
- **D-3. Errores no controlados como no fatales.** Un error de Dart no cierra la app y la spec separa «cierre» (RF-1) de «error no controlado» (RF-2). Se distinguen con la clave `kind`. Descartado: marcarlos fatales, como sugiere la guía de FlutterFire, porque inflarían «cierres» que no lo son.
- **D-4. `ProviderObserver` para los streams que fallan**, en lugar de registrar en el `error:` de cada vista. El `error:` se ejecuta en cada `build` y mandaría el mismo error muchas veces; el observador avisa una vez por fallo. Filtra con `isReportableProviderError` para no contar los fallos propios de la app (enums).
- **D-5. Recogida activada en código según `kReleaseMode`.** Descartado: el atributo del manifiesto o del `Info.plist`, porque no distingue el modo de compilación y `setCrashlyticsCollectionEnabled` persiste entre ejecuciones.
- **D-6. Pantalla con el patrón de la ruta (`fullPath`)**, no `matchedLocation` ni la dirección, que llevan los ids de los turnos y `?next=` (RF-9, RF-10).
- **D-7. Sin interruptor remoto** (fuera de alcance en la spec).

## 9. Estrategia de tests
Fakes: `FakeErrorReporter` (`test/helpers/fake_error_reporter.dart`) guarda cada `record` (error, motivo, `uncaught`), `setAccount` y `setScreen`. `pumpApp`, `pumpWebApp` y `pumpMobileApp` lo inyectan por defecto en `errorReporterProvider`, con el parámetro `errorReporter:` para leerlo en el test. Ningún test crea `CrashlyticsErrorReporter` (RNF-3).

| RF | Test |
| --- | --- |
| RF-1, RF-6, RF-12 | Manual: cierre de prueba en la versión de Play y en la de TestFlight, con y sin red (criterios de la spec). El de iOS, con nombres legibles. |
| RF-2 | `test/core/errors/error_handlers_test.dart`: tras `installErrorHandlers(fake)`, `FlutterError.reportError(details)` llega a `recordFlutterError`; `PlatformDispatcher.instance.onError!(e, st)` llega a `record(uncaught: true)` y devuelve `true`. Restaura los manejadores al terminar. |
| RF-3 | Un test por controlador de § 4.4 con su repositorio falso fallando (`saveError`, `updateError`…): `fake.records` tiene un registro con el motivo de ese sitio. `agenda_functions_test` (si no existe, con un `FirebaseFunctions` falso de `HttpsCallable`): `failed` registra. `ErrorReportingObserver` con un `StreamProvider` que falla: un solo registro con el nombre del provider. |
| RF-4 | Los mismos tests con rechazos: `slotTaken`, `outsideMargin`, `blocked`, `changed` y `AuthFailure.cancelled` no registran nada. `isUnexpectedAgendaRejection` y `isReportableProviderError` con todos los valores de los enums. |
| RF-5 | Manual (lo pone Crashlytics) + `reportedMessage` en el test puro. |
| RF-7, RF-8 | `error_context_sync_test.dart` con `pumpMobileApp`: con una clienta, `setAccount(uid, 'cliente')`; con la admin, `'admin'`; al cerrar la sesión, `setAccount(null, null)`. |
| RF-9 | El mismo test: abrir `/booking` → `setScreen('/booking')`; la edición de la admin → `'/admin/appointments/:id/edit'`; `/capture_phone?next=…` → `'/capture_phone'`. `screenOf` en el test puro. |
| RF-10 | `error_reporting_logic_test.dart`: `reportedMessage` de un error externo no lleva el `message`; uno de Dart, sí. `screenOf` nunca devuelve ids ni consulta. |
| RF-11, RF-14 | `reportsToCrashlytics`: solo `isWeb: false, isRelease: true`. `errorReporterProvider` por defecto es `DebugErrorReporter`. |
| RF-13, RNF-1 | `ErrorContextSync` no añade widgets visibles (el test compara el árbol con y sin él). |
| RF-15 | `legal_page_test`: `/privacy` en ES y PT contiene «informes de errores» / «relatórios de erros», «Firebase Crashlytics» y «90 días»; `lastUpdated` nuevo. |
| RNF-2 | `CrashlyticsErrorReporter` no se prueba con Firebase real; su `try/catch` se revisa en el código. Manual: sin red, la app sigue igual. |

## 10. Pasos manuales (van a `specs/015-crashlytics/release-check.md`)
1. **Firebase Console → Crashlytics:** activar Crashlytics en el proyecto, en las apps de Android e iOS.
2. **Prueba (criterios de la spec):** con una compilación de publicación hecha solo para la prueba, provocar desde un punto temporal un cierre, un error no controlado y uno controlado. El punto temporal no se publica. Comprobar en la consola, en Android y en iOS: versión, dispositivo, pantalla, uid, rol, y en iOS los nombres legibles. Ningún nombre, correo ni WhatsApp.
3. Con `flutter run` (desarrollo), el mismo error no llega.
4. **Tiendas:**
   - Play, «Seguridad de los datos»: **Registros de fallos** y **Diagnóstico** (recogidos, no compartidos, para el funcionamiento de la app), e **ID de usuario** si no estaba.
   - Apple, App Privacy: «Crash Data» y «Other Diagnostic Data», sin rastreo.
   - Añadirlo a `specs/013-publicacion/release-check.md` § 8.
5. **Opcional:** avisos de Crashlytics por correo («Alerts», sin código; fuera de alcance de la spec).

## 11. Requisitos comunes
- **RC-1:** los únicos textos nuevos (la política) van en ES y PT.
- **RC-2, RC-3:** sin cambios.
- **RC-4:** la web no tiene Crashlytics, por la propia spec (RF-14), que es la excepción permitida.
