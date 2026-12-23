# Spec 017 — Stock de tienda en el panel de admin

Estado: implementada

## Resumen

Esta spec añade al panel de administración una sección de **Stock de tienda** para gestionar el inventario de productos de ropa en una nueva colección de base de datos, exclusiva para la admin (invisible para clientas y visitantes).

**Qué cambia para la admin:**
- Accede desde el panel de admin (en Web y en Android/iOS) a la sección **Tienda / Stock**.
- Administra un CRUD completo de prendas con **nombre, código de etiqueta (único entre productos activos), precio de venta, precio de costo (opcional), talla, color, sexo, categoría, cantidad en stock, proveedor (opcional), notas (opcional) y hasta 5 imágenes opcionales** subidas desde su dispositivo (la primera como portada).
- Busca productos en tiempo real por nombre o código de etiqueta, y filtra por sexo, disponibilidad (con stock / agotados) y estado (activos / desactivados).
- Consulta el detalle completo de cada prenda, la edita, la **desactiva o reactiva** (con confirmación), o la **elimina** permanentemente junto con sus imágenes (con confirmación).

**División propuesta del alcance original:**
- **Spec 017 (esta spec):** sección de Tienda/Stock y CRUD completo de productos con imágenes, búsqueda, filtros, desactivación/reactivación y borrado seguro.
- **Spec 018 (siguiente spec, `018-shop-invoices`):** facturas de tienda (**Venta**, **Troca** y **Devolución al proveedor**), actualización automática y atómica del stock, historial de facturas con detalle y anulación, y la regla de desactivar automáticamente (en lugar de borrar) cualquier producto que ya haya sido usado en una factura.

**Qué queda fuera de esta spec:**
- Facturas de venta, troca y devolución al proveedor (pasan a la spec 018).
- Tienda pública o vista de productos para clientas y visitantes.
- Escaneo de códigos de barras/QR con cámara.
- Exportación a Excel/PDF o reportes financieros de márgenes.

## Contexto y objetivo

Además de los servicios de uñas del salón, Studio Shaddai vende productos de ropa y necesita controlar su inventario desde la misma aplicación, dentro del panel de administración. Hoy la app solo gestiona agenda, clientas, cierres, servicios y horarios.

El objetivo de esta primera entrega es que la admin pueda cargar, organizar, consultar y mantener al día todo su stock de prendas (incluyendo fotos desde su teléfono o navegador) de forma segura, en español y portugués, y dejando la base de productos y estados (activos/desactivados) lista para que la siguiente spec conecte las facturas de venta, troca y devolución al proveedor.

## Usuarios

- **Admin:** única usuaria con acceso a la sección de Stock de tienda (ver, buscar, filtrar, crear, editar, subir/quitar fotos, desactivar, reactivar y eliminar productos).
- **Clienta (activa o bloqueada):** no ve esta sección ni puede acceder a sus pantallas ni a sus datos.
- **Visitante sin sesión:** no ve esta sección ni puede acceder a sus pantallas ni a sus datos.

## Historias de usuario

- HU-1. Como admin, quiero registrar prendas con todos sus atributos y hasta 5 fotos desde mi dispositivo, para llevar el inventario de la tienda en un solo lugar.
- HU-2. Como admin, quiero buscar por nombre o código de etiqueta y filtrar por sexo, disponibilidad y estado, para encontrar cualquier prenda en segundos.
- HU-3. Como admin, quiero que el código de etiqueta no se repita entre productos activos, para evitar confusiones al identificar cada prenda.
- HU-4. Como admin, quiero ver el detalle de una prenda, editar sus datos o ajustar su stock, y desactivarla o eliminarla con confirmación, para mantener el stock limpio sin borrar nada por error.
- HU-5. Como admin, quiero que el inventario sea privado de administración, para que ni clientas ni visitantes puedan verlo o alterarlo.

## Definiciones

- **Producto de tienda:** registro de una prenda concreta con sus atributos (nombre, código de etiqueta, talla, color, sexo, categoría, precio de venta, cantidad en stock y campos opcionales) e imágenes (0 a 5).
- **Código de etiqueta:** identificador alfanumérico corto impreso en la etiqueta de la prenda. Para comprobar unicidad se ignora el uso de mayúsculas/minúsculas y los espacios al inicio y al final (por ejemplo, `" ab-12 "` equivale a `"AB-12"`).
- **Portada:** la primera imagen de la lista de imágenes de un producto, que se muestra en la lista de stock.
- **Producto activo:** producto visible en la lista principal de stock y disponible para la operación diaria (aunque su stock sea 0).
- **Producto agotado:** producto activo cuya cantidad en stock es `0`.
- **Producto desactivado:** producto archivado que no aparece en la lista principal de stock, conserva todos sus datos y puede reactivarse después.
- **Hora del salón:** hora de Curitiba (`−3 h`), independiente de la zona horaria del dispositivo.

## Requisitos funcionales

### Acceso y seguridad

- RF-1: EL SISTEMA ofrece en el panel de administración un acceso a la sección **Tienda / Stock**, disponible tanto en Web como en Android/iOS.
- RF-2: EL SISTEMA restringe la lectura, creación, edición, desactivación, reactivación y eliminación de productos de tienda y de sus imágenes exclusivamente a usuarias con rol `admin`. Esta restricción se aplica también en el servidor.
- RF-3: SI una persona sin sesión o con rol distinto de `admin` intenta abrir una ruta de la tienda de administración en Web, ENTONCES EL SISTEMA la redirige fuera del panel siguiendo las mismas reglas de acceso del resto de páginas de administración.

### Listado de stock, búsqueda y filtros

- RF-4: CUANDO la admin abre la sección de Stock, EL SISTEMA muestra un resumen del inventario activo (cantidad de productos activos, suma total de unidades en stock y cantidad de productos agotados) y la lista de productos activos ordenada alfabéticamente por nombre sin distinguir mayúsculas, minúsculas ni acentos (desempatando por código de etiqueta).
- RF-5: EL SISTEMA muestra en cada elemento de la lista: la imagen de portada (o un marcador visual si no tiene fotos), nombre, código de etiqueta, talla, color, sexo, categoría, precio de venta en reales (`R$`) y cantidad en stock, destacando con una etiqueta visible cuando el producto está agotado (`stock = 0`).
- RF-6: SI no existen productos en el estado seleccionado, ENTONCES EL SISTEMA muestra un estado vacío informativo con un botón para añadir el primer producto (cuando está en la vista de activos); SI existen productos pero ninguno coincide con la búsqueda o los filtros aplicados, ENTONCES EL SISTEMA muestra un estado de "sin resultados" con una acción para limpiar la búsqueda y los filtros.
- RF-7: MIENTRAS la admin escribe en el campo de búsqueda, EL SISTEMA filtra la lista mostrada por coincidencias parciales en el nombre o en el código de etiqueta, sin distinguir mayúsculas, minúsculas ni acentos.
- RF-8: EL SISTEMA permite filtrar la lista por **sexo** (`Todos`, `Femenino`, `Masculino`, `Unisex`), por **disponibilidad** (`Todos`, `En stock`, `Agotados`) y por **estado** (`Activos` por defecto, `Desactivados`), combinando los filtros entre sí y con la búsqueda de texto.
- RF-9: SI la lista de productos no se puede cargar, ENTONCES EL SISTEMA muestra un aviso en el idioma activo (nunca el error técnico en crudo) y ofrece la acción "Reintentar".
- RF-10: CUANDO se crea, edita, desactiva, reactiva o elimina un producto (desde el mismo dispositivo o desde otro), EL SISTEMA actualiza la lista y los contadores sin necesidad de recargar.

### Crear y editar productos

- RF-11: EL SISTEMA ofrece un formulario para crear un producto y para editar uno existente con los siguientes atributos:
  - **Obligatorios:** nombre, código de etiqueta, precio de venta (en `R$`, mayor que 0), talla (texto corto flexible, p. ej. `PP`, `P`, `M`, `G`, `GG`, `38`, `Única`), color, sexo (`Femenino`, `Masculino`, `Unisex`), categoría/tipo de prenda y cantidad en stock (entero ≥ 0).
  - **Opcionales:** precio de costo (en `R$`, ≥ 0 si se indica), proveedor, notas/descripción e imágenes (de 0 a 5).
- RF-12: SI la admin intenta guardar un producto activo cuyo código de etiqueta normalizado coincide con el de otro producto activo distinto, ENTONCES EL SISTEMA impide guardar y muestra un mensaje claro indicando que el código de etiqueta ya está en uso.
- RF-13: SI algún campo obligatorio está vacío (o solo contiene espacios), el precio de venta es menor o igual a 0 o no es un importe válido (máx. `R$ 999.999,99`), el precio de costo informado es negativo o no es un importe válido (máx. `R$ 999.999,99`), la cantidad en stock es negativa, no entera o mayor que `99.999`, o algún texto supera su longitud máxima (nombre 120, código de etiqueta 40, talla 20, color 40, categoría 60, proveedor 100, notas 500 caracteres), ENTONCES EL SISTEMA impide guardar y muestra el error junto a cada campo afectado. Los importes aceptan coma o punto como separador decimal (p. ej. `129,90` o `129.90`) con hasta 2 decimales.
- RF-14: EL SISTEMA permite guardar un producto con cantidad en stock igual a `0`, tanto al crearlo como al editarlo.
- RF-15: MIENTRAS se guarda un producto (incluida la subida o limpieza de sus imágenes), EL SISTEMA muestra un indicador de progreso y deshabilita el envío para impedir duplicados.
- RF-16: CUANDO un producto se crea o actualiza correctamente, EL SISTEMA informa el resultado a la admin y regresa a la vista anterior con los datos actualizados.
- RF-17: SI guardar un producto falla (por red, permisos, error al subir una imagen o porque el producto fue eliminado en otro dispositivo mientras se editaba), ENTONCES EL SISTEMA no guarda un estado a medias (intenta limpiar las imágenes nuevas subidas en ese intento), mantiene los datos introducidos en el formulario (salvo si el producto ya no existe, en cuyo caso avisa y vuelve a la lista), muestra un aviso en el idioma activo y permite reintentar.

### Imágenes del producto

- RF-18: EL SISTEMA permite añadir entre 0 y 5 imágenes por producto seleccionándolas desde el dispositivo (galería o cámara en Android/iOS; selector de archivos en Web). MIENTRAS el producto tiene 5 imágenes, EL SISTEMA impide añadir más e indica que se alcanzó el máximo. SI la admin selecciona más archivos de los cupos disponibles hasta llegar a 5, ENTONCES EL SISTEMA añade solo los primeros que quepan hasta completar 5 y avisa de que se omitió el exceso por el límite.
- RF-19: SI la admin intenta añadir un archivo que no es una imagen admitida (JPEG, PNG o WebP) o que supera el tamaño máximo permitido (5 MB por imagen), ENTONCES EL SISTEMA rechaza ese archivo con un aviso en el idioma activo sin perder las imágenes válidas ni el resto del formulario.
- RF-20: EL SISTEMA muestra una vista previa de las imágenes del producto en el formulario, identifica la primera como **Portada**, y permite marcar cualquier otra imagen como portada y quitar cualquier imagen antes de guardar.
- RF-21: CUANDO se guarda una edición en la que se quitaron imágenes previamente almacenadas, EL SISTEMA elimina esos archivos del almacenamiento. SI la eliminación de un archivo huérfano falla tras guardar el producto, ENTONCES EL SISTEMA no revierte el guardado del producto y registra el fallo internamente.

### Detalle, desactivación, reactivación y eliminación

- RF-22: CUANDO la admin selecciona un producto de la lista, EL SISTEMA abre su vista de detalle mostrando todas sus imágenes (navegables si hay más de una, o un marcador si no tiene), todos sus atributos (incluyendo precio de costo, proveedor y notas cuando existan, y fecha de creación y última actualización en hora del salón) y las acciones **Editar**, **Desactivar** (si está activo) o **Reactivar** (si está desactivado) y **Eliminar**.
- RF-23: CUANDO la admin solicita **Desactivar** un producto activo, EL SISTEMA pide confirmación en un diálogo con el nombre y código de etiqueta, explicando que dejará de aparecer en el stock activo y que podrá reactivarse más adelante. CUANDO confirma, EL SISTEMA lo marca como desactivado; CUANDO cancela o cierra el diálogo, no cambia nada.
- RF-24: CUANDO la admin solicita **Reactivar** un producto desactivado, EL SISTEMA comprueba (sin pedir diálogo de confirmación) que su código de etiqueta normalizado no esté en uso por ningún producto activo; SI está en uso, ENTONCES EL SISTEMA impide reactivarlo y explica que debe editar el código primero; SI está libre, ENTONCES EL SISTEMA lo marca como activo y lo comunica.
- RF-25: CUANDO la admin solicita **Eliminar** un producto, EL SISTEMA pide confirmación en un diálogo con el nombre y código de etiqueta, advirtiendo que la eliminación es permanente y también eliminará sus imágenes. CUANDO confirma, EL SISTEMA elimina el producto y sus imágenes; CUANDO cancela o cierra el diálogo, no cambia nada.
- RF-26: MIENTRAS se ejecuta una desactivación, reactivación o eliminación, EL SISTEMA indica progreso y evita acciones repetidas; SI la operación falla, ENTONCES EL SISTEMA mantiene el estado anterior, muestra un aviso en el idioma activo y permite reintentar.

### Lo que se mantiene

- RF-27: EL SISTEMA mantiene sin cambios el resto del panel de administración (Agenda, Clientas, Cierres, Servicios y Horarios/Seña) y toda la experiencia de clientas y visitantes.

## Requisitos no funcionales

- RNF-1: Todos los textos de la interfaz (etiquetas, títulos, botones, filtros, opciones de sexo, estados, validaciones, diálogos y avisos) se ofrecen en español y en portugués (RC-1). Los campos de texto libre ingresados por la admin para un producto (nombre, color, categoría, proveedor, notas) se almacenan en un único campo de texto por ser inventario interno exclusivo de administración (decisión del autor; si en una spec futura la tienda se expone a clientas, se evaluará soporte bilingüe de catálogo).
- RNF-2: Toda la sección de tienda cumple contraste WCAG AA en tema claro y tema oscuro. Los productos agotados o desactivados se distinguen por etiquetas y tokens de color, nunca reduciendo la opacidad del texto por debajo de AA.
- RNF-3: Todos los controles interactivos (acceso a tienda, buscar, limpiar, filtros, añadir/quitar/hacer portada una foto, guardar, editar, desactivar, reactivar, eliminar, reintentar) tienen área táctil mínima de 48 × 48 px y nombre descriptivo para el lector de pantalla; cada fila de producto anuncia su resumen (nombre, código, talla, precio, stock/estado) y los avisos de éxito y error se anuncian al lector.
- RNF-4: La lista de stock, los filtros, el detalle del producto, el formulario y los diálogos son utilizables con el texto al 200 % en un ancho de 320 px sin desbordes ni texto cortado.
- RNF-5: Seguridad y protección de datos (constitución, principio 5): las reglas del servidor bloquean todo acceso (lectura y escritura) a productos e imágenes a cualquier usuario que no sea `admin`. Ningún producto se desactiva ni se elimina sin confirmación previa.
- RNF-6: Mientras se descarga una imagen de un producto se muestra un marcador de carga, y si falla la descarga se muestra un marcador visual de respaldo sin romper el diseño ni bloquear las acciones.

## Plataformas

- **Android/iOS:** el acceso a **Tienda / Stock** aparece en el panel de administración (abierto desde Perfil). Las vistas de Stock, Detalle y Crear/Editar producto se apilan sobre el panel. Para añadir imágenes se puede elegir desde la galería o tomar una foto con la cámara del dispositivo.
- **Web:** el acceso a **Tienda / Stock** aparece en el panel de administración (`/admin`). Las vistas de Stock, Detalle y Crear/Editar tienen direcciones propias dentro del área de administración, con la barra superior de la web y adaptadas tanto a ancho menor de 900 px como mayor o igual a 900 px. Para añadir imágenes se abre el selector de archivos del navegador.

## Navegación

- Panel de admin → **Tienda / Stock** → lista de productos activos.
- Lista de stock → botón **Nuevo producto** → formulario de creación → guardar → vuelve a la lista con el producto nuevo.
- Lista de stock → tocar un producto → **Detalle del producto**.
- Detalle del producto → **Editar** → formulario de edición → guardar → vuelve al detalle con los datos actualizados.
- Detalle del producto → **Desactivar** / **Reactivar** → diálogo de confirmación (en desactivar) → detalle/lista actualizado.
- Detalle del producto → **Eliminar** → diálogo de confirmación → al confirmar, vuelve a la lista sin el producto.
- En Web, todas estas pantallas soportan navegación hacia atrás y las guardas de ruta de administración (RF-3).

## Casos límite

- **Dos productos con el mismo nombre pero distinta talla o color:** permitido, siempre que sus códigos de etiqueta normalizados sean distintos; se ordenan por nombre y desempatan por código de etiqueta.
- **Código de etiqueta con distinta capitalización o espacios:** `" vest-01 "` y `"VEST-01"` se consideran el mismo código y no se permite duplicarlo entre productos activos.
- **Reutilizar el código de un producto desactivado:** permitido al crear un nuevo producto activo; si más tarde se intenta reactivar el producto desactivado con el mismo código, el sistema bloquea la reactivación y pide editar el código antes (RF-24).
- **Editar un producto sin cambiar su propio código de etiqueta:** permitido (no debe reportar conflicto consigo mismo).
- **Producto sin imágenes:** permitido; muestra un marcador visual de prenda sin foto tanto en la lista como en el detalle.
- **Añadir varias imágenes de una vez cuando ya hay algunas:** si la admin tiene 3 imágenes y selecciona 4 archivos válidos, se añaden los primeros 2 hasta completar 5 y se avisa de que el resto superó el límite.
- **Producto eliminado desde otro dispositivo mientras se edita o consulta:** al intentar guardar, desactivar, reactivar o eliminar, el sistema avisa que el producto ya no existe y vuelve a la lista sin recrearlo.
- **Quitar la imagen de portada:** la siguiente imagen restante pasa automáticamente a ser la portada.
- **Error al subir una de las imágenes al guardar:** el producto no se guarda a medias ni deja imágenes nuevas huérfanas sin limpiar; el formulario conserva todos los campos y permite reintentar.
- **Precios con coma o punto y decimales:** `"89,90"`, `"89.90"` y `"89"` son válidos; `"89,999"`, `"-10"`, `"0"` (en precio de venta) o `"abc"` son rechazados. En precio de costo, `"0"` y vacío son válidos.
- **Stock en 0:** permitido al crear y al editar; aparece en la lista de activos con marca "Agotado" y en el filtro "Agotados".
- **Búsqueda con acentos o mayúsculas:** buscar `"blusa"` encuentra `"Blúsa Floral"` y buscar `"etq-05"` encuentra `"ETQ-05"`.
- **Sin conexión o pérdida de red:** la lista muestra error con "Reintentar"; guardar/desactivar/eliminar muestra aviso legible y no altera el estado local como si se hubiera guardado.
- **Dispositivo en otra zona horaria:** las fechas de creación y actualización en el detalle se muestran en hora del salón (Curitiba).
- **Cambio de idioma ES ↔ PT:** todas las etiquetas, filtros, opciones de sexo, diálogos y avisos cambian inmediatamente de idioma; los valores ingresados por la admin (nombre, color, categoría, proveedor, notas) permanecen tal como los escribió.

## Casos de aceptación

- CA-1 (RF-1): Dado que la admin abre el panel de administración (en Web o en Android/iOS), cuando mira las acciones del panel, entonces ve el acceso a **Tienda / Stock** y al tocarlo abre la lista de stock.
- CA-2 (RF-2, RF-3): Dado una visitante sin sesión o una clienta (activa o bloqueada), cuando intenta abrir la ruta de Tienda en Web o acceder a los datos de productos, entonces en Web es redirigida fuera de `/admin` y las reglas del servidor deniegan lectura y escritura de productos e imágenes (**las reglas en consola/simulador se comprueban también en recorrido manual**).
- CA-3 (RF-4, RF-5): Dado que existen 3 productos activos (uno con stock 4, otro con stock 2 y otro agotado con stock 0) y 1 desactivado, cuando la admin abre Stock, entonces ve en el resumen "3 productos activos", "6 unidades" y "1 agotado", y la lista muestra solo los 3 activos ordenados alfabéticamente (desempatando por código) con portada/marcador, nombre, código, talla, color, sexo, categoría, precio en `R$` y marca "Agotado" en el de stock 0.
- CA-4 (RF-6): Dado que no hay productos activos, cuando la admin abre Stock, entonces ve el estado vacío con un botón para crear el primer producto.
- CA-5 (RF-6, RF-7): Dado que existen productos en stock, cuando la admin escribe un texto parcial en el buscador (con o sin acentos/mayúsculas), entonces se muestran solo los productos cuyo nombre o código de etiqueta coincide; si ninguno coincide, ve el estado "sin resultados" con opción de limpiar filtros.
- CA-6 (RF-8): Dado que existen productos de distintos sexos, con stock, agotados y desactivados, cuando la admin combina los filtros de sexo, disponibilidad y estado junto con el buscador, entonces la lista muestra únicamente los productos que cumplen todos los criterios activos.
- CA-7 (RF-9): Dado que la carga de productos falla con error de red/servidor, cuando la admin abre Stock, entonces ve un mensaje de error en el idioma activo (sin detalles técnicos en crudo) y un botón "Reintentar" que vuelve a cargar la lista.
- CA-8 (RF-10): Dado que la admin tiene la lista de Stock abierta, cuando cambia el stock o se añade/elimina un producto en la fuente de datos, entonces la lista y los contadores se actualizan automáticamente sin recargar.
- CA-9 (RF-11, RF-14, RF-16): Dado que la admin abre "Nuevo producto", cuando completa todos los campos obligatorios (incluso con stock `0`, precio con coma como `149,90` y opcionales como precio de costo, proveedor y notas) y pulsa Guardar, entonces el producto se guarda, se anuncia el éxito y aparece en la lista de stock.
- CA-10 (RF-12): Dado que existe un producto activo con código `"ETQ-100"`, cuando la admin intenta crear o editar otro producto activo con código `" etq-100 "`, entonces el sistema impide guardar y muestra un aviso de código duplicado.
- CA-11 (RF-12): Dado que la admin edita el producto con código `"ETQ-100"` sin cambiar su código, cuando guarda otros cambios (p. ej. precio o stock), entonces el guardado tiene éxito sin reportar duplicado.
- CA-12 (RF-13): Dado que la admin abre el formulario de producto, cuando intenta guardar con campos obligatorios vacíos, precio de venta `0` o negativo, precio de costo negativo, formato decimal inválido (`10,999`) o stock negativo/decimal, entonces no se guarda y cada campo inválido muestra su mensaje de error.
- CA-13 (RF-15, RF-17): Dado que el guardado está en curso, entonces el botón Guardar queda deshabilitado con indicador de carga; y si el guardado falla, entonces el formulario conserva todos los valores introducidos, muestra un aviso en el idioma activo y permite reintentar.
- CA-14 (RF-18, RF-20): Dado que la admin crea o edita un producto, cuando añade hasta 5 imágenes, entonces ve sus vistas previas, la primera queda marcada como portada, puede cambiar la portada a otra imagen, puede quitar una imagen (promoviendo la siguiente a portada si quitó la primera) y al llegar a 5 no puede añadir una sexta. (**La selección real desde cámara/galería en móvil y selector de archivos en Web se verifica además en recorrido manual**.)
- CA-15 (RF-19): Dado que la admin intenta añadir un archivo que no es JPEG/PNG/WebP o que supera 5 MB, cuando lo selecciona, entonces el sistema lo rechaza con un mensaje claro y mantiene intactos las demás imágenes y los campos del formulario.
- CA-16 (RF-21): Dado que un producto guardado tiene 2 imágenes, cuando la admin lo edita, quita 1 imagen y guarda, entonces el producto queda con 1 imagen y el sistema solicita eliminar del almacenamiento la imagen quitada; si esa limpieza falla, el guardado del producto sigue completándose sin error para la admin.
- CA-17 (RF-22): Dado que la admin toca un producto de la lista, cuando se abre el detalle, entonces ve sus imágenes (navegables si hay varias), todos sus atributos (incluidos opcionales si existen y fechas en hora del salón) y los botones Editar, Desactivar/Reactivar y Eliminar.
- CA-18 (RF-23, RF-26): Dado que la admin toca "Desactivar" en un producto activo, cuando cancela el diálogo, entonces no cambia nada; cuando confirma, entonces el producto pasa a desactivado, deja de aparecer en la vista de activos y aparece al filtrar por "Desactivados". Si falla la operación, se avisa y el estado no cambia.
- CA-19 (RF-24): Dado un producto desactivado con código `"ETQ-200"`, cuando no existe ningún producto activo con ese código y la admin pulsa "Reactivar", entonces el producto vuelve a estar activo; cuando ya existe otro producto activo con código `"ETQ-200"`, entonces el sistema impide reactivarlo e indica que debe cambiar su código antes.
- CA-20 (RF-25, RF-26): Dado que la admin toca "Eliminar" en un producto con imágenes, cuando cancela el diálogo, entonces no se borra nada; cuando confirma, entonces se eliminan el producto y sus imágenes y la admin regresa a la lista sin ese producto. Si falla, se avisa y el producto sigue existiendo.
- CA-21 (RF-27): Dado el panel de admin con la sección de Tienda incorporada, cuando la admin usa Agenda, Clientas, Cierres, Servicios y Horarios/Seña, entonces todas esas secciones siguen funcionando sin regresiones.
- CA-22 (RNF-1, RNF-2, RNF-3, RNF-4): Dado la sección de Stock, Detalle, Formulario y diálogos en español y en portugués, en tema claro y oscuro, con texto al 200 % en 320 px de ancho (y en Web < 900 px y ≥ 900 px), entonces no hay textos sin traducir, ni desbordes, ni fallos de contraste WCAG AA ni controles menores de 48 × 48 px. (**Verificación visual final en dispositivo/navegador en recorrido manual**.)

## Fuera de alcance

- **Facturas de tienda (Venta, Troca, Devolución al proveedor), historial de facturas, anulación y actualización automática de stock por factura** → pasan a la spec **018 (`018-shop-invoices`)**, que también añadirá la regla de que los productos referenciados en facturas se desactivan en lugar de borrarse.
- Vista pública de tienda o carrito de compras para clientas y visitantes.
- Variantes anidadas (matriz de tallas/colores dentro de un único documento de producto): cada registro representa una combinación concreta con su propio código de etiqueta y stock.
- Escaneo de códigos de barras o QR por cámara.
- Reportes contables, exportación CSV/Excel o generación de PDF.

## Criterios de finalización

- Todos los casos de aceptación automatizables (CA-1 a CA-22) están cubiertos por tests de aceptación en verde y los tests existentes de la app siguen en verde.
- Las reglas de seguridad del servidor para la nueva colección de productos y para el almacenamiento de imágenes están documentadas para comprobar en simulador (`rules-check.md`) y verificadas por el autor.
- Recorrido manual confirmado por el autor en Web (ancho < 900 px y ≥ 900 px) y en Android/iOS, en tema claro y oscuro, español y portugués, incluyendo subida real de fotos, edición, desactivación/reactivación y eliminación.

## Dudas abiertas

- Ninguna pendiente para la spec funcional.
- *(Nota para la fase de plan técnico, no bloquea la spec):* antes de implementar habrá que decidir con el autor el servicio de almacenamiento de imágenes (Firebase Storage vs. S3, dado el principio 1 de la constitución sobre stack mínimo) y las nuevas dependencias necesarias para seleccionar y subir imágenes, además de aprobar el esquema de la nueva colección de Firestore y sus reglas de seguridad.
