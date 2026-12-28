# Especificación funcional — Studio Shaddai

*Versión inicial: 2026-10-20*

> Visión global del producto. Los requisitos de cada funcionalidad (RF en EARS, navegación, casos límite y criterios de finalización) viven en las specs numeradas de `specs/` (sección 8). Aquí solo están los **requisitos comunes**, que aplican a todas (sección 7). Los principios innegociables están en `docs/constitution.md`, y la arquitectura en `CLAUDE.md`.

## 1. Descripción

**Studio Shaddai** es una aplicación Flutter para Android, iOS y Web del salón de uñas **Studio Shaddai · Nail Designer · Beidis Viera** (Capão da Imbuia, Curitiba). Las clientas ven la información del salón (servicios, precios, galería y contacto) y **reservan turnos** según la disponibilidad que configura la administradora. La administradora confirma o cancela turnos, contacta por WhatsApp, configura el calendario y bloquea clientas problemáticas. El backend es Firebase.

### Objetivos
- Un solo código base para Android, iOS y Web.
- Reserva de turnos por las propias clientas, sin intermediarios.
- Aviso inmediato a la administradora de cada cita nueva.
- Publicación en Google Play y App Store, y web en dshaddai.com.

## 2. Decisiones

| Tema | Decisión |
| --- | --- |
| Nombre | Studio Shaddai |
| Plataformas | Android, iOS y Web, con las mismas funciones |
| Interfaz por plataforma | Web: landing de una página donde el scroll es la estructura principal. Android/iOS: barra de navegación inferior |
| Diseño | El de la web: tema claro, oscuro y del sistema (del sistema por defecto), Cormorant Garamond para títulos e Inter para la interfaz |
| Panel de admin en pantallas grandes | Desde 720 px de ancho y 480 px de alto, el mismo diseño en Web y tabletas: menú lateral fijo con las seis secciones y contenido a lo ancho; por debajo, como en el móvil (spec 020) |
| Idiomas | Español y portugués, con selector manual que se recuerda; sin preferencia, el del dispositivo (por defecto español) |
| Acceso | Información pública sin sesión; para reservar, inicio de sesión con Google o con Apple (spec 013) y WhatsApp obligatorio (y el nombre, si Apple no lo da) |
| Servicios y precios | Guardados en Firestore |
| Seña | Pix fuera de la app: la app muestra el QR y el código, y la admin comprueba el pago en su banco y confirma el turno (spec 014) |
| Hosting web | Hostinger, dominio dshaddai.com |
| Backend | Firebase (Auth, Firestore, Storage, Cloud Messaging, Cloud Functions) |
| Publicación | Google Play y App Store con las cuentas personales de desarrollador del autor (cambio del 2026-12-03; la responsable de los datos sigue siendo Studio Shaddai con su CNPJ), solo en Brasil, con prueba previa y, en Google Play, la prueba cerrada de 12 personas y 14 días antes de la primera publicación (spec 013); web en dshaddai.com con política de privacidad y página de borrado de la cuenta; versión mínima obligatoria en Android/iOS. Pasos manuales en `specs/013-publicacion/release-check.md` |
| Navegación | Cada spec define la suya |

## 3. Roles

- **Visitante**: sin sesión. Ve la información pública.
- **Cliente**: con sesión de Google o de Apple (spec 013) y WhatsApp registrado. Reserva turnos, ve los suyos y cancela el activo fuera del margen de edición; cambia su WhatsApp y puede borrar su cuenta (spec 009; si entró con Apple, en la app de iPhone también se retira el acceso de la app en su cuenta de Apple, y en Android y la web se le explica cómo hacerlo en appleid.apple.com). Si está bloqueada, no puede reservar ni borrar la cuenta (sí cancelar).
- **Admin**: rol asignado a mano en Firestore. Configura el calendario, gestiona turnos y bloquea clientas. En Android/iOS recibe un aviso push cuando una clienta reserva, edita o cancela un turno (spec 011).

### El panel de administración en pantallas grandes (spec 020)

En una pantalla grande (720 px o más de ancho y 480 px o más de alto; una ventana estrecha no lo es, y el teclado en pantalla no cuenta), en Web, Android e iOS:

- **Menú lateral fijo** con Agenda, Clientes, Servicios, Cierres, Tienda y Horarios, y al final «Volver al sitio» (Web) o «Volver a la app». Reducido (icono y nombre debajo) hasta 999 px y completo desde 1000 px. En Web sustituye a la barra superior del sitio y lleva el logo, el tema y el idioma.
- **Contenido a lo ancho:** la agenda del día y las listas, en 1 a 3 columnas según quepan tarjetas de al menos 280 px (más con el texto ampliado); los formularios y detalles, en dos columnas si el contenido mide 720 px o más, sin campos de más de 600 px.
- **Cambios sin guardar:** salir de un formulario a medias con el menú, la salida, volver, «Cancelar» o atrás de Android pide confirmación. Cerrar la pestaña, recargar y atrás del navegador no.

En pantalla pequeña el panel y el resto de la app no cambian. La semana en la agenda y ver lista y detalle a la vez quedan fuera.

## 4. Modelo de datos (actual)

- **Usuaria**: correo, nombre, foto, WhatsApp, rol (`cliente` | `admin`), bloqueada (sí/no), seña al reservar (sí/no; sí si no está, spec 014, solo la cambia la admin). El antiguo token de notificaciones queda obsoleto (spec 011): se lee en las fichas antiguas, pero ya no se escribe.
- **Dispositivos de la admin** (spec 011): dentro de su ficha, uno por cada teléfono donde recibe los avisos push, con su identificador de instalación, la plataforma (Android o iOS) y cuándo se registró. Solo los lee el servidor que envía los avisos.
- **Turno**: clienta (id, nombre, teléfono, foto), inicio, fin, estado (`waiting_confirmation` | `confirmed` | `cancelled`) y fecha de creación. Desde la spec 009, quién lo canceló (`cancelledBy: 'client'` si fue la clienta; sin el campo, el salón) y si la cuenta de la clienta se borró (`accountDeleted: true`: conserva nombre y WhatsApp para la admin, sin la foto). Desde la spec 014, la lista de lo reservado (varios servicios o combos, cada uno con sus adicionales; los turnos antiguos, con uno solo) y la seña pedida (porcentaje, importe y lo que pidió el último guardado). Los estados siguen siendo tres.
- **Calendario**: horario de cada día de la semana (apertura, cierre, cerrado), duración global del turno, fechas bloqueadas y margen de edición. Desde la spec 014 lo lee cualquiera, también sin sesión, porque la política de cancelación publicada usa el margen como plazo.
- **Pago** (spec 014): porcentaje de la seña (30 % si no está) y datos de Pix de la admin (tipo de clave, clave, beneficiario y ciudad). Sin datos de Pix no se pide seña. Lo leen las usuarias con sesión y solo lo cambia la admin.
- **Servicio**: nuevo en Firestore; sus campos se definen en su spec.
- **Versión mínima** (spec 013): el número de compilación más antiguo de la app de Android/iOS que se puede usar. La lee cualquiera, también sin sesión, y solo se cambia desde la consola; sin él, no hay mínima.
- **Escritura de la agenda** (spec 012): los turnos, sus horas ocupadas y los cierres solo los guarda el servidor, que comprueba antes las reglas de la agenda (sin solapes, un turno activo por persona, horario, ventana, duración y lo reservado según la lista de precios). Confirmar, cancelar, bloquear y quitar cierres siguen guardándose desde la app.
- **Producto de tienda** (spec 017; ampliado en spec 018): inventario interno de ropa (`shopProducts`) exclusivo para la admin en Firestore y Firebase Storage (`shopProducts/{productId}/{fileName}`): nombre, código de etiqueta (único entre activos), precio de venta, precio de costo opcional, talla, color, sexo, categoría, stock, proveedor y notas opcionales, hasta 5 imágenes (portada en el índice 0), estado activo/desactivado, marca de participación en facturas (`hasInvoices`, gestionada solo por el servidor para impedir su borrado permanente) y fechas de creación/actualización.
- **Factura de tienda** (spec 018): registro interno e inmutable de movimientos de tienda (`shopInvoices`) exclusivo para la admin, de lectura directa y escritura únicamente mediante las Cloud Functions `createShopInvoice` y `voidShopInvoice` con actualización atómica del stock: tipo (`sale` | `exchange` | `supplier_return`), estado (`active` | `voided`), fecha de factura, líneas instantáneas de prendas vendidas/llevadas y devueltas, totales y descuento, método de pago opcional, clienta opcional (registrada o libre), proveedor, notas, fecha de creación y datos de anulación (`voidedAt`, `voidReason`).

## 5. Glosario

| Término | Significado |
| --- | --- |
| Turno / cita | Reserva de una clienta para una fecha y hora |
| Hueco libre | Hora de inicio posible según el calendario y los turnos existentes |
| Esperando confirmación | Estado inicial de un turno hasta que la admin lo confirma o lo cancela |
| Clienta bloqueada | Clienta a la que la admin ha impedido iniciar sesión y reservar. Desde la spec 010, bloquearla cancela su turno activo |
| Cuenta eliminada | Marca de la agenda en los turnos de una clienta que borró su cuenta (spec 009) |
| Landing | Página única de la web con toda la información del salón |

## 6. Alcance

**Dentro (v1):** landing/inicio, servicios y precios, inicio de sesión con Google o con Apple y captura de WhatsApp, reserva de turnos, perfil con mis turnos, panel admin (turnos, usuarias y calendario), aviso push a la admin, reglas de la agenda comprobadas en el servidor (spec 012), varios servicios por turno y seña con Pix con su política de cancelación (spec 014), publicación en las tiendas y en dshaddai.com con páginas legales y versión mínima (spec 013), tema claro/oscuro y ES/PT.

**Fuera (v1):** campañas push a clientas (descuentos, promociones, recordatorios).

## 7. Requisitos comunes

> [!NOTE]
> Propuesta derivada de las decisiones de la sección 2. Pendiente de revisión del autor.

- **RC-1**: EL SISTEMA muestra todos los textos de la interfaz en español o en portugués, incluidos los textos propios de Flutter (fechas, diálogos, botones del sistema).
- **RC-2**: EL SISTEMA ofrece tema claro, oscuro y del sistema, usa el del sistema si la persona no ha elegido ninguno y recuerda su elección.
- **RC-3**: EL SISTEMA recuerda el idioma elegido; sin elección, usa el del dispositivo si es español o portugués y, si no, español.
- **RC-4**: EL SISTEMA ofrece las mismas funciones en Android, iOS y Web; en Web la navegación es una página con scroll y en Android/iOS, una barra de navegación inferior.

## 8. Specs

Cada funcionalidad se define con `/sdd-spec NNN-nombre <idea>` y se lista aquí.

Mapa aprobado el 2026-10-20, en orden. El 2026-10-24 el autor dividió las reservas en 005, 006-editar-turno y 007-reserva-admin, añadió 008-agenda-admin y las siguientes se renumeraron. Las specs 001 a 004 citan la numeración original (perfil 006, admin 007, push 008, reglas 009, publicación 010). Varias funcionalidades (reservas, perfil, admin) ya existen en el código: su plan parte de lo que hay.

| Spec | Nombre | Estado |
| --- | --- | --- |
| 001-design-system | Tema claro/oscuro, tipografía y selector de idioma | implementada (2026-10-21) |
| 002-landing-web | Landing de una página en Web | implementada (2026-10-21) |
| 003-navegacion-movil | Barra de navegación inferior en Android/iOS | implementada (2026-10-21) |
| 004-servicios-firestore | Servicios y precios en Firestore, y vista de detalle de cada servicio (Web y Android/iOS) | implementada (2026-10-23) |
| 005-reservas | Reserva de la clienta: una vista con fecha, hora y servicio de Firestore (con adicionales), un turno activo, "Reservar" desde el detalle con el servicio elegido, hora de Curitiba y reglas de seguridad de turnos y usuarias | spec, plan y tareas aprobados (2026-11-02) |
| 006-editar-turno | La clienta edita su turno activo (día, hora, servicio) fuera del margen de edición; vuelve a esperar confirmación | spec en borrador (2026-10-24; puesta al día con la 006 el 2026-11-16) |
| 007-reserva-admin | La admin reserva para una clienta con cuenta o una persona sin cuenta (nombre y WhatsApp) | spec en borrador (2026-10-24; puesta al día con la 006 el 2026-11-16) |
| 008-agenda-admin | Agenda de la admin: cerrar franjas de horas o días enteros (descanso, enfermedad), editar cualquier turno (día, hora, servicio y clienta) y cambiar el margen de edición | spec, plan y tareas aprobados (2026-11-17) |
| 009-perfil | Perfil y mis turnos: cancelar el turno, historial, cambiar el WhatsApp y borrar la cuenta (Cloud Function `deleteAccount`) | implementada (2026-11-18) |
| 010-admin | Panel de administración: confirmar al cancelar y al bloquear (bloquear cancela el turno activo), "Hoy" y calendario en la agenda, turnos pasados de solo lectura, lista de clientas sin admins y con WhatsApp | implementada (2026-11-20) |
| 011-push | Avisos push a la admin (solo Android/iOS, en español) cuando una clienta reserva, edita o cancela un turno; tocarlo abre la agenda de ese día | implementada (2026-11-23) |
| 012-reglas | Reglas de la agenda en el servidor: sin solapes entre turnos ni con cierres, un turno activo por persona, horario, ventana, duración y lo reservado según la lista de precios | implementada (2026-11-24) |
| 013-publicacion | Publicación en Google Play, App Store y dshaddai.com (Hostinger): páginas legales, versión mínima obligatoria y avisos push en iPhone | tareas T1 a T10 hechas (2026-11-26; con iniciar sesión con Apple; RF-25 solo retira el acceso de Apple en iOS, cambio del 2026-11-26); falta la validación y los pasos manuales de `release-check.md` |
| 014-sena-reservas | Varios servicios por turno y seña al reservar con Pix: porcentaje y datos de Pix de la admin, seña por clienta, datos de pago con QR, la seña en la agenda y la política de cancelación en la app y en la web | implementada (2026-12-03; validada con el recorrido manual del autor) |
| 015-crashlytics | Informes de errores en Firebase Crashlytics (solo Android/iOS, versiones de publicación): cierres, errores no controlados y controlados, con el identificador de la cuenta, el rol y la pantalla, sin datos personales; la política de privacidad lo explica | implementada (2026-12-09); probada en Android con `flutter run --release`; pendientes la prueba en iOS (TestFlight) y desde la prueba interna de Play (`specs/015-crashlytics/release-check.md`) |
| 016-fix-booking-provider-build | Corrección del error al volver a Reservas desde la captura del perfil | implementada (2026-12-23; validada con recorrido manual del autor) |
| 017-shop-admin | Stock de tienda en el panel de admin: CRUD completo de prendas con hasta 5 imágenes en Firebase Storage, búsqueda sin acentos, filtros combinados, desactivación/reactivación y borrado seguro, exclusivo para `admin` | implementada (2026-12-23; validada con recorrido manual del autor) |
| 018-shop-invoices | Facturas de tienda en el panel de admin: ventas, trocas y devoluciones al proveedor inmutables con actualización atómica de stock, historial filtrado, anulación con reversión de stock y protección de borrado de productos facturados | implementada (2026-12-21; validada con recorrido manual del autor y reglas/funciones desplegadas) |
| 019-material-ui | Migración solo técnica a la UI desacoplada de Flutter (`material_ui` y `cupertino_ui`), sin cambios visibles; el análisis queda sin avisos y el CI falla también con los «info» | implementada (2026-12-23; validada con recorrido manual del autor) |
| 020-panel-pantalla-completa | Panel de administración a pantalla completa en pantallas grandes (Web y tabletas): menú lateral, contenido en columnas y aviso de cambios sin guardar | spec aprobada (2026-12-26); implementada y validada (2026-12-27), falta el recorrido manual del autor (CA-29) |
