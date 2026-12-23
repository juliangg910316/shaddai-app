# Spec 016 — Corrección de la vuelta desde captura de perfil a Reservas
Estado: implementada

## Resumen
En Android e iOS, cuando una persona con el perfil incompleto (sin WhatsApp, sin nombre o sin ambos) intenta entrar en Reservas, completa sus datos en la pantalla de captura de perfil y vuelve automáticamente a Reservas, la aplicación produce un error en ejecución al construir la pantalla.

Esta spec corrige esa transición para que volver desde la captura de perfil a Reservas funcione sin errores ni falsos informes de error en Android, iOS y Web, tanto al entrar directamente a Reservas como al llegar desde el detalle de un servicio o combo, y para todos los roles y estados posibles (clienta lista para reservar, clienta con turno activo, clienta bloqueada y administradora).

No se añaden pantallas, pasos, textos ni cambios de navegación: el comportamiento visible y las reacciones en vivo de Reservas se mantienen exactamente iguales que hoy. Quedan fuera de alcance cambios en el diseño de la captura de perfil, en las reglas de reserva o en las reglas de redirección.

## Contexto y objetivo
Cuando una persona inicia sesión por primera vez con Google o con Apple y le falta completar el WhatsApp o el nombre, la aplicación la lleva a la pantalla de captura de perfil y, al guardar, la devuelve al destino original. En Android e iOS, cuando ese destino es Reservas, la reconstrucción de la vista al volver dispara una actualización de estado durante la propia construcción de la pantalla y produce un error en ejecución (registrado ya como incidencia conocida desde la spec 013).

El objetivo es eliminar ese fallo en la transición de vuelta a Reservas (y evitar que genere falsos informes de error en producción), manteniendo intactos el flujo de reserva, la preselección desde el detalle de un servicio o combo, las actualizaciones en vivo y la redirección tanto en Android/iOS como en Web.

## Usuarios
- **Clienta**: persona con sesión iniciada cuyo perfil está incompleto (sin WhatsApp, sin nombre o sin ambos) o completo, que puede no tener turno, tener un turno activo o estar bloqueada.
- **Administradora**: usuaria con rol de administración cuyo perfil podría estar incompleto al entrar a Reservas.
- **Autor (desarrollador)**: recibe los informes de error de Android/iOS y necesita que una vuelta normal a Reservas no produzca errores ni falsos informes.

## Historias de usuario
- HU-1. Como clienta nueva en el móvil, quiero completar mi WhatsApp o mi nombre y volver automáticamente a Reservas sin que la aplicación falle, para poder reservar mi turno con normalidad.
- HU-2. Como clienta que tocó «Reservar cita» en un servicio o combo antes de completar su perfil, quiero llegar a Reservas con ese servicio o combo ya elegido y sin errores, para no tener que buscarlo de nuevo.
- HU-3. Como clienta con turno activo, clienta bloqueada o administradora que acaba de completar su perfil, quiero ver la vista de Reservas que corresponde a mi situación sin fallos en la aplicación.
- HU-4. Como autor, quiero que volver desde la captura de perfil a Reservas no dispare errores en ejecución ni falsos informes de error, sin alterar las redirecciones ni el comportamiento de Reservas en Web ni en Android/iOS.

## Definiciones
- **Captura de perfil**: pantalla en la que una persona con sesión iniciada completa su WhatsApp y, si falta (por ejemplo, al entrar con Apple sin nombre), también su nombre antes de continuar.
- **Vuelta a Reservas**: redirección automática hacia la pantalla de Reservas en cuanto el perfil queda completo tras guardar en la captura de perfil.
- **Servicio o combo pedido**: servicio o combo elegido al pulsar «Reservar cita» desde su vista de detalle antes de pasar por la captura de perfil.

## Requisitos funcionales
- RF-1: CUANDO una persona con el perfil incompleto (sin WhatsApp, sin nombre o sin ambos) accede a Reservas en Android o iOS, completa sus datos en la captura de perfil y guarda, EL SISTEMA vuelve automáticamente a Reservas sin producir errores en ejecución.
- RF-2: CUANDO una persona con el perfil incompleto pulsa «Reservar cita» desde el detalle de un servicio o combo en Android o iOS, completa sus datos en la captura de perfil y guarda, EL SISTEMA vuelve automáticamente a Reservas sin producir errores en ejecución y deja ese servicio o combo seleccionado en el formulario si la persona puede reservar.
- RF-3: CUANDO una persona vuelve desde la captura de perfil a Reservas en Android, iOS o Web, EL SISTEMA muestra sin errores la vista correspondiente a su rol y estado: el formulario de reserva con el primer día disponible seleccionado para una clienta sin turno activo, su turno activo para una clienta que ya tiene uno (esté o no bloqueada), el aviso de cuenta bloqueada para una clienta bloqueada sin turno activo y el formulario de reserva para otra persona si es administradora.
- RF-4: SI el perfil actualizado llega antes de que finalice la operación de guardado en la captura de perfil, ENTONCES EL SISTEMA completa la vuelta a Reservas (en Android, iOS y Web) sin producir errores en ejecución ni dejar la pantalla bloqueada.
- RF-5: CUANDO cambian en vivo el catálogo de servicios, los horarios del calendario, los turnos ocupados, los cierres o la hora actual tras volver de la captura de perfil a Reservas, EL SISTEMA actualiza la selección disponible y muestra los avisos habituales sin producir errores en ejecución.
- RF-6: EL SISTEMA mantiene intactas las redirecciones tras completar el perfil en Web (hacia Reservas, con o sin servicio o combo pedido) y en Android/iOS hacia las demás pestañas (Inicio, Servicios y Perfil), así como el paso directo a Reservas al iniciar sesión con un perfil ya completo, sin producir errores en ejecución.
- RF-7: CUANDO una persona completa su perfil y vuelve a Reservas en Android o iOS, EL SISTEMA no produce errores no controlados ni genera falsos informes de error.

## Requisitos no funcionales
- RNF-1: La corrección no añade pantallas, pasos, diálogos ni textos nuevos en español ni en portugués; la experiencia visible permanece idéntica a la actual.
- RNF-2: El flujo corregido funciona igual en español y en portugués, y en tema claro y oscuro.

## Plataformas
- **Android/iOS:** el fallo se reproduce al volver desde la captura de perfil a la pestaña Reservas dentro de la navegación por barra inferior; la corrección elimina el error y mantiene el resto de pestañas y flujos intactos.
- **Web:** no cambia nada en la experiencia ni en las rutas; se verifica que volver desde la captura de perfil a Reservas (directo o con servicio/combo, en ancho menor y mayor de 900 px) sigue funcionando sin errores.

## Navegación
No cambia ninguna ruta ni flujo de navegación respecto a las specs existentes (002, 003, 005 y 013):
- Desde Reservas (o desde «Reservar cita» en el detalle de un servicio o combo) con perfil incompleto → captura de perfil → vuelta automática a Reservas (conservando el servicio o combo pedido).
- Desde Inicio, Servicios o Perfil con perfil incompleto en Android/iOS → captura de perfil → vuelta automática a la pestaña de origen.

## Casos límite
- Falta solo el WhatsApp, falta solo el nombre (con WhatsApp ya guardado) o faltan ambos: en los tres casos la vuelta a Reservas ocurre sin errores.
- El servicio o combo pedido desde su detalle deja de estar disponible antes de volver a Reservas: al llegar, la aplicación muestra el aviso habitual de elemento no disponible sin producir errores en ejecución.
- Una clienta con turno activo o bloqueada (sin turno activo) pulsa «Reservar cita» desde el detalle de un servicio con el perfil incompleto: tras completar el perfil, vuelve a Reservas y ve su turno activo o el aviso de cuenta bloqueada, sin errores.
- Una administradora con el perfil incompleto intenta abrir Reservas: tras completar el perfil, vuelve al formulario de reserva de la administradora sin errores.
- La ficha actualizada llega en vivo antes de que termine la escritura de guardado: la captura de perfil se cierra y la vuelta a Reservas termina limpiamente en Android/iOS y en Web.
- Llegan cambios en vivo (catálogo, calendario, turnos ocupados, cierres o cambio de minuto) inmediatamente al volver a Reservas: la selección se reconcilia sin errores.
- En Android/iOS, una persona con perfil ya completo inicia sesión desde la pestaña Reservas: pasa directamente a su vista de Reservas sin pasar por la captura de perfil y sin errores.
- Sin conexión durante el guardado en la captura de perfil: se mantiene el comportamiento actual sin introducir nuevos estados ni romper la pantalla al reintentar cuando vuelve la conexión.

## Casos de aceptación
- CA-1 (RF-1, RF-3, RF-7): Dado que una clienta sin WhatsApp y sin turno activo accede a Reservas en Android/iOS, cuando introduce un WhatsApp válido y guarda en la captura de perfil, entonces vuelve automáticamente a Reservas mostrando el formulario de reserva con el primer día disponible seleccionado, sin errores en ejecución ni informes de error.
- CA-2 (RF-1, RF-3, RF-7): Dado que una clienta con WhatsApp pero sin nombre accede a Reservas en Android/iOS, cuando introduce su nombre y guarda en la captura de perfil, entonces vuelve automáticamente a Reservas mostrando el formulario de reserva, sin errores en ejecución ni informes de error.
- CA-3 (RF-1, RF-3, RF-7): Dado que una clienta sin nombre ni WhatsApp accede a Reservas en Android/iOS, cuando introduce ambos datos y guarda en la captura de perfil, entonces vuelve automáticamente a Reservas mostrando el formulario de reserva, sin errores en ejecución ni informes de error.
- CA-4 (RF-2, RF-7): Dado que una clienta con perfil incompleto pulsa «Reservar cita» desde el detalle de un servicio (y también desde un combo) en Android/iOS, cuando completa su perfil y guarda, entonces vuelve a Reservas sin errores en ejecución ni informes de error y ese servicio o combo aparece seleccionado en el formulario.
- CA-5 (RF-2): Dado que una clienta con perfil incompleto llega desde el detalle de un servicio que deja de estar disponible antes de volver a Reservas en Android/iOS, cuando completa su perfil y guarda, entonces vuelve a Reservas sin errores en ejecución y se muestra el aviso habitual de servicio no disponible.
- CA-6 (RF-3, RF-7): Dado que una clienta con perfil incompleto y un turno activo accede a Reservas en Android/iOS, cuando completa su perfil y guarda, entonces vuelve a Reservas sin errores en ejecución ni informes de error y ve su turno activo.
- CA-7 (RF-3, RF-7): Dado que una clienta bloqueada sin turno activo y con perfil incompleto accede a Reservas en Android/iOS, cuando completa su perfil y guarda, entonces vuelve a Reservas sin errores en ejecución ni informes de error y ve el aviso de cuenta bloqueada.
- CA-8 (RF-3, RF-7): Dado que una administradora con perfil incompleto accede a Reservas en Android/iOS, cuando completa su perfil y guarda, entonces vuelve a Reservas sin errores en ejecución ni informes de error y ve el formulario de reserva para otra persona.
- CA-9 (RF-4, RF-7): Dado que una clienta con perfil incompleto guarda sus datos en la captura de perfil en Android/iOS y en Web, cuando el perfil actualizado llega antes de que termine la operación de guardado, entonces la vuelta a Reservas termina sin errores en ejecución ni informes de error.
- CA-10 (RF-5, RF-7): Dado que una clienta acaba de volver desde la captura de perfil a Reservas en Android/iOS con una selección en curso, cuando cambian en vivo el catálogo, el calendario, los turnos ocupados, los cierres o la hora del salón, entonces la vista actualiza la disponibilidad y muestra los avisos correspondientes sin errores en ejecución ni informes de error.
- CA-11 (RF-6): Dado que una clienta con perfil incompleto accede a Reservas (directo o con servicio o combo pedido) en Web, cuando completa su perfil y guarda, entonces vuelve a Reservas (conservando el servicio o combo si lo había) sin errores en ejecución.
- CA-12 (RF-6): Dado que una clienta con perfil incompleto viene de otra pestaña en Android/iOS (Inicio, Servicios o Perfil), cuando completa su perfil y guarda, entonces vuelve a esa pestaña de origen sin errores en ejecución.
- CA-13 (RF-6): Dado que una clienta con perfil ya completo inicia sesión desde la pestaña Reservas en Android/iOS, cuando la sesión queda activa, entonces pasa a su vista de Reservas sin pasar por la captura de perfil y sin errores en ejecución.
- CA-14 (RNF-1, RNF-2 — recorrido manual): Dado que se ejecuta la app en Android/iOS y en Web (en español y en portugués, en tema claro y oscuro, y en Web en ancho menor y mayor de 900 px), cuando se recorre el acceso a Reservas con perfil incompleto (directo y desde el detalle de un servicio) y se completa el perfil, entonces la vuelta a Reservas ocurre sin errores visibles ni en consola y sin cambios visuales no previstos.

## Fuera de alcance
- Cambios en el diseño, textos o validaciones de la pantalla de captura de perfil.
- Cambios en las reglas de reserva, edición de turnos, seña o disponibilidad.
- Cambios en las reglas de redirección o nuevas rutas.
- Correcciones de otros errores no relacionados con la vuelta a Reservas desde la captura de perfil.
- Cambios en base de datos, reglas de seguridad o funciones del servidor.

## Criterios de finalización
- Todos los casos de aceptación automatizados (CA-1 a CA-13) existen y pasan en verde, sin regresiones en el resto de pruebas de la aplicación.
- El recorrido manual (CA-14) confirma en Android/iOS y Web que volver desde la captura de perfil a Reservas ocurre sin errores y con el comportamiento visual habitual.
- La validación de todos los RF concluye sin fallos pendientes.

## Dudas abiertas
Ninguna.
