# Plan técnico — Spec 018 (Facturas de tienda en el panel de admin)

Estado: listo

> **Excepciones SDD pendientes de aprobación del autor antes de avanzar a tareas, QA e implementación:**
> 1. **Nueva colección en Firestore:** `shopInvoices/{invoiceId}` (inmutable desde la app; solo escrita por Cloud Functions) y candado interno `locks/shop` (sin reglas → denegado a clientes, igual que `locks/agenda`).
> 2. **Nuevo campo opcional en `shopProducts/{productId}`:** `hasInvoices: bool` (ausente en docs previos de la 017 → se lee como `false`; nunca escrito por la app; marcado `true` atómicamente por `createShopInvoice`).
> 3. **Cambios en `firestore.rules`:**
>    - Nueva regla para `shopInvoices/{invoiceId}`: `allow get, list: if isAdmin(); allow create, update, delete: if false;`.
>    - Ajuste a `shopProducts/{productId}`: admitir `hasInvoices` (bool opcional) en `validShopProductData()`, prohibir que la app lo establezca en `create` (`!('hasInvoices' in request.resource.data)`) o lo modifique en `update` (`!affectedKeys().hasAny(['hasInvoices'])`), y cambiar `allow delete` a `if isAdmin() && resource.data.get('hasInvoices', false) == false;`.
> 4. **Dos nuevas Cloud Functions callables** (`southamerica-east1`): `createShopInvoice` y `voidShopInvoice` (contrato exacto en § 8).
> 5. **Dependencias nuevas:** ninguna (ni en `pubspec.yaml` ni en `functions/package.json`). **Índices compuestos nuevos:** ninguno (las queries nuevas son de campo único o reutilizan la misma igualdad de `shopProducts` de la 017).

---

## 1. Qué parte de la spec ya existe en el código

- **Sección Tienda / Stock (spec 017):**
  - `lib/data/models/shop_product_model.dart`, `lib/data/repositories/shop_product_repository.dart`, `lib/features/shop/logic/shop_catalog_logic.dart`, `lib/features/shop/logic/shop_product_rules.dart`.
  - `lib/features/shop/providers/shop_provider.dart` (repositorios, streams, filtros y `ShopProductActions`).
  - `lib/features/shop/presentation/admin_shop_view.dart`, `admin_shop_product_detail_view.dart`, `admin_shop_product_form_view.dart`, `shop_widgets.dart`.
  - Rutas `/admin/shop`, `/admin/shop/new`, `/admin/shop/:id`, `/admin/shop/:id/edit` en `lib/core/router/app_router.dart` y guardas `_isAdminPage` / `_adminShopPath` en `lib/core/router/redirect_logic.dart`.
  - Helpers de test en `test/helpers/fake_shop.dart`, `pump_app.dart` y `pump_web_app.dart`.
- **Utilidades reutilizables ya existentes:**
  - `foldText` (`lib/features/booking/logic/recipient.dart`) para búsqueda sin acentos ni mayúsculas.
  - `toSalon`, `salonTime`, `salonDay` (`lib/features/booking/logic/salon_time.dart`) y `clockProvider` (`booking_provider.dart`) para hora fija de Curitiba (`-3 h`).
  - `parseShopPriceCents`, `normalizeTagCode`, `shopMaxPriceCents`, `shopMaxStock`, `shopMaxSupplierLength`, `shopMaxNotesLength` (`lib/features/shop/logic/shop_product_rules.dart`).
  - `formatPrice` (`lib/features/services/logic/price_list_view_logic.dart`) para reales (`R$`).
  - `adminClientsProvider` (`lib/features/admin/providers/admin_clients_provider.dart` o `admin_provider.dart`) para listar clientas registradas sin admins.
  - `openAdminPage` (`lib/features/admin/presentation/admin_navigation.dart`).
  - Patrón de Cloud Functions con transacción + candado + `HttpsError` (`functions/src/agenda_handler.ts`, `agenda_write.ts`, `agenda_store.ts`, `lib/data/repositories/agenda_functions.dart`).
  - `ErrorReporter` (`lib/core/errors/error_reporting.dart`) para registrar fallos inesperados y nunca los rechazos del negocio.

El plan **amplía** `lib/features/shop/` y `functions/src/` sin rehacer ni romper nada de la 017.

---

## 2. Archivos que se crean o modifican y su responsabilidad

Respetando `features → data → Firebase` (constitución, principio 3):

### Capa `lib/data/` (única capa que toca Firebase)
- **Modificar `lib/data/models/shop_product_model.dart`** *(RF-26, RF-27)*: añadir campo `bool hasInvoices = false` (leído en `fromMap` con defecto `false`, expuesto en `copyWith`; **`toMap()` NO lo escribe** para que editar el producto desde la app nunca lo pise ni lo cree).
- **Modificar `lib/data/repositories/shop_product_repository.dart`** *(RF-26, RF-28)*: añadir excepción `ShopProductInUseException`; en `delete(id)`, si el documento leído tiene `hasInvoices == true` o si Firestore responde `permission-denied` y al re-leer el doc tiene `hasInvoices == true`, lanzar `ShopProductInUseException`.
- **Crear `lib/data/models/shop_invoice_model.dart`** *(RF-4, RF-5, RF-13 a RF-15, RF-21, RNF-6)*: enums `ShopInvoiceType` (`sale`, `exchange`, `supplierReturn`), `ShopInvoiceStatus` (`active`, `voided`), `ShopPaymentMethod` (`pix`, `cash`, `debitCard`, `creditCard`) y modelos `ShopInvoiceLineModel` y `ShopInvoiceModel` con `fromMap`/`toMap`/`copyWith`.
- **Crear `lib/data/repositories/shop_invoice_repository.dart`** *(RF-2, RF-4, RF-9, RF-10, RF-21)*: lectura en tiempo real de `shopInvoices` (`watchAll()`, `watchById(id)`, `fetchById(id)`), recibiendo `FirebaseFirestore?` opcional por constructor.
- **Crear `lib/data/repositories/shop_invoice_rejection.dart`** *(RF-18, RF-19, RF-24, RF-25)*: archivo **puro** (sin Firebase) con `ShopInvoiceRejection` (`notAllowed`, `invalid`, `productNotFound`, `productInactive`, `insufficientStock`, `stockOverflow`, `duplicateTagCode`, `alreadyExists`, `notFound`, `alreadyVoided`, `failed`) y `ShopInvoiceWriteResult` (con `id`, `rejection`, `productId`, `productName`, `tagCode`, `availableStock`).
- **Crear `lib/data/repositories/shop_invoice_functions.dart`** *(RF-2, RF-17 a RF-20, RF-23 a RF-25)*: cliente de las callables `createShopInvoice` y `voidShopInvoice` en región `southamerica-east1`, con `FirebaseFunctions?` y `ErrorReporter` inyectables; solo registra en `ErrorReporter` fallos inesperados (`failed`), nunca rechazos de negocio.

### Capa `lib/features/shop/logic/` (funciones puras, sin Flutter ni Firebase)
- **Crear `lib/features/shop/logic/shop_invoice_rules.dart`** *(RF-12 a RF-19, RF-23, RF-24, RNF-6)*:
  - Constantes de límites (`shopInvoiceMaxLines = 50`, `shopInvoiceMaxClientNameLength = 120`, `shopInvoiceMaxClientPhoneLength = 30`, `shopInvoiceMaxVoidReasonLength = 300`).
  - Cálculo de totales en céntimos (`computeShopInvoiceTotals`).
  - Validación de fecha en hora del salón (`isFutureSalonDay`, `resolveInvoiceDate`).
  - Validación del formulario de nueva factura (`validateShopInvoiceForm`) y validación del motivo de anulación (`validateVoidReason`).
  - Verificación pura de stock y unicidad al crear y al anular (`evaluateInvoiceCreation`, `evaluateInvoiceVoid`) — **espejo exacto** de `functions/src/shop_invoice_rules.ts`, validado contra `test/fixtures/shop_invoice_cases.json`.
- **Crear `lib/features/shop/logic/shop_invoice_history_logic.dart`** *(RF-4 a RF-8)*:
  - Filtros (`ShopInvoicePeriodFilter`: `all`, `thisMonth`, `previousMonth`, `last30Days`; `ShopInvoiceStatusFilter`: `active`, `voided`, `all`; `ShopInvoiceHistoryFilter`).
  - Resumen (`ShopInvoiceSummary`: `activeCount`, `netSalesAndExchangesCents`, `supplierReturnsCents`, `supplierReturnsCount`).
  - `filterAndSortShopInvoices(invoices, filter, now)` (con `now` inyectado, usando día del salón) y `summarizeActiveInvoices(filteredInvoices)`.
  - `formatSignedPrice(int cents)` (helper puro para mostrar `R$` con signo o valor absoluto según etiqueta).

### Capa `lib/features/shop/providers/`
- **Modificar `lib/features/shop/providers/shop_provider.dart`** *(RF-26 a RF-28)*: añadir `ShopActionStatus.inUse` y `ShopActionResult.inUse()`; en `ShopProductActions.deleteProduct`, capturar `ShopProductInUseException` → `ShopActionResult.inUse()` (sin registrar error en Crashlytics por ser rechazo de negocio).
- **Crear `lib/features/shop/providers/shop_invoice_provider.dart`** *(RF-4 a RF-10, RF-17 a RF-25)*:
  - `shopInvoiceRepositoryProvider`, `shopInvoiceFunctionsProvider`.
  - `shopInvoicesStreamProvider`, `shopInvoiceByIdProvider(id)`.
  - `shopInvoiceFilterProvider` (`ShopInvoiceFilterController`).
  - `filteredShopInvoicesProvider`, `shopInvoiceSummaryProvider`.
  - `shopInvoiceActionsProvider` (`ShopInvoiceActions`: `createInvoice(...)`, `voidInvoice(...)`).

### Capa `lib/features/shop/presentation/`
- **Modificar `lib/features/shop/presentation/admin_shop_view.dart`** *(RF-1)*: aceptar `ShopTab initialTab = ShopTab.stock`; añadir barra de pestañas accesible (`Stock` / `Facturas`, ≥ 48×48 px, `Wrap` adaptable al 200 % en 320 px); mantener el cuerpo de Stock íntegro cuando está en `ShopTab.stock` y mostrar `AdminShopInvoicesTab` cuando está en `ShopTab.invoices`; en Web el cambio de pestaña navega con `context.go('/admin/shop')` / `context.go('/admin/shop/invoices')`; en móvil cambia la pestaña en estado local. El botón `+` del `AppBar` abre `/admin/shop/new` en Stock (`shop-add-product`) y `/admin/shop/invoices/new` en Facturas (`shop-invoice-add`).
- **Modificar `lib/features/shop/presentation/admin_shop_product_detail_view.dart`** *(RF-26 a RF-28)*: cuando `product.hasInvoices` es `true`, ocultar `shop-detail-delete` y mostrar `shop-detail-has-invoices-note` (con icono informativo y texto en ES/PT); conservar `shop-detail-edit` y `shop-detail-deactivate`/`shop-detail-reactivate`; manejar `ShopActionStatus.inUse` mostrando aviso claro e invalidando `shopProductByIdProvider(product.id)`.
- **Crear `lib/features/shop/presentation/admin_shop_invoices_tab.dart`** *(RF-4 a RF-10, RNF-1 a RNF-4)*: resumen de facturas activas, campo de búsqueda con limpiar, filtros combinables (estado, tipo, período), estados vacío / sin resultados / error con reintentar, y lista de tarjetas de facturas.
- **Crear `lib/features/shop/presentation/admin_shop_invoice_form_view.dart`** *(RF-11 a RF-20, RNF-1 a RNF-4, RNF-6)*: formulario de creación para los 3 tipos (`Venta`, `Troca`, `Devolución al proveedor`) con selector de tipo (confirmación al cambiar si ya hay prendas), selector de fecha en hora del salón (bloqueando días futuros), buscador/selector de productos con control de cantidad (`-` / `+`), precios editables por línea en Devolución al proveedor, cálculo en vivo de totales/diferencia/descuento/precio final, selector de método de pago condicional, selector opcional de clienta (registrada sin admins con botón quitar, o libre nombre/WhatsApp), proveedor sugerido y notas, y manejo de errores de campo y rechazos del servidor.
- **Crear `lib/features/shop/presentation/admin_shop_invoice_detail_view.dart`** *(RF-21 a RF-25, RNF-1 a RNF-4)*: vista de solo lectura con cabecera, badges de tipo y estado, fechas en hora del salón, clienta/proveedor/pago/notas, líneas (en Troca separadas en «Prendas devueltas» y «Prendas llevadas»), totales, bloque de anulación si está anulada, botón «Anular factura» si está activa y diálogo de confirmación con motivo opcional.
- **Crear `lib/features/shop/presentation/shop_invoice_widgets.dart`** *(RNF-1 a RNF-4)*: etiquetas localizadas (`shopInvoiceTypeLabel`, `shopPaymentMethodLabel`, `shopInvoiceRejectionMessage`, etc.) y widgets compartidos de chips/badges con contraste WCAG AA.

### Enrutamiento y errores
- **Modificar `lib/core/router/app_router.dart`** *(RF-1, RF-3, Navegación)*:
  - En Web (dentro de `/admin` → `shop`, **antes** de `:id`):
    - `invoices` → `WebAccountPage(child: AdminShopView(initialTab: ShopTab.invoices))`
      - `new` → `WebAccountPage(child: AdminShopInvoiceFormView())`
      - `:invoiceId` → `WebAccountPage(child: AdminShopInvoiceDetailView(invoiceId: ...))`
  - En Android/iOS (**antes** de `/admin/shop/:id`):
    - `/admin/shop/invoices` → `AdminShopView(initialTab: ShopTab.invoices)`
    - `/admin/shop/invoices/new` → `AdminShopInvoiceFormView()`
    - `/admin/shop/invoices/:invoiceId` → `AdminShopInvoiceDetailView(invoiceId: ...)`
- **Modificar `lib/core/router/redirect_logic.dart`** *(RF-3)*: añadir `/admin/shop/invoices` y `/admin/shop/invoices/new` a `_allowedNext`, y patrón `_adminShopInvoicePath = RegExp(r'^/admin/shop/invoices/[A-Za-z0-9_-]{1,64}$')` en `_isAllowed` (las rutas `/admin/shop/invoices*` ya quedan cubiertas por `_isAdminPage` porque empiezan por `/admin/`).

### Backend (`functions/src/` y `firestore.rules`)
- **Crear `functions/src/shop_invoice_rules.ts`**: traducción directa de `shop_invoice_rules.dart` (sintaxis TypeScript borrable para `node --test`: sin `enum` ni propiedades en constructor).
- **Crear `functions/src/shop_invoice_write.ts`**: casos de uso `createShopInvoice` y `voidShopInvoice` sobre la interfaz `ShopInvoiceStore` (con transacción y candado `locks/shop`, Firebase-free para testear con store en memoria).
- **Crear `functions/src/shop_invoice_store.ts`**: implementación Firestore Admin SDK de `ShopInvoiceStore` (transacción con `locks/shop`, lectura de `users/{uid}`, `shopProducts/{id}`, query de `tagCodeNormalized` activo dentro de la transacción, escritura atómica de `shopProducts` + `shopInvoices`).
- **Crear `functions/src/shop_invoice_handler.ts`**: adaptador callable (`handleCreateShopInvoice`, `handleVoidShopInvoice`) con validación estricta de forma (rechaza campos extra), traducción de `ShopInvoiceError` a `HttpsError` con `details.reason` y logging de errores internos.
- **Modificar `functions/src/index.ts`**: exportar `createShopInvoice` y `voidShopInvoice` en `region: 'southamerica-east1'`.
- **Modificar `firestore.rules`**: reglas de `shopInvoices/{invoiceId}` y protección `hasInvoices` en `shopProducts/{productId}`.
- **Crear `test/fixtures/shop_invoice_cases.json`**: casos compartidos entre Dart y TypeScript.
- **Crear `specs/018-shop-invoices/rules-check.md`**: batería manual para el simulador de Firebase.

### Helpers de tests (`test/helpers/` y `functions/test/`)
- **Crear `test/helpers/fake_shop_invoices.dart`**: `FakeShopInvoiceRepository` y `FakeShopInvoiceFunctions` (con `FakeShopInvoiceFunctions.linked(Ref ref)` usando las reglas puras sobre `FakeShopProductRepository` + `FakeShopInvoiceRepository` + `FakeUserRepository`).
- **Modificar `test/helpers/fake_shop.dart`**: `FakeShopProductRepository.delete` lanza `ShopProductInUseException` cuando `current.hasInvoices == true` (o si `inUseError` está configurado) y añadir método auxiliar `applyServerProductUpdate(...)` para que `FakeShopInvoiceFunctions.linked` pueda actualizar `stock`, `isActive` y `hasInvoices` atómicamente.
- **Modificar `test/helpers/pump_app.dart` y `test/helpers/pump_web_app.dart`**: añadir parámetros opcionales `shopInvoiceRepository` y `shopInvoiceFunctions` con valores por defecto (`FakeShopInvoiceRepository()` y `FakeShopInvoiceFunctions.linked`).
- **Crear `functions/test/memory_shop_invoice_store.ts`**: implementación en memoria de `ShopInvoiceStore` con soporte de concurrencia para tests de Cloud Functions y tests de aceptación en TypeScript.

---

## 3. Funciones puras de lógica y validaciones

Todas en `lib/features/shop/logic/` (sin importar Flutter ni Firebase) y con `DateTime now` como parámetro cuando dependen del tiempo:

1. **`computeShopInvoiceTotals({required ShopInvoiceType type, required List<ShopInvoiceLineCalc> items, required List<ShopInvoiceLineCalc> returnedItems, required int discountCents}) → ShopInvoiceTotals`** *(RF-13, RF-14, RF-15, RNF-6)*:
   - `itemsTotalCents = sum(line.quantity * line.unitPriceCents)`
   - `returnedTotalCents = sum(line.quantity * line.unitPriceCents)` (`0` fuera de troca)
   - `grossTotalCents = type == exchange ? itemsTotalCents - returnedTotalCents : itemsTotalCents`
   - `effectiveDiscountCents = (type == exchange && grossTotalCents <= 0) ? 0 : discountCents`
   - `finalTotalCents = grossTotalCents - effectiveDiscountCents`
   - `requiresPaymentMethod = type != supplierReturn && finalTotalCents > 0`
   - `exchangeDirection`: `toCollect` (`> 0`), `even` (`== 0`), `inClientFavor` (`< 0`).

2. **`isFutureSalonDay(DateTime candidate, DateTime now) → bool`** *(RF-12)*:
   - Compara `salonDay(candidate).isAfter(salonDay(now))` (ambos en Curitiba `-3 h`).

3. **`resolveInvoiceDate(DateTime chosenDay, DateTime now) → DateTime`** *(RF-12)*:
   - Si `salonDay(chosenDay) == salonDay(now)`, devuelve `now` (conserva hora actual del salón).
   - Si es día pasado, devuelve `salonTime(d.year, d.month, d.day, 0, 0)` (00:00 Curitiba en UTC).

4. **`validateShopInvoiceForm(ShopInvoiceFormInput input, {required Iterable<ShopProductModel> products, required DateTime now}) → ShopInvoiceFormResult`** *(RF-12 a RF-16, RF-19)*:
   - Valida fecha no futura (`isFutureSalonDay`).
   - Valida líneas obligatorias (`sale` y `supplierReturn`: `items.isNotEmpty`; `exchange`: `returnedItems.isNotEmpty`, `items` puede estar vacío).
   - Valida tope total de líneas (`items.length + returnedItems.length <= 50`).
   - Valida unicidad de `productId` en cada lista y sin intersección entre `returnedItems` e `items` en `exchange`.
   - Para cada salida: producto existe, `isActive == true`, `quantity >= 1`, `quantity <= product.stock`.
   - Para cada entrada (`exchange`): producto existe, `quantity >= 1`, `product.stock + quantity <= 99999`; si `!product.isActive`, comprueba que `hasDuplicateActiveTagCode(product.tagCode, products, excludeId: product.id)` sea `false` (si no, error `duplicateTagCode` con el producto afectado).
   - En `supplierReturn`, parsea cada `unitPriceText` con `parseShopPriceCents(..., allowZero: true)` (`0..99999999`).
   - Parsea `discountText` (vacío = `0`, si no `parseShopPriceCents(..., allowZero: true)`); valida `0 <= discountCents <= maxDiscount` (`maxDiscount = max(0, grossTotalCents)`).
   - Valida `paymentMethod != null` cuando `requiresPaymentMethod` es `true`.
   - Valida longitudes máximas: `clientName ≤ 120`, `clientPhone ≤ 30`, `supplier ≤ 100`, `notes ≤ 500`.

5. **`evaluateInvoiceCreation(...)` y `evaluateInvoiceVoid(...)`** *(RF-17, RF-18, RF-19, RF-23, RF-24)*:
   - Reglas puras espejo de `functions/src/shop_invoice_rules.ts`: reciben los productos actuales y la petición/factura, y devuelven o el rechazo exacto (`productNotFound`, `productInactive`, `insufficientStock`, `stockOverflow`, `duplicateTagCode`, `alreadyVoided`) o el mapa de actualizaciones de stock/activación (`productId → {newStock, reactivate}`) y la factura normalizada lista para persistir.

6. **`filterAndSortShopInvoices(Iterable<ShopInvoiceModel> invoices, ShopInvoiceHistoryFilter filter, DateTime now) → List<ShopInvoiceModel>`** *(RF-4, RF-7, RF-8)*:
   - Filtra por estado (`active`, `voided`, `all`), tipo (`null` = todas, `sale`, `exchange`, `supplierReturn`), período en hora del salón:
     - `thisMonth`: mismo año y mes que `salonDay(now)`.
     - `previousMonth`: mes calendario anterior a `salonDay(now)` (manejando enero → diciembre año anterior).
     - `last30Days`: `salonDay(invoice.invoiceDate)` en `[salonDay(now) - 29 días, salonDay(now)]` inclusive.
     - `all`: cualquiera.
   - Búsqueda `foldText(query)` sobre `clientName`, `clientPhone`, `supplier`, y para cada línea de `items` y `returnedItems` sobre `name` y `tagCode`.
   - Orden: `invoiceDate` descendente, desempatando por `createdAt` descendente y luego `id` ascendente.

7. **`summarizeActiveInvoices(Iterable<ShopInvoiceModel> filteredInvoices) → ShopInvoiceSummary`** *(RF-4)*:
   - Recorre solo las facturas con `status == ShopInvoiceStatus.active`.
   - Incrementa `activeCount`.
   - Para `sale` y `exchange`: suma `finalTotalCents` (con signo) a `netSalesAndExchangesCents`.
   - Para `supplierReturn`: suma `finalTotalCents` a `supplierReturnsCents` e incrementa `supplierReturnsCount`.

---

## 4. Algoritmo en pseudocódigo

### 4.1 Creación atómica (`createShopInvoice` en servidor)
```
1. Verificar auth.uid != null (si no → unauthenticated).
2. Validar esquema estricto de petición (campos exactos, tipos, rangos, max 50 líneas, fecha no futura) → si falla, invalid-argument.
3. Iniciar transacción Firestore:
   a. Leer locks/shop (serializa escrituras de tienda) y users/{uid}.
   b. Si users/{uid}.role != 'admin' → permission-denied.
   c. Si shopInvoices/{req.id} ya existe → failed-precondition(already_exists).
   d. Si req.clientId != null (en sale/exchange): leer users/{clientId}; si existe tomar displayName y phoneNumber de la ficha (respaldo a los enviados si faltan), si no existe → invalid-argument.
   e. Leer todos los shopProducts/{productId} referenciados en items y returnedItems.
   f. Para cada producto devuelto en exchange que tenga isActive == false:
      consultar dentro de la transacción shopProducts donde isActive == true && tagCodeNormalized == product.tagCodeNormalized.
      Si existe otro doc distinto con ese código → failed-precondition(duplicate_tag_code, productId, productName, tagCode).
   g. Ejecutar evaluateInvoiceCreation(req, loadedProducts, activeTagConflicts, now):
      - Verifica existencia, isActive en salidas, stock >= quantity en salidas, stock + quantity <= 99999 en entradas, totales y descuento en céntimos, método de pago si finalTotalCents > 0.
      - Si hay rechazo → failed-precondition con reason y datos del producto.
   h. Escribir locks/shop { updatedAt: now }.
   i. Para cada producto afectado: actualizar stock = newStock, hasInvoices = true, y si reactivate == true poner isActive = true; updatedAt = now.
   j. Crear shopInvoices/{req.id} con snapshots de todas las líneas, totales, status = 'active', invoiceDate, createdAt = now, voidedAt = null, voidReason = null.
4. Devolver { id: req.id }.
```

### 4.2 Anulación atómica (`voidShopInvoice` en servidor)
```
1. Verificar auth.uid != null → unauthenticated.
2. Validar { id, reason? } (reason null o string <= 300) → invalid-argument.
3. Iniciar transacción Firestore:
   a. Leer locks/shop y users/{uid}; si role != 'admin' → permission-denied.
   b. Leer shopInvoices/{id}:
      - Si no existe → failed-precondition(not_found).
      - Si status == 'voided' → failed-precondition(already_voided).
   c. Leer todos los shopProducts referenciados en items y returnedItems.
   d. Ejecutar evaluateInvoiceVoid(invoice, loadedProducts):
      - Todos los productos deben existir (si no → product_not_found).
      - Para cada línea de items (salidas originales): newStock = currentStock + quantity; si > 99999 → stock_overflow.
      - Para cada línea de returnedItems (entradas originales de troca): newStock = currentStock - quantity; si < 0 → insufficient_stock (con productId, productName, tagCode, availableStock).
   e. Escribir locks/shop { updatedAt: now }.
   f. Para cada producto afectado: actualizar stock = newStock, updatedAt = now (no desactiva productos reactivados; mantiene hasInvoices = true).
   g. Actualizar shopInvoices/{id}: status = 'voided', voidedAt = now, voidReason = trimmedReasonOrNull.
4. Devolver { id }.
```

---

## 5. Interfaz: Web y Android/iOS, Riverpod y go_router

- **Pestañas en `AdminShopView` (RF-1):**
  - En la parte superior del cuerpo (bajo el `AppBar`), fila adaptable (`Wrap` con dos botones de pestaña `shop-tab-stock` y `shop-tab-invoices`, mínimo `48×48 px`, `Semantics(button: true, selected: ...)`):
    - **Stock** (por defecto en `/admin/shop`): muestra exactamente la lista, resumen, búsqueda y filtros de la spec 017 sin romper ningún `Key`.
    - **Facturas** (`/admin/shop/invoices`): muestra `AdminShopInvoicesTab`.
  - En **Web**, pulsar «Facturas» llama `context.go('/admin/shop/invoices')` y pulsar «Stock» llama `context.go('/admin/shop')`, teniendo cada pestaña su URL propia dentro de `WebAccountPage` y `WebShell` (adaptable `< 900 px` y `≥ 900 px`).
  - En **Android/iOS**, cambiar de pestaña actualiza `_activeTab` en estado local (y también responde a `initialTab` si se navega directamente a `/admin/shop/invoices`).
- **Historial (`AdminShopInvoicesTab`, RF-4 a RF-10):**
  - `FlatCard` de resumen (`shop-invoices-summary`): métricas en `Wrap` con cantidad de facturas activas, total neto ventas/trocas (`R$`) y, cuando `supplierReturnsCount > 0`, total devoluciones al proveedor (`R$`) aparte; cuando el filtro es `Anuladas`, muestra `0` activas / `R$ 0,00` + nota breve de que las anuladas no suman.
  - Buscador (`shop-invoices-search-field` + botón limpiar `shop-invoices-search-clear`).
  - Chips de filtro (`48×48 px` mínimo, mismo estilo WCAG AA de la 017):
    - Estado: `shop-invoices-filter-status-active`, `voided`, `all`.
    - Tipo: `shop-invoices-filter-type-all`, `sale`, `exchange`, `supplier_return`.
    - Período: `shop-invoices-filter-period-all`, `thisMonth`, `previousMonth`, `last30Days`.
  - Lista de tarjetas (`shop-invoice-<id>`) con `Semantics(container: true, button: true, label: ...)`, badges de tipo y «Anulada» (nunca bajando opacidad por debajo de AA), fecha en hora del salón, clienta/proveedor, resumen de prendas, importe final con etiqueta en Troca («A cobrar» / «Sin diferencia» / «A favor») y método de pago.
  - Estados vacío (`shop-invoices-empty-add`), sin resultados (`shop-invoices-clear-filters`) y error (`shop-invoices-retry`).
- **Formulario (`AdminShopInvoiceFormView`, RF-11 a RF-20):**
  - `SingleChildScrollView` centrada (`maxWidth: 760`), utilizable al 200 % en 320 px.
  - Selector de tipo (`shop-invoice-type-sale`, `exchange`, `supplier_return`); si ya hay prendas añadidas al cambiar, pide confirmación en diálogo (`shop-invoice-switch-type-dialog`).
  - Selector de fecha (`shop-invoice-date-button`): abre `showDatePicker` con `lastDate = salonDay(now)` (bloqueando fechas futuras); convierte fecha local del picker con `salonTime`.
  - Selector de prendas:
    - En Venta y Devolución al proveedor: sección «Prendas» + botón «Añadir prenda» (`shop-invoice-add-item`), que abre un selector/diálogo searchable filtrado a productos activos con `stock > 0` no añadidos aún.
    - En Troca: dos secciones separadas: «Prendas devueltas» (`shop-invoice-add-returned`, muestra activos **y desactivados** con badge «Desactivado» si aplica) y «Prendas llevadas (opcional)» (`shop-invoice-add-item`, activos con `stock > 0` y excluyendo los que estén en devueltas).
    - Cada línea muestra nombre, código, talla/color, controles `-` / `+` (`48×48 px`), quitar (`48×48 px`) y subtotal; en Devolución al proveedor incluye `TextField` editable de precio unitario (`shop-invoice-line-price-<productId>`).
  - Bloque de totales en vivo (`shop-invoice-totals`): subtotal / devuelto / llevado / diferencia, campo de descuento (`shop-invoice-discount`, oculto o deshabilitado en Troca cuando diferencia ≤ 0), y precio final destacado con etiqueta en Troca.
  - Selector de método de pago (`shop-invoice-payment-pix`, `cash`, `debit_card`, `credit_card`): visible en Venta y en Troca cuando `grossTotalCents > 0`; obligatorio cuando `finalTotalCents > 0`.
  - Sección opcional de Clienta (en Venta y Troca): selector de modo (`Ninguna` / `Clienta registrada` / `Otra persona`) usando `adminClientsProvider` (lista sin admins, buscable, con botón quitar) o campos libres de nombre (`shop-invoice-client-name`) y WhatsApp (`shop-invoice-client-phone`).
  - En Devolución al proveedor: campo `Proveedor (opcional)` (`shop-invoice-supplier`, autocompletado si vacío y todas las prendas comparten proveedor).
  - Campo `Notas (opcional)` (`shop-invoice-notes`).
  - Botón `Guardar factura` (`shop-invoice-submit`, deshabilitado con spinner mientras guarda).
- **Detalle (`AdminShopInvoiceDetailView`, RF-21 a RF-25):**
  - Solo lectura (sin botones Editar ni Eliminar).
  - Badges de tipo y estado (`Activa` / `Anulada`), fecha de factura y fecha de creación en hora del salón, datos de clienta o proveedor, método de pago, notas.
  - Desglose de líneas (instantáneas); en Troca dos bloques («Prendas devueltas» y «Prendas llevadas», o texto «Sin prendas llevadas» si vacío).
  - Desglose de totales (precio total, descuento si > 0, precio final).
  - Si anulada: recuadro con fecha/hora de anulación en hora del salón y motivo si existe.
  - Si activa: botón `Anular factura` (`shop-invoice-void-button`) → diálogo (`shop-invoice-void-dialog`) con campo opcional de motivo (`shop-invoice-void-reason`) y botones cancelar (`shop-dialog-cancel`) y confirmar (`shop-invoice-void-confirm`).
- **Rutas `go_router`:**
  - Web (anidadas bajo `/admin` → `shop`, **antes** de `:id`):
    - `/admin/shop` → `AdminShopView(initialTab: ShopTab.stock)`
    - `/admin/shop/invoices` → `AdminShopView(initialTab: ShopTab.invoices)`
    - `/admin/shop/invoices/new` → `AdminShopInvoiceFormView()`
    - `/admin/shop/invoices/:invoiceId` → `AdminShopInvoiceDetailView(invoiceId: ...)`
  - Mobile (antes de `/admin/shop/:id`): mismas 4 rutas sin `WebAccountPage`.

---

## 6. Datos en Firestore y reglas de seguridad (EXCEPCIÓN)

### 6.1 Colección `shopInvoices/{invoiceId}`
| Campo | Tipo Firestore | Obligatorio | Descripción |
| --- | --- | --- | --- |
| `type` | `string` | Sí | `'sale'`, `'exchange'` o `'supplier_return'` |
| `status` | `string` | Sí | `'active'` o `'voided'` |
| `invoiceDate` | `Timestamp` | Sí | Fecha/hora de la factura (UTC) |
| `items` | `list<map>` | Sí | Líneas de salida (`[]` permitido solo en `exchange`) |
| `returnedItems` | `list<map>` | Sí | Líneas de entrada (`[]` en `sale` y `supplier_return`) |
| `itemsTotalCents` | `int` | Sí | Suma de `items` en céntimos (≥ 0) |
| `returnedTotalCents` | `int` | Sí | Suma de `returnedItems` en céntimos (≥ 0) |
| `grossTotalCents` | `int` | Sí | `itemsTotalCents` (venta/devolución) o `itemsTotalCents - returnedTotalCents` (troca) |
| `discountCents` | `int` | Sí | Descuento en céntimos (≥ 0) |
| `finalTotalCents` | `int` | Sí | `grossTotalCents - discountCents` |
| `paymentMethod` | `string \| null` | Sí | `'pix'`, `'cash'`, `'debit_card'`, `'credit_card'` o `null` |
| `clientId` | `string \| null` | Sí | UID de clienta registrada o `null` |
| `clientName` | `string \| null` | Sí | Nombre snapshot o libre (≤ 120) o `null` |
| `clientPhone` | `string \| null` | Sí | WhatsApp snapshot o libre (≤ 30) o `null` |
| `supplier` | `string \| null` | Sí | Proveedor (≤ 100) o `null` |
| `notes` | `string \| null` | Sí | Notas/motivo (≤ 500) o `null` |
| `createdAt` | `Timestamp` | Sí | Hora del servidor al crear |
| `voidedAt` | `Timestamp \| null` | Sí | Hora del servidor al anular o `null` |
| `voidReason` | `string \| null` | Sí | Motivo de anulación (≤ 300) o `null` |

Cada elemento de `items` / `returnedItems`:
`{ productId: string, name: string, tagCode: string, size: string, color: string, quantity: int, unitPriceCents: int, lineTotalCents: int }`.

### 6.2 Campo `hasInvoices` en `shopProducts/{productId}` (compatible con 017)
- Tipo: `bool`, opcional. Documentos previos de la 017 sin este campo se leen como `false`.
- La app nunca lo envía en `toMap()` ni en `create`/`update`.
- `createShopInvoice` establece `hasInvoices: true` atómicamente en todo producto referenciado.

### 6.3 Cambios exactos en `firestore.rules`
```firestore
// En validShopProductData():
// Añadir 'hasInvoices' a hasOnly([...]) y validar:
// && (!('hasInvoices' in data) || data.hasInvoices is bool)

match /shopProducts/{productId} {
  allow get, list: if isAdmin();
  allow create: if isAdmin() && validShopProductData()
    && !('hasInvoices' in request.resource.data)
    && request.resource.data.createdAt == request.time
    && request.resource.data.updatedAt == request.time;
  allow update: if isAdmin() && validShopProductData()
    && !request.resource.data.diff(resource.data).affectedKeys().hasAny(['hasInvoices'])
    && request.resource.data.createdAt == resource.data.createdAt
    && request.resource.data.updatedAt == request.time;
  allow delete: if isAdmin()
    && resource.data.get('hasInvoices', false) == false;
}

// Facturas de tienda (spec 018, RF-2, RF-26, RNF-5): solo lectura admin;
// escritura exclusiva de las Cloud Functions createShopInvoice y voidShopInvoice.
match /shopInvoices/{invoiceId} {
  allow get, list: if isAdmin();
  allow create, update, delete: if false;
}
```
- `locks/shop` no tiene regla → denegado a cualquier cliente.
- `firestore.indexes.json`: sin cambios (no se requieren índices compuestos nuevos).

---

## 7. Cloud Functions: contrato y paridad Dart / TypeScript (EXCEPCIÓN)

Región: `southamerica-east1`.

### 7.1 `createShopInvoice`
- **Petición:**
  ```ts
  {
    id: string;                     // docId (1..128 sin '/')
    type: 'sale' | 'exchange' | 'supplier_return';
    invoiceDate: string;            // ISO 8601 UTC
    items: Array<{
      productId: string;
      quantity: number;             // int >= 1
      unitPriceCents?: number;      // requerido solo en supplier_return (int 0..99999999)
    }>;
    returnedItems: Array<{
      productId: string;
      quantity: number;             // int >= 1
    }>;
    discountCents: number;          // int >= 0
    paymentMethod: 'pix' | 'cash' | 'debit_card' | 'credit_card' | null;
    clientId: string | null;
    clientName: string | null;
    clientPhone: string | null;
    supplier: string | null;
    notes: string | null;
  }
  ```
- **Respuesta:** `{ id: string }`.
- **Rechazos (`HttpsError`):**
  - `unauthenticated` (`'unauthenticated'`)
  - `permission-denied` (`'not_allowed'`)
  - `invalid-argument` (`'invalid'`)
  - `failed-precondition` con `details: { reason, productId?, productName?, tagCode?, availableStock? }`:
    - `'already_exists'`
    - `'product_not_found'`
    - `'product_inactive'`
    - `'insufficient_stock'`
    - `'stock_overflow'`
    - `'duplicate_tag_code'`

### 7.2 `voidShopInvoice`
- **Petición:** `{ id: string, reason: string | null }` (rechaza campos extra; `reason` ≤ 300 chars).
- **Respuesta:** `{ id: string }`.
- **Rechazos (`HttpsError`):**
  - `unauthenticated` (`'unauthenticated'`)
  - `permission-denied` (`'not_allowed'`)
  - `invalid-argument` (`'invalid'`)
  - `failed-precondition` con `details: { reason, productId?, productName?, tagCode?, availableStock? }`:
    - `'not_found'`
    - `'already_voided'`
    - `'product_not_found'`
    - `'insufficient_stock'`
    - `'stock_overflow'`

### 7.3 Paridad Dart / TypeScript
- Fixture compartido `test/fixtures/shop_invoice_cases.json` con casos de:
  - Totales (venta sin/con descuento, venta 100 % descuento, troca a cobrar con descuento, troca sin diferencia, troca a favor, troca sin prendas llevadas, devolución con costo, devolución con `0,00`).
  - Fecha en hora de Curitiba (mismo día con zona horaria distinta, día pasado, día futuro rechazado).
  - Creación atómica (éxito, stock insuficiente, producto inactivo en salida, producto desactivado devuelto con código libre → reactivado, producto desactivado devuelto con código en conflicto → `duplicate_tag_code`, overflow `> 99.999`, más de 50 líneas, mismo producto en devueltas y llevadas).
  - Anulación atómica (venta revertida, devolución revertida, troca revertida OK, troca bloqueada por stock insuficiente en entrada, ya anulada, producto inexistente, overflow `> 99.999`).

---

## 8. Textos nuevos en `.arb` (ES y PT)

Se añaden al final de `lib/l10n/app_es.arb` y `lib/l10n/app_pt.arb` como texto (nunca con `json.dump`) y se regenera `lib/l10n/app_localizations*.dart` con `flutter gen-l10n`. Las claves exactas figuran en § 10.6.

---

## 9. Decisiones técnicas justificadas

- **D-1: Cloud Functions callables + `locks/shop` para crear y anular facturas.** Alternativa descartada: transacción Firestore desde el cliente. Motivo: la comprobación de unicidad de `tagCodeNormalized` al reactivar un producto desactivado en Troca exige una query dentro de la transacción (imposible en reglas de cliente), y solo el servidor garantiza atomicidad de hasta 50 productos + snapshot + `hasInvoices: true` sin posibilidad de manipulación.
- **D-2: Campo `hasInvoices` gestionado solo por el servidor en `shopProducts`.** Alternativa descartada: consultar `shopInvoices` cada vez que se abre el detalle de un producto. Motivo: evita queries extra en cada apertura de detalle, permite enforcing directo en `firestore.rules` (`allow delete: if isAdmin() && resource.data.get('hasInvoices', false) == false`) y es 100 % retrocompatible con los productos ya creados en la spec 017.
- **D-3: Pestañas Stock / Facturas dentro de `AdminShopView` con URL propia en Web (`/admin/shop` y `/admin/shop/invoices`).** Alternativa descartada: ruta separada fuera de `/admin/shop`. Motivo: cumple la decisión explícita del autor («dentro de la tienda»), mantiene Stock como vista por defecto sin romper los tests de la 017 y conserva navegación atrás en Web.
- **D-4: `invoices` declarado antes de `:id` en `go_router`.** Alternativa descartada: cambiar las rutas de producto de la 017 a `/admin/shop/products/:id`. Motivo: no rompe enlaces ni ningún test existente de la 017.
- **D-5: Instantáneas de líneas guardadas en cada factura.** Alternativa descartada: referenciar solo `productId` y leer nombre/precio en vivo. Motivo: editar el nombre o precio de una prenda en Stock nunca debe alterar el histórico de facturas ya emitidas (RF-21).
- **D-6: Período `Últimos 30 días` = `[salonDay(now) - 29 días, salonDay(now)]` inclusive; `invoiceDate` de día pasado = `00:00` en Curitiba.** Alternativa descartada: restar `30 * 24h` al instante UTC. Motivo: consistente en cualquier zona horaria del dispositivo y determinista en los tests.

---

## 10. Interfaces para los tests

> Esta sección fija **todas** las firmas públicas, modelos, rutas, `Key` de widgets, claves `.arb` y helpers de test que usará el rol QA (`qa-aceptacion`) para escribir los tests de aceptación en `test/acceptance/018-shop-invoices/` y `functions/test/acceptance/018-shop-invoices/`.

### 10.1 Modelos (`lib/data/models/`)
- En `ShopProductModel` (`lib/data/models/shop_product_model.dart`):
  - Nuevo parámetro opcional en constructor y `copyWith`: `bool hasInvoices = false` (en `copyWith`: `bool? hasInvoices`).
  - Nuevo getter/campo: `final bool hasInvoices;`.
  - `fromMap`: `map['hasInvoices'] is bool ? map['hasInvoices'] as bool : false`.
  - `toMap()`: **no** incluye `'hasInvoices'`.
- En `lib/data/models/shop_invoice_model.dart`:
  - `enum ShopInvoiceType { sale, exchange, supplierReturn }` con `String get wireValue` (`'sale'`, `'exchange'`, `'supplier_return'`) y `static ShopInvoiceType? fromWire(Object? value)`.
  - `enum ShopInvoiceStatus { active, voided }` con `static ShopInvoiceStatus? fromWire(Object? value)`.
  - `enum ShopPaymentMethod { pix, cash, debitCard, creditCard }` con `String get wireValue` (`'pix'`, `'cash'`, `'debit_card'`, `'credit_card'`) y `static ShopPaymentMethod? fromWire(Object? value)`.
  - `class ShopInvoiceLineModel`:
    - Constructor: `const ShopInvoiceLineModel({required this.productId, required this.name, required this.tagCode, required this.size, required this.color, required this.quantity, required this.unitPriceCents, required this.lineTotalCents})`
    - `factory ShopInvoiceLineModel.fromMap(Map<String, dynamic> map)`
    - `Map<String, dynamic> toMap()`
  - `class ShopInvoiceModel`:
    - Constructor:
      ```dart
      const ShopInvoiceModel({
        required this.id,
        required this.type,
        this.status = ShopInvoiceStatus.active,
        required this.invoiceDate,
        this.items = const [],
        this.returnedItems = const [],
        required this.itemsTotalCents,
        this.returnedTotalCents = 0,
        required this.grossTotalCents,
        this.discountCents = 0,
        required this.finalTotalCents,
        this.paymentMethod,
        this.clientId,
        this.clientName,
        this.clientPhone,
        this.supplier,
        this.notes,
        required this.createdAt,
        this.voidedAt,
        this.voidReason,
      })
      ```
    - `bool get isActive => status == ShopInvoiceStatus.active;`
    - `bool get isVoided => status == ShopInvoiceStatus.voided;`
    - `factory ShopInvoiceModel.fromMap(String id, Map<String, dynamic> map)`
    - `Map<String, dynamic> toMap()`
    - `ShopInvoiceModel copyWith(...)`

### 10.2 Repositorios y Functions (`lib/data/repositories/`)
- En `lib/data/repositories/shop_product_repository.dart`:
  - `class ShopProductInUseException implements Exception { const ShopProductInUseException(); }`
- En `lib/data/repositories/shop_invoice_repository.dart`:
  - `class ShopInvoiceRepository({FirebaseFirestore? firestore})`
  - `Stream<List<ShopInvoiceModel>> watchAll()`
  - `Stream<ShopInvoiceModel?> watchById(String id)`
  - `Future<ShopInvoiceModel?> fetchById(String id)`
- En `lib/data/repositories/shop_invoice_rejection.dart`:
  - `enum ShopInvoiceRejection { notAllowed, invalid, productNotFound, productInactive, insufficientStock, stockOverflow, duplicateTagCode, alreadyExists, notFound, alreadyVoided, failed }`
  - `class ShopInvoiceWriteResult`:
    - `const ShopInvoiceWriteResult.ok(String id)`
    - `const ShopInvoiceWriteResult.rejected(ShopInvoiceRejection rejection, {String? productId, String? productName, String? tagCode, int? availableStock})`
    - Campos: `final String? id; final ShopInvoiceRejection? rejection; final String? productId; final String? productName; final String? tagCode; final int? availableStock; bool get isOk;`
- En `lib/data/repositories/shop_invoice_functions.dart`:
  - `class ShopInvoiceLineInput`: `const ShopInvoiceLineInput({required this.productId, required this.quantity, this.unitPriceCents})`
  - `class ShopInvoiceCreateRequest`: `const ShopInvoiceCreateRequest({required this.id, required this.type, required this.invoiceDate, this.items = const [], this.returnedItems = const [], this.discountCents = 0, this.paymentMethod, this.clientId, this.clientName, this.clientPhone, this.supplier, this.notes})`
  - `class ShopInvoiceFunctions({FirebaseFunctions? functions, Duration timeout = const Duration(seconds: 15), ErrorReporter errorReporter = const DebugErrorReporter()})`:
    - `Future<ShopInvoiceWriteResult> createInvoice(ShopInvoiceCreateRequest request)`
    - `Future<ShopInvoiceWriteResult> voidInvoice({required String id, String? reason})`

### 10.3 Funciones puras (`lib/features/shop/logic/`)
- En `lib/features/shop/logic/shop_invoice_rules.dart`:
  - Constantes: `shopInvoiceMaxLines = 50`, `shopInvoiceMaxClientNameLength = 120`, `shopInvoiceMaxClientPhoneLength = 30`, `shopInvoiceMaxVoidReasonLength = 300`.
  - `enum ShopExchangeDirection { toCollect, even, inClientFavor }`
  - `class ShopInvoiceLineCalc { const ShopInvoiceLineCalc({required this.quantity, required this.unitPriceCents}); final int quantity; final int unitPriceCents; }`
  - `class ShopInvoiceTotals`:
    ```dart
    const ShopInvoiceTotals({
      required this.itemsTotalCents,
      required this.returnedTotalCents,
      required this.grossTotalCents,
      required this.discountCents,
      required this.finalTotalCents,
      required this.requiresPaymentMethod,
      this.exchangeDirection,
    });
    final int itemsTotalCents;
    final int returnedTotalCents;
    final int grossTotalCents;
    final int discountCents;
    final int finalTotalCents;
    final bool requiresPaymentMethod;
    /// `null` si `type != ShopInvoiceType.exchange`; en `exchange`, según
    /// el signo de `finalTotalCents` (`> 0` toCollect, `== 0` even, `< 0` inClientFavor).
    final ShopExchangeDirection? exchangeDirection;
    ```
  - `ShopInvoiceTotals computeShopInvoiceTotals({required ShopInvoiceType type, required List<ShopInvoiceLineCalc> items, List<ShopInvoiceLineCalc> returnedItems = const [], int discountCents = 0})`
  - `bool isFutureSalonDay(DateTime candidate, DateTime now)`
  - `DateTime resolveInvoiceDate(DateTime chosenDay, DateTime now)`
  - `enum ShopInvoiceField { type, invoiceDate, items, returnedItems, linePrice, discount, paymentMethod, clientName, clientPhone, supplier, notes }`
  - `enum ShopInvoiceFieldError { required, futureDate, tooManyLines, duplicateProduct, productInBothLists, productNotFound, productInactive, insufficientStock, stockOverflow, duplicateTagCode, invalidPrice, invalidDiscount, discountExceedsTotal, tooLong }`
  - `class ShopInvoiceFormLineInput { const ShopInvoiceFormLineInput({required this.productId, required this.quantity, this.unitPriceText}); final String productId; final int quantity; final String? unitPriceText; }`
  - `class ShopInvoiceFormInput { const ShopInvoiceFormInput({required this.type, required this.invoiceDate, this.items = const [], this.returnedItems = const [], this.discountText = '', this.paymentMethod, this.clientId, this.clientName = '', this.clientPhone = '', this.supplier = '', this.notes = ''}); }`
  - `class ValidatedShopInvoiceData`:
    ```dart
    const ValidatedShopInvoiceData({
      required this.type,
      required this.invoiceDate,
      required this.items,
      required this.returnedItems,
      required this.discountCents,
      this.paymentMethod,
      this.clientId,
      this.clientName,
      this.clientPhone,
      this.supplier,
      this.notes,
      required this.totals,
    });
    final ShopInvoiceType type;
    final DateTime invoiceDate;
    final List<ShopInvoiceLineInput> items;
    final List<ShopInvoiceLineInput> returnedItems;
    final int discountCents;
    final ShopPaymentMethod? paymentMethod;
    final String? clientId;
    final String? clientName;
    final String? clientPhone;
    final String? supplier;
    final String? notes;
    final ShopInvoiceTotals totals;
    ```
  - `class ShopInvoiceFormResult`:
    ```dart
    const ShopInvoiceFormResult({
      required this.errors,
      this.linePriceErrors = const {},
      this.duplicateTagProduct,
      this.data,
    });
    final Map<ShopInvoiceField, ShopInvoiceFieldError> errors;
    /// Clave = `productId` de la línea con precio unitario inválido (devolución al proveedor).
    final Map<String, ShopInvoiceFieldError> linePriceErrors;
    /// Producto desactivado cuyo código normalizado choca con otro activo en Troca.
    final ShopProductModel? duplicateTagProduct;
    final ValidatedShopInvoiceData? data;
    bool get isValid => errors.isEmpty && linePriceErrors.isEmpty && data != null;
    ```
  - `ShopInvoiceFormResult validateShopInvoiceForm(ShopInvoiceFormInput input, {required Iterable<ShopProductModel> products, required DateTime now})`
  - `bool isValidVoidReason(String? reason)`
- En `lib/features/shop/logic/shop_invoice_history_logic.dart`:
  - `enum ShopInvoiceStatusFilter { active, voided, all }`
  - `enum ShopInvoicePeriodFilter { all, thisMonth, previousMonth, last30Days }`
  - `class ShopInvoiceHistoryFilter`:
    ```dart
    const ShopInvoiceHistoryFilter({
      this.query = '',
      this.type,
      this.status = ShopInvoiceStatusFilter.active,
      this.period = ShopInvoicePeriodFilter.all,
    });
    bool get hasActiveFilters;
    ShopInvoiceHistoryFilter copyWith({
      String? query,
      ShopInvoiceType? Function()? type,
      ShopInvoiceStatusFilter? status,
      ShopInvoicePeriodFilter? period,
    });
    ```
    (para limpiar `type` se pasa `type: () => null`, igual que `ShopCatalogFilter.copyWith` en la 017).
  - `class ShopInvoiceSummary { const ShopInvoiceSummary({required this.activeCount, required this.netSalesAndExchangesCents, required this.supplierReturnsCents, required this.supplierReturnsCount}); }`
  - `List<ShopInvoiceModel> filterAndSortShopInvoices(Iterable<ShopInvoiceModel> invoices, ShopInvoiceHistoryFilter filter, DateTime now)`
  - `ShopInvoiceSummary summarizeActiveInvoices(Iterable<ShopInvoiceModel> invoices)`

### 10.4 Providers y controladores (`lib/features/shop/providers/`)
- En `shop_provider.dart`:
  - `ShopActionStatus`: `{ ok, duplicateTagCode, notFound, inUse, failed }`
  - `ShopActionResult.inUse()` y `bool get isInUse`
- En `shop_invoice_provider.dart`:
  - `shopInvoiceRepositoryProvider` (`Provider<ShopInvoiceRepository>`)
  - `shopInvoiceFunctionsProvider` (`Provider<ShopInvoiceFunctions>`)
  - `shopInvoicesStreamProvider` (`StreamProvider<List<ShopInvoiceModel>>`)
  - `shopInvoiceByIdProvider` (`StreamProvider.family<ShopInvoiceModel?, String>`)
  - `shopInvoiceFilterProvider` (`NotifierProvider<ShopInvoiceFilterController, ShopInvoiceHistoryFilter>`)
  - `filteredShopInvoicesProvider` (`Provider<AsyncValue<List<ShopInvoiceModel>>>`)
  - `shopInvoiceSummaryProvider` (`Provider<ShopInvoiceSummary>`)
  - `shopInvoiceActionsProvider` (`Provider<ShopInvoiceActions>`) con:
    - `Future<ShopInvoiceWriteResult> createInvoice(ValidatedShopInvoiceData data, {String? invoiceId})`
    - `Future<ShopInvoiceWriteResult> voidInvoice(String id, {String? reason})`

### 10.5 Rutas y `Key` de widgets
- **Rutas:** `/admin/shop`, `/admin/shop/invoices`, `/admin/shop/invoices/new`, `/admin/shop/invoices/:invoiceId`.
- **`Key` nuevos (todos `ValueKey<String>`):**
  - Pestañas en `AdminShopView`: `shop-tab-stock`, `shop-tab-invoices`, `shop-invoice-add`.
  - Historial (`AdminShopInvoicesTab`):
    - `shop-invoices-summary`
    - `shop-invoices-search-field`, `shop-invoices-search-clear`
    - `shop-invoices-filter-status-active`, `shop-invoices-filter-status-voided`, `shop-invoices-filter-status-all`
    - `shop-invoices-filter-type-all`, `shop-invoices-filter-type-sale`, `shop-invoices-filter-type-exchange`, `shop-invoices-filter-type-supplier_return`
    - `shop-invoices-filter-period-all`, `shop-invoices-filter-period-thisMonth`, `shop-invoices-filter-period-previousMonth`, `shop-invoices-filter-period-last30Days`
    - `shop-invoices-empty-add`, `shop-invoices-clear-filters`, `shop-invoices-retry`
    - `shop-invoice-<invoiceId>`
  - Formulario (`AdminShopInvoiceFormView`):
    - `shop-invoice-type-sale`, `shop-invoice-type-exchange`, `shop-invoice-type-supplier_return`
    - `shop-invoice-switch-type-dialog`, `shop-invoice-switch-type-confirm`
    - `shop-invoice-date-button`
    - `shop-invoice-add-item`, `shop-invoice-add-returned`
    - En el selector de producto (diálogo/hoja): `shop-invoice-picker-search`, `shop-invoice-picker-item-<productId>`
    - En cada línea añadida: `shop-invoice-line-inc-<productId>`, `shop-invoice-line-dec-<productId>`, `shop-invoice-line-remove-<productId>`, `shop-invoice-line-price-<productId>` (devolución al proveedor), y para devueltas en Troca: `shop-invoice-returned-inc-<productId>`, `shop-invoice-returned-dec-<productId>`, `shop-invoice-returned-remove-<productId>`
    - `shop-invoice-totals`, `shop-invoice-discount`
    - `shop-invoice-payment-pix`, `shop-invoice-payment-cash`, `shop-invoice-payment-debit_card`, `shop-invoice-payment-credit_card`
    - `shop-invoice-client-mode-none`, `shop-invoice-client-mode-registered`, `shop-invoice-client-mode-free`
    - `shop-invoice-client-pick`, `shop-invoice-client-clear`, `shop-invoice-client-option-<uid>`
    - `shop-invoice-client-name`, `shop-invoice-client-phone`
    - `shop-invoice-supplier`, `shop-invoice-notes`, `shop-invoice-submit`
  - Detalle de factura (`AdminShopInvoiceDetailView`):
    - `shop-invoice-detail-void-button`, `shop-invoice-void-dialog`, `shop-invoice-void-reason`, `shop-invoice-void-confirm`, `shop-invoice-detail-retry`
  - Detalle de producto (`AdminShopProductDetailView`):
    - `shop-detail-has-invoices-note` (visible cuando `product.hasInvoices == true`, y en ese caso `shop-detail-delete` no se construye).

### 10.6 Claves `.arb` nuevas (`app_es.arb` y `app_pt.arb`)
- Pestañas y navegación: `adminShopTabStock`, `adminShopTabInvoices`, `adminShopInvoicesAddAction`.
- Tipos de factura: `adminShopInvoiceTypeSale`, `adminShopInvoiceTypeExchange`, `adminShopInvoiceTypeSupplierReturn`.
- Estados y filtros: `adminShopInvoiceStatusActive`, `adminShopInvoiceStatusVoided`, `adminShopInvoiceStatusAll`, `adminShopInvoiceTypeAll`, `adminShopInvoicePeriodAll`, `adminShopInvoicePeriodThisMonth`, `adminShopInvoicePeriodPreviousMonth`, `adminShopInvoicePeriodLast30Days`.
- Resumen y lista: `adminShopInvoicesSummaryCount(count)`, `adminShopInvoicesSummaryNet(amount)`, `adminShopInvoicesSummarySupplierReturns(amount)`, `adminShopInvoicesSummaryVoidedNote`, `adminShopInvoicesSearchHint`, `adminShopInvoicesEmpty`, `adminShopInvoicesEmptyVoided`, `adminShopInvoicesEmptyAddAction`, `adminShopInvoicesNoResults`, `adminShopInvoicesLoadError`, `adminShopInvoiceUnitsCount(count)`.
- Métodos de pago: `adminShopPaymentMethodTitle`, `adminShopPaymentPix`, `adminShopPaymentCash`, `adminShopPaymentDebitCard`, `adminShopPaymentCreditCard`.
- Etiquetas de totales y troca: `adminShopInvoiceSubtotal`, `adminShopInvoiceReturnedTotal`, `adminShopInvoiceTakenTotal`, `adminShopInvoiceDifference`, `adminShopInvoiceDiscount`, `adminShopInvoiceFinalTotal`, `adminShopInvoiceExchangeToCollect`, `adminShopInvoiceExchangeEven`, `adminShopInvoiceExchangeClientFavor`.
- Formulario: `adminShopInvoiceFormTitle`, `adminShopInvoiceTypeLabel`, `adminShopInvoiceSwitchTypeTitle`, `adminShopInvoiceSwitchTypeBody`, `adminShopInvoiceSwitchTypeConfirm`, `adminShopInvoiceDateLabel`, `adminShopInvoiceItemsTitle`, `adminShopInvoiceReturnedTitle`, `adminShopInvoiceTakenTitle`, `adminShopInvoiceAddItemAction`, `adminShopInvoiceAddReturnedAction`, `adminShopInvoiceNoTakenItems`, `adminShopInvoicePickerTitle`, `adminShopInvoicePickerEmpty`, `adminShopInvoiceUnitPriceLabel`, `adminShopInvoiceClientSection`, `adminShopInvoiceClientNone`, `adminShopInvoiceClientRegistered`, `adminShopInvoiceClientFree`, `adminShopInvoiceClientPickAction`, `adminShopInvoiceClientClearAction`, `adminShopInvoiceClientNameLabel`, `adminShopInvoiceClientPhoneLabel`, `adminShopInvoiceSupplierLabel`, `adminShopInvoiceNotesLabel`, `adminShopInvoiceSaveAction`, `adminShopInvoiceCreated`, `adminShopInvoiceLineIncrease`, `adminShopInvoiceLineDecrease`, `adminShopInvoiceLineRemove`.
- Errores de validación y rechazos del servidor: `adminShopInvoiceErrorItemsRequired`, `adminShopInvoiceErrorReturnedRequired`, `adminShopInvoiceErrorFutureDate`, `adminShopInvoiceErrorTooManyLines`, `adminShopInvoiceErrorInvalidPrice`, `adminShopInvoiceErrorInvalidDiscount`, `adminShopInvoiceErrorDiscountExceedsTotal`, `adminShopInvoiceErrorPaymentRequired`, `adminShopInvoiceErrorInsufficientStock(product, available)`, `adminShopInvoiceErrorProductInactive(product)`, `adminShopInvoiceErrorProductNotFound(product)`, `adminShopInvoiceErrorStockOverflow(product)`, `adminShopInvoiceErrorDuplicateTagCode(product, code)`, `adminShopInvoiceErrorAlreadyVoided`, `adminShopInvoiceErrorVoidInsufficientStock(product, available)`, `adminShopInvoiceSaveError`.
- Detalle y anulación: `adminShopInvoiceDetailTitle`, `adminShopInvoiceDetailNotFound`, `adminShopInvoiceDetailInvoiceDate(date)`, `adminShopInvoiceDetailCreatedAt(date)`, `adminShopInvoiceDetailVoidedAt(date)`, `adminShopInvoiceDetailVoidReason(reason)`, `adminShopInvoiceVoidAction`, `adminShopInvoiceVoidTitle`, `adminShopInvoiceVoidBody`, `adminShopInvoiceVoidReasonLabel`, `adminShopInvoiceVoidConfirm`, `adminShopInvoiceVoidedSuccess`, `adminShopInvoiceVoidError`.
- Protección de productos facturados (spec 017 + 018): `adminShopDetailHasInvoicesNote`, `adminShopDeleteInUseError`.

### 10.7 Helpers y fakes de test (`test/helpers/` y `functions/test/`)
- `test/helpers/fake_shop_invoices.dart`:
  - `class FakeShopInvoiceRepository implements ShopInvoiceRepository`: constructor `FakeShopInvoiceRepository({List<ShopInvoiceModel>? initial})`, `loadError`, `currentInvoices`, `emit(List<ShopInvoiceModel>)`, `emitError(Object)`, `upsert(ShopInvoiceModel)`.
  - `class FakeShopInvoiceFunctions implements ShopInvoiceFunctions`:
    - `FakeShopInvoiceFunctions({FakeShopProductRepository? products, FakeShopInvoiceRepository? invoices, UserRepository? users, DateTime Function()? now})`
    - `factory FakeShopInvoiceFunctions.linked(Ref ref)`
    - `ShopInvoiceWriteResult? createResult`, `ShopInvoiceWriteResult? voidResult`, `Completer<void>? createCompleter`, `Completer<void>? voidCompleter`, `List<ShopInvoiceCreateRequest> createdCalls`, `List<({String id, String? reason})> voidCalls`.
- `test/helpers/pump_app.dart` y `test/helpers/pump_web_app.dart`:
  - Nuevos parámetros opcionales: `ShopInvoiceRepository? shopInvoiceRepository`, `ShopInvoiceFunctions? shopInvoiceFunctions`.
- `functions/src/shop_invoice_handler.ts`, `functions/src/shop_invoice_write.ts` y `functions/test/memory_shop_invoice_store.ts`:
  - Handlers exportados en `functions/src/shop_invoice_handler.ts`:
    - `export interface ShopInvoiceCall { auth?: { uid: string }; data?: unknown; }`
    - `export interface ShopInvoiceLog { error(message: string, details: Record<string, unknown>): void; }`
    - `export async function handleCreateShopInvoice(call: ShopInvoiceCall, store: ShopInvoiceStore, now: Date, log: ShopInvoiceLog): Promise<{ id: string }>`
    - `export async function handleVoidShopInvoice(call: ShopInvoiceCall, store: ShopInvoiceStore, now: Date, log: ShopInvoiceLog): Promise<{ id: string }>`
  - Formato exacto de `call.data`: el especificado en § 7.1 (`createShopInvoice`: `{ id, type, invoiceDate: ISO string UTC, items: [{ productId, quantity, unitPriceCents? }], returnedItems: [{ productId, quantity }], discountCents, paymentMethod, clientId, clientName, clientPhone, supplier, notes }`) y § 7.2 (`voidShopInvoice`: `{ id, reason }`).
  - Respuesta en éxito: `{ id: string }`.
  - Respuesta en error/rechazo: **lanza `HttpsError`** (de `firebase-functions/v2/https`):
    - Sin sesión: `code === 'unauthenticated'`, `message === 'unauthenticated'`.
    - No admin / sin ficha: `code === 'permission-denied'`, `details.reason === 'not_allowed'`.
    - Datos inválidos / campos extra / fecha futura / etc.: `code === 'invalid-argument'`, `details.reason === 'invalid'` (o sin `details` si falla el parser de esquema).
    - Rechazos de negocio: `code === 'failed-precondition'`, `details`: `{ reason: 'already_exists' | 'product_not_found' | 'product_inactive' | 'insufficient_stock' | 'stock_overflow' | 'duplicate_tag_code' | 'not_found' | 'already_voided', productId?: string, productName?: string, tagCode?: string, availableStock?: number }`.
  - Tipos de `functions/src/shop_invoice_write.ts` usados en `MemoryShopInvoiceStore`:
    - `ShopUserProfile`: `{ uid: string; role: string; displayName?: string | null; phoneNumber?: string | null }`
    - `ShopProductRecord`: `{ id: string; name: string; tagCode: string; tagCodeNormalized: string; priceCents: number; costCents: number | null; size: string; color: string; stock: number; supplier: string | null; isActive: boolean; hasInvoices: boolean }`
    - `ShopInvoiceLineRecord`: `{ productId: string; name: string; tagCode: string; size: string; color: string; quantity: number; unitPriceCents: number; lineTotalCents: number }`
    - `ShopInvoiceRecord`: `{ id: string; type: 'sale' | 'exchange' | 'supplier_return'; status: 'active' | 'voided'; invoiceDate: Date; items: ShopInvoiceLineRecord[]; returnedItems: ShopInvoiceLineRecord[]; itemsTotalCents: number; returnedTotalCents: number; grossTotalCents: number; discountCents: number; finalTotalCents: number; paymentMethod: 'pix' | 'cash' | 'debit_card' | 'credit_card' | null; clientId: string | null; clientName: string | null; clientPhone: string | null; supplier: string | null; notes: string | null; createdAt: Date; voidedAt: Date | null; voidReason: string | null }`
  - `MemoryShopInvoiceStore` (`functions/test/memory_shop_invoice_store.ts`): expone `users: Map<string, ShopUserProfile>`, `products: Map<string, ShopProductRecord>`, `invoices: Map<string, ShopInvoiceRecord>`, `lockVersion: number`, `lockUpdatedAt: Date | null`, `retries: number`.

---

## 11. Estrategia de tests (RF por RF)

- **Tests de paridad (Dart + TypeScript):** `test/fixtures/shop_invoice_cases.json` ejecutado por `test/features/shop/logic/shop_invoice_cases_test.dart` y `functions/test/shop_invoice_cases.test.ts` (RF-12 a RF-19, RF-23, RF-24, RNF-6).
- **Tests unitarios de app:**
  - `test/data/models/shop_invoice_model_test.dart` y `shop_product_model_test.dart` (`hasInvoices` retrocompatible y fuera de `toMap`).
  - `test/features/shop/logic/shop_invoice_rules_test.dart` y `shop_invoice_history_logic_test.dart` (RF-4 a RF-8, RF-12 a RF-16, RF-19, RNF-6).
  - `test/features/shop/providers/shop_invoice_provider_test.dart` y actualización de `shop_provider_test.dart` (`ShopActionStatus.inUse`).
  - `test/core/router/redirect_logic_test.dart` (rutas `/admin/shop/invoices*`, RF-3).
- **Tests de Cloud Functions (`functions/test/`):**
  - `functions/test/shop_invoice_handler.test.ts` (auth, rol `admin`, validación estricta de forma, creación atómica de 3 tipos, reactivación y conflicto de código, anulación exitosa y bloqueada por stock insuficiente / ya anulada / overflow).
- **Tests de aceptación (escritos por QA sin leer la implementación):**
  - App: `test/acceptance/018-shop-invoices/` (cubriendo CA-1 a CA-21).
  - Funciones: `functions/test/acceptance/018-shop-invoices/shop_invoices.test.ts` (cubriendo CA-2, CA-7, CA-10 a CA-14, CA-16 a CA-18).
- **Fakes:** nunca Firebase real; `FakeShopProductRepository`, `FakeShopInvoiceRepository`, `FakeShopInvoiceFunctions.linked`, `FakeErrorReporter`, `clockProvider` fijado y `MemoryShopInvoiceStore` en Node.

---

## 12. Pasos manuales para el autor (al finalizar la implementación)

1. Comprobar las reglas de `firestore.rules` en el simulador de la consola siguiendo `specs/018-shop-invoices/rules-check.md` (lectura admin de `shopInvoices`, denegación de escritura directa a `shopInvoices` incluso para `admin`, denegación total a clientas y visitantes, bloqueo de `delete` en `shopProducts` con `hasInvoices == true`, y bloqueo de modificar `hasInvoices` desde la app).
2. Desplegar en el **orden obligatorio**:
   1. **Funciones:** `firebase deploy --only functions:createShopInvoice,functions:voidShopInvoice` (o `firebase deploy --only functions`) en `southamerica-east1`.
   2. **App:** compilar y desplegar Web (`rm -rf build/web && flutter build web`) y apps móviles.
   3. **Reglas:** `firebase deploy --only firestore:rules`.
3. Recorrido manual en Web (`flutter run -d chrome --web-port 5050`, `< 900 px` y `≥ 900 px`) y Android/iOS (`flutter run`), en tema claro/oscuro y ES/PT, probando Venta, Troca (con y sin llevadas, y reactivación de producto desactivado + bloqueo por código duplicado), Devolución al proveedor, anulación (exitosa y bloqueada por stock insuficiente) y protección de borrado de producto facturado.
