# Tareas 013 — Publicación
Estado: aprobada

Spec: `specs/013-publicacion/spec.md` (aprobada). Plan: `specs/013-publicacion/plan.md` (aprobado el 2026-11-24).

Datos que da el autor antes de la tarea que los usa:
- T2: la clave de Maps JavaScript para Web, limitada a `dshaddai.com`, `www` y `localhost:5050`.
- T3: la razón social, el CNPJ, el correo y el WhatsApp de privacidad, y su revisión del texto legal.
- T10: el id de la App Store, en cuanto exista la app en App Store Connect. Hasta entonces se queda pendiente en `release-check.md`.

- [x] **T1. Versión mínima: lógica, lectura y pantalla de actualizar** (`app_version.dart`, `update_logic.dart`, `config_repository.dart`, `app_update_provider.dart`, `app_update_gate.dart`, `update_required_view.dart`, `main.dart`, `firestore.rules`, `.arb`; plan § 2, § 3, § 5, D-1, D-2, D-9). RF-9 a RF-12, RNF-1 a RNF-3
  - Tests:
    - `update_logic_test.dart`:
      - `parseMinBuild` con un entero, un double, un texto, un negativo, 0 y `null`;
      - `mustUpdate` con la mínima menor, igual o mayor, sin mínima y en Web.
    - `app_version_test.dart`: `appBuild` es el número de `pubspec.yaml`.
    - `fake_config` con `fetchMinBuild`.
    - `app_update_gate_test.dart`:
      - la pantalla tapa la app, en ES y PT;
      - «Actualizar» abre el enlace de Play o de la App Store (`RecordingLinkLauncher`);
      - un fallo de lectura deja usar la app;
      - al bajar la mínima, el siguiente `resumed` vuelve a la app;
      - en Web no se consulta.
    - Contraste y texto al 200 % de la pantalla, en tema claro y oscuro.
    - `firestore_rules_test.dart`: `settings/app` con lectura `if true` y escritura `if false`; la cabecera cita la 013.
  - Hecho cuando: las claves `updateRequired*` están en los dos `.arb` y `flutter gen-l10n` está ejecutado, `AppUpdateGate` está en el `builder` por fuera de `AdminPushGate`, y todo está en verde.

- [x] **T2. Web: direcciones sin `#`, Hostinger y página** (`main.dart`, `pubspec.yaml`, `web/.htaccess`, `web/index.html`, `web/manifest.json`, `web/og-image.png`, y el mapa en el contacto de la landing: `landing_page.dart`, `google_map_container.dart` (añadido por el autor el 2026-11-25, porque la clave sola no muestra el mapa); plan § 2, D-3, D-8). RF-1, RF-2, RF-4, RF-5, RF-12
  - Tests: `test/web/web_config_test.dart` lee los archivos y comprueba:
    - `.htaccess`: fuerza HTTPS, `www` a `dshaddai.com` con 301, las rutas que no son un archivo sirven `index.html`, y `no-cache` para `index.html`, `flutter_bootstrap.js` y `version.json`;
    - `index.html`: `lang="pt-BR"`, título y descripción en portugués, `og:title`, `og:description`, `og:image` absoluta, `og:url` y `og:locale`, y una clave de Maps que no es el placeholder;
    - `manifest.json`: «Studio Shaddai», sin «A new Flutter project» ni el azul de la plantilla;
    - `og-image.png` existe y mide 1200×630;
    - `main.dart` llama a `usePathUrlStrategy`.

    `web_map_test.dart`: el contacto de la landing ancha y estrecha tiene el mapa con su etiqueta; en la web, la rueda mueve la página (`cooperative`) y no se pide la ubicación.
  - Hecho cuando:
    - `flutter build web --release` deja `.htaccess` en `build/web`; si no, `release-check.md` lo dice (plan § 10);
    - con `flutter run -d chrome --web-port 5050`, la dirección es `/booking` (sin `#`) y la landing sigue funcionando;
    - todo está en verde.

- [x] **T3. Páginas legales en la web** (`legal_links.dart`, `legal_content.dart`, `legal_page_view.dart`, `app_router.dart`, `redirect_logic.dart`, `.arb`; plan § 2, § 7, D-4, D-5). RF-13 a RF-15, RNF-1, RNF-2
  - Tests:
    - `legal_links_test.dart`: rutas, `legalPageUri` (ES y PT) y `languageFromQuery` (`es`, `pt`, otro valor, vacío).
    - Tablas de `resolveRedirect`: `/privacy` y `/delete-account` sin sesión y sin WhatsApp no redirigen.
    - `legal_page_test.dart` con `pumpWebApp`, sin sesión:
      - cada página en ES y PT, con todas sus secciones, el CNPJ, el correo y el WhatsApp de `LegalContent`;
      - el enlace a la otra página;
      - `?lang=pt` la abre en portugués;
      - «Ler em português» / «Leer en español» cambia el idioma.
    - Contraste y texto al 200 % en 320 px, en tema claro y oscuro.
    - Las claves `legal*` están en los dos `.arb`.
  - Hecho cuando: el autor revisa el texto de las dos páginas en ES y PT, `flutter gen-l10n` está ejecutado y todo está en verde.

- [x] **T4. Enlaces a la política** (`legal_link.dart`, `footer_section.dart`, `google_sign_in_controls.dart`, `profile_view.dart`, `.arb`; plan § 3, § 4). RF-16, RF-17
  - Tests:
    - En Web (`pumpWebApp`), el pie de la landing, `/login` y el perfil tienen «Política de privacidad», que lleva a `/privacy`.
    - En móvil (`pumpMobileApp`), `LoginView`, la invitación de Reservas y el perfil abren `https://dshaddai.com/privacy?lang=es` o `?lang=pt` (`RecordingLinkLauncher`), según el idioma elegido.
    - El destino del enlace mide 48 px como mínimo.
  - Hecho cuando: `privacyPolicyLink` está en los dos `.arb` y todo está en verde.

- [x] **T5. Apple: datos y controlador** (`auth_repository.dart`, `auth_errors.dart`, `auth_failure.dart`, `auth_provider.dart`, `auth_error_text.dart`, `fake_auth.dart`, `.arb`; plan § 2, § 3). RF-22, RF-24, RF-26
  - Tests:
    - `auth_errors_test.dart`: `account-exists-with-different-credential` da `useGoogle`; cada código de cancelación da `cancelled`; uno desconocido da `unknown`.
    - `auth_controller_test.dart`, con el `FakeAuthRepository` y su `signInWithApple`:
      - una persona nueva → ficha de clienta sin foto y, si Apple no da nombre, con el nombre vacío;
      - una existente no se vuelve a crear;
      - bloqueada → `blocked` y cierra la sesión;
      - `null` → `cancelled`;
      - el error de la cuenta existente → `useGoogle`.
    - `authErrorMessage(useGoogle)` en ES y PT.
  - Hecho cuando: `authUseGoogleAccount` está en los dos `.arb` y todo está en verde. Google sigue igual: los tests de las specs 003 y 005 siguen en verde.

- [x] **T6. Apple: el botón** (`apple_brand_button.dart`, `sign_in_controls.dart` (renombra `google_sign_in_controls.dart`), `assets/images/apple_logo.svg`, `pubspec.yaml`, `Runner.entitlements`, `no_hardcoded_style_test.dart`, `.arb`; plan § 2, D-10). RF-21, RNF-2, RNF-6
  - Tests: `sign_in_controls_test.dart`:
    - el botón de Apple está, debajo del de Google, en `/login` y en la invitación de Reservas, en Web y en móvil;
    - el texto «Iniciar sesión con Apple» / «Iniciar sessão com a Apple»;
    - negro con texto blanco en tema claro, y blanco con texto negro en oscuro;
    - 44 px de alto como mínimo;
    - tocarlo llama a `signInWithApple`;
    - mientras se inicia sesión, la rueda sustituye a los dos botones.

    El botón es una excepción listada en `no_hardcoded_style_test`. Un test de estructura comprueba que `Runner.entitlements` tiene `com.apple.developer.applesignin`.
  - Hecho cuando: `appleSignInAction` está en los dos `.arb` y todo está en verde.

- [x] **T7. El nombre en la captura** (`profile_completion.dart`, `redirect_logic.dart`, `user_repository.dart`, `phone_capture_view.dart`, `fake_session.dart`/`fake_auth.dart`, `.arb`; plan § 2, § 3, § 5). RF-23
  - Tests:
    - `profile_completion_test.dart`: `needsName` con el nombre vacío o solo espacios, y `isProfileComplete`.
    - Tablas de `resolveRedirect`: sin nombre, a la captura con `next`, en móvil y en Web; con nombre y WhatsApp, como hoy.
    - `phone_capture_view_test.dart`:
      - el campo «Tu nombre» solo si falta;
      - es obligatorio y muestra `captureNameRequired`;
      - guarda nombre y WhatsApp con `completeProfile` y vuelve a `next`;
      - sin campo de nombre, la pantalla queda como hoy (los tests de las specs 003 y 009 siguen en verde).
  - Hecho cuando: `captureNameLabel` y `captureNameRequired` están en los dos `.arb`, `updatePhoneNumber` ya no se usa en la captura, y todo está en verde.

- [x] **T8. Borrar una cuenta de Apple** (`auth_repository.dart`, `account_deletion_provider.dart`, `fake_auth.dart`; plan § 3, D-6). RF-25
  - Comprobado el 2026-11-26: `revokeTokenWithAuthorizationCode` solo funciona en iOS. El autor decidió retirarlo solo en iOS; en Android y Web el diálogo de borrado y la página `/delete-account` explican cómo quitarlo en appleid.apple.com (`.arb`, `delete_account_dialog.dart`).
  - Tests: `account_deletion_test.dart`:
    - en iOS, una cuenta de Apple vuelve a entrar, retira el acceso con el código y después llama a `deleteAccount`, en ese orden;
    - en Android y Web, una cuenta de Apple se borra sin volver a entrar ni retirar, y el diálogo muestra cómo quitar el acceso en appleid.apple.com (ES y PT);
    - si cancela la nueva entrada, no se borra ni se retira nada;
    - si la retirada falla, no se borra y devuelve el fallo, que da el aviso de siempre;
    - una cuenta de Google sigue igual (los tests de la 009 siguen en verde).
  - Hecho cuando: todo está en verde.

- [x] **T9. Nombre, iconos y secretos de las apps** (`pubspec.yaml`, `flutter_launcher_icons`, `AndroidManifest.xml`, `values{,-pt}/strings.xml`, `Info.plist`, los iconos de Android, iOS y Web, y `.gitignore`; plan § 2, D-7). RF-6, RNF-4
  - Tests:
    - `platform_config_test.dart`: `android:label="@string/app_name"` con «Studio Shaddai» en `values` y `values-pt`, y `CFBundleDisplayName` = «Studio Shaddai».
    - `secrets_test.dart`: `.gitignore` cubre `key.properties`, `*.jks`, `*.p8` y `*.p12`, y `git ls-files` no tiene archivos con esas extensiones.
  - Hecho cuando:
    - `dart run flutter_launcher_icons` generó los iconos del sello: adaptativo en Android, todos los tamaños en iOS, y `favicon` e iconos en Web;
    - el autor los ve bien en el emulador y en el simulador;
    - todo está en verde.

- [x] **T10. Comprobación de la publicación y documentos** (`specs/013-publicacion/release-check.md`, `CLAUDE.md`, `docs/ESPECIFICACION.md`, `MEMORY.md`; plan § 6, § 10). RF-1 a RF-8, RF-18 a RF-20, RNF-5
  - Tests: ninguno nuevo. Las suites completas de Flutter y de `functions/` en verde.
  - Hecho cuando:
    - `release-check.md` tiene, en orden y con casillas, los pasos 1 a 9 del plan, además de:
      - los casos del simulador de `settings/app` (leer sin sesión → permitido; escribir como admin → denegado);
      - la prueba de Apple en las tres plataformas;
      - un aviso push real en el iPhone;
      - la medida de Lighthouse en 4G (RNF-5);
      - la cuenta de prueba para la revisión de Apple;
      - poner el id de la App Store en `StoreLinks.ios` y fijar `minBuild` solo después de publicar en las dos tiendas;
      - la sección «Resultado» para el autor;
    - `CLAUDE.md` explica la versión mínima (`settings/app`, `appBuild`, la puerta), las páginas legales y sus enlaces, las direcciones sin `#` con `.htaccess`, y el inicio de sesión con Apple (cómo se borra la cuenta y la captura del nombre);
    - `docs/ESPECIFICACION.md` tiene la 013 al día, con «Iniciar sesión con Apple» en el acceso;
    - `MEMORY.md` tiene el estado y las lecciones;
    - `dart format`, `flutter analyze`, `flutter test`, `npm test` y `npm run build` pasan.

- [x] **T11. Apple solo en dispositivos de Apple (cambio del 2026-12-09)** (`auth/logic/apple_sign_in.dart`, `platform_provider.dart`, `sign_in_controls.dart`, sus tests; `CLAUDE.md`, `MEMORY.md`; plan § 2, D-11). RF-21, RF-21a
  - Tests: `apple_sign_in_test.dart` con cada `TargetPlatform`; en `sign_in_controls_test.dart`, sin botón de Apple con el provider en `false` (inicio de sesión e invitación, Web y móvil) y con él en `true` como hasta ahora.
  - Hecho cuando: en la app de Android y en la web desde Windows o Linux solo se ve Google; en la app de iOS y en la web desde un Mac o un iPhone se ven los dos; `dart format`, `flutter analyze` y `flutter test` pasan.

- [x] **T12. Ventas de la tienda y seña en las páginas legales (cambio del 2026-12-28)** (`app_es.arb`, `app_pt.arb`, localizaciones generadas, `legal_content.dart`; plan § 11). RF-13, RF-14
  - Tests: los propios que comprueben los textos o la fecha se adaptan; no hacen falta nuevos si los de aceptación lo cubren.
  - Hecho cuando: CA-1 a CA-3 y toda la suite en verde, y `dart format` y `flutter analyze` sin nada que señalar.
