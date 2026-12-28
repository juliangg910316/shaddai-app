# Comprobación de la publicación (spec 013)

Los pasos que no se pueden hacer ni probar desde el código: cuentas, consolas, tiendas y la prueba en dispositivos reales. Se hacen en este orden; cada uno depende de los anteriores. Marca cada casilla al terminarla y anota en «Resultado» lo que no salga como se espera.

Proyecto de Firebase: `shaddai-68df1`. Identificador de la app en Android y en iOS: `com.juliangg.shaddai`.

> [!IMPORTANT]
> Ninguna clave privada entra en el repositorio (RNF-4): ni `upload-keystore.jks` ni `key.properties`, ni las claves `.p8` de Apple ni las contraseñas de las tiendas. `.gitignore` ya las excluye, y `test/core/publication/secrets_test.dart` falla si alguna se sube. Guárdalas en un gestor de contraseñas y con una copia fuera del ordenador.

## 1. Cuentas (RF-18)

Cuentas personales del autor (cambio del 2026-12-03): en ellas publicará también sus otras apps. No hace falta el D-U-N-S.

- [ ] Crear la cuenta **personal** de Google Play Console («Para mí», 25 USD, pago único), con el nombre de desarrollador público del autor, y verificar la identidad, el teléfono y un dispositivo Android.
- [ ] Inscribirse en el **Apple Developer Program como persona** (99 USD al año). La App Store mostrará el nombre legal del autor como vendedor.
- [ ] Cumplir las políticas de las tiendas en todas las apps de la cuenta: una suspensión por otra app afectaría también a esta. Si el salón necesita su propia cuenta más adelante, la app se transfiere conservando su identificador, sus instalaciones y sus reseñas.

## 2. Apple (RF-7, RF-8, RF-21)

En [developer.apple.com](https://developer.apple.com/account/resources):

- [ ] En el App ID `com.juliangg.shaddai`, activar **Sign in with Apple** y **Push Notifications**.
- [ ] Crear un **Services ID** (por ejemplo `com.juliangg.shaddai.signin`) para Web y Android, con Sign in with Apple activado:
  - dominio: `shaddai-68df1.firebaseapp.com`;
  - dirección de retorno: `https://shaddai-68df1.firebaseapp.com/__/auth/handler`.
- [ ] Crear una clave `.p8` con **Sign in with Apple** y otra con **Apple Push Notifications service (APNs)**. Apuntar el **Key ID** de cada una y el **Team ID** de la cuenta. Apple solo deja bajar cada clave una vez.
- [ ] En Firebase, **Project settings → Cloud Messaging → Apple app configuration**: subir la clave APNs con su Key ID y el Team ID.
- [ ] En Firebase, **Authentication → Sign-in method → Apple**: activarlo, con el Services ID, el Team ID, el Key ID y la clave de Sign in with Apple.
- [ ] En Xcode, abrir `ios/Runner.xcworkspace` y, en **Signing & Capabilities**, elegir el equipo personal del autor. Comprobar que aparecen **Sign in with Apple** y **Push Notifications** (vienen de `Runner.entitlements`).

## 3. Firebase Authentication y Google (RF-3)

- [ ] **Authentication → Settings → Authorized domains**: añadir `dshaddai.com` y `www.dshaddai.com`.
- [ ] En Google Cloud, **APIs & Services → Credentials**, en el cliente OAuth «Web client (auto created by Google Service)»: añadir `https://dshaddai.com` y `https://www.dshaddai.com` a los orígenes de JavaScript autorizados. Deja `http://localhost:5050` para el desarrollo.

## 4. Google Maps en la web (RF-4)

- [ ] Comprobar que la clave de Maps JavaScript de `web/index.html` está limitada por referente HTTP a `https://dshaddai.com/*`, `https://www.dshaddai.com/*` y `http://localhost:5050/*`, y solo a la API **Maps JavaScript API** (plan D-8). La clave es pública: lo que la protege es esa limitación.

## 5. Android (RF-7)

- [ ] Generar la clave de subida, fuera del repositorio:
  ```bash
  keytool -genkey -v -keystore ~/upload-keystore.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
  ```
- [ ] Crear `android/key.properties` (ignorado por git) con `storePassword`, `keyPassword`, `keyAlias=upload` y `storeFile=<ruta de upload-keystore.jks>`. `android/app/build.gradle.kts` lo usa para firmar la versión de publicación.
- [ ] `flutter build appbundle --release` y subir el `.aab` a la prueba interna de Play Console, con **Play App Signing** activado.
- [ ] Copiar de **Play Console → Configuración → Integridad de la app** los SHA-1 y SHA-256 de la **clave de firma de la app** y de la **clave de subida**, y añadirlos en Firebase, en **Project settings → Your apps → Android**. Sin ellos, Google no deja entrar en la app que baja de Play.
- [ ] Volver a bajar `google-services.json` a `android/app/` y compilar de nuevo.

## 6. Hostinger (RF-1, RF-2, RF-5, RF-12)

- [ ] DNS: `dshaddai.com` (registro A) y `www` (CNAME o A) apuntan al alojamiento de Hostinger.
- [ ] Activar el certificado SSL gratuito para `dshaddai.com` y `www.dshaddai.com`.
- [ ] `flutter build web --release` y comprobar que `build/web/.htaccess` existe (`ls -a build/web`).
- [ ] Subir **todo** el contenido de `build/web`, incluido `.htaccess`, a `public_html`. Al actualizar, reemplazar los archivos antiguos.
- [ ] Comprobar:
  - [ ] `http://dshaddai.com`, `http://www.dshaddai.com` y `https://www.dshaddai.com` llevan a `https://dshaddai.com` (RF-1).
  - [ ] Abrir y **recargar** directamente `https://dshaddai.com/booking`, `/profile`, `/admin`, `/privacy`, `/delete-account` y `/?section=prices`: cada una muestra su página, sin error 404 (RF-2). Una dirección que no existe muestra la landing.
  - [ ] Iniciar sesión con Google en `dshaddai.com` y en `www.dshaddai.com` (RF-3).
  - [ ] El mapa del salón aparece en el contacto de la landing (RF-4).
  - [ ] La pestaña muestra «Studio Shaddai» y el sello. Pegar el enlace en WhatsApp muestra el nombre, la frase y la imagen del sello (RF-5). Si WhatsApp muestra una vista previa vieja, probar con `https://dshaddai.com/?v=1`.
  - [ ] Tras subir una versión nueva, una recarga normal la carga sin borrar la caché (RF-12).

## 7. Reglas de Firestore: `settings/app` (RF-9, RF-10)

Copia antes las reglas publicadas en un archivo aparte. Publica `firestore.rules` de esta rama y, en **Firestore Database → Reglas → Simulador**:

| # | Tipo | Ubicación | Autenticación | Datos | Resultado esperado |
| --- | --- | --- | --- | --- | --- |
| 1 | `get` | `settings/app` | sin sesión | — | **Permitido** (la app lo lee antes de iniciar sesión) |
| 2 | `get` | `settings/app` | clienta | — | **Permitido** |
| 3 | `create` | `settings/app` | admin | `minBuild: 1` | **Denegado** (solo desde la consola) |
| 4 | `update` | `settings/app` | admin | `minBuild: 2` | **Denegado** |
| 5 | `update` | `settings/app` | clienta | `minBuild: 1` | **Denegado** |

- [ ] Casos 1 a 5 correctos.
- [ ] Todavía **no** crear `settings/app`: sin el documento, ninguna versión mínima se aplica (RF-10). Se crea en el paso 12.

## 8. Fichas de las tiendas (RF-18, RF-19)

- [ ] Ficha en **portugués (Brasil)** y en **español**, en las dos tiendas: nombre «Studio Shaddai», descripción (textos listos en `store-listing.md`), icono (el sello) y capturas de Android y de iPhone (claro y oscuro, inicio, servicios, reservas y perfil).
- [ ] Enlace a la política de privacidad: `https://dshaddai.com/privacy`.
- [ ] Enlace al borrado de la cuenta (Play lo pide aparte): `https://dshaddai.com/delete-account`.
- [ ] **Data safety** (Play) y **App Privacy** (App Store Connect), igual que la política: nombre, correo y foto de la cuenta de Google o Apple; WhatsApp; turnos; las compras de la tienda registradas a nombre de una persona (Play: «Historial de compras»; App Store: «Historial de compras»); los dispositivos de los avisos, solo de la admin. Nada se vende ni se usa para publicidad. Los datos viajan cifrados, y la cuenta se puede borrar desde la app y desde la página de borrado.
- [ ] **Informes de errores (spec 015)**, solo de las apps:
  - Play, «Seguridad de los datos»: **Registros de fallos** y **Diagnóstico**, recogidos y no compartidos, para el funcionamiento de la app, y **ID de usuario** si no estaba marcado.
  - Apple, App Privacy: **Crash Data** y **Other Diagnostic Data**, vinculados a la cuenta, para el funcionamiento de la app y sin rastreo.
- [ ] Clasificación por edades (cuestionario de cada tienda) y disponibilidad **solo en Brasil**.
- [ ] Revisar con la autora los textos legales pendientes: el plazo de conservación de los turnos, la edad mínima (18) y el plazo de respuesta (15 días).

## 9. Cuenta de prueba para la revisión de las tiendas

Google Play y Apple revisan la app con una cuenta que les damos; sin ella, suelen rechazarla. La misma cuenta sirve para las dos.

- [ ] Crear una cuenta de Google solo para la revisión, sin verificación en dos pasos (el revisor no puede recibir el código).
- [ ] Entrar con ella una vez en la app y completar su nombre y su WhatsApp, para que tenga ficha de clienta. No darle el rol de admin: el revisor vería los datos de las clientas reales.
- [ ] Nota en inglés para las dos tiendas (con un móvil en inglés, la app sale en español):
  ```
  The app has no username/password of its own. Tap "Continuar con Google" (Spanish) / "Continuar com o Google" (Portuguese) and choose the Google account above. Its name and WhatsApp are already saved.
  To book: open the "Turnos" / "Horários" tab, pick a service, a day and a time, and confirm.
  The account can be deleted in "Perfil" > "Eliminar mi cuenta"; please keep it for future reviews.
  The "Admin" area is only for the salon owner and is not available to clients.
  ```
- [ ] **Play Console → Contenido de la app → Acceso a la app**: «Client account», el correo y la contraseña de esa cuenta y la nota. En los métodos de creación de cuentas, solo **OAuth** (Google y Apple), y el enlace de borrado `https://dshaddai.com/delete-account`.
- [ ] **App Store Connect → App Review Information**: el correo, la contraseña y la nota.
- [ ] Si cambia la contraseña de la cuenta, actualizarla en las dos tiendas: la usan en cada versión nueva.
- [ ] Cancelar después en la agenda los turnos que deje la revisión.

## 10. Prueba previa (RF-7, RF-8, RF-20, RF-21)

La prueba interna de Play y TestFlight, con la admin y al menos dos clientas invitadas, con la app que baja de las tiendas (no la de `flutter run`).

- [ ] **Prueba cerrada de Google Play** (RF-20a, solo antes de la primera publicación): crear la pista de prueba cerrada con el mismo `.aab`, invitar a unas 15 personas con cuenta de Google (mínimo 12), que acepten, instalen y sigan apuntadas **14 días seguidos**. Anotar lo que encuentren y, al terminar, pedir el **acceso a producción** en el panel (cuestionario sobre la prueba).

- [ ] **Google en las apps de las tiendas** (RF-7): entrar con Google en Android y en iPhone.
- [ ] **Apple en las tres plataformas** (RF-21 a RF-26):
  - [ ] iPhone: la hoja de Apple del sistema. Probar a ocultar el correo.
  - [ ] Android: la página de Apple en el navegador.
  - [ ] Web: la ventana de Apple.
  - [ ] Una cuenta nueva de Apple sin nombre pide «Tu nombre» y el WhatsApp antes de reservar (RF-23).
  - [ ] Con el mismo correo que una cuenta de Google, dice que se entre con Google (RF-24).
  - [ ] Cerrar la ventana de Apple deja la pantalla como estaba, sin aviso (RF-26).
  - [ ] Borrar una cuenta de Apple desde el **iPhone**: después, en Ajustes → [tu nombre] → Iniciar sesión con Apple, Studio Shaddai ya no aparece (RF-25).
  - [ ] Borrar una cuenta de Apple desde **Android o la web**: el diálogo explica appleid.apple.com (RF-25).
- [ ] **Aviso push en el iPhone** (RF-8): con la admin en un iPhone y los avisos permitidos, una clienta reserva, edita y cancela; llega cada aviso, y tocarlo abre la agenda de ese día.
- [ ] **Versión mínima** (RF-9 a RF-11), con un documento de prueba en la consola:
  - [ ] Crear `settings/app` con `minBuild` (número **entero**) igual a la compilación instalada + 1. Al abrir la app o volver a ella, aparece la pantalla de actualizar, en el idioma elegido, y el botón abre la tienda.
  - [ ] Bajar `minBuild` a la instalada: la siguiente vez que se abre o vuelve, la app funciona.
  - [ ] En la web no aparece nunca (RF-12).
  - [ ] **Borrar `settings/app`** al terminar.
- [ ] Enlaces de privacidad desde el inicio de sesión y el perfil: abren el navegador en el idioma elegido (RF-16, RF-17).
- [ ] La admin y las clientas recorren reservar, editar, cancelar, el perfil y el panel, y el autor aprueba la versión (RF-20).

## 11. Velocidad de la web (RNF-5)

- [ ] En Chrome, en una ventana de incógnito, abrir `https://dshaddai.com`, **DevTools → Lighthouse**, modo **Navigation**, dispositivo **Mobile** (simula 4G). Apuntar el tiempo hasta que se ve la landing en «Resultado».
- [ ] Si pasa de 3 s, decide el autor (plan § 9): aceptarlo, o mostrar el sello en `index.html` mientras se descarga la app.

## 12. Publicar, y después (RF-9, RF-20)

- [ ] Publicar en las dos tiendas, para todas, solo después de aprobar la prueba previa.
- [ ] El mismo día: quitar de `web/index.html` el `<meta name="robots" content="noindex">` provisional (la web sube antes que las apps porque las tiendas piden sus páginas legales, pero no se indexa hasta el lanzamiento), `flutter build web --release` y volver a subirla (§ 6). Después, en **Google Search Console**, añadir `dshaddai.com` y pedir la indexación de `https://dshaddai.com`.
- [ ] Cuando la App Store dé el id de la app (el número de `https://apps.apple.com/app/id…`), ponerlo en `appStoreId` (`lib/core/app_version.dart`). Llega a las clientas con la **siguiente** versión; hasta entonces, el botón busca la app en la tienda de Brasil.
- [ ] Solo cuando **las dos** tiendas tengan la versión publicada: crear `settings/app` con `minBuild` (entero) igual a la compilación más antigua que se acepta. Nunca por encima de la publicada: las clientas quedarían bloqueadas hasta bajarla (casos límite de la spec).
- [ ] En cada versión nueva: subir la compilación en `pubspec.yaml` (tras el `+`) y en `appBuild` (`lib/core/app_version.dart`); `app_version_test` comprueba que coinciden.

## Resultado

- [ ] Cuentas personales del autor activas en las dos tiendas.
- [ ] Prueba cerrada de Google Play terminada (12 personas, 14 días) y acceso a producción concedido.
- [ ] Apple configurado: App ID, Services ID, claves en Firebase.
- [ ] Dominios y orígenes de Google autorizados.
- [ ] Web publicada en `https://dshaddai.com` y comprobada (paso 6).
- [ ] Casos 1 a 5 del simulador correctos.
- [ ] Fichas, declaraciones de datos y cuenta de prueba listas.
- [ ] Prueba previa aprobada en Android, iPhone y Web.
- [ ] Lighthouse (4G, móvil): ___ s hasta ver la landing.
- [ ] Publicada en Google Play el ___ y en la App Store el ___.
- [ ] `appStoreId` puesto y `settings/app.minBuild` fijado.

Notas:
