# Spec 015 — Informes de errores (Crashlytics)
Estado: implementada

## Contexto y objetivo
La app empieza la prueba interna y la prueba cerrada de Google Play (spec 013, RF-20a: 12 personas durante 14 días) y TestFlight. Hoy, cuando algo falla en el móvil de una tester, el autor solo se entera si ella se lo cuenta, y casi nunca con detalle: los errores quedan en la consola de depuración, que solo se ve con la app conectada al ordenador. Un caso real: el 2026-12-07, al guardar el WhatsApp en la captura, la app dio un error que no se habría visto sin `flutter run`.

El objetivo es que cada fallo de la app instalada desde las tiendas llegue al autor en Firebase Crashlytics, con lo necesario para reproducirlo (qué pasó, en qué pantalla, versión, dispositivo y de quién, sin datos personales), durante las pruebas y después en producción.

## Usuarios
- **Autor (desarrollador)**: lee los informes en la consola de Firebase. No es un rol de la app.
- **Clienta y admin**: sus errores en Android/iOS generan informes. No ven nada nuevo en la app.
- **Visitante sin sesión**: sus errores en Android/iOS generan informes sin identificador de cuenta.

## Historias de usuario
- HU-1. Como autor, quiero ver en Crashlytics cada cierre y cada error de la app de las tiendas, para arreglarlos sin depender de que me los cuenten.
- HU-2. Como autor, quiero saber de qué cuenta, con qué rol y en qué pantalla pasó cada error, para reproducirlo y saber si afecta a la admin o a las clientas.
- HU-3. Como autor, quiero enterarme también de los errores que la app ya resuelve con un aviso genérico, porque son los que hoy no veo.
- HU-4. Como clienta, quiero que mis datos personales no salgan de la app hacia los informes, y que la política de privacidad lo explique.

## Definiciones
- **Versión de publicación**: la app compilada para publicar (la de Google Play y la App Store, también en sus pruebas). La que se ejecuta en desarrollo no lo es.
- **Cierre**: la app se cierra de golpe por un error.
- **Error no controlado**: un error que ningún código de la app esperaba ni atendió, aunque la app siga abierta.
- **Error controlado**: un fallo inesperado que la app atrapa y resuelve con un aviso genérico o en silencio (p. ej., falla una reserva por la red o el servidor, falla el inicio de sesión con Google, falla el registro de los avisos push, falla la lectura de la versión mínima). **No** lo son los rechazos previstos por las reglas del negocio, que la app explica a la persona con su propio aviso: hora ocupada, fuera del margen, clienta bloqueada, turno cambiado por otra persona, inicio de sesión cancelado por la persona, etc.
- **Informe**: lo que llega a Crashlytics por cada cierre o error.
- **Identificador de la cuenta**: el código interno que Firebase da a cada cuenta. No es el nombre, el correo ni el WhatsApp, y solo se relaciona con una persona desde la consola de Firebase del autor.
- **Pantalla**: la dirección de la página abierta, sin identificadores de turnos ni de personas (p. ej., `/admin/appointments/:id/edit`, no el id del turno).

## Requisitos funcionales

### Qué se registra
- RF-1: CUANDO la app se cierra por un error en una versión de publicación de Android o iOS, EL SISTEMA envía un informe de cierre.
- RF-2: CUANDO se produce un error no controlado en una versión de publicación de Android o iOS, EL SISTEMA envía un informe de error, sin cerrar la app.
- RF-3: CUANDO la app atrapa un error controlado en una versión de publicación de Android o iOS, EL SISTEMA envía un informe de error, además del aviso que ya muestra a la persona.
- RF-4: EL SISTEMA no envía informes por los rechazos previstos por las reglas del negocio (ver «Error controlado»).
- RF-5: EL SISTEMA incluye en cada informe qué pasó (tipo de error y dónde, en el código, se produjo), la versión y la compilación de la app, el sistema operativo, el modelo del dispositivo y la fecha.
- RF-6: EL SISTEMA incluye en cada informe de iOS dónde se produjo el error con nombres legibles, no solo direcciones de memoria.

### De quién y dónde
- RF-7: MIENTRAS hay una sesión iniciada, EL SISTEMA incluye en cada informe el identificador de la cuenta y su rol (clienta o admin).
- RF-8: CUANDO se cierra la sesión o se borra la cuenta, EL SISTEMA deja de incluir ese identificador y ese rol en los informes siguientes.
- RF-9: EL SISTEMA incluye en cada informe la pantalla en la que estaba la persona.
- RF-10: EL SISTEMA nunca incluye en un informe el nombre, el correo, el WhatsApp, la foto, los turnos, lo reservado, los importes ni los datos de Pix.

### Cuándo se envía
- RF-11: MIENTRAS la app no es una versión de publicación, EL SISTEMA no envía informes y los errores siguen apareciendo solo en la consola de depuración, como hoy.
- RF-12: SI no hay conexión cuando se produce el error, ENTONCES EL SISTEMA guarda el informe y lo envía la siguiente vez que abra la app con conexión.
- RF-13: EL SISTEMA envía los informes siempre, sin pedir permiso ni ofrecer una opción para desactivarlos.

### Web
- RF-14: EL SISTEMA no envía informes desde la web: allí los errores siguen yendo solo a la consola del navegador.

### Privacidad
- RF-15: EL SISTEMA explica en la política de privacidad (español y portugués, en la web y en la app) que, en las apps de Android e iOS, se envían informes de errores con datos técnicos del dispositivo y el identificador de la cuenta, para qué se usan (mantener la app funcionando), quién los procesa (Google, Firebase Crashlytics), la base legal (interés legítimo) y cuánto tiempo se guardan.

## Requisitos no funcionales
- RNF-1: Registrar un error no hace la app más lenta para la persona ni cambia lo que ve: ningún aviso, pantalla ni espera nuevos.
- RNF-2: Si el envío de un informe falla, la app sigue funcionando igual, sin aviso.
- RNF-3: Los tests nunca envían informes reales (constitución, principio 4).

## Plataformas
- **Android/iOS:** todo lo de esta spec, solo en versiones de publicación.
- **Web:** nada cambia (RF-14), salvo la política de privacidad, que explica lo de las apps (RF-15).

## Navegación
No hay pantallas nuevas ni cambios de navegación. La política de privacidad se abre desde donde ya se abre (spec 013).

## Casos límite
- Un error antes de iniciar sesión o antes de que la ficha cargue: el informe va sin identificador ni rol.
- Un error mientras se cierra la sesión: puede llevar todavía el identificador de la cuenta que se cierra.
- Una persona borra su cuenta: sus informes anteriores siguen en Crashlytics con su identificador hasta que caducan (RF-15 dice cuánto); no se borran uno a uno.
- La misma persona en dos dispositivos: los informes de los dos llevan el mismo identificador.
- Muchos errores iguales seguidos (p. ej., sin red): Crashlytics los agrupa; la app no los filtra.
- El texto de un error del sistema o de Firebase contiene un dato personal (p. ej., un correo en un mensaje de Google): la app no manda el texto de esos errores, solo su tipo y su código (RF-10).

## Fuera de alcance
- Informes de errores de la web (RF-14).
- Desactivar los informes sin publicar una versión nueva (interruptor remoto).
- Pedir consentimiento o una opción para desactivarlos (RF-13).
- Medir el rendimiento, el uso o las pantallas visitadas (Analytics, Performance).
- Avisos al autor por correo o en el móvil cuando llega un fallo nuevo (se configuran en la consola de Firebase, sin código).
- Errores de las Cloud Functions: siguen en sus registros.

## Criterios de finalización
- Todos los RF tienen su test, o su comprobación manual cuando dependen de Crashlytics real, y están en verde.
- En una versión de publicación de Android instalada desde la prueba interna de Play, y en una de iOS desde TestFlight, un cierre, un error no controlado y un error controlado provocados a propósito aparecen en Crashlytics con la versión, el dispositivo, la pantalla, el identificador de la cuenta y el rol; el de iOS, con nombres legibles.
- Ningún informe de esa prueba lleva nombre, correo, WhatsApp ni otros datos de RF-10.
- Con `flutter run` en modo de desarrollo, el mismo error no llega a Crashlytics.
- La política de privacidad en ES y PT explica los informes (RF-15), y `specs/013-publicacion/release-check.md` incluye declararlos en «Seguridad de los datos» de Play y en App Privacy de Apple.
- `dart format` sin cambios, `flutter analyze` sin avisos y `flutter test` en verde.

## Dudas abiertas
Ninguna.
