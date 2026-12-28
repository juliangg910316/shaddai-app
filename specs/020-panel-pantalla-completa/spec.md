# Spec 020 — Panel de administración a pantalla completa en pantallas grandes
Estado: implementada

## Resumen
En la web, el panel de administración se ve hoy en una columna centrada de 640 px, aunque la ventana sea mucho mayor. En las tablets ocupa el ancho, pero con el diseño del móvil estirado. Esta spec le da un diseño propio para pantallas grandes, **el mismo en la web y en las tablets**.

**Qué cambia para la admin, solo en pantallas grandes:**
- **Menú lateral fijo** con Agenda, Clientes, Servicios, Cierres, Tienda y Horarios. Se cambia de sección con un toque, sin volver a la agenda (RF-3 a RF-8).
- **Tablets en vertical y en horizontal:** desde 720 px de ancho. Hasta 1000 px, el menú es una franja de iconos con su nombre; desde ahí, se ve completo (RF-1, RF-4).
- **La web usa la ventana entera:** dentro del panel desaparece la barra superior del sitio. El menú lleva el logo, «Volver al sitio», el tema y el idioma (RF-9, RF-10).
- **Contenido a lo ancho:** la agenda del día y las listas pasan a 2 o 3 columnas; los formularios agrupan sus campos en columnas (RF-11 a RF-15).
- **Aviso de cambios sin guardar:** al salir de un formulario a medias se pregunta antes de perder lo escrito (RF-16 a RF-19).

**Qué no cambia:** el panel en el móvil y en ventanas estrechas; lo que hace cada sección (datos, reglas, botones y avisos); y todo lo que ven las clientas y las visitantes.

**Fuera:** la semana entera en la agenda, un calendario fijo al lado, y ver la lista y el detalle a la vez.

## Contexto y objetivo
La admin trabaja en el panel a diario: agenda, clientas, tienda y facturas. En un ordenador, la mayor parte de la ventana queda vacía; en una tablet, las tarjetas y los campos se alargan sin mostrar más información. Además, para ir de una sección a otra siempre hay que pasar por la agenda.

El objetivo es que en una pantalla grande se vea más de un vistazo y se cambie de sección con un toque, sin tocar cómo funciona el panel en el móvil.

Decisiones del autor (2026-12-26):
- Menú lateral fijo y contenido ancho (se descartó mantener los iconos de la cabecera, y también ver lista y detalle a la vez).
- Diseño nuevo en tablets siempre, en vertical y en horizontal.
- En la web, sin la barra superior del sitio dentro del panel.
- La agenda sigue mostrando un solo día, con las tarjetas en columnas.
- Avisar al salir de un formulario solo si hay cambios sin guardar, y solo en pantalla grande.
- (2026-12-27) Botón de volver a la agenda en pantalla pequeña cuando la sección no tiene ninguna página debajo (RF-21).
- (2026-12-27) «Cancelar» también avisa si hay cambios (RF-16).

Cambios en otras specs, solo para el panel en pantalla grande:
- **002** (RF-13 y RF-30): el panel deja de llevar la barra superior y el ancho máximo de las páginas de cuenta. Las demás páginas de cuenta los conservan.
- **003** (fuera de alcance, «diseños específicos para tableta en horizontal»): el panel pasa a tenerlo; el resto de la app, no.
- **008** (RF-35): salir de la edición de un turno sin guardar pide confirmación si hay cambios.
- **017 y 018** (Plataformas): la tienda y las facturas siguen el diseño de esta spec.

## Usuarios
- **Admin:** la única que nota el cambio.
- **Clienta (también bloqueada) y visitante sin sesión:** ningún cambio; siguen sin ver el panel.

## Historias de usuario
- HU-1. Como admin, quiero que el panel ocupe toda la pantalla en el ordenador y en la tablet, para ver más información de un vistazo.
- HU-2. Como admin, quiero un menú siempre visible, para pasar de una sección a otra con un toque.
- HU-3. Como admin, quiero ver los turnos del día en varias columnas, para revisar la agenda sin desplazarme tanto.
- HU-4. Como admin, quiero que me avise antes de perder un formulario a medias, para no volver a escribirlo.

## Definiciones
- **Panel:** la agenda de la admin y todas las páginas que se abren desde ella: clientes, servicios, cierres, tienda, facturas, horarios y sus formularios y detalles.
- **Pantalla grande:** espacio disponible para la app de **720 px o más de ancho y 480 px o más de alto**. Cuenta el espacio, no el tipo de aparato: una ventana estrecha o una tablet con la pantalla dividida pueden no serlo. El alto mínimo deja fuera a los móviles en horizontal. El teclado en pantalla no cuenta: abrirlo no cambia el diseño.
- **Pantalla pequeña:** cualquier otra.
- **Menú reducido / menú completo:** franja estrecha con el icono de cada sección y su nombre debajo, entre 720 y 999 px de ancho / columna con el icono y el nombre al lado, desde 1000 px.
- **Sección:** cada una de las seis entradas del menú, en este orden: Agenda, Clientes, Servicios, Cierres, Tienda y Horarios.
- **Zona de contenido:** todo lo que no es el menú lateral.
- **Formulario del panel:** crear o editar una prenda, una factura, una categoría, un servicio, un combo o un cierre; editar un turno; y los horarios con la seña.
- **Cambios sin guardar:** algún valor del formulario es distinto del que tenía al abrirlo o al guardarlo por última vez. Si se vuelve a dejar como estaba, no hay cambios.

## Requisitos funcionales

**Cuándo se usa el diseño**
- RF-1: MIENTRAS el panel está en una pantalla grande, EL SISTEMA lo muestra con el menú lateral y la zona de contenido, que juntos ocupan todo el ancho y todo el alto disponibles, igual en Web, Android e iOS.
- RF-2: MIENTRAS el panel está en una pantalla pequeña, EL SISTEMA lo muestra como antes de esta spec, sin menú lateral, salvo lo que añade RF-21.

**Menú lateral**
- RF-3: EL SISTEMA muestra en el menú lateral las seis secciones, siempre visible en todas las páginas del panel.
- RF-4: EL SISTEMA muestra el menú reducido entre 720 y 999 px de ancho y el menú completo desde 1000 px.
- RF-5: CUANDO la admin toca una sección, EL SISTEMA abre su página principal en la zona de contenido, sin pasar por la agenda.
- RF-6: EL SISTEMA marca en el menú la sección de la página abierta, también en sus formularios y detalles (editar un turno pertenece a Agenda; las facturas, a Tienda), y la anuncia como seleccionada a los lectores de pantalla.
- RF-7: MIENTRAS el menú lateral está visible, EL SISTEMA no muestra en la cabecera de la agenda los botones que abren las otras secciones.
- RF-8: EL SISTEMA ofrece al final del menú una salida del panel: «Volver al sitio» en Web, que lleva a la landing, y «Volver a la app» en Android/iOS, que lleva a la pantalla desde la que se abrió el panel o, si no la hay, a Inicio.

**Web**
- RF-9: MIENTRAS el panel está en una pantalla grande en Web, EL SISTEMA no muestra la barra superior del sitio.
- RF-10: MIENTRAS el panel está en una pantalla grande en Web, EL SISTEMA muestra en el menú lateral el logo y los selectores de tema y de idioma.

**Contenido**
- RF-11: MIENTRAS la agenda está en una pantalla grande, EL SISTEMA muestra las tarjetas del día (turnos y cierres) en columnas, ordenadas por hora de izquierda a derecha y de arriba abajo, con los mismos datos y botones que en el móvil.
- RF-12: MIENTRAS están en una pantalla grande, EL SISTEMA muestra en columnas las listas de clientes, cierres, prendas y facturas, con el mismo orden, datos y botones que en el móvil.
- RF-13: EL SISTEMA elige el número de columnas de RF-11 y RF-12 según el espacio: las que quepan con al menos 280 px por tarjeta, con un máximo de 3. Con el texto ampliado, ese mínimo crece en la misma proporción.
- RF-14: MIENTRAS los servicios están en una pantalla grande, EL SISTEMA muestra las categorías y los combos en columnas con la regla de RF-13; los servicios de cada categoría siguen juntos y en su orden.
- RF-15: MIENTRAS un formulario o un detalle del panel está en una pantalla grande, EL SISTEMA reparte sus grupos de campos o de datos en dos columnas si la zona de contenido mide 720 px o más, y ningún campo de texto supera los 600 px de ancho.

**Cambios sin guardar (solo en pantalla grande)**
- RF-16: SI la admin sale de un formulario del panel con cambios sin guardar mediante el menú lateral, la salida del panel, el botón de volver del formulario, su botón «Cancelar» si lo tiene o el gesto o botón atrás de Android, ENTONCES EL SISTEMA no sale y le avisa de que tiene cambios sin guardar, con «Seguir editando» y «Salir sin guardar».
- RF-17: CUANDO la admin elige «Seguir editando» o cierra el aviso, EL SISTEMA sigue en el formulario con todo lo escrito.
- RF-18: CUANDO la admin elige «Salir sin guardar», EL SISTEMA descarta los cambios y va a donde ella pidió.
- RF-19: CUANDO la admin sale de un formulario sin cambios, o después de guardarlo, EL SISTEMA sale sin avisar.

**Cambio de tamaño**
- RF-20: CUANDO cambia el espacio disponible (girar la tablet, dividir la pantalla o cambiar el tamaño de la ventana), EL SISTEMA adapta el diseño y conserva la página abierta, el día de la agenda, los filtros y búsquedas, y lo escrito en un formulario.

**Volver a la agenda en pantalla pequeña**
- RF-21: MIENTRAS la página principal de una sección distinta de Agenda está en una pantalla pequeña y no tiene ninguna página debajo, EL SISTEMA muestra en su cabecera un botón de volver que lleva a la agenda.

## Requisitos no funcionales
- RNF-1: Los textos nuevos están en español y en portugués, y el diseño funciona en tema claro y oscuro.
- RNF-2: Los textos y los iconos del menú cumplen el contraste WCAG AA en los dos temas.
- RNF-3: Cada entrada del menú mide al menos 48 × 48 px, tiene nombre para los lectores de pantalla y, en Web, se puede recorrer y activar con el teclado.
- RNF-4: Con el texto al 200 %, nada se desborda ni se corta en 720, 1000 y 1440 px de ancho. Por encima del 130 %, el menú reducido puede mostrar solo los iconos, con el nombre al mantener pulsado o pasar el ratón. Si las entradas no caben de alto, el menú se desplaza.
- RNF-5: Sin dependencias nuevas y sin cambios en los datos, las reglas ni las funciones del servidor.

## Plataformas
- **Web:** el diseño nuevo sustituye a la barra superior dentro del panel. Por debajo de 720 px (o de 480 px de alto) todo sigue como ahora, con la barra. Cada página conserva su dirección, y atrás y adelante del navegador funcionan igual. La landing y las páginas de cuenta (inicio de sesión, reserva, perfil y páginas legales) no cambian.
- **Android e iOS:** el diseño nuevo aparece en tablets y iPad. El menú no lleva tema ni idioma, que siguen en Perfil. Fuera del panel, la app sigue con su barra inferior también en la tablet.

## Navegación
- **Entrada:** la misma de ahora: Perfil en Android/iOS y el botón de la cuenta en Web. Se abre en la agenda.
- **Entre secciones:** con el menú lateral. En Android, atrás desde la página principal de una sección lleva a la agenda y, desde la agenda, sale del panel.
- **Dentro de una sección:** los formularios y detalles se abren en la zona de contenido y conservan su botón de volver. Las páginas principales de las secciones no lo llevan en pantalla grande: para eso está el menú. En pantalla pequeña siempre lo llevan, salvo la agenda: si hay una página debajo, vuelve a ella; si no, va a la agenda (RF-21).
- **Salida:** «Volver al sitio» o «Volver a la app».

## Casos límite
- **Tocar la sección ya abierta:** en su página principal, no cambia nada. En uno de sus formularios o detalles, vuelve a la página principal, con el aviso de RF-16 si hay cambios.
- **Editar un turno desde un cierre en conflicto:** ir a la edición no cuenta como salir del cierre; al terminar se vuelve al cierre con lo elegido (spec 008). El aviso solo sale si se abandona la edición con cambios, o el cierre.
- **Guardado en curso:** mientras se guarda, tocar el menú no sale del formulario ni interrumpe el guardado. Vale también para el margen de edición de Horarios, que se guarda al elegirlo.
- **El guardado falla:** lo escrito sigue siendo un cambio sin guardar.
- **Navegador:** cerrar la pestaña, recargar, o usar atrás y adelante del navegador no muestra el aviso; se sale como ahora.
- **Tocar un aviso push con un formulario a medias:** abre la agenda del día del aviso como ahora; si eso cerrara un formulario con cambios en pantalla grande, se avisa antes (RF-16).
- **Pasar a pantalla pequeña con un formulario a medias:** se conserva lo escrito (RF-20); desde ahí, al salir no se avisa, como en el móvil.
- **Estrechar la ventana en una sección abierta con el menú, o abrir su dirección directamente en una ventana estrecha:** no hay página debajo, así que sale el botón de volver a la agenda (RF-21). Al volver a pantalla grande, desaparece.
- **Listas vacías, cargando o con error:** el mensaje sale centrado en la zona de contenido, con el menú disponible.
- **Una sola tarjeta:** ocupa una columna; no se estira a todo el ancho.
- **Sin permiso:** quien no es admin no ve el panel ni el menú lateral, con las mismas redirecciones de ahora.
- **La admin pierde la sesión dentro del panel:** se aplican las redirecciones de ahora, sin el aviso de cambios sin guardar.
- **Ventanas y diálogos** (selector de fecha, cancelar, bloquear, anular): no cambian; salen centrados sobre toda la pantalla.

## Casos de aceptación
- CA-1 (RF-1, RF-3): Dada la admin en el panel, en Web y en Android con 1280 × 800, cuando abre la agenda, entonces ve el menú lateral con las seis secciones en su orden, y el menú y el contenido ocupan los 1280 px.
- CA-2 (RF-1): Dada la admin en una tablet de 800 × 1280 (vertical) y de 1280 × 800 (horizontal), cuando abre el panel, entonces ve el menú lateral en las dos.
- CA-3 (RF-2): Dada la admin en el panel con 719 × 1000, con 400 × 800 y con un móvil en horizontal de 900 × 400, cuando lo abre, entonces no hay menú lateral y la agenda conserva sus botones de cabecera; en Web, además, está la barra superior.
- CA-4 (RF-4): Dada la admin en el panel, cuando el ancho es de 720 y de 999 px, entonces el menú es el reducido; cuando es de 1000 px, el completo.
- CA-5 (RF-5, RF-6): Dada la admin en Clientes en pantalla grande, cuando toca Tienda, entonces se abre la tienda sin pasar por la agenda y Tienda queda marcada y anunciada como seleccionada; lo mismo con cada una de las seis secciones.
- CA-6 (RF-6): Dada la admin en pantalla grande, cuando abre la edición de un turno, una factura y el formulario de una categoría, entonces el menú marca Agenda, Tienda y Servicios.
- CA-7 (RF-7): Dada la agenda en pantalla grande, cuando se muestra, entonces su cabecera no tiene los botones de las otras secciones y conserva las flechas, la fecha, «Hoy» y los contadores.
- CA-8 (RF-8): Dada la admin en el panel en pantalla grande, cuando toca la salida, entonces en Web («Volver al sitio») llega a la landing y en Android («Volver a la app») a la pantalla desde la que lo abrió.
- CA-9 (RF-9, RF-10): Dada la admin en Web con 1280 px, cuando entra en el panel, entonces no hay barra superior y el menú tiene el logo, el tema y el idioma; al cambiar el idioma y el tema desde ahí, el panel cambia; al volver a la landing, la barra superior está.
- CA-10 (RF-9): Dada una clienta o la admin en Web con 1280 px, cuando abre Reservas o Perfil, entonces siguen con la barra superior y con un ancho máximo de 640 px.
- CA-11 (RF-11, RF-13): Dado un día con cinco turnos y un cierre, cuando la agenda se ve con 720, 1024 y 1440 px de ancho, entonces las tarjetas salen en 2, 2 y 3 columnas, por orden de hora de izquierda a derecha y de arriba abajo, con sus botones de siempre.
- CA-12 (RF-12, RF-13): Dados datos suficientes, cuando se abren Clientes, Cierres, Stock y Facturas con 1440 px, entonces cada lista sale en 3 columnas, en el mismo orden que en el móvil.
- CA-13 (RF-13): Dada la agenda con un solo turno en 1440 px, cuando se muestra, entonces su tarjeta ocupa una columna; con el texto al 200 % en 1024 px, las tarjetas salen en una sola columna.
- CA-14 (RF-14): Dados varios servicios, categorías y combos, cuando se abre Servicios con 1440 px, entonces las categorías y los combos salen en columnas y cada servicio está dentro de su categoría.
- CA-15 (RF-15): Dados los formularios de prenda, factura, servicio y horarios con 1440 px, cuando se abren, entonces sus grupos están en dos columnas y ningún campo de texto supera los 600 px.
- CA-16 (RF-16, RF-17): Dada la admin en pantalla grande con el nombre de una prenda cambiado, cuando toca otra sección, la salida del panel o el botón de volver, entonces sale el aviso; al elegir «Seguir editando», sigue en el formulario con el nombre cambiado.
- CA-17 (RF-16): Dada la admin en una tablet Android con un formulario con cambios, cuando usa atrás del sistema, entonces sale el aviso.
- CA-18 (RF-18): Dado el aviso abierto tras tocar Clientes, cuando la admin elige «Salir sin guardar», entonces llega a Clientes y la prenda no cambió.
- CA-19 (RF-19): Dado un formulario sin tocar, uno con un cambio deshecho a mano y uno recién guardado, cuando la admin toca otra sección, entonces cambia sin aviso.
- CA-20 (RF-16): Dados todos los formularios del panel (prenda, factura, categoría, servicio, combo, cierre, edición de un turno y horarios) con un cambio en pantalla grande, cuando la admin toca otra sección, entonces en todos sale el aviso.
- CA-21 (RF-2, RF-19): Dada la admin en un móvil de 400 × 800 con una prenda a medias, cuando vuelve atrás, entonces sale sin aviso, como ahora.
- CA-22 (RF-20): Dada la admin con un formulario a medias en 1280 × 800, cuando la pantalla pasa a 800 × 1280 y a 400 × 800 y vuelve a 1280 × 800, entonces sigue en el formulario con lo escrito.
- CA-23 (RF-20): Dada la agenda en otro día y una búsqueda en Stock, cuando cambia el tamaño de la pantalla, entonces se conservan el día y la búsqueda.
- CA-24 (caso límite, spec 008): Dado un cierre con turnos en conflicto en pantalla grande, cuando la admin toca «Editar» en uno, entonces no sale el aviso, y al terminar vuelve al cierre con lo elegido.
- CA-25 (caso límite): Dado un formulario que se está guardando, cuando la admin toca otra sección, entonces no sale del formulario y el guardado termina.
- CA-26 (caso límite): Dadas una clienta y una visitante en Web y una clienta en una tablet, cuando intentan abrir el panel, entonces ocurre lo mismo que antes de esta spec y no ven el menú lateral.
- CA-27 (RNF-1 a RNF-4): Dado el panel en español y portugués y en tema claro y oscuro, cuando se muestran el menú reducido y el completo, con texto normal y al 200 %, entonces no hay desbordes, los textos cumplen AA y las entradas miden al menos 48 px y tienen nombre.
- CA-28 (RNF-3): Dado el panel en Web en pantalla grande, cuando se usa el tabulador y Enter, entonces se puede llegar a cada sección y abrirla.
- CA-30 (RF-21): Dada la admin en Web con 1280 px en Clientes, Servicios u Horarios, abiertos desde el menú, cuando la ventana pasa a 700 px, entonces la cabecera muestra un botón de volver y, al tocarlo, llega a la agenda; si en lugar de tocarlo la ventana vuelve a 1280 px, el botón desaparece y está el menú. Lo mismo al abrir directamente la dirección de cada sección, salvo Agenda, con 700 px: hay un solo botón de volver y lleva a la agenda.
- CA-31 (RF-16 a RF-18): Dada la admin en pantalla grande con un cambio en una categoría, un servicio, un combo o la edición de un turno, cuando toca «Cancelar», entonces sale el aviso; con «Seguir editando» sigue en el formulario con el cambio, y con «Salir sin guardar» sale sin guardarlo. Sin cambios, «Cancelar» sale sin aviso.
- CA-29 (RF-1 a RF-21, **recorrido manual**): Dada la app en Web (ventanas de 700, 800 y 1400 px), en una tablet Android y en un iPad o su simulador, cuando el autor recorre las seis secciones, sus formularios y detalles, gira la tablet con el teclado abierto y cambia de tema e idioma, entonces todo se ve completo y sin saltos, y en un móvil todo sigue como antes.

## Fuera de alcance
- La semana en la agenda, un calendario fijo a su lado, y lista y detalle a la vez.
- Pantallas nuevas, resúmenes o estadísticas.
- Avisar de cambios sin guardar en el móvil, y al cerrar, recargar o usar atrás del navegador.
- Un diseño de tablet para el resto de la app (Inicio, Servicios, Reservas y Perfil). La reserva que hace la admin para otra persona sigue en Reservas, fuera del panel.
- Atajos de teclado, y plegar o reordenar el menú.

## Criterios de finalización
- Todos los casos de aceptación automáticos en verde y CA-29 confirmado por el autor.
- Análisis sin errores, avisos ni «info», y formato sin cambios.
- `docs/ESPECIFICACION.md` y `CLAUDE.md` recogen el diseño del panel en pantallas grandes.

## Dudas abiertas
Ninguna.
