# Spec 018 — Facturas de tienda en el panel de admin

Estado: implementada

## Resumen

Esta spec amplía la sección **Tienda** del panel de administración (creada en la spec 017) con la gestión interna de **Facturas de tienda**, exclusiva para la admin e invisible para clientas y visitantes.

**Qué cambia para la admin:**
- Dentro de **Tienda** (en Web y en Android/iOS) dispone de dos pestañas: **Stock** (inventario existente de la spec 017) y **Facturas**.
- Crea facturas inmutables de tres tipos con actualización automática y atómica del stock:
  - **Venta:** descuenta del stock las prendas vendidas, calcula el precio total y permite aplicar un descuento para obtener el precio final, registrando método de pago, clienta opcional y fecha (hoy por defecto o pasada).
  - **Troca (cambio):** registra las prendas devueltas por la clienta (vuelven al stock; si alguna estaba desactivada se reactiva automáticamente salvo conflicto de código de etiqueta) y, opcionalmente, las prendas que se lleva a cambio (salen del stock; se permiten trocas sin llevarse nada). Calcula la diferencia a cobrar (con descuento opcional y método de pago) o a favor de la clienta.
  - **Devolución al proveedor:** descuenta del stock las prendas devueltas al proveedor, tomando el precio de costo del producto o `R$ 0,00` editable por línea, con descuento opcional, proveedor y motivo/notas.
- Consulta el **historial de facturas** con resumen de totales activos, búsqueda sin acentos (por clienta, proveedor, prenda o código de etiqueta) y filtros combinados por tipo, estado y período.
- Abre el **detalle de cada factura** y puede **anular** cualquier factura activa en cualquier momento (con confirmación y motivo opcional), revirtiendo el stock de forma atómica (impidiendo la anulación si faltase stock para revertir una entrada de troca).
- Los productos que ya figuran en alguna factura (activa o anulada) quedan protegidos: no pueden eliminarse permanentemente y en su detalle solo se ofrece **Desactivar** (si está activo) o **Reactivar** (si ya está desactivado).

**Qué queda fuera de esta spec:**
- Numeración correlativa de facturas (`FAC-0001`, etc.).
- Edición de facturas ya guardadas (son inmutables; ante un error se anula y se registra una nueva).
- Comprobantes para compartir por WhatsApp, exportación a CSV/Excel, generación de PDF o impresión fiscal (NFC-e / NF-e).
- Reportes financieros de ganancias/márgenes, cuentas por cobrar/fiado o saldo acumulado por clienta.
- Vista pública de tienda o historial de compras para clientas y visitantes.

## Contexto y objetivo

La spec 017 incorporó el inventario de ropa en el panel de administración de Studio Shaddai, permitiendo cargar prendas, fotos y ajustar el stock manualmente. Sin embargo, para llevar el día a día de la tienda sin descuadres de inventario ni planillas externas, la admin necesita registrar cada **venta**, **troca** y **devolución al proveedor** directamente en la app, de forma que el stock se actualice automáticamente en el mismo acto y quede un historial interno confiable.

El objetivo de esta spec es cerrar el ciclo operativo de la tienda interna: registrar facturas de los tres tipos con impacto atómico en el stock, consultar y filtrar el historial, anular facturas revirtiendo stock de forma segura y garantizar la integridad del historial impidiendo el borrado permanente de productos ya facturados.

## Usuarios

- **Admin:** única usuaria con acceso a Facturas de tienda (ver historial, buscar, filtrar, crear facturas, ver detalle y anular facturas) y a la protección de borrado de productos facturados.
- **Clienta (activa o bloqueada):** no ve la sección ni puede leer, crear ni anular facturas.
- **Visitante sin sesión:** no ve la sección ni puede leer, crear ni anular facturas.

## Historias de usuario

- HU-1. Como admin, quiero registrar una **Venta** eligiendo prendas del stock, aplicando un descuento opcional y anotando el método de pago y la clienta, para que el stock se descuente automáticamente y quede el registro interno.
- HU-2. Como admin, quiero registrar una **Troca** indicando las prendas que devuelve la clienta y las que se lleva (o ninguna si solo devuelve), para que el stock suba y baje al instante y saber la diferencia a cobrar o a favor.
- HU-3. Como admin, quiero registrar una **Devolución al proveedor** descontando las prendas del stock con su costo (o `R$ 0,00` editable) y el motivo, para diferenciar las salidas a proveedor de las ventas.
- HU-4. Como admin, quiero consultar el historial de facturas filtrado por tipo, estado, período y búsqueda, junto con un resumen de los importes activos, para revisar los movimientos de la tienda con rapidez.
- HU-5. Como admin, quiero poder anular una factura equivocada revirtiendo automáticamente el stock, sin que ninguna anulación deje stock negativo.
- HU-6. Como admin, quiero que los productos que ya participaron en una factura no puedan eliminarse por accidente y en su lugar se desactiven, para no perder nunca la trazabilidad del historial.

## Definiciones

- **Factura de tienda:** registro interno e inmutable de un movimiento de prendas de uno de tres tipos: **Venta**, **Troca** o **Devolución al proveedor**. No lleva numeración correlativa.
- **Línea de factura (instantánea):** detalle de un producto dentro de una factura (identificador del producto, nombre, código de etiqueta, talla, color, cantidad entera ≥ 1, precio unitario en reales y subtotal de línea). Guarda los datos tal como estaban al emitir la factura, de modo que futuras ediciones del producto no alteren facturas históricas.
- **Precio total (subtotal):**
  - En **Venta** y **Devolución al proveedor**: suma de los subtotales (`cantidad × precio unitario`) de todas las líneas.
  - En **Troca**: diferencia bruta = `total llevado − total devuelto` (donde `total llevado` es `R$ 0,00` si no se lleva ninguna prenda).
- **Descuento:** importe opcional en reales (`R$`, ≥ 0) restado al importe a cobrar. En **Venta** y **Devolución al proveedor** no puede superar el precio total; en **Troca** solo aplica cuando la diferencia bruta es mayor que `R$ 0,00` y no puede superar dicha diferencia.
- **Precio final:**
  - En **Venta** y **Devolución al proveedor**: `precio total − descuento` (siempre ≥ `R$ 0,00`).
  - En **Troca**: si la diferencia bruta > 0, `diferencia bruta − descuento` (importe a cobrar a la clienta, ≥ `R$ 0,00`); si la diferencia bruta ≤ 0, igual a la diferencia bruta (0 = sin diferencia; negativo = importe a favor de la clienta).
- **Método de pago:** forma de cobro elegida de una lista fija: `Pix`, `Efectivo`, `Tarjeta débito` o `Tarjeta crédito`.
- **Factura activa:** factura vigente cuyo efecto sobre el stock está aplicado y que cuenta en los totales del resumen.
- **Factura anulada:** factura revertida cuyo efecto sobre el stock fue deshecho; permanece visible en el historial al filtrar por anuladas o todas, pero no suma en los totales del resumen ni puede volver a anularse.
- **Producto con historial de facturas:** producto de tienda referenciado en al menos una línea de cualquier factura (activa o anulada, como entrada o como salida).
- **Hora del salón:** hora de Curitiba (`−3 h`), independiente de la zona horaria del dispositivo.

## Requisitos funcionales

### Acceso y seguridad

- RF-1: EL SISTEMA organiza la sección **Tienda** del panel de administración (en Web y en Android/iOS) en dos vistas/pestañas: **Stock** (por defecto, conservando todas las funciones de la spec 017) y **Facturas**.
- RF-2: EL SISTEMA restringe la lectura, creación y anulación de facturas de tienda exclusivamente a usuarias con rol `admin`, aplicando esta restricción también en el servidor.
- RF-3: SI una persona sin sesión o con rol distinto de `admin` intenta abrir una ruta de Facturas de tienda en Web, ENTONCES EL SISTEMA la redirige fuera del panel siguiendo las mismas reglas de acceso del resto de páginas de administración.

### Historial de facturas, resumen, búsqueda y filtros

- RF-4: CUANDO la admin abre la pestaña **Facturas**, EL SISTEMA muestra un resumen de las facturas **activas** que coinciden con la búsqueda y los filtros actuales (cantidad de facturas activas, total neto de ventas y trocas en `R$` —calculado como la suma de precios finales de Ventas más los precios finales con signo de Trocas— y, cuando haya devoluciones al proveedor en la selección, el total de devoluciones al proveedor en `R$` aparte para no mezclarlo con los ingresos; si el filtro de estado está en `Anuladas`, el resumen muestra `0` activas y `R$ 0,00` indicando que las anuladas no suman) y la lista de facturas ordenada por fecha de la factura de más reciente a más antigua (desempatando por fecha de creación descendente).
- RF-5: EL SISTEMA muestra en cada elemento de la lista: tipo de factura (Venta, Troca o Devolución al proveedor) con etiqueta distinguible, estado destacado cuando esté **Anulada**, fecha de la factura en hora del salón, clienta o proveedor (si se registró), resumen de prendas (cantidad total de unidades y primera prenda o cantidad de líneas), precio final en `R$` (indicando en Troca si es «A cobrar», «Sin diferencia» o «A favor») y método de pago cuando exista.
- RF-6: SI no existen facturas en el estado seleccionado (y sin búsqueda ni filtros de tipo/período activos), ENTONCES EL SISTEMA muestra un estado vacío informativo con un botón para crear la primera factura (en la vista de Activas o Todas); SI existen facturas pero ninguna coincide con la búsqueda o los filtros aplicados, ENTONCES EL SISTEMA muestra un estado de "sin resultados" con una acción para limpiar la búsqueda y los filtros.
- RF-7: MIENTRAS la admin escribe en el campo de búsqueda de Facturas, EL SISTEMA filtra la lista por coincidencias parciales sin distinguir mayúsculas, minúsculas ni acentos en: nombre o WhatsApp de la clienta, nombre del proveedor, o nombre o código de etiqueta de cualquiera de las prendas de la factura.
- RF-8: EL SISTEMA permite filtrar el historial de facturas por **tipo** (`Todas` por defecto, `Venta`, `Troca`, `Devolución al proveedor`), **estado** (`Activas` por defecto, `Anuladas`, `Todas`) y **período** (`Todas` por defecto, `Este mes`, `Mes anterior`, `Últimos 30 días` —30 días calendario inclusive en hora del salón, desde `hoy − 29 días` hasta `hoy`—), combinando los filtros entre sí y con la búsqueda de texto.
- RF-9: SI el historial de facturas no se puede cargar, ENTONCES EL SISTEMA muestra un aviso en el idioma activo (nunca el error técnico en crudo) y ofrece la acción "Reintentar".
- RF-10: CUANDO se crea o anula una factura (desde el mismo dispositivo o desde otro), EL SISTEMA actualiza la lista de facturas, los totales del resumen y el stock de los productos afectados sin necesidad de recargar.

### Creación de facturas (Venta, Troca y Devolución al proveedor)

- RF-11: EL SISTEMA ofrece un formulario de **Nueva factura** donde la admin elige primero el tipo (**Venta**, **Troca** o **Devolución al proveedor**) y completa los campos correspondientes a ese tipo. SI la admin cambia de tipo cuando ya añadió prendas o datos específicos del tipo anterior, ENTONCES EL SISTEMA reinicia las líneas y campos propios del tipo anterior tras confirmar (o directamente si aún no añadió prendas).
- RF-12: EL SISTEMA asigna por defecto la **fecha de la factura** al día y hora actual del salón (Curitiba) y permite a la admin elegir cualquier **día pasado** en hora del salón (sin selector de hora; si mantiene el día actual conserva la hora actual del salón). SI la admin intenta seleccionar un día futuro respecto al día actual del salón, ENTONCES EL SISTEMA lo impide.
- RF-13: Para una factura de **Venta**, EL SISTEMA permite:
  - Añadir 1 o más prendas distintas seleccionadas únicamente entre productos **activos con stock > 0**, eligiendo una cantidad entera entre `1` y el stock disponible del producto; el precio unitario se toma del precio de venta actual del producto (no editable).
  - Ver en vivo el **precio total** (subtotal), ingresar un **descuento** opcional en `R$` (≥ 0 y ≤ precio total) y ver en vivo el **precio final** (`precio total − descuento`).
  - Elegir un **método de pago** (`Pix`, `Efectivo`, `Tarjeta débito`, `Tarjeta crédito`), obligatorio cuando el precio final es mayor que `R$ 0,00` y opcional cuando es `R$ 0,00`.
  - Asociar opcionalmente una **clienta** (eligiendo una clienta registrada de la lista sin admins —con opción de quitarla— o ingresando nombre libre, WhatsApp libre o ambos) y escribir **notas** opcionales (máx. 500 caracteres).
- RF-14: Para una factura de **Troca**, EL SISTEMA permite:
  - Añadir **1 o más prendas devueltas** por la clienta (entradas al stock), seleccionables entre productos **activos o desactivados**, con cantidad entera ≥ `1` (máx. `99.999` por línea) y precio unitario igual al precio de venta actual del producto.
  - Añadir **0 o más prendas llevadas** por la clienta (salidas del stock; se permiten trocas sin llevarse ninguna prenda), seleccionables únicamente entre productos **activos con stock > 0**, con cantidad entera entre `1` y el stock disponible y precio unitario igual al precio de venta actual del producto. Un mismo producto no puede agregarse duplicado dentro de la misma lista ni figurar a la vez como devuelto y como llevado en la misma troca.
  - Ver en vivo el **total devuelto**, el **total llevado**, la **diferencia bruta** (`total llevado − total devuelto`), un **descuento** opcional en `R$` (habilitado solo cuando la diferencia bruta > 0, con valor ≥ 0 y ≤ diferencia bruta) y el **precio final**, etiquetado claramente como **A cobrar** (> 0), **Sin diferencia** (= 0) o **A favor de la clienta** (< 0).
  - Elegir un **método de pago** (`Pix`, `Efectivo`, `Tarjeta débito`, `Tarjeta crédito`), obligatorio solo cuando el precio final es **A cobrar** (> `R$ 0,00`), y oculto/no requerido cuando es `0` o a favor de la clienta.
  - Asociar opcionalmente una **clienta** (registrada sin admins —con opción de quitarla— o nombre libre, WhatsApp libre o ambos) y escribir **notas** opcionales (máx. 500 caracteres).
- RF-15: Para una factura de **Devolución al proveedor**, EL SISTEMA permite:
  - Añadir 1 o más prendas distintas seleccionadas únicamente entre productos **activos con stock > 0**, con cantidad entera entre `1` y el stock disponible.
  - Precargar como precio unitario de cada prenda su **precio de costo** si el producto lo tiene registrado, o **`R$ 0,00`** si no tiene precio de costo, permitiendo a la admin editar el precio unitario de cualquier línea (importe válido ≥ `R$ 0,00` y ≤ `R$ 999.999,99`).
  - Ver en vivo el **precio total** (subtotal), ingresar un **descuento** opcional en `R$` (≥ 0 y ≤ precio total) y ver en vivo el **precio final**.
  - Indicar opcionalmente el **proveedor** (máx. 100 caracteres; si todas las prendas añadidas comparten un mismo proveedor registrado y el campo está vacío, puede sugerirlo) y **motivo / notas** opcionales (máx. 500 caracteres). No solicita método de pago.
- RF-16: SI al intentar guardar una factura faltan prendas obligatorias según el tipo, se supera el máximo de **50 líneas** en total en la factura, algún descuento es negativo o supera el importe permitido, algún precio unitario editable es inválido o negativo, falta el método de pago siendo obligatorio, alguna cantidad es menor que `1` o supera el stock disponible (o una devolución en Troca haría superar el stock máximo de `99.999`), o algún texto supera su longitud máxima (nombre clienta libre 120, WhatsApp libre 30, proveedor 100, notas 500 caracteres), ENTONCES EL SISTEMA impide guardar y muestra el error junto a cada campo afectado. Los importes aceptan coma o punto con hasta 2 decimales.
- RF-17: CUANDO la admin guarda una factura válida, EL SISTEMA ejecuta de forma **atómica en el servidor**:
  1. Comprueba nuevamente que cada producto de salida sigue existiendo, sigue activo y tiene stock suficiente para la cantidad solicitada.
  2. En **Troca**, comprueba que cada producto devuelto sigue existiendo y, si está **desactivado**, verifica que su código de etiqueta normalizado no esté en uso por ningún otro producto activo.
  3. Actualiza el stock de todos los productos involucrados (resta las salidas, suma las entradas) y **reactiva automáticamente** cualquier producto devuelto en una Troca que estuviera desactivado.
  4. Guarda la factura inmutable con la instantánea de todas sus líneas y sus totales calculados y verificados en el servidor.
- RF-18: SI durante el guardado en el servidor algún producto de salida ya no existe, fue desactivado o ya no tiene stock suficiente, ENTONCES EL SISTEMA rechaza la operación sin guardar la factura ni modificar ningún stock, muestra un aviso claro indicando qué producto falló y mantiene los datos del formulario para que la admin ajuste la factura.
- RF-19: SI en una **Troca** un producto devuelto está desactivado y su código de etiqueta normalizado ya está en uso por otro producto activo, ENTONCES EL SISTEMA impide guardar la troca (tanto en la validación previa como en el servidor), no modifica ningún stock y muestra un aviso indicando que debe editar primero el código de etiqueta de ese producto antes de registrar la troca.
- RF-20: MIENTRAS se guarda una factura, EL SISTEMA muestra un indicador de progreso y deshabilita el envío para impedir duplicados. CUANDO se guarda correctamente, informa el resultado y regresa al historial de facturas. SI falla por red o error inesperado, mantiene el formulario intacto, muestra un aviso en el idioma activo y permite reintentar.

### Detalle e inmutabilidad / anulación de facturas

- RF-21: CUANDO la admin selecciona una factura del historial, EL SISTEMA abre su **Detalle de factura** en modo de solo lectura (sin botón de editar ni de eliminar), mostrando: tipo, estado (`Activa` o `Anulada`), fecha de la factura y fecha de creación en hora del salón, clienta o proveedor (cuando existan), método de pago (cuando exista), notas (cuando existan), desglose completo de líneas con sus datos de instantánea (en Troca separando **Prendas devueltas** y **Prendas llevadas**), precio total, descuento (si > 0) y precio final (con etiqueta «A cobrar» / «Sin diferencia» / «A favor» en Troca). Si está anulada, muestra además la fecha/hora de anulación en hora del salón y el motivo de anulación (si se indicó).
- RF-22: SI la factura está **Activa**, EL SISTEMA ofrece la acción **Anular factura** en cualquier momento (sin límite de días). CUANDO la admin pulsa **Anular factura**, EL SISTEMA pide confirmación en un diálogo explicando que se revertirá el movimiento de stock y ofreciendo un campo opcional de **motivo de anulación** (máx. 300 caracteres). CUANDO cancela o cierra el diálogo, no cambia nada.
- RF-23: CUANDO la admin confirma la anulación, EL SISTEMA ejecuta de forma **atómica en el servidor**:
  1. Comprueba que la factura sigue activa (si ya fue anulada en otro dispositivo, avisa sin revertir dos veces).
  2. Comprueba que todos los productos referenciados siguen existiendo y que, en el caso de una **Troca**, cada producto que había entrado al stock tiene actualmente stock suficiente (`stock actual ≥ cantidad devuelta`) para revertir la entrada sin quedar negativo.
  3. Revierte el stock (suma de vuelta las salidas; resta las entradas de Troca) y marca la factura como **Anulada** con la fecha/hora actual del servidor y el motivo opcional.
- RF-24: SI al intentar anular una **Troca** algún producto que había entrado ya no tiene stock suficiente para revertir la entrada (quedaría negativo), o si al anular cualquier factura alguno de sus productos referenciados ya no existe o superaría el stock máximo (`99.999`), ENTONCES EL SISTEMA **impide la anulación**, no modifica ni el stock ni la factura, y muestra un aviso claro indicando qué producto impide la reversión.
- RF-25: MIENTRAS se ejecuta la anulación, EL SISTEMA indica progreso y evita acciones repetidas; SI la operación falla por red o error del servidor, mantiene la factura activa, muestra un aviso en el idioma activo y permite reintentar.

### Protección de productos usados en facturas (integración con spec 017)

- RF-26: EL SISTEMA impide eliminar permanentemente cualquier producto de tienda que figure en al menos una factura (activa o anulada), aplicando esta protección tanto en la interfaz como en el servidor.
- RF-27: CUANDO la admin abre el detalle de un producto de tienda que ya tiene historial de facturas:
  - SI el producto está **activo**, EL SISTEMA oculta/no ofrece la acción **Eliminar**, mantiene disponible **Desactivar** y muestra una nota informativa indicando que no puede eliminarse porque tiene facturas asociadas (puede desactivarse para archivarlo).
  - SI el producto está **desactivado**, EL SISTEMA oculta/no ofrece la acción **Eliminar**, mantiene disponible **Reactivar** y muestra la nota informativa de que tiene facturas asociadas.
  - SI el producto **no** tiene facturas asociadas, EL SISTEMA conserva el comportamiento de la spec 017 (incluyendo **Eliminar** con confirmación).
- RF-28: SI por concurrencia (p. ej. otro dispositivo creó una factura justo antes) la admin intenta eliminar un producto que ya tiene facturas asociadas, ENTONCES el servidor rechaza el borrado y EL SISTEMA muestra un aviso claro indicando que el producto tiene facturas asociadas y que debe desactivarlo en su lugar, actualizando el detalle del producto.

### Lo que se mantiene

- RF-29: EL SISTEMA mantiene sin cambios todas las funciones de Stock de la spec 017 (salvo la protección de RF-26 a RF-28 para productos con facturas), el resto del panel de administración (Agenda, Clientas, Cierres, Servicios y Horarios/Seña) y toda la experiencia de clientas y visitantes.

## Requisitos no funcionales

- RNF-1: Todos los textos de la interfaz (pestañas, tipos de factura, métodos de pago, etiquetas de totales, filtros, períodos, estados, validaciones, diálogos y avisos) se ofrecen en español y en portugués (RC-1). Los campos de texto libre ingresados por la admin (notas, motivo de anulación, proveedor, nombre libre de clienta) se almacenan en un único campo por ser uso interno exclusivo de administración.
- RNF-2: Toda la sección de Facturas cumple contraste WCAG AA en tema claro y tema oscuro. Las facturas anuladas y las diferencias «A cobrar» / «A favor» se distinguen mediante etiquetas y tokens de color, nunca reduciendo la opacidad del texto por debajo de AA.
- RNF-3: Todos los controles interactivos (pestañas Stock/Facturas, nueva factura, buscar, limpiar, filtros, añadir/quitar prenda, sumar/restar cantidad, selector de fecha, método de pago, guardar, anular, reintentar) tienen área táctil mínima de 48 × 48 px y nombre descriptivo para el lector de pantalla; cada fila de factura anuncia su resumen (tipo, fecha, clienta/proveedor, importe y estado) y los avisos de éxito y error se anuncian al lector.
- RNF-4: Las pestañas de Tienda, el historial de facturas con resumen y filtros, el formulario de nueva factura (en sus tres tipos), el detalle de factura y el diálogo de anulación son utilizables con el texto al 200 % en un ancho de 320 px sin desbordes ni texto cortado.
- RNF-5: Integridad y seguridad (constitución, principio 5): solo `admin` puede leer, crear o anular facturas; la creación y la anulación validan y actualizan el stock de forma atómica en el servidor; las facturas son inmutables (no se editan ni se borran) y ninguna factura se anula sin confirmación previa.
- RNF-6: El descuento en una factura, los precios unitarios y los totales se calculan siempre en céntimos enteros (sin errores de redondeo en punto flotante) y se muestran formateados en reales (`R$`).

## Plataformas

- **Android/iOS:** dentro de **Tienda** (abierta desde el panel de administración en Perfil), la admin cambia entre **Stock** y **Facturas**. Las pantallas de **Nueva factura** y **Detalle de factura** se apilan sobre **Tienda**.
- **Web:** dentro de **Tienda** en el panel de administración, **Stock** y **Facturas**, así como **Nueva factura** y **Detalle de factura**, tienen direcciones propias dentro del área de administración, conservan la barra superior de la web, aplican las guardas de rol `admin` (RF-3) y se adaptan tanto a ancho menor de 900 px como mayor o igual a 900 px.

## Navegación

- Panel de admin → **Tienda** → pestaña **Stock** (por defecto) | pestaña **Facturas**.
- Pestaña **Facturas** → botón **Nueva factura** → formulario de creación → guardar → vuelve a **Facturas** con la factura nueva y el stock actualizado.
- Pestaña **Facturas** → tocar una factura → **Detalle de factura**.
- **Detalle de factura** (activa) → **Anular factura** → diálogo de confirmación (con motivo opcional) → al confirmar, actualiza el detalle a **Anulada** (y la lista y el stock al volver).
- Pestaña **Stock** → detalle de un producto con facturas asociadas → solo **Editar** y **Desactivar** (o **Reactivar**), sin **Eliminar**.
- En Web, todas las vistas soportan navegación hacia atrás y las guardas de ruta de administración.

## Casos límite

- **Troca sin llevarse nada (solo devolución de la clienta):** permitido; `total llevado = R$ 0,00`, `precio final = −total devuelto` (etiquetado «A favor de la clienta»), sin campo de descuento ni método de pago obligatorio; las prendas devueltas suman su cantidad al stock.
- **Troca donde la clienta devuelve un producto desactivado cuyo código está libre:** permitido; al guardar, el producto suma la cantidad devuelta y pasa automáticamente a estado **activo**.
- **Troca donde la clienta devuelve un producto desactivado cuyo código ya lo usa otro producto activo:** bloqueado (RF-19); no se guarda la troca ni se altera stock y se indica editar primero el código del producto.
- **Troca con descuento igual a la diferencia bruta (`precio final = R$ 0,00`):** permitido; el método de pago pasa a ser opcional.
- **Venta con descuento del 100 % (`precio final = R$ 0,00`):** permitido; el método de pago pasa a ser opcional.
- **Devolución al proveedor de una prenda sin precio de costo registrado:** el precio unitario se precarga en `R$ 0,00` y puede dejarse en `R$ 0,00` (incluso dejando el precio final de toda la factura en `R$ 0,00`, lo cual es válido) o editarse a cualquier importe válido ≥ 0.
- **Devolución al proveedor de una prenda con precio de costo registrado:** se precarga con su precio de costo y también puede editarse antes de guardar.
- **Mismo producto en una factura:** en una misma lista (p. ej. Venta o Devueltas) no se duplica la fila; si se intenta añadir de nuevo o se aumenta cantidad, se ajusta la cantidad de la línea respetando el stock disponible. En Troca, el mismo producto no puede estar simultáneamente en Devueltas y en Llevadas.
- **Stock se agota o cambia en otro dispositivo mientras se llena la factura:** al pulsar Guardar, el servidor rechaza atómicamente sin crear la factura ni tocar ningún stock, y avisa qué producto no tiene stock suficiente.
- **Anular una Troca cuya prenda devuelta ya se vendió después (stock actual < cantidad devuelta):** el servidor impide la anulación (RF-24) para no dejar stock negativo y avisa qué producto impide la reversión.
- **Anular una Troca que había reactivado un producto desactivado:** al anular se revierte únicamente la cantidad de stock (no se vuelve a desactivar el producto automáticamente; si queda en 0 aparece como agotado en Stock).
- **Anular una factura que ya fue anulada desde otro dispositivo:** el servidor rechaza la segunda anulación sin volver a modificar el stock y muestra un aviso informativo.
- **Editar el precio o nombre de un producto después de haberlo facturado:** las facturas ya guardadas conservan intactos los datos y precios originales de su instantánea.
- **Fecha pasada y cambio de zona horaria:** si la admin registra una factura con fecha del mes pasado desde un dispositivo en otra zona horaria, se guarda y se muestra según el día del salón (Curitiba) y entra en el filtro de período correspondiente (`Mes anterior` / `Todas`).
- **Producto con solo facturas anuladas:** sigue considerándose un producto con historial de facturas y no puede eliminarse permanentemente (solo desactivarse).
- **Desactivar un producto después de facturarlo:** sigue permitido en cualquier momento (no borra nada y conserva el historial).
- **Búsqueda con acentos o mayúsculas en Facturas:** buscar `"maria"` encuentra `"María José"` y buscar `"etq-05"` encuentra facturas que contengan una prenda con código `"ETQ-05"`.
- **Cambio de idioma ES ↔ PT:** todas las pestañas, tipos de factura, métodos de pago, filtros, períodos, resúmenes, etiquetas («A cobrar» / «A favor»), diálogos y avisos cambian inmediatamente de idioma; los datos ingresados libremente (notas, motivo, nombre de prenda) permanecen tal como se escribieron.
- **Sin conexión o pérdida de red:** el historial muestra aviso legible con "Reintentar"; guardar o anular una factura muestra aviso en el idioma activo sin alterar el formulario ni el estado local.
- **Visitante o clienta (activa o bloqueada):** en Web es redirigida fuera de `/admin`; en Android/iOS no ve el panel de administración; en el servidor todas las operaciones de facturas son denegadas.

## Casos de aceptación

- CA-1 (RF-1): Dado que la admin abre **Tienda** (en Web o en Android/iOS), entonces ve las pestañas **Stock** (activa por defecto con el inventario de la 017) y **Facturas**, y al cambiar a **Facturas** ve el historial de facturas.
- CA-2 (RF-2, RF-3): Dado una visitante sin sesión o una clienta (activa o bloqueada), cuando intenta abrir una ruta de Facturas en Web o acceder/escribir facturas en el servidor, entonces en Web es redirigida fuera de `/admin` y el servidor deniega lectura, creación y anulación (**las reglas y despliegue en Firebase se verifican además en recorrido manual**).
- CA-3 (RF-4, RF-5): Dado que existen 2 Ventas activas (`R$ 100,00` y `R$ 50,00`), 1 Troca activa con saldo a favor de la clienta (`−R$ 20,00`), 1 Devolución al proveedor activa (`R$ 40,00`) y 1 Venta anulada (`R$ 80,00`), cuando la admin abre **Facturas** (filtro por defecto: `Activas`), entonces ve 4 facturas ordenadas por fecha descendente, la anulada queda excluida, el resumen muestra 4 facturas activas, total neto de ventas/trocas `R$ 130,00` y devoluciones al proveedor `R$ 40,00` aparte; cada fila muestra tipo, fecha en hora del salón, clienta/proveedor, resumen de prendas, precio final y método de pago cuando corresponda.
- CA-4 (RF-6): Dado que no existen facturas activas, cuando la admin abre **Facturas**, entonces ve el estado vacío con el botón para crear la primera factura; y dado que existen facturas pero ninguna coincide con una búsqueda o filtro, entonces ve "sin resultados" con acción para limpiar búsqueda y filtros.
- CA-5 (RF-7, RF-8): Dado un historial con facturas de los 3 tipos, activas y anuladas, de este mes y del mes anterior, cuando la admin combina búsqueda (sin acentos/mayúsculas por clienta, proveedor, prenda o código) y filtros de tipo, estado y período, entonces la lista y el resumen muestran únicamente las facturas que cumplen todos los criterios.
- CA-6 (RF-9, RF-10): Dado un fallo de carga del historial, entonces se muestra un aviso legible en el idioma activo con botón "Reintentar"; y cuando se crea o anula una factura en la fuente de datos, la lista, el resumen y el stock se actualizan automáticamente sin recargar.
- CA-7 (RF-11, RF-12, RF-13, RF-17, RF-20): Dado un producto activo A con stock `5` y precio `R$ 100,00`, cuando la admin crea una **Venta** de 2 unidades con descuento `R$ 20,00`, método de pago `Pix`, clienta y fecha pasada válida, entonces ve subtotal `R$ 200,00` y precio final `R$ 180,00`, al guardar se crea la factura inmutable con la instantánea, el stock de A baja atómicamente a `3`, se anuncia éxito y aparece en el historial.
- CA-8 (RF-12, RF-16): Dado el formulario de Nueva factura, cuando la admin intenta elegir una fecha futura, o guardar una Venta sin prendas, con descuento mayor que el subtotal, con descuento o precio negativo/formato inválido (`10,999`), sin método de pago cuando el precio final > 0, o con cantidad mayor al stock disponible, entonces no se guarda y cada campo afectado muestra su error.
- CA-9 (RF-13): Dado una Venta con descuento igual al 100 % del subtotal (`precio final = R$ 0,00`), cuando la admin guarda sin elegir método de pago, entonces la factura se guarda correctamente.
- CA-10 (RF-14, RF-17): Dado un producto A (stock `2`, `R$ 80,00`) y un producto B (stock `4`, `R$ 120,00`), cuando la admin crea una **Troca** donde la clienta devuelve 1 unidad de A y se lleva 1 unidad de B con descuento `R$ 10,00` y método `Tarjeta crédito`, entonces ve total devuelto `R$ 80,00`, total llevado `R$ 120,00`, diferencia `R$ 40,00`, precio final **A cobrar** `R$ 30,00`, y al guardar A pasa a stock `3` y B pasa a stock `3`.
- CA-11 (RF-14, RF-17): Dado un producto A (stock `1`, `R$ 80,00`), cuando la admin crea una **Troca** donde la clienta devuelve 1 unidad de A sin llevarse ninguna prenda, entonces no requiere método de pago, muestra `R$ 80,00` **A favor de la clienta**, y al guardar A pasa a stock `2`.
- CA-12 (RF-14, RF-17, RF-19): Dado un producto desactivado D (stock `0`, código `"ETQ-50"`), cuando la admin registra una **Troca** devolviendo 1 unidad de D:
  - si ningún producto activo usa `"ETQ-50"`, entonces la troca se guarda, D pasa a stock `1` y se **reactiva automáticamente**;
  - si ya existe otro producto activo con código `"etq-50"`, entonces el sistema impide guardar la troca, no cambia ningún stock y avisa que debe editar el código de D primero.
- CA-13 (RF-15, RF-17): Dado un producto P1 con precio de costo `R$ 45,00` (stock `3`) y un producto P2 sin precio de costo (stock `2`), cuando la admin crea una **Devolución al proveedor** con 1 unidad de P1 y 1 unidad de P2, entonces P1 se precarga en `R$ 45,00` y P2 en `R$ 0,00` (editable, p. ej. a `R$ 30,00`), no pide método de pago, y al guardar P1 baja a `2`, P2 baja a `1` y la factura guarda proveedor, motivo y los importes editados.
- CA-14 (RF-18, RF-20): Dado que mientras se crea una factura el stock de un producto de salida se reduce en otro dispositivo por debajo de la cantidad pedida, cuando la admin pulsa Guardar, entonces el servidor rechaza la operación atómicamente, no guarda la factura ni modifica el stock de ningún otro producto de la factura, mantiene los datos en el formulario y avisa qué producto falló. Mientras está guardando, el botón queda deshabilitado con indicador de carga.
- CA-15 (RF-21): Dado una factura guardada, cuando el producto se edita después en Stock (cambia nombre o precio) y la admin abre el **Detalle de factura**, entonces el detalle es de solo lectura (sin editar ni eliminar) y muestra la instantánea original de líneas, totales, fecha en hora del salón y datos de clienta/proveedor/pago/notas.
- CA-16 (RF-22, RF-23, RF-25): Dado una factura de **Venta** activa (que descontó 2 unidades de A, actualmente en stock `3`), cuando la admin abre su detalle y pulsa **Anular factura**, entonces al cancelar el diálogo no cambia nada; al confirmar con motivo opcional, la factura pasa a **Anulada** (mostrando fecha/hora y motivo en el detalle y sin botón de anular), y el stock de A vuelve atómicamente a `5`.
- CA-17 (RF-23, RF-24): Dado una factura de **Troca** activa (donde entró 1 unidad de A y salió 1 unidad de B):
  - si A tiene stock actual `≥ 1` (p. ej. `2`) y B tiene stock `3`, cuando la admin confirma la anulación, entonces A baja a `1`, B sube a `4` y la factura queda **Anulada**;
  - si A tiene stock actual `0` (la unidad devuelta ya se vendió), cuando la admin confirma la anulación, entonces el servidor **impide la anulación**, no modifica el stock de A ni de B, la factura sigue **Activa** y se muestra un aviso claro indicando que falta stock de A para revertir la entrada.
- CA-18 (RF-23): Dado una factura ya anulada en otro dispositivo, cuando se intenta anular nuevamente en el servidor, entonces se rechaza sin volver a alterar el stock y la app muestra un aviso informativo.
- CA-19 (RF-26, RF-27, RF-28): Dado un producto X que figura en al menos una factura (activa o anulada) y un producto Y sin facturas:
  - al abrir el detalle de X estando activo, no aparece **Eliminar**, sí aparece **Desactivar** y una nota indicando que tiene facturas asociadas;
  - al abrir el detalle de X estando desactivado, no aparece **Eliminar**, sí aparece **Reactivar** y la nota de historial;
  - al abrir el detalle de Y, sigue apareciendo **Eliminar** como en la spec 017;
  - si en el servidor se intenta eliminar X directamente o por concurrencia, el servidor lo rechaza y la app avisa que debe desactivarlo en su lugar.
- CA-20 (RF-29): Dado el panel de admin con Facturas incorporadas, cuando la admin usa Stock (crear, editar, fotos, buscar, filtrar, desactivar/reactivar, eliminar productos sin facturas) y el resto del panel (Agenda, Clientas, Cierres, Servicios, Horarios/Seña), entonces todas las funciones previas siguen operando sin regresiones.
- CA-21 (RNF-1, RNF-2, RNF-3, RNF-4): Dado la sección de Facturas (pestañas, historial, resumen, filtros, formulario en sus 3 tipos, detalle y diálogo de anulación) en español y en portugués, en tema claro y oscuro, con texto al 200 % en 320 px de ancho (y en Web `< 900 px` y `≥ 900 px`), entonces no hay textos sin traducir, ni desbordes, ni fallos de contraste WCAG AA ni controles menores de 48 × 48 px. (**Verificación visual final en dispositivo/navegador en recorrido manual**.)

## Fuera de alcance

- Numeración correlativa de facturas (`FAC-0001`, etc.).
- Edición de facturas una vez creadas (son inmutables).
- Comprobantes compartibles por WhatsApp, exportación CSV/Excel, generación de PDF o facturación fiscal electrónica (NFC-e / NF-e).
- Informes de rentabilidad, cálculo de márgenes de ganancia o control de pagos parciales/fiado.
- Acceso de clientas o visitantes a tienda o historial de compras.
- Escaneo de códigos de barras/QR con cámara para agregar productos a una factura.

## Criterios de finalización

- Todos los casos de aceptación automatizables (CA-1 a CA-21) están cubiertos por tests de aceptación en verde (app y lógica/funciones del servidor), y todos los tests existentes de la app y del servidor siguen en verde.
- Las reglas de seguridad y las operaciones atómicas del servidor para facturas y protección de borrado de productos están documentadas para comprobación manual (`rules-check.md`) y verificadas por el autor.
- Recorrido manual confirmado por el autor en Web (ancho `< 900 px` y `≥ 900 px`) y en Android/iOS, en tema claro y oscuro, español y portugués, probando los 3 tipos de factura, anulación (exitosa y bloqueada por stock insuficiente), reactivación automática en troca y protección de borrado de producto facturado.

## Dudas abiertas

- Ninguna pendiente para la spec funcional.
- *(Nota para la fase de plan técnico, no bloquea la spec):* la escritura atómica de facturas y la protección de borrado de productos requerirán decidir y aprobar con el autor la nueva colección de Firestore, las reglas de seguridad (`firestore.rules`), índices si aplican y si las operaciones atómicas (crear factura, anular factura y/o borrar producto seguro) van por Cloud Functions o transacciones de Firestore con reglas — siguiendo las excepciones del flujo SDD.
