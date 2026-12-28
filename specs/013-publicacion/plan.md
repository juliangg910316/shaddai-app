# Plan 013 — Publicación
Estado: aprobada

Spec: `specs/013-publicacion/spec.md` (aprobada el 2026-11-24, con el cambio de «Iniciar sesión con Apple»).

## 1. Qué existe ya

- **Web:**
  - La app ya corre en Web (`flutter run -d chrome --web-port 5050`), con `firebase_options.dart` para Web y el cliente OAuth de Google para Web (`AuthRepository._webClientId`).
  - Usa la estrategia de direcciones **con `#`** (no hay `usePathUrlStrategy`): las direcciones son `/#/booking`.
  - `web/index.html` tiene el título y una descripción en español, la clave de Maps en `REPLACE_WITH_WEB_MAPS_API_KEY` (por eso no hay mapa en Web, RF-4) y está sin `lang`.
  - `web/manifest.json` sigue siendo la plantilla de Flutter («A new Flutter project», azul).
  - No hay nada para Hostinger (ni `.htaccess` ni pasos de subida).
- **Android:**
  - `android:label="shaddai"`.
  - Firma de release preparada: `key.properties` y `*.jks` están ignorados por git, y sin ellos se firma con la clave de depuración.
  - Identificador `com.juliangg.shaddai`.
  - Los iconos del lanzador son los de Flutter.
- **iOS:**
  - `CFBundleDisplayName = Shaddai`.
  - Equipo `GS7S8QCS3F`, identificador `com.juliangg.shaddai`.
  - `Runner.entitlements` con `aps-environment = development` y `remote-notification` (spec 011): falta la clave APNs.
  - Los iconos son los de Flutter.
- **Versión:** `pubspec.yaml` `version: 1.0.0+1`. La app no lee su propia versión y no hay `package_info_plus`.
- **Inicio de sesión:**
  - Solo Google: `AuthRepository.signInWithGoogle`, y en Web el botón GIS con `authenticationEvents`.
  - `AuthController._syncFirestoreUser` crea la ficha, rechaza a la bloqueada (`AuthFailure.blocked`) y trata la cancelación (`AuthFailure.cancelled`).
  - `GoogleSignInControls` es el bloque común de `LoginView` y de `BookingSignInPrompt`.
  - `PhoneCaptureView` solo pide el WhatsApp, y `resolveRedirect` manda allí si falta `phoneNumber`.
- **Borrar la cuenta:** `AccountDeleter` llama a la función `deleteAccount` y cierra la sesión (spec 009).
- **Enlaces externos:** `externalLinkLauncherProvider` abre las direcciones web en otra pestaña o en el navegador, y `RecordingLinkLauncher` las registra en los tests.
- **Avisos push en iOS:** el código está hecho (spec 011). Falta la clave APNs y la prueba real.
- **No existe:** las páginas legales, la versión mínima, «Iniciar sesión con Apple», `settings/app`, la ficha de las tiendas ni las cuentas de desarrollador.

## 2. Archivos

Las capas son las de siempre: `features → data → Firebase`.

### Datos (`lib/data/`)

| Archivo | Cambio | RF |
| --- | --- | --- |
| `repositories/auth_repository.dart` | `signInWithApple()`: con `firebase_auth`, `signInWithProvider(AppleAuthProvider()..addScope('email')..addScope('name'))` en Android/iOS y `signInWithPopup` en Web. Devuelve `UserCredential?`, que es `null` si se cancela. `reauthenticateWithAppleForDeletion()` devuelve el código de autorización de Apple, y `revokeAppleToken(code)` retira el acceso (D-6). `signOut` no cambia. | RF-21, RF-22, RF-25, RF-26 |
| `repositories/user_repository.dart` | `completeProfile(uid, {phone, name})`: guarda el WhatsApp y, si viene, el nombre (`displayName`), en una sola escritura. Sustituye a `updatePhoneNumber` en la captura. | RF-23 |
| `repositories/config_repository.dart` | `fetchMinBuild()`: lee `settings/app.minBuild`. Devuelve `null` si no hay documento, si falla o si el valor no es un entero ≥ 1. | RF-9, RF-10 |

### Lógica pura (sin Flutter ni Firebase)

| Archivo | Responsabilidad | RF |
| --- | --- | --- |
| `lib/core/app_version.dart` | La constante `appBuild` (el número tras el `+` de `pubspec.yaml`) y los enlaces a las tiendas (`StoreLinks.android`, `StoreLinks.ios`; el id de la App Store lo da el autor al crear la app). Un test comprueba que `appBuild` coincide con `pubspec.yaml` (D-2). | RF-9 |
| `lib/core/update/update_logic.dart` | `parseMinBuild(Object? raw) → int?`, y `mustUpdate({required int installed, required int? minBuild, required bool isWeb}) → bool`: es `false` en Web o sin mínima, y `installed < minBuild` en lo demás. | RF-9 a RF-12 |
| `lib/features/legal/logic/legal_links.dart` | `enum LegalPage { privacy, deleteAccount }`, sus rutas (`/privacy`, `/delete-account`), `legalPageUri(page, languageCode)` (que da `https://dshaddai.com/privacy?lang=pt`) y `languageFromQuery(String?) → AppLanguage?`, que solo acepta `es` y `pt`. | RF-14 a RF-17 |
| `lib/features/auth/logic/auth_errors.dart` | `authFailureOf(Object error) → AuthFailure`: `account-exists-with-different-credential` da `useGoogle`; los códigos de cancelación de Apple (`canceled`, `web-context-canceled`, `popup-closed-by-user`, `cancelled-popup-request`) dan `cancelled`; lo demás da `unknown`. | RF-24, RF-26 |
| `lib/features/auth/logic/profile_completion.dart` | `needsName(UserModel)`, que es el nombre vacío tras quitar espacios, y `isProfileComplete(UserModel)`, que pide WhatsApp y nombre. `resolveRedirect` pasa a usar `isProfileComplete`. | RF-22, RF-23 |

### Interfaz

| Archivo | Cambio | RF |
| --- | --- | --- |
| `lib/features/auth/logic/apple_sign_in.dart` (nuevo, cambio del 2026-12-09) | Pura: `offersAppleSignIn(TargetPlatform)` es `true` solo con `iOS` y `macOS`. | RF-21, RF-21a |
| `lib/core/platform/platform_provider.dart` (cambio del 2026-12-09) | `appleSignInAvailableProvider`: `offersAppleSignIn(defaultTargetPlatform)`. En Web, Flutter saca `defaultTargetPlatform` del navegador (iPhone y iPad → `iOS`, Mac → `macOS`; Windows, Linux, Android y ChromeOS dan otros valores). Los tests lo sustituyen. | RF-21, RF-21a |
| `lib/features/auth/providers/auth_failure.dart` | Nuevo valor `useGoogle`. | RF-24 |
| `lib/features/auth/providers/auth_provider.dart` | `AuthController.signInWithApple()` reutiliza `_syncFirestoreUser`: crea la ficha la primera vez, aunque falte el nombre, y rechaza a la bloqueada. Los errores pasan por `authFailureOf`. | RF-22, RF-24, RF-26 |
| `lib/features/auth/presentation/auth_error_text.dart` | El texto de `useGoogle`. | RF-24 |
| `lib/features/auth/presentation/widgets/sign_in_controls.dart` (renombra `google_sign_in_controls.dart`) | Debajo del botón de Google, `AppleBrandButton` (solo si `appleSignInAvailableProvider`; cambio del 2026-12-09) y el enlace «Política de privacidad». Lo usan `LoginView` y `BookingSignInPrompt`. | RF-16, RF-21 |
| `lib/features/auth/presentation/widgets/apple_brand_button.dart` (nuevo) | El botón según la guía de Apple: logotipo SVG en `assets/images/apple_logo.svg`, «Iniciar sesión con Apple» / «Iniciar sessão com a Apple», negro en tema claro y blanco en oscuro, 44 px como mínimo. Es una excepción de marca, como `google_brand_button.dart`, y se añade a la lista de `no_hardcoded_style_test`. | RF-21, RNF-6 |
| `lib/features/auth/presentation/phone_capture_view.dart` | Si `needsName`, pide antes el campo «Tu nombre» (obligatorio) y guarda los dos con `completeProfile`. Sin nombre vacío, la pantalla queda como hoy. | RF-23 |
| `lib/core/router/redirect_logic.dart` | «Sin WhatsApp» pasa a ser «perfil incompleto» (`isProfileComplete`), en móvil y en Web. `/privacy` y `/delete-account` son públicas en Web. | RF-15, RF-23 |
| `lib/features/profile/providers/account_deletion_provider.dart` | Si la cuenta es de Apple (`providerData` con `apple.com`) **y la app es la de iOS**, primero se vuelve a entrar con Apple para obtener el código y se retira el acceso; después se llama a `deleteAccount`. En Android y Web se borra como una de Google, y el diálogo de borrado explica cómo retirar el acceso en appleid.apple.com (cambio del 2026-11-26). Si cancela, no se borra nada. Si falla la retirada, no se borra y se muestra el aviso de error que ya existe (D-6). | RF-25 |
| `lib/features/legal/presentation/legal_page_view.dart` (nuevo) | La página de una `LegalPage` (solo en Web): título, «Última actualización», secciones con encabezado y párrafos (todo de los `.arb`), los datos del responsable (`LegalContent`), el enlace a la otra página y «Leer en portugués» / «Ler em espanhol», que cambia el idioma con el control de preferencias. Al abrirse con `?lang=`, aplica ese idioma (D-5). | RF-13 a RF-15 |
| `lib/features/legal/legal_content.dart` (nuevo) | Datos que no se traducen: razón social, CNPJ, correo y WhatsApp de privacidad, y la fecha de la última actualización. Los da el autor antes de la T3. | RF-13, RF-14 |
| `lib/features/legal/presentation/legal_link.dart` (nuevo) | El enlace a una `LegalPage`. En Web, `context.go(route)`; en Android/iOS, `externalLinkLauncherProvider` con `legalPageUri(page, idioma activo)`, que abre el navegador. | RF-16, RF-17 |
| `lib/core/router/app_router.dart` | En Web, las rutas `/privacy` y `/delete-account` dentro de `WebShell`, envueltas en `WebAccountPage` (640 px). En móvil no hay rutas: se abre el navegador. | RF-15 |
| `lib/features/landing/presentation/sections/footer_section.dart` | El enlace «Política de privacidad». | RF-16 |
| `lib/features/profile/presentation/profile_view.dart` | En «Tu cuenta», la fila «Política de privacidad», en todas las plataformas. | RF-16 |
| `lib/core/update/app_update_provider.dart` (nuevo) | `AppUpdateController` (`appUpdateProvider`, un `Notifier<bool>` que dice si hay que actualizar). Comprueba al empezar y en cada `resumed` (`AppLifecycleListener`). En Web no hace nada. | RF-9 a RF-12 |
| `lib/core/update/app_update_gate.dart` (nuevo) | Se pone en el `builder` de `MaterialApp.router`, por fuera de `AdminPushGate`. Si `mustUpdate`, devuelve `UpdateRequiredView` en lugar de la app; si no, su hijo. Lo que se estaba eligiendo se pierde, como dice la spec. | RF-9 |
| `lib/core/update/update_required_view.dart` (nuevo) | Pantalla completa sin barra: `BrandLogo`, título, texto y el botón «Actualizar», que abre `StoreLinks` de su plataforma. No usa nada que necesite `Navigator` ni `Overlay` (sin tooltips), porque está por encima del navegador. | RF-9, RNF-2 |
| `lib/main.dart` | `usePathUrlStrategy()` antes de `runApp` (D-3) y `AppUpdateGate` en el `builder`. | RF-2, RF-9 |

### Configuración de las plataformas

| Archivo | Cambio | RF |
| --- | --- | --- |
| `pubspec.yaml` | `flutter_web_plugins: sdk: flutter` (D-3); `flutter_launcher_icons` como **dev_dependency** (D-7, decisión del autor); el asset `apple_logo.svg`. | RF-2, RF-6 |
| `web/index.html` | `<html lang="pt-BR">`, título y descripción en portugués, Open Graph y Twitter (`og:title`, `og:description`, `og:image` absoluto `https://dshaddai.com/og-image.png`, `og:url`, `og:locale pt_BR`), `theme-color` crema, `apple-mobile-web-app-title` «Studio Shaddai», y la clave de Maps para Web (D-8). | RF-4, RF-5 |
| `lib/features/landing/presentation/landing_page.dart`, `lib/features/home/presentation/google_map_container.dart` | El contacto de la landing web recibe el mapa (`salonMapProvider`), como Inicio en Android/iOS. En la web, gestos `cooperative` (la rueda mueve la página) y sin pedir la ubicación (`salonMapBehaviour`). Añadido en T2: la clave sola no lo muestra. | RF-4 |
| `web/manifest.json` | Nombre «Studio Shaddai», descripción en portugués y colores de la marca. | RF-5 |
| `web/og-image.png`, `web/favicon.png`, `web/icons/*` (nuevos o regenerados) | Desde el sello, con `flutter_launcher_icons` (D-7). La vista previa mide 1200×630, con el sello sobre crema. | RF-5, RF-6 |
| `web/.htaccess` (nuevo) | Para el Apache/LiteSpeed de Hostinger: forzar HTTPS; `www` a `dshaddai.com` con 301; cualquier ruta que no sea un archivo sirve `index.html` (RF-2); `Cache-Control: no-cache` para `index.html`, `flutter_bootstrap.js` y `version.json`, para que siempre cargue la última versión (RF-12). | RF-1, RF-2, RF-12 |
| `android/app/src/main/AndroidManifest.xml` | `android:label="@string/app_name"`, con «Studio Shaddai» en `values/strings.xml` y `values-pt/strings.xml`. | RF-6 |
| `android/app/src/main/res/mipmap-*` | Los iconos del sello, adaptativos (D-7). | RF-6 |
| `ios/Runner/Info.plist` | `CFBundleDisplayName` = «Studio Shaddai». | RF-6 |
| `ios/Runner/Assets.xcassets/AppIcon.appiconset` | Los iconos del sello (D-7). | RF-6 |
| `ios/Runner/Runner.entitlements` | Añade `com.apple.developer.applesignin = [Default]`. `aps-environment` se queda en `development`: Xcode lo cambia a `production` al exportar para la App Store (lo comprueba `release-check.md`). | RF-8, RF-21 |
| `specs/013-publicacion/release-check.md` (nuevo) | Los pasos manuales de la § 6 y la sección «Resultado». | RF-1 a RF-8, RF-18 a RF-21 |

## 3. Algoritmos

**Versión mínima (RF-9 a RF-12).**
```
AppUpdateController.build():
  si isWeb → false (RF-12)
  programa check(); escucha el ciclo de vida: resumed → check()
  devuelve false (deja usar la app hasta saberlo; RF-10)

check():
  min = await config.fetchMinBuild()        // null si falla o no está (RF-10)
  state = mustUpdate(installed: appBuild, minBuild: min, isWeb: false)
  // Bajarla por debajo de appBuild → false en el siguiente resumed (RF-11)
```
`fetchMinBuild` usa `get()` normal: sin conexión, Firestore responde con la caché si la tiene, y si no, falla y devuelve `null`. Se aplica la última mínima conocida, lo que sigue siendo «poder leerla» (RF-10).

**Apple (RF-21 a RF-26).**
```
signInWithApple():
  state = loading
  try credential = await repo.signInWithApple()
  catch e → state = error(authFailureOf(e))   // useGoogle, cancelled o unknown
  si credential == null → cancelled (RF-26)
  _syncFirestoreUser(credential)              // igual que con Google (RF-22)

resolveRedirect: con sesión y ficha, si !isProfileComplete(user) → /capture_phone?next=…
PhoneCaptureView: si needsName(user) → campo nombre (obligatorio) + WhatsApp
                  → userRepo.completeProfile(uid, phone, name)   (RF-23)

AccountDeleter.delete():
  si la cuenta es de Apple y la app es la de iOS (en Android/Web, el diálogo explica appleid.apple.com):
    code = await auth.reauthenticateWithAppleForDeletion()   // null si cancela → sin borrar
    await auth.revokeAppleToken(code)                        // si falla → failure, sin borrar
  failure = await accountRepository.deleteAccount()          // como en la 009
  …
```

**Enlaces legales (RF-16, RF-17).**
```
LegalLink.onTap:
  si isWeb → context.go(page.route)
  si no    → launcher.open(legalPageUri(page, idioma activo))   // navegador
LegalPageView.initState: lang = languageFromQuery(uri.queryParameters['lang'])
                         si lang != null → preferences.setLanguage(lang) (D-5)
```

## 4. Interfaz

- **Web:**
  - `/privacy` y `/delete-account` son páginas de cuenta de `WebShell`, con la barra superior y centradas a 640 px. No piden sesión.
  - El pie de la landing enlaza la política. El inicio de sesión (`/login`) muestra Google (el botón GIS), Apple y el enlace a la política.
  - En el perfil, «Tu cuenta» tiene la fila de la política.
  - No hay versión mínima.
- **Android/iOS:**
  - `LoginView` y la invitación de Reservas muestran Google, Apple y el enlace a la política. El perfil también la enlaza.
  - Cada enlace abre el navegador con `?lang=`.
  - La pantalla de actualizar tapa toda la app.
  - La captura pide el nombre cuando falta.
- **Riverpod:** `appUpdateProvider` (nuevo) y `authControllerProvider` (con `signInWithApple`). El resto se reutiliza: `externalLinkLauncherProvider`, `isWebProvider` y el control del idioma.
- **go_router:**
  - Dos rutas nuevas solo en Web.
  - `resolveRedirect` deja pasar `/privacy` y `/delete-account` sin sesión y usa «perfil incompleto».
  - `safeNext` no cambia: no hace falta volver a una página legal tras iniciar sesión.

## 5. Firestore

- **`settings/app`** (documento nuevo): `{minBuild: int}`. Lo crea y cambia el autor en la consola, como entero (`int64`, MEMORY). Sin documento o sin campo, no se aplica ninguna mínima (RF-10).
- **`firestore.rules`:**
  ```
  match /settings/app {
    allow read: if true;     // la app lo lee antes de iniciar sesión
    allow write: if false;   // solo desde la consola
  }
  ```
  La cabecera cita la spec 013. Hay que añadirlo a `firestore_rules_test.dart` y al simulador (`release-check.md`).
- **`users`:**
  - Sin campos nuevos. Las fichas de Apple usan los mismos campos; `email` puede ser el correo oculto, y `photoUrl` va vacío, porque Apple no da foto.
  - La regla de hoy ya deja a la dueña cambiar su `displayName` y su `phoneNumber`.
  - Las fichas existentes con nombre siguen igual. Una ficha antigua con el nombre vacío pasará por la captura una vez (RF-23).
- **Índices:** ninguno.

## 6. Pasos manuales (en `release-check.md`)

1. **Cuentas (cambio del 2026-12-03):** las cuentas personales de desarrollador del autor: Google Play Console «Para mí» (25 USD, pago único) y el Apple Developer Program como persona (99 USD al año). Sin D-U-N-S. En Google Play, la prueba cerrada (12 personas durante 14 días) antes de pedir el acceso a producción (RF-20a).
2. **Apple:**
   - En el App ID `com.juliangg.shaddai`, activar Sign in with Apple y Push Notifications.
   - Crear un Service ID para Web y Android, con el dominio `shaddai-68df1.firebaseapp.com` y la dirección de retorno `https://shaddai-68df1.firebaseapp.com/__/auth/handler`.
   - Crear una clave `.p8` para Sign in with Apple y otra para APNs.
   - Subir la de APNs a Firebase (Cloud Messaging) y configurar el proveedor Apple en Firebase Authentication (Service ID, Team ID, Key ID y clave).
   - Las claves no entran en el repositorio (RNF-4).
3. **Firebase Authentication:** dar de alta `dshaddai.com` y `www.dshaddai.com` en los dominios autorizados. En Google Cloud, añadir los dos orígenes al cliente OAuth Web (RF-3).
4. **Maps:** una clave de Maps JavaScript limitada por referente a `https://dshaddai.com/*`, `https://www.dshaddai.com/*` y `http://localhost:5050/*` (D-8).
5. **Android:**
   - Generar la clave de subida (`upload-keystore.jks` y `key.properties`, ignorados por git).
   - Activar Play App Signing.
   - Añadir a Firebase los SHA-1 y SHA-256 de la clave de firma de Play y de la de subida, y volver a bajar `google-services.json` (RF-7).
6. **Hostinger:**
   - DNS de `dshaddai.com` y `www` y certificado SSL gratuito.
   - `flutter build web --release`, y subir el contenido de `build/web` (con `.htaccess`) a `public_html`.
7. **Tiendas:**
   - Fichas en portugués y en español, con capturas de Android e iOS.
   - Declaración de datos (Data safety de Play y la de privacidad de App Store Connect), igual que la política.
   - Los enlaces de privacidad y de borrado.
   - Clasificación por edades y disponibilidad solo en Brasil (RF-18, RF-19).
8. **Prueba previa:** prueba interna de Play y TestFlight con la admin y al menos dos clientas, por la lista de comprobación (RF-20).
9. **Tras publicar en las dos tiendas:** poner el id de la App Store en `StoreLinks.ios` (en una versión ya publicada, desde la siguiente) y fijar `settings/app.minBuild` (casos límite de la spec).

## 7. Textos nuevos (`.arb`, ES y PT)

| Clave | ES | PT |
| --- | --- | --- |
| `appleSignInAction` | Iniciar sesión con Apple | Iniciar sessão com a Apple |
| `authUseGoogleAccount` | Ya tienes una cuenta con Google con este correo. Entra con Google. | Você já tem uma conta Google com este e-mail. Entre com o Google. |
| `captureNameLabel` | Tu nombre | Seu nome |
| `captureNameRequired` | Escribe tu nombre. | Digite seu nome. |
| `privacyPolicyLink` | Política de privacidad | Política de privacidade |
| `deleteAccountPageLink` | Cómo borrar tu cuenta | Como excluir sua conta |
| `legalLastUpdated` | Última actualización: {date} | Última atualização: {date} |
| `legalReadInOtherLanguage` | Ler em português | Leer en español |
| `legalPrivacyTitle` y unas 9 secciones (`legalPrivacy…Title`/`…Body`): responsable, datos que se guardan, para qué, con quién se comparten, cuánto tiempo, derechos (LGPD), cómo ejercerlos, menores, cambios | El autor revisa el texto final (spec, decisiones) | ídem |
| `legalDeleteTitle` y unas 4 secciones (`legalDelete…`): desde la app, qué se borra y qué se conserva, sin la app (correo o WhatsApp), plazo | ídem | ídem |
| `updateRequiredTitle` | Actualiza la app | Atualize o app |
| `updateRequiredBody` | Hay una versión nueva de Studio Shaddai. Actualízala para seguir reservando. | Há uma nova versão do Studio Shaddai. Atualize para continuar agendando. |
| `updateRequiredAction` | Actualizar | Atualizar |

Las líneas de las páginas legales llevan placeholders (`{company}`, `{cnpj}`, `{email}`, `{whatsapp}`), que se rellenan con `LegalContent`.

## 8. Decisiones

| # | Decisión | Por qué | Alternativa descartada |
| --- | --- | --- | --- |
| D-1 | La versión mínima, en `settings/app.minBuild` de Firestore, leída con un `get` al abrir y al volver | Ya usamos Firestore; un documento público, de solo lectura y cambiado en la consola, basta para RF-9 a RF-11. | **Remote Config**: una dependencia nueva para un solo número. **Escuchar en vivo**: bloquearía en mitad del uso, y la spec dice «al abrir o volver». |
| D-2 | `appBuild` como constante en Dart, con un test que la compara con `pubspec.yaml` | Sin dependencias, y el test impide olvidarla al subir la versión. | **`package_info_plus`**: una dependencia nueva (se podría, con aprobación del autor). **`--dart-define`**: se olvida fácil en un build. |
| D-3 | Direcciones sin `#` (`usePathUrlStrategy`, de `flutter_web_plugins`, que viene con el SDK de Flutter) y `.htaccess` que sirve `index.html` | Las tiendas y quien comparta reciben `dshaddai.com/privacy`, y no `/#/privacy`. RF-2 lo cubre el `.htaccess`. | **Seguir con `#`**: RF-2 saldría gratis, pero las direcciones legales y las de la landing serían feas, y los buscadores no ven lo que va tras `#`. |
| D-4 | Las páginas legales como **rutas de la app web**, con el texto en los `.arb` | Mismo diseño, tema, idioma y barra superior; el texto sigue en los `.arb` (constitución, principio 6) y se prueba con los tests de siempre. | **HTML estático en `web/`**: carga más rápido y sin JavaScript, pero duplica el diseño, el texto queda fuera de los `.arb` y no sigue el idioma elegido. |
| D-5 | `?lang=es\|pt` en el enlace desde Android/iOS, que fija el idioma (y lo guarda) | Abre la página en el idioma de la app (RF-15). Guardarlo es lo mismo que elegirlo en el selector. | **No pasar el idioma**: el navegador usaría el del dispositivo, que puede ser distinto del elegido en la app. |
| D-6 | Retirar el acceso de Apple **desde la app**, volviendo a entrar con Apple para obtener el código, antes de llamar a `deleteAccount` | Es lo que documenta Firebase (`revokeTokenWithAuthorizationCode`), sin guardar tokens ni claves en el servidor. **Hay que comprobar al empezar la tarea** que `firebase_auth` lo ofrece en Android y Web, además de iOS. Si no, paro y pregunto: la alternativa es retirarlo en la función `deleteAccount` con la API de Apple y la clave `.p8` como secreto de Functions. | **En el servidor desde el principio**: más piezas (un secreto, firmar un JWT y guardar el token de refresco) sin saber si hace falta. |
| D-6 (resultado, 2026-11-26) | Retirar el acceso de Apple **solo desde la app de iOS**; en Android y Web, borrar igual y explicar cómo quitarlo en appleid.apple.com | `firebase_auth` 7.0.1: en Android `revokeTokenWithAuthorizationCode` responde «hecho» sin hacer nada; en Web lanza «only available on apple platforms». La App Store revisa la app de iOS. | **En el servidor** con la `.p8`: más piezas y sin garantía de tener el código de Apple en Android y Web. **Apple solo en iOS**: rompe RC-4 (entrar en la web con la misma cuenta). |
| D-7 | Los iconos con **`flutter_launcher_icons`** como `dev_dependency` (**decisión del autor**) | Genera de una vez los iconos adaptativos de Android, todos los tamaños de iOS y los de Web, desde un PNG del sello. No va en la app. | **Generarlos a mano** (con `sips` y los XML adaptativos): sin dependencia, pero es fácil equivocarse con un tamaño. |
| D-8 | La clave de Maps para Web, en `index.html`, limitada por referente | Las claves de Maps del navegador son públicas por diseño, así que no incumplen RNF-4. La protege el límite de dominios. | **Ocultarla tras un servidor**: Maps JavaScript necesita la clave en el navegador. |
| D-9 | La pantalla de actualizar, en el `builder` de `MaterialApp.router` | Tapa la app entera, también la barra y cualquier ruta, sin tocar las rutas. | **Una ruta y una redirección**: cada ruta tendría que comprobarla, y la barra de navegación seguiría visible. |
| D-10 | Apple en Android y Web, con el flujo web de Firebase (Service ID) | Cumple RC-4 y el caso «entra con Apple en el iPhone y luego en la web». | **Solo iOS**: quien entrara con Apple no podría usar la web. |
| D-11 (cambio del 2026-12-09) | El botón de Apple solo en dispositivos de Apple, según `defaultTargetPlatform`. El código de Apple en Android se queda (sin botón, no se llama), y el Service ID sigue para la web desde Mac o iPhone | Sin dependencias: Flutter ya deduce el sistema del navegador. Un provider permite probar los dos casos sin tocar la plataforma global. | **Leer el `userAgent` a mano** con `package:web`: más código para el mismo dato. **Quitar el código de Apple de Android**: más cambios y nada que ganar. |

## 9. Tests

Ningún test toca Firebase. Se usan los fakes de siempre (`fake_auth.dart`, `fake_config.dart`), con `signInWithApple`, `revokeAppleToken`, `fetchMinBuild` y `completeProfile`, más `RecordingLinkLauncher`.

| RF | Test |
| --- | --- |
| RF-1, RF-2, RF-12 | `test/web/web_config_test.dart` lee `web/.htaccess` y comprueba: HTTPS, `www` a la dirección principal, que las rutas sirvan `index.html` y el `no-cache` de `index.html`. `main.dart` usa `usePathUrlStrategy`. El resto, en `release-check.md`. |
| RF-3, RF-4, RF-7, RF-8, RF-18 a RF-20 | Manuales, en `release-check.md`. En los tests, solo que la clave de Maps no es el placeholder y que `Runner.entitlements` tiene `applesignin`. |
| RF-5 | `web_config_test.dart`: `index.html` tiene `lang="pt-BR"`, título y descripción en portugués, `og:*` con la imagen absoluta, y `web/og-image.png` existe. `manifest.json` sin la plantilla. |
| RF-6 | `platform_config_test.dart`: la etiqueta de Android es «Studio Shaddai» (ES y PT) y `CFBundleDisplayName` también. Los iconos, en `release-check.md`. |
| RF-9 a RF-12 | `update_logic_test.dart`: `parseMinBuild` (entero, double, texto, negativo, null) y `mustUpdate` (menor, igual, mayor, null, Web). `app_update_gate_test.dart`: la pantalla bloquea en ES y PT; «Actualizar» abre el enlace de Play o de la App Store; un `fetchMinBuild` que falla deja usar; bajar la mínima y `resumed` vuelve a la app; en Web no se consulta. `app_version_test.dart`: `appBuild` coincide con `pubspec.yaml`. |
| RF-13, RF-14 | `legal_page_test.dart`: cada página, en ES y PT, tiene todas sus secciones y los datos de `LegalContent` (CNPJ, correo y WhatsApp), y enlaza con la otra. Las claves están en los dos `.arb`. |
| RF-15 | `pumpWebApp` en `/privacy` y `/delete-account` sin sesión: se ven sin redirigir. `?lang=pt` la muestra en portugués. «Ler em português» cambia el idioma. Tablas de `resolveRedirect`. |
| RF-16, RF-17 | En Web, el pie de la landing, `/login` y el perfil llevan a `/privacy`. En móvil, `LoginView`, la invitación de Reservas y el perfil abren `https://dshaddai.com/privacy?lang=…` (`RecordingLinkLauncher`). `legal_links_test.dart`. |
| RF-21a | `apple_sign_in_test.dart`: `offersAppleSignIn` con cada `TargetPlatform` (solo `iOS` y `macOS` dan `true`). `sign_in_controls_test.dart`: con `appleSignInAvailableProvider` en `false`, ni en el inicio de sesión ni en la invitación hay botón de Apple (Web y móvil), y Google sigue. |
| RF-21, RNF-6 | `sign_in_controls_test.dart` (con `appleSignInAvailableProvider` en `true`): el botón de Apple está en el inicio de sesión y en la invitación (Web y móvil), y su texto en ES y PT. Tocarlo llama a `signInWithApple`. Negro en tema claro y blanco en oscuro. Es una excepción listada en `no_hardcoded_style_test`. |
| RF-22 | `auth_controller_test.dart`: con Apple, ficha nueva de clienta (sin foto), bloqueada → `blocked` y cierre de sesión, y una cuenta ya existente no se vuelve a crear. |
| RF-23 | `profile_completion_test.dart`; tablas de `resolveRedirect` (sin nombre → captura); `phone_capture_view_test.dart`: el campo de nombre solo si falta, obligatorio, y guarda los dos con `completeProfile`. |
| RF-24, RF-26 | `auth_errors_test.dart` (cada código); en el controlador, `useGoogle` muestra el aviso en ES y PT, y la cancelación no muestra nada. |
| RF-25 | `account_deletion_test.dart`: una cuenta de Apple vuelve a entrar y retira el acceso antes de `deleteAccount`; si cancela, no se borra; si la retirada falla, no se borra y avisa; una cuenta de Google no cambia (los tests de la 009 siguen en verde). |
| RNF-1 | El test de claves: las nuevas están en los dos `.arb`, y español y portugués tienen las mismas claves (ya existe). |
| RNF-2 | `UpdateRequiredView`, el botón de Apple, los enlaces y `LegalPageView`: `textContrastGuideline` y `androidTapTargetGuideline` en tema claro y oscuro, y el texto al 200 % en 320 px sin desbordes. |
| RNF-3 | Todo lo anterior con fakes. |
| RNF-4 | `secrets_test.dart`: `.gitignore` cubre `key.properties`, `*.jks`, `*.p8` y `*.p12`, y el repositorio no tiene archivos con esas extensiones. |
| RNF-5 | Manual: Lighthouse en móvil con 4G simulado, en `release-check.md`. **Riesgo:** la primera carga de Flutter Web (el motor más `main.dart.js`) puede pasar de 3 s en 4G. Si se mide más, decide el autor: aceptarlo, o una pantalla de carga con el sello en `index.html` mientras se descarga, que no cuenta como abrir la landing. |
| `settings/app` | `firestore_rules_test.dart`: lectura `if true` y escritura `if false`, y la cabecera cita la 013. Casos del simulador en `release-check.md`. |

## 10. Riesgos

- **RF-25 en Android y Web:** comprobado el 2026-11-26: `revokeTokenWithAuthorizationCode` no hace nada en Android y falla en Web. El autor decidió retirarlo solo en iOS (spec, cambio del 2026-11-26).
- **RNF-5:** puede no cumplirse con Flutter Web (§ 9).
- **Revisión de Apple:** puede pedir cambios que no se ven ahora, por ejemplo una cuenta de prueba para la revisión. `release-check.md` incluye preparar una cuenta de clienta de prueba con su WhatsApp.
- **`.htaccess`:** hay que comprobar en la tarea que `flutter build web` lo copia a `build/web`, porque es un archivo oculto. Si no lo copia, el paso de subida lo copia a mano.

## 11. Cambio del 2026-12-28: ventas de la tienda y seña en las páginas legales
Solo textos (`.arb` ES y PT, `flutter gen-l10n`) y `LegalContent.lastUpdated` = 28/12/2026. No cambian claves, secciones ni datos.

| Clave | Cambio | ES | PT |
| --- | --- | --- | --- |
| `legalPrivacyDataBody` | En el punto de los turnos, tras «el precio» / «preço» | la seña, si la hay, | sinal, se houver, |
| `legalPrivacyDataBody` | Punto nuevo tras el de «Si el salón reserva para ti sin cuenta» | • Si compras ropa en el salón y registramos la venta a tu nombre: las prendas, el precio, la fecha, la forma de pago, las notas de la venta y, si los anotamos, tu nombre y tu WhatsApp. Puede ocurrir aunque no tengas cuenta. | • Se você comprar roupas no salão e registrarmos a venda em seu nome: as peças, o preço, a data, a forma de pagamento, as observações da venda e, se os anotarmos, seu nome e seu WhatsApp. Isso pode acontecer mesmo que você não tenha conta. |
| `legalPrivacyPurposeBody` | Punto nuevo tras el de WhatsApp | • Registrar las ventas, los cambios y las devoluciones de la tienda. | • Registrar as vendas, as trocas e as devoluções da loja. |
| `legalPrivacyRetentionBody` | Frase nueva tras la de los turnos | Las ventas de la tienda se conservan, con el nombre y el WhatsApp que tengan, como registro de ventas del salón, también si eliminas tu cuenta. | As vendas da loja são mantidas, com o nome e o WhatsApp que tiverem, como registro de vendas do salão, mesmo que você exclua sua conta. |
| `legalDeleteKeptBody` | El texto pasa a tener dos puntos y la frase final | • Tus turnos pasados y cancelados, con tu nombre y tu WhatsApp y sin tu foto, como registro de la agenda del salón.\n• Las compras de la tienda registradas a tu nombre, como registro de ventas del salón.\n\nSi quieres que también se borren, escríbenos. | • Seus horários passados e cancelados, com seu nome e seu WhatsApp e sem sua foto, como registro da agenda do salão.\n• As compras da loja registradas em seu nome, como registro de vendas do salão.\n\nSe quiser que eles também sejam apagados, escreva para nós. |

### Interfaces para los tests
- **Montaje:** `pumpWebApp(tester, location: '/privacy' | '/delete-account', stored: {'language': 'es' | 'pt'})`, sin usuario (sin sesión).
- **Página:** cada apartado es un `Text` con su título y otro con su cuerpo completo; todos están construidos aunque no se vean. Los trozos se buscan con `find.textContaining` y los textos literales de la tabla.
- **Fecha:** clave `legalLastUpdated` del `.arb`, con la fecha escrita con `DateFormat.yMMMMd(<idioma>)`.
