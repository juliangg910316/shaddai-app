Estado: listo

# Tareas 020 — Panel de administración a pantalla completa en pantallas grandes

Spec y plan en esta carpeta. Tests primero en cada tarea. **Puerta** de todas: `dart format lib test` sin cambios, `flutter analyze` sin errores, avisos ni «info», y `flutter test` en verde, salvo los tests de `test/acceptance/020-panel-pantalla-completa/` que correspondan a tareas posteriores. Los demás tests de aceptación, siempre en verde.

En todas: los tests propios (`test/features/`, `test/core/`) que fallen porque la spec cambia ese comportamiento se adaptan en la misma tarea; en pantalla pequeña nada cambia (RF-2).

- [x] **T1. Lógica pura y textos** (RF-1, 2, 4, 5, 8, 13, 15; RNF-1). `admin_layout.dart` y `admin_section.dart` (plan § 3) y los textos de § 6 en los dos `.arb`, con `flutter gen-l10n`.
  - Tests: tablas con los límites 719/720, 999/1000 y 479/480, columnas con escala, y pilas de navegación.
  - Hecho cuando: los tests unitarios pasan y las localizaciones generadas están al día.
- [x] **T2. Marco y menú lateral** (RF-1 a 6, 8 a 10, 20; RNF-2 a 4). `AdminFrame`, `AdminLayout`, `AdminSideMenu`, `openAdminSection`, `leaveAdminPanel`, rutas en Web y móvil, `WebShell` sin barra en el panel, «Panel» de Perfil con `go` en Web.
  - Tests: menú por tamaños y plataformas, sección marcada, ir a cada sección, salida, barra de Web, conservar el estado al cambiar de tamaño, quien no es admin, teclado, contraste y texto al 200 %.
  - Hecho cuando: CA-1 a CA-6, CA-8 a CA-10, CA-26 y CA-28 de la 020 en verde.
- [x] **T3. Agenda en columnas** (RF-7, 11, 13). `admin_columns.dart` (rejilla normal, `Sliver` y `AdminTwoColumns`) y la agenda: cabecera sin botones de sección ni flecha en pantalla grande y tarjetas en columnas.
  - Tests: alturas distintas, una sola tarjeta, texto al 200 %, orden, estados vacío, cargando y error.
  - Hecho cuando: CA-3, CA-7, CA-11 y CA-13 en verde.
- [x] **T4. Listas en columnas** (RF-12 a 14, 20). Clientes, cierres, stock, facturas y servicios; sin botón de volver ni ancho máximo en pantalla grande.
  - Tests: columnas y orden por lista, servicios dentro de su categoría, búsqueda conservada al cambiar de tamaño.
  - Hecho cuando: CA-12, CA-14 y CA-23 en verde, y CA-3 de 017 y 018 también.
- [x] **T5. Aviso de cambios sin guardar** (RF-16 a 19). `AdminFormGuard`, registro, aviso, `confirmAdminLeave`, `PopScope` en `AdminFrame`, y su uso en `openAdminSection` y `leaveAdminPanel`. Aplicado a categoría, servicio y combo, con sus dos columnas (RF-15).
  - Tests: cambio, deshacer, guardar, guardado fallido, guardando, varios formularios en una página, volver, atrás de Android, «Cancelar», pantalla pequeña, y un aviso push con un formulario a medias (la agenda se abre encima, sin aviso, y al volver el formulario conserva lo escrito).
  - Hecho cuando: los casos de categoría, servicio y combo de CA-15 y CA-20 pasan.
- [x] **T6. Tienda: formularios y detalles** (RF-15 a 20). Prenda, factura y sus detalles: dos columnas y aviso.
  - Tests: foto inicial con prenda existente e imágenes, líneas de factura, dos columnas, máximo de 600 px, estado conservado.
  - Hecho cuando: CA-16 a CA-19, CA-21, CA-22 y CA-25 en verde.
- [x] **T7. Cierre, horarios y seña** (RF-15 a 20). Dos columnas y aviso; horarios y seña llaman a `markSaved` al guardar; el margen no cuenta.
  - Tests: cierre con cambios, choques en columnas, horarios y seña por separado y a la vez, no perder lo escrito al cambiar de tamaño.
  - Hecho cuando: los casos de cierre y horarios de CA-15 y CA-20 pasan.
- [x] **T8. Edición de un turno** (RF-15 a 20; spec 008). Dos columnas en `BookingForm` solo para la edición de la admin, aviso, y la edición abierta desde un cierre en conflicto.
  - Tests: sin cambios no avisa, cada cambio avisa, «Cancelar», volver al cierre con lo elegido, menú con los dos formularios abiertos, Reservas igual que antes.
  - Hecho cuando: CA-20 y CA-24 completos en verde.
- [x] **T9. Repaso de accesibilidad y documentación** (RNF-1 a 4). Recorrer panel, formularios y detalles en 720, 1000 y 1440 px, ES/PT, claro/oscuro, texto normal y al 200 %; corregir desbordes. Actualizar `CLAUDE.md` y `docs/ESPECIFICACION.md`.
  - Hecho cuando: CA-27 y **todos** los tests de aceptación de la 020 están en verde y los documentos describen el diseño.

- [x] **T10. Correcciones de la validación, ronda 1** (RF-2, RF-19). Un test que falle antes de cada arreglo.
  - **Factura:** `_pickDate` guarda una fecha local y la inicial es UTC, así que elegir el mismo día cuenta como cambio. Debe dar una fecha comparable con la inicial, y la fecha que se envía al guardar no puede cambiar. Tests: aceptar el mismo día, y cambiarlo y volver al original, no avisan; cambiarlo sí; la fecha enviada es la misma que antes del arreglo.
  - **Entrada desde Perfil en Web:** en pantalla pequeña, abrir el panel como antes de esta spec (`push`), para que la agenda conserve su flecha de volver; en pantalla grande, `go`. Test: a 700 px está la flecha y vuelve a Perfil.
  - Hecho cuando: los tests nuevos y toda la suite están en verde.

- [x] **T11. Volver a la agenda en pantalla pequeña** (RF-21). Plan § 4, «Volver a la agenda en pantalla pequeña».
  - Tests: cada sección en pequeña con y sin página debajo, en Web y en móvil; al pasar de grande a pequeña y volver; Horarios cargando y con error.
  - Hecho cuando: CA-30 y toda la suite en verde.

- [x] **T12. Correcciones de la validación, ronda 2** (RF-16, RF-19 y caso límite «Guardado en curso»), aprobadas por el autor el 2026-12-27. Un test que falle antes de cada arreglo.
  - **Edición de un turno:** la foto compara lo elegido sin tener en cuenta el orden de los servicios ni de sus adicionales. Tests: quitar un servicio y volver a marcarlo no avisa; quitarlo, sí; cambiar un adicional, sí.
  - **Margen de edición:** mientras se guarda, cuenta como guardado en curso: el menú, la salida y volver no salen de Horarios en pantalla grande. Sigue sin contar como cambio sin guardar. Tests: con el guardado pendiente no se sale; al terminar, sí; si falla, se ve el aviso de error que ya existe.
  - **Horarios, guardado fallido** (fallo anterior a esta spec): el botón de guardar vuelve, sale el aviso `bookingEditSaveError` como los demás errores de la página, lo escrito se conserva como cambio sin guardar y se puede reintentar; el error se registra con `ErrorReporter` y un motivo fijo. En pantalla grande y pequeña. Sin textos nuevos.
  - Hecho cuando: los tests nuevos, CA-31 y toda la suite en verde.

**Orden:** T1 → T2 → T3 → T4 → T5 → T6 → T7 → T8 → T9 → T10 → T11 → T12, una cada vez. T3/T4 y T6/T7/T8 dependen de los mismos componentes y comparten `admin_columns.dart` y los tests del panel, así que no van en paralelo.
