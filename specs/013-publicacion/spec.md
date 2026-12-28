# Spec 013 — Publicación
Estado: aprobada

## Contexto y objetivo
La app ya hace todo lo de la versión 1 (specs 001 a 012), pero solo funciona en los equipos del autor: no está en Google Play ni en la App Store, la web no está en dshaddai.com, los avisos push reales en iOS no llegan, y no hay política de privacidad. Las tiendas la exigen, y la LGPD de Brasil también, porque la app guarda nombre, correo, foto, WhatsApp y turnos de las clientas.

El objetivo es que cualquier clienta de Curitiba pueda instalar la app desde Google Play o la App Store, o abrir dshaddai.com, y usarla igual que hoy; que sepa qué datos se guardan y cómo borrarlos; que una app vieja nunca se quede rota sin decir por qué; y que la App Store la acepte, para lo que hace falta ofrecer también «Iniciar sesión con Apple» (cambio del 2026-11-24).

## Usuarios
- **Visitante sin sesión**: abre dshaddai.com o instala la app; ve la política de privacidad y cómo borrar la cuenta sin iniciar sesión.
- **Clienta**: usa la app publicada como hasta ahora, y puede entrar con Google o con Apple. Si su app es demasiado vieja, se le pide que la actualice.
- **Admin**: usa la app publicada y recibe los avisos push también en iPhone.
- **Autor**: desarrollador y dueño de la app (el salón es suyo y de su esposa). La publica con sus cuentas personales de desarrollador, fija la versión mínima y mantiene las fichas de las tiendas.

## Historias de usuario
- HU-1. Como clienta, quiero instalar la app desde la tienda de mi teléfono o abrir dshaddai.com para reservar sin pedírselo a nadie.
- HU-2. Como clienta, quiero leer en mi idioma qué datos guarda el salón y cómo borrar mi cuenta, para confiar en la app.
- HU-3. Como admin, quiero recibir los avisos de reservas en mi iPhone igual que en Android.
- HU-4. Como clienta con una app vieja, quiero que se me diga que la actualice, en lugar de ver errores que no entiendo.
- HU-5. Como autor, quiero probar cada versión con la admin y algunas clientas antes de que llegue a todas.
- HU-6. Como clienta con iPhone, quiero entrar con mi cuenta de Apple, sin tener que usar Google ni mostrar mi correo.

## Definiciones
- **Responsable de los datos**: Studio Shaddai, como empresa con su CNPJ, con un correo y un WhatsApp de contacto para la privacidad. Los datos exactos los da el autor antes de publicar.
- **Páginas legales**: la política de privacidad y la página de borrado de la cuenta, públicas en dshaddai.com, en español y en portugués.
- **Versión mínima**: la versión más antigua de la app de Android/iOS que el servidor deja usar. La fija el autor.
- **Correo oculto de Apple**: la dirección que Apple da en lugar del correo real si la persona elige ocultarlo; los mensajes que se le envíen llegan a su correo real.
- **Prueba previa**: la prueba interna de Google Play y TestFlight de Apple, con la admin y algunas clientas invitadas, antes de publicar para todas.
- **Cuenta de desarrollador**: la cuenta personal del autor en cada tienda, con la que también publica sus otras apps (cambio del 2026-12-03). En la tienda, el desarrollador es el autor; el nombre de la app es «Studio Shaddai», y la responsable de los datos sigue siendo Studio Shaddai con su CNPJ.
- **Prueba cerrada**: la prueba de Google Play que exige a las cuentas personales nuevas antes de su primera publicación: al menos 12 personas invitadas con la app instalada durante 14 días seguidos.

## Requisitos funcionales

### Web en dshaddai.com
- RF-1: EL SISTEMA sirve la web en https://dshaddai.com, con HTTPS, y lleva https://www.dshaddai.com y http:// a esa dirección.
- RF-2: CUANDO una persona abre o recarga directamente cualquier dirección de la web (por ejemplo, la reserva, el perfil, la agenda o una sección de la landing), EL SISTEMA muestra esa página como al navegar dentro de la web, sin un error del servidor.
- RF-3: EL SISTEMA permite iniciar sesión con Google desde dshaddai.com y desde www.dshaddai.com.
- RF-4: EL SISTEMA muestra en la web el mapa del salón, como en Android/iOS.
- RF-5: EL SISTEMA da a la web su título, su descripción, su icono y su vista previa al compartir el enlace (nombre, sello y una frase del salón), en portugués por defecto.

### Android e iOS
- RF-6: EL SISTEMA muestra «Studio Shaddai» como nombre de la app bajo su icono, y el sello del salón como icono, en Android y en iOS.
- RF-7: EL SISTEMA permite iniciar sesión con Google y con Apple en la app instalada desde Google Play y desde la App Store, no solo en las versiones de desarrollo.
- RF-8: CUANDO una clienta reserva, edita o cancela un turno, EL SISTEMA avisa a la admin también en iPhone, como hace en Android (spec 011).

### Versión mínima
- RF-9: CUANDO la app de Android/iOS se abre o vuelve a primer plano y su versión es más antigua que la versión mínima, EL SISTEMA muestra una pantalla, en el idioma elegido, que pide actualizar, con un botón que abre la app en su tienda, y no deja usar el resto de la app.
- RF-10: SI la versión mínima no se puede leer (sin conexión o sin fijar), ENTONCES EL SISTEMA deja usar la app como siempre.
- RF-11: CUANDO el autor baja la versión mínima por debajo de la instalada, EL SISTEMA deja usar la app la próxima vez que se abra o vuelva a primer plano, sin reinstalarla.
- RF-12: EL SISTEMA no aplica la versión mínima en la web, que siempre carga la última versión.

### Privacidad y borrado de la cuenta
- RF-13: EL SISTEMA publica en dshaddai.com una política de privacidad, en español y en portugués, que dice quién es la responsable de los datos (Studio Shaddai, con su CNPJ), qué datos guarda (los de la cuenta de Google o de Apple, el WhatsApp, los turnos con su seña, las ventas de la tienda registradas a nombre de una persona y, solo para la admin, los dispositivos de los avisos), para qué, con quién se comparten (los servicios de Google que alojan la app), cuánto tiempo se guardan, qué derechos tiene la persona según la LGPD y cómo ejercerlos (correo y WhatsApp de contacto).
- RF-14: EL SISTEMA publica en dshaddai.com una página, en español y en portugués, que explica cómo borrar la cuenta desde la app (spec 009), qué se borra y qué se conserva (los turnos y las ventas de la tienda registradas a su nombre), y cómo pedir el borrado por correo o WhatsApp a quien ya no tenga la app.
- RF-15: EL SISTEMA muestra las páginas legales sin iniciar sesión y en el idioma elegido, con un enlace para cambiar al otro idioma.
- RF-16: EL SISTEMA enlaza la política de privacidad desde el pie de la landing en la web, desde la pantalla de inicio de sesión (en todas las plataformas) y desde el perfil (en todas las plataformas).
- RF-17: CUANDO una persona toca uno de esos enlaces en Android/iOS, EL SISTEMA abre la página en el navegador.

### Tiendas
- RF-18: EL SISTEMA está en Google Play y en la App Store, publicada con las cuentas personales de desarrollador del autor (cambio del 2026-12-03), disponible en Brasil, con su ficha en portugués y en español: nombre, descripción, icono, capturas de pantalla de Android/iOS y el enlace a la política de privacidad.
- RF-19: EL SISTEMA declara en cada tienda los datos que recoge y para qué, igual que la política de privacidad, y que la cuenta se puede borrar desde la app y desde la página de borrado.
- RF-20: CUANDO hay una versión nueva, EL SISTEMA pasa primero por la prueba previa (prueba interna de Google Play y TestFlight) con la admin y las clientas invitadas, y solo después de que el autor la apruebe se publica para todas.
- RF-20a: ANTES de la primera publicación en Google Play, EL SISTEMA pasa por la prueba cerrada (al menos 12 personas invitadas durante 14 días seguidos) y el autor pide el acceso a producción; sin él no se publica (cambio del 2026-12-03).

### Iniciar sesión con Apple (cambio del 2026-11-24)
- RF-21: EL SISTEMA ofrece «Iniciar sesión con Apple» junto a «Iniciar sesión con Google» en la pantalla de inicio de sesión y en la invitación a iniciar sesión de Reservas, solo en los dispositivos de Apple: en la app de iOS y en la web abierta desde un iPhone, un iPad o un Mac (cambio del 2026-12-09).
- RF-21a: MIENTRAS la app es la de Android, o la web se abre desde otro sistema (Windows, Linux, Android, ChromeOS…), EL SISTEMA no muestra «Iniciar sesión con Apple»; solo ofrece Google (cambio del 2026-12-09).
- RF-22: CUANDO una persona entra con Apple, EL SISTEMA la trata igual que a quien entra con Google: crea su ficha como clienta la primera vez, le pide su WhatsApp si no lo tiene, y la rechaza si está bloqueada.
- RF-23: SI Apple no da el nombre de la persona, ENTONCES EL SISTEMA se lo pide junto al WhatsApp, antes de dejarla reservar.
- RF-24: SI la persona ya tiene una cuenta con Google con el mismo correo, ENTONCES EL SISTEMA no crea otra cuenta y le dice que entre con Google.
- RF-25: CUANDO una persona que entró con Apple borra su cuenta (spec 009) desde la app de iOS, EL SISTEMA también retira el acceso de la app en su cuenta de Apple; CUANDO la borra desde Android o la web, EL SISTEMA la borra igual y le explica cómo retirar ese acceso ella misma en appleid.apple.com (cambio del 2026-11-26: Firebase solo lo permite en iOS).
- RF-26: SI la persona cancela el inicio de sesión con Apple o este falla, ENTONCES EL SISTEMA la deja donde estaba, con el aviso de error que ya existe si falló.

## Requisitos no funcionales
- RNF-1: Los textos nuevos de la app (pantalla de actualizar, enlaces legales e inicio de sesión con Apple) van en español y en portugués (RC-1); el contenido de las páginas legales también.
- RNF-2: La pantalla de actualizar, los enlaces legales y el botón de Apple cumplen el contraste AA y funcionan con el lector de pantalla y con el texto al 200 %, en tema claro y oscuro.
- RNF-3: La lógica de la versión mínima y el inicio de sesión con Apple se prueban con tests sin Firebase real.
- RNF-4: Ninguna clave privada (firma de Android, claves de Apple para los avisos y para iniciar sesión, contraseñas de las tiendas) se guarda en el repositorio.
- RNF-5: La web abre la landing en menos de 3 segundos con una conexión 4G normal, la primera vez.
- RNF-6: El botón de Apple sigue la guía de Apple (su logotipo, su texto y sus colores, en blanco o negro según el tema), como el de Google sigue la suya.

## Plataformas
- **Web:** se publica en dshaddai.com (Hostinger). Lleva las páginas legales y su enlace en el pie de la landing y en el inicio de sesión. No tiene versión mínima. Iniciar sesión con Apple solo se ofrece desde un iPhone, un iPad o un Mac, y abre la ventana de Apple.
- **Android:** Google Play, cuenta personal del autor; prueba cerrada antes de la primera publicación y prueba interna antes de cada una. Versión mínima y enlaces legales en el inicio de sesión y el perfil. Sin «Iniciar sesión con Apple» (cambio del 2026-12-09).
- **iOS:** App Store, cuenta personal del autor (la tienda muestra su nombre legal como vendedor), TestFlight antes de cada publicación. Avisos push reales a la admin. Iniciar sesión con Apple usa la hoja del sistema (Face ID o código). Versión mínima y enlaces legales en el inicio de sesión y el perfil.

## Navegación
- **Web:** pie de la landing → política de privacidad; inicio de sesión → política de privacidad; perfil → política de privacidad. Desde la política se llega a la página de borrado y se vuelve a la landing con el logo. Las páginas legales tienen su propia dirección, que se puede abrir y compartir.
- **Android/iOS:** inicio de sesión (y la invitación a iniciar sesión de Reservas) y Perfil → abren la política en el navegador. La pantalla de actualizar sustituye a toda la app, sin barra de navegación; su único botón lleva a la tienda.

## Casos límite
- La clienta abre la app sin conexión: no se puede leer la versión mínima y la app funciona como siempre (RF-10); al volver la conexión y la app a primer plano, se comprueba (RF-9).
- La app vieja está a mitad de una reserva cuando la vuelve a primer plano por debajo de la mínima: se muestra la pantalla de actualizar y lo elegido se pierde.
- El autor sube la versión mínima por error por encima de la publicada: las clientas ven la pantalla de actualizar sin poder hacer nada hasta que la baje (RF-11). La versión mínima se cambia solo después de publicar la versión nueva en las dos tiendas.
- La versión de iOS tarda más en aprobarse que la de Android: la versión mínima no sube hasta que las dos estén publicadas.
- Alguien abre una dirección de la web que no existe: ve la landing, como hoy.
- Alguien que borró la app pide borrar su cuenta por correo: el salón la borra a mano siguiendo lo que dice la página de borrado (RF-14).
- La admin tiene la app en un iPhone y en un Android: recibe los avisos en los dos (spec 011).
- Una clienta entra con Apple en el iPhone y después abre la web desde un Mac o el iPhone: entra con Apple también allí y ve su misma cuenta (RF-21).
- Una clienta que creó su cuenta con Apple abre la app de Android o la web desde Windows o Linux: no ve el botón de Apple y no puede entrar con esa cuenta ahí; entra desde un dispositivo de Apple. Aceptado por el autor (cambio del 2026-12-09, RF-21a).
- Un iPad con Safari se presenta a la web como un Mac: sigue siendo un dispositivo de Apple y ve el botón.
- Una clienta oculta su correo al entrar con Apple: su ficha guarda el correo oculto; la admin ve su nombre y su WhatsApp como siempre.
- Una clienta entra con Apple por segunda vez en otro dispositivo: Apple ya no da su nombre, pero su ficha ya lo tiene y no se le vuelve a pedir (RF-23).
- Una clienta con cuenta de Google usa Apple con el mismo correo: no se crea otra cuenta; se le dice que entre con Google (RF-24).
- Una clienta bloqueada entra con Apple: se la rechaza igual que con Google (RF-22).
- Menos de 12 personas siguen en la prueba cerrada los 14 días: Google no da el acceso a producción y la prueba se repite; por eso se invita a unas 15 (RF-20a).
- Google o Apple suspenden la cuenta del autor por otra de sus apps: la app del salón cae con ella. El autor cumple las políticas de las tiendas en todas sus apps; si el salón necesita su propia cuenta más adelante, la app se transfiere a ella conservando su identificador, sus instalaciones y sus reseñas.
- Una clienta ve el nombre del autor como desarrollador en la tienda: la ficha y la política dicen que la app es de Studio Shaddai, responsable de los datos (RF-13).

## Casos de aceptación
Solo del cambio del 2026-12-28; el resto de la spec es anterior a los tests de aceptación.
- CA-1 (RF-13): Dada una visitante sin sesión en la web, en español y en portugués, cuando abre la política de privacidad, entonces lee que se guardan la seña de los turnos y las ventas de la tienda registradas a su nombre (también sin cuenta), para qué, y que las ventas se conservan aunque elimine su cuenta.
- CA-2 (RF-14): Dada una visitante sin sesión en la web, en español y en portugués, cuando abre la página de borrado de la cuenta, entonces lee que se conservan los turnos y las compras registradas a su nombre, y que puede pedir que también se borren.
- CA-3 (RF-13, RF-14): Dadas las dos páginas en los dos idiomas, cuando se abren, entonces muestran como última actualización el 28 de diciembre de 2026.

## Fuera de alcance
- Borrar una venta de la tienda, o quitarle el nombre, desde la app: si una persona lo pide, lo hace el autor en la consola de Firebase (cambio del 2026-12-28).
- Términos de uso que la clienta acepte al registrarse.
- Una pantalla de la admin para cambiar la versión mínima: la cambia el autor.
- Analítica, informes de fallos o reseñas desde la app.
- Publicar fuera de Brasil o en otras tiendas.
- Avisos push a clientas (campañas, recordatorios).
- Avisar de una versión nueva sin obligar a actualizar.
- Instalar la web como app (PWA) o usarla sin conexión.
- Unir en una sola cuenta la de Google y la de Apple de la misma persona.
- Otros métodos de inicio de sesión (correo y contraseña, teléfono, Facebook).
- Cuentas de organización a nombre de Studio Shaddai y el número D-U-N-S (cambio del 2026-12-03); transferir la app a ellas queda para más adelante.

## Criterios de finalización
- dshaddai.com abre la landing con HTTPS; recargar cualquier página de la web muestra esa página; el inicio de sesión con Google funciona allí.
- La app está publicada en Google Play y en la App Store en Brasil, con su ficha en PT y ES, la declaración de datos y la política de privacidad aprobadas por las tiendas.
- La versión publicada pasó por la prueba previa con la admin y al menos dos clientas en Android y en iOS.
- La prueba cerrada de Google Play terminó con al menos 12 personas durante 14 días y Google dio el acceso a producción.
- La admin recibe un aviso push real en un iPhone.
- Con la versión mínima por encima de la instalada, la app muestra la pantalla de actualizar en ES y PT; al bajarla, deja usar la app.
- Las páginas legales están publicadas en ES y PT y enlazadas desde la landing, el inicio de sesión y el perfil.
- Se puede iniciar sesión con Apple en la app de iOS y en la web desde un dispositivo de Apple, y el botón no aparece en Android ni en la web desde otros sistemas; borrar esa cuenta desde iOS retira el acceso en Apple, y desde Android o la web explica cómo retirarlo.
- Todos los tests en verde, `dart format` sin cambios y `flutter analyze` sin avisos.

## Dudas abiertas
Ninguna. Resueltas por el autor el 2026-11-24:
- Se publica en Web, Android e iOS a la vez.
- Política de privacidad y página de borrado como páginas de la web, en ES y PT, enlazadas desde la app.
- Responsable de los datos: Studio Shaddai con su CNPJ.
- Cuentas de organización en las dos tiendas y prueba previa (prueba interna y TestFlight) antes de publicar. Sustituido el 2026-12-03, ver abajo.
- Versión mínima que obliga a actualizar en Android/iOS.
- Cambio del 2026-11-24: añadir «Iniciar sesión con Apple», porque la App Store lo exige a las apps que ofrecen Google.
- Cambio del 2026-11-26 (autor): retirar el acceso de Apple al borrar la cuenta solo desde iOS. `firebase_auth` 7.0.1 no lo hace en Android (responde «hecho» sin hacerlo) ni en la web (falla). La revisión de la App Store mira la app de iOS, donde sí se cumple. Se descartó hacerlo en el servidor (más piezas, y no está claro que Firebase dé el código de Apple en Android y Web).
- Cambio del 2026-12-03 (autor): publicar con las cuentas personales de desarrollador del autor, no con cuentas de organización del salón. El autor es el desarrollador y dueño (el salón es suyo y de su esposa), quiere la app en su portafolio y publicará otras apps personales en la misma cuenta. A cambio: Google exige la prueba cerrada (RF-20a), la tienda muestra al autor como desarrollador, y una suspensión de su cuenta afectaría también a la app del salón. Ya no hace falta el D-U-N-S. Se descartó la cuenta de organización (otros 25 USD en Google y 99 USD al año en Apple, D-U-N-S, y la app fuera del portafolio del autor). La responsable de los datos sigue siendo Studio Shaddai con su CNPJ.
- Cambio del 2026-12-09 (autor): «Iniciar sesión con Apple» solo en dispositivos de Apple (app de iOS y web desde iPhone, iPad o Mac). En Android y en la web desde Windows, Linux, Android o ChromeOS se ofrece solo Google, que es lo que usan las clientas allí. La App Store solo exige Apple en la app de iOS. Quien cree su cuenta con Apple solo podrá entrar desde un dispositivo de Apple; el autor lo acepta. Se descartó «todo menos Windows y Linux» y un enlace «¿Creaste tu cuenta con Apple?» en los demás sistemas.

- Cambio del 2026-12-28 (autor): la política y la página de borrado recogen las ventas de la tienda (spec 018) y la seña (spec 014), que la app ya guardaba. Solo cambian textos.

Decisiones tomadas en la redacción (cámbialas si no te convencen):
- La versión mínima la cambia el autor en el servidor; no hay pantalla para la admin.
- Solo Brasil, con la ficha de las tiendas en portugués y en español.
- La web, su vista previa y su descripción van en portugués por defecto, porque las clientas son de Curitiba; dentro, el idioma sigue las reglas de siempre (RC-3).
- Los datos exactos del responsable (razón social, CNPJ, correo, WhatsApp) y el texto final de la política los aporta y revisa el autor; la spec fija qué debe decir, no su redacción legal.
- RNF-5 fija 3 segundos para la primera carga de la landing en 4G.
- Apple en la app de iOS y en la web desde dispositivos de Apple, para que quien entre con Apple en el iPhone pueda entrar también en la web (RC-4). Hasta el 2026-12-09 también se ofrecía en Android y en la web desde cualquier sistema.
- La política de privacidad (RF-13) incluye los datos de la cuenta de Apple igual que los de Google.
