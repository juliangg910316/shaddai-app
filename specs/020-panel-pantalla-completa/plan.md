Estado: listo

# Plan 020 — Panel de administración a pantalla completa en pantallas grandes

Spec: `specs/020-panel-pantalla-completa/spec.md` (aprobada el 2026-12-26). Solo interfaz: sin cambios en `lib/data/`, Firestore, reglas, funciones ni dependencias (RNF-5).

**Excepción aprobada por el autor (2026-12-26):** § 9, cambio de una línea en dos tests de aceptación (017 y 018).

## 1. Qué existe ya
- **Web:** `ShellRoute` → `WebShell` (barra `WebTopBar` + página) y `WebAccountPage` (640 px) en cada ruta. `/admin/closures…` y `/admin/shop…` están anidadas bajo `/admin`; clientas, horarios, servicios y la edición de un turno son rutas planas.
- **Android/iOS:** rutas `/admin…` planas en el navegador raíz, abiertas con `push` encima de las pestañas.
- **Cabecera de la agenda:** la flecha de volver y los botones que abren las otras secciones (`admin-open-shop` y otros cuatro).
- **Ningún formulario del panel avisa al salir** ni compara con el valor inicial, salvo la edición de un turno (`adminEditChanges`, solo al guardar).
- Las listas son de una columna. La tienda limita su ancho a 960, 760 y 720 px.
- `ThemeMenuButton`, `LanguageSwitch` y `BrandLogo` se reutilizan en el menú.
- Las páginas cambian sin animación (spec 019, D-7): un menú dibujado en cada página se ve fijo.

## 2. Archivos

| Archivo | Responsabilidad | RF |
| --- | --- | --- |
| `lib/features/admin/logic/admin_layout.dart` (**nuevo**, puro) | Pantalla grande, tipo de menú, columnas y dos columnas (§ 3) | RF-1, 2, 4, 13, 15 |
| `lib/features/admin/logic/admin_section.dart` (**nuevo**, puro) | `AdminSection` y los pasos para ir a una sección o salir (§ 3) | RF-5, 8 |
| `lib/features/admin/presentation/admin_frame.dart` (**nuevo**) | `AdminFrame` (menú + contenido, `PopScope`) y `AdminLayout` (`InheritedWidget`) | RF-1, 2, 3, 6, 16, 20 |
| `lib/features/admin/presentation/admin_side_menu.dart` (**nuevo**) | `AdminSideMenu` | RF-3 a 6, 8, 10 |
| `lib/features/admin/presentation/admin_unsaved.dart` (**nuevo**) | `AdminFormGuard`, el aviso y `confirmAdminLeave` | RF-16 a 19 |
| `lib/features/admin/providers/admin_unsaved_provider.dart` (**nuevo**) | Registro de los formularios montados | RF-16 |
| `lib/features/admin/presentation/admin_columns.dart` (**nuevo**) | `AdminCardGrid`, `SliverAdminCardGrid`, `AdminTwoColumns` | RF-11 a 15 |
| `lib/features/admin/presentation/admin_navigation.dart` | `openAdminSection`, `leaveAdminPanel` | RF-5, 8 |
| `lib/core/router/app_router.dart` | Cada ruta del panel, en Web y en móvil, se envuelve en `AdminFrame(section:, isSectionRoot:)`; en Web sustituye a `WebAccountPage` | RF-1, 2 |
| `lib/features/navigation/presentation/web_shell.dart` | Quita `WebTopBar` si la página de arriba es del panel, la pantalla es grande y la persona es admin | RF-9 |
| `lib/features/profile/presentation/profile_view.dart` | «Panel»: `go` solo en Web en pantalla grande; en el resto, `push` como antes (T10) | RF-9 |
| `admin_dashboard_view.dart` | Cabecera sin botones de sección ni flecha; tarjetas en columnas | RF-7, 11 |
| `admin_users_view.dart`, `admin_services_view.dart`, `admin_settings_view.dart` y, si hace falta, cierres y tienda | Botón de volver a la agenda en pantalla pequeña sin página debajo (§ 4) | RF-21 |
| `admin_users_view.dart`, `admin_closures_view.dart`, `admin_shop_view.dart`, `admin_shop_invoices_tab.dart`, `admin_services_view.dart` | Columnas; sin botón de volver ni ancho máximo en pantalla grande | RF-12, 14 |
| Formularios de prenda, factura, categoría, servicio, combo, cierre, turno y horarios, más `admin_deposit_section.dart` | Dos columnas y `AdminFormGuard` | RF-15 a 19 |
| `lib/features/booking/presentation/booking_form.dart` | Dos columnas solo en la edición de la admin | RF-15 |
| Detalles de prenda y de factura | Dos columnas | RF-15 |
| `lib/l10n/app_es.arb`, `app_pt.arb` y generados | Textos (§ 6) | RNF-1 |
| `CLAUDE.md`, `docs/ESPECIFICACION.md` | El diseño del panel | Criterios de finalización |

## 3. Lógica pura

```
enum AdminMenuMode { none, compact, full }

adminMenuMode(width, height):
  si width < 720 o height < 480 → none
  si width < 1000 → compact; si no → full

adminMenuWidth(mode): none 0, compact 96, full 240
adminContentWidth(width, mode) = width − adminMenuWidth(mode)

adminColumns(available, textScale, {spacing = 12}):
  min = 280 × max(1, textScale)
  devuelve floor((available + spacing) / (min + spacing)) entre 1 y 3

adminUsesTwoColumns(mode, contentWidth) = mode ≠ none y contentWidth ≥ 720

adminSectionMove(stack, target):   // móvil; stack = direcciones, de abajo arriba
  root = primer índice de '/admin'
  si no hay root → (pops 0, replace true, push target ≠ '/admin')
    // replace: la agenda sustituye a la página de arriba y, encima, se abre push
  si target está en stack a partir de root, en i → (pops = última − i, sin push)
  si no → (pops = última − root, push target)

adminExitPops(stack): páginas desde la primera del panel hasta arriba;
  null si no hay ninguna debajo (entonces, go('/home'))
```

`available` es la zona de contenido menos sus márgenes (20 + 20). Comprobación de CA-11 y CA-13: 720 → 584 → 2; 1024 → 744 → 2; 1440 → 1160 → 3 (tope); 1024 al 200 % → 1.

Se usa `MediaQuery.sizeOf`, que no cambia con el teclado (definición de pantalla grande).

`AdminSection`, en orden: `agenda` `/admin`, `clients` `/admin/users`, `services` `/admin/services`, `closures` `/admin/closures`, `shop` `/admin/shop`, `schedule` `/admin/settings`.

## 4. Interfaz

### AdminFrame (RF-1, 2, 20)
- Mismo árbol en pantalla grande y pequeña, para no perder el estado: `Row` estirado con el menú (solo si es grande) y un `Expanded` **con clave fija** que contiene la página. En pantalla pequeña en Web, la página va centrada a 640 px, como `WebAccountPage`.
- Solo hay menú si `currentUserProvider` dice que es admin; en otro caso, diseño de siempre (CA-26).
- `AdminLayout.of(context)` da `mode`, `isLarge`, `contentWidth` y `twoColumns`. Sin `AdminFrame` encima (tests de una vista suelta) devuelve el diseño pequeño.
- El contenido no repite el margen seguro izquierdo que ya consume el menú.
- La sección marcada la da la ruta (`section:`), sin interpretar la dirección (RF-6).

### Menú (RF-3 a 6, 8, 10)
- De arriba abajo: logo (Web), seis secciones, tema e idioma (Web) y la salida. En una columna que se desplaza y que empuja la salida al fondo si sobra alto.
- Reducido: icono y nombre debajo; por encima de 1,3 de escala, solo icono con `Tooltip`. Completo: icono y nombre al lado; el nombre puede ocupar dos líneas.
- Cada entrada: mínimo 48 × 48, `Semantics(button, selected)`, foco y Enter.
- Tocar la sección abierta en su página principal no hace nada. Stock y Facturas cuentan las dos como página principal de Tienda.

### Ir a una sección y salir (RF-5, 8, 18)
```
openAdminSection(section):
  si la página es la principal de esa sección → nada
  si algún formulario montado está guardando → nada
  si no confirmAdminLeave(todos los formularios montados) → nada
  Web: go(section.path)
  Móvil: aplicar adminSectionMove con pop / push

leaveAdminPanel(): mismas comprobaciones;
  Web: go('/')      Móvil: adminExitPops, o go('/home')
```
En móvil la agenda queda siempre debajo de las otras secciones: atrás de Android vuelve a ella y, desde ella, sale.

### Barra de la web (RF-9)
`WebShell` mira la página de arriba con `currentConfiguration.last.matchedLocation` (con `push`, la dirección no cambia). El hijo del `Column` lleva clave fija.

### Volver a la agenda en pantalla pequeña (RF-21)
- Un solo componente compartido para el `leading` de las páginas principales de sección, salvo la agenda: en pantalla grande, nada; en pequeña con página debajo, la flecha de siempre (`pop`); en pequeña sin página debajo, un `BackButton` con la clave `admin-back-to-agenda` que hace `go('/admin')`.
- En Horarios, también en sus estados cargando y error. Cierres y Tienda cuelgan de `/admin` en Web y ya tienen flecha; el componente las cubre igual.
- No pregunta por cambios sin guardar: en pantalla pequeña nunca se pregunta.

### Cambios sin guardar (RF-16 a 19)
- `AdminFormGuard(ready, saving, snapshot, child)`: al estar `ready` guarda la primera foto de los valores (`List<Object?>`, comparada con `listEquals`); hay cambios si la foto actual es distinta. Deshacer a mano deja de contar como cambio. `markSaved()` toma una foto nueva (horarios y seña, que no se cierran al guardar).
- Se registra en el `AdminFrame` de su página y en `adminUnsavedProvider`. Una página puede tener varios (horarios y seña).
- Un solo `PopScope` por página, en `AdminFrame`: bloquea solo si es pantalla grande y hay formularios registrados. Cubre el botón de volver de la `AppBar` y atrás de Android. Los `pop()` de la app tras guardar no pasan por él.
- **«Cancelar» de los formularios** pasa también por `confirmAdminLeave` (D-5).
- En pantalla pequeña nunca pregunta (CA-21), ni con las redirecciones por perder la sesión, ni con atrás del navegador.
- El margen de edición se guarda al elegirlo: no cuenta como cambio.
- «Editar» desde un cierre en conflicto abre encima, no es salir. Desde esa edición, el menú pregunta por los dos formularios con un solo aviso.
- Aviso push: `open` hace `push('/admin')` encima, no cierra el formulario, y por eso no pregunta. Queda como está.

### Qué compara cada formulario
| Formulario | Foto |
| --- | --- |
| Prenda | Textos, género y categoría, imágenes (existentes y nuevas, en orden) |
| Factura | Tipo, día, líneas (prenda, cantidad, precio), descuento, pago, clienta, proveedor, notas |
| Categoría, servicio, combo | Textos, más categoría y «desde» en el servicio |
| Cierre | Tipo, días y horas |
| Turno | Persona, día, hora y lo elegido, tomado tras `AdminEditController.start` |
| Horarios | Los siete días; y, aparte, la seña y los datos de Pix |

### Columnas (RF-11 a 15)
- **Tarjetas:** filas de N huecos con alturas libres, alineadas arriba; una tarjeta sola ocupa un hueco. La agenda usa la versión `Sliver`, que construye por filas.
- **Servicios:** cada categoría con sus servicios es un bloque del grid; los combos, otro grid.
- **`AdminTwoColumns(first, second, footer)`:** en pequeña, `first` + `second` + `footer` **en el orden de hoy** (RF-2). En dos columnas, cada una con un máximo de 600 px. En una columna de pantalla grande, también 600 px de máximo. Los grupos llevan `GlobalKey` para conservar su estado al recolocarse.

| Pantalla | Primera columna | Segunda columna | Pie |
| --- | --- | --- | --- |
| Prenda | Fotos y datos principales | Resto de datos | Guardar |
| Factura | Tipo, fecha y prendas | Totales, pago, clienta o proveedor, notas | Guardar |
| Categoría | Nombre y subtítulo | Notas | Acciones |
| Servicio | Categoría, nombre y descripción | Grupo, precio, «desde», duración | Acciones |
| Combo | Nombre y descripción | Precio y duración | Acciones |
| Cierre | Tipo y primera fecha | Horas o último día | Guardar y choques (en columnas) |
| Turno | Para quién, fecha y horas | Servicios, resumen y botones | — |
| Horarios | Margen y seña | Los siete días | — |
| Detalle de prenda | Fotos | Datos y acciones | — |
| Detalle de factura | Primera mitad de sus grupos, en su orden | El resto | — |

El punto de corte exacto lo ajusta el `dev`, sin cambiar el orden de hoy en pantalla pequeña.

## 5. Firestore y funciones
Sin cambios. `rules-check.md` no hace falta.

## 6. Textos

| Clave | ES | PT |
| --- | --- | --- |
| `adminMenuLabel` | Menú del panel | Menu do painel |
| `adminMenuAgenda` | Agenda | Agenda |
| `adminMenuClients` | Clientes | Clientes |
| `adminMenuServices` | Servicios | Serviços |
| `adminMenuClosures` | Cierres | Fechamentos |
| `adminMenuShop` | Tienda | Loja |
| `adminMenuSchedule` | Horarios | Horários |
| `adminMenuBackToSite` | Volver al sitio | Voltar ao site |
| `adminMenuBackToApp` | Volver a la app | Voltar ao app |
| `adminUnsavedTitle` | Tienes cambios sin guardar | Você tem alterações não salvas |
| `adminUnsavedBody` | Si sales ahora, se pierde lo que cambiaste. | Se sair agora, você perde o que alterou. |
| `adminUnsavedKeep` | Seguir editando | Continuar editando |
| `adminUnsavedDiscard` | Salir sin guardar | Sair sem salvar |

## 7. Decisiones
- **D-1. El menú va en cada página (`AdminFrame`), no en un `ShellRoute` nuevo.** Descartado: un shell en móvil cambiaría la pila (`push` desde Perfil, avisos push, edición desde un cierre). Sin animación entre páginas, el resultado se ve igual.
- **D-2. Un `InheritedWidget` decide el diseño.** Descartado: medir en cada vista; un móvil en horizontal mide más de 720 px de ancho y no es pantalla grande.
- **D-3. Filas de alturas libres, no `GridView`.** `GridView` obliga a una altura fija y corta el texto ampliado. Un paquete de rejilla sería una dependencia nueva.
- **D-4. Comparar fotos, no marcar «tocado».** RF-19 pide que deshacer a mano no cuente.
- **D-5. «Cancelar» también avisa si hay cambios.** Recogido en RF-16 y CA-31 (aprobado por el autor el 2026-12-27).
- **D-6. La entrada Tienda conserva la clave `admin-open-shop`** dentro de `admin-menu-shop`: hace lo mismo que el botón de la cabecera, y así los tests de acceso de 017 y 018 no cambian.
- **D-7. Menú reducido de 96 px:** «Fechamentos» cabe al 130 % y siguen cabiendo dos columnas en 720 px.

## 8. Interfaces para los tests
- **Montaje:** `pumpWebApp` y `pumpMobileApp` con `width`, `height`, `location`, `user: testAdmin`. Cambio de tamaño dentro del test: `tester.view.physicalSize = Size(w, h)` y `pump`. Atrás de Android: `tester.binding.handlePopRoute()`. No hacen falta helpers nuevos.
- **Para que los tests compilen y fallen por comportamiento,** usar las claves y los textos literales de § 6, no los símbolos nuevos de Dart ni de `AppLocalizations`.

| `ValueKey` | Qué es |
| --- | --- |
| `admin-menu` | El menú lateral; no existe en pantalla pequeña |
| `admin-content` | La zona de contenido |
| `admin-menu-agenda`, `-clients`, `-services`, `-closures`, `-shop`, `-schedule` | Las entradas |
| `admin-open-shop` | Dentro de `admin-menu-shop`; en pantalla pequeña, el botón de la cabecera |
| `admin-menu-exit` | La salida |
| `admin-back-to-agenda` | El botón de volver a la agenda (`BackButton`); solo en pantalla pequeña y sin página debajo. En Cierres y Tienda en Web hay página debajo: ahí es la flecha normal, sin esta clave, y se busca por tipo `BackButton` |
| `admin-unsaved-dialog`, `admin-unsaved-keep`, `admin-unsaved-discard` | El aviso y sus botones |
| `admin-column-first`, `admin-column-second` | Los grupos de un formulario o detalle: con dos columnas, mismo `dy` y distinto `dx`; con una, uno debajo del otro |
| `admin-services-category-<id>` | El bloque de una categoría con sus servicios |

- **Ya existen:** `agenda-header`, `agenda-body`, `agenda-date`, `agenda-next-day`, `agenda-today`, `agenda-appointment-<id>`, `agenda-closure-<id>`, `client-<uid>`, `closure-<id>`, `shop-product-<id>`, `shop-invoice-<id>`, `admin-services-row-<id>`, `closure-field-<nombre>`, `closure-conflict-<id>`, `shop-field-*`, `shop-form-save`, `shop-search-field`.
- **«Cancelar»** de categoría, servicio, combo y edición de un turno: no lleva clave; es el texto `cancelAction` del `.arb`, único en la página.
- **Tipos:** `WebTopBar`, `BrandLogo`, `ThemeMenuButton`, `LanguageSwitch`.
- **Medidas:** menú de 96 px entre 720 y 999, y de 240 px desde 1000.
- **Selección:** `isSemantics(isSelected: true)` en la entrada.

## 9. Adaptación mecánica de los tests de aceptación
Aprobada por el autor el 2026-12-26.

Los dos montan Web a 1280 px y comprueban el orden pidiendo que cada tarjeta esté **más abajo** que la anterior. Con RF-12, a ese ancho salen en la misma fila.

| Test | Cambio |
| --- | --- |
| `test/acceptance/017-shop-admin/shop_access_and_listing_test.dart`, CA-3 | Añadir `width: 700` a su `pumpWebApp` |
| `test/acceptance/018-shop-invoices/shop_invoices_access_and_history_test.dart`, CA-3 | Añadir `width: 700` a su `pumpWebApp` |

A 700 px la página sigue midiendo 640 px, como cuando se escribieron, y no cambia ninguna comprobación. El orden en columnas lo cubre CA-12 de esta spec. Lo aplicaría `qa-aceptacion`, nunca el `dev`. Si durante la implementación aparece otro test de aceptación afectado, se vuelve a parar.

## 10. Estrategia de tests
| Qué | Test | RF |
| --- | --- | --- |
| `adminMenuMode`, `adminColumns`, `adminUsesTwoColumns` | Unitario, con los límites 719/720, 999/1000, 479/480 | RF-1, 2, 4, 13, 15 |
| `adminSectionMove`, `adminExitPops` | Unitario, por tabla | RF-5, 8 |
| `AdminFrame`, menú, barra de Web | Widget, Web y móvil | RF-1 a 10, 20 |
| `AdminFormGuard` | Widget: cambio, deshacer, guardar, guardando, varios | RF-16 a 19 |
| Rejilla y dos columnas | Widget: alturas distintas, una sola tarjeta, texto al 200 % | RF-11 a 15 |
| Cada formulario | Widget: foto inicial, cambio y aviso | RF-16, 19 |
| Accesibilidad | Contraste, 48 px, nombres, teclado, desbordes en 720, 1000 y 1440 | RNF-2 a 4 |

Fakes: los de `test/helpers/`. Los tests propios de la app (`test/features/`) que montan el panel a más de 720 px y cuentan con la barra, los botones de la cabecera o una sola columna se adaptan en la tarea que cambia ese comportamiento.

## 11. Pasos manuales del autor
Solo CA-29 (Web a 700, 800 y 1400 px, tablet Android y iPad o simulador, y un móvil). Sin despliegue de funciones ni de reglas.
