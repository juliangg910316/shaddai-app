# Plan técnico — Spec 017: Stock de tienda en el panel de admin

Estado: listo

> **Excepciones aprobadas por el autor (2026-12-18):**
> 1. **Constitución (Principio 1 — Stack mínimo) y almacenamiento de imágenes:** se propone usar **Firebase Storage** (ampliando el principio 1 con `Storage`, igual que se hizo con `Crashlytics` en la spec 015) en lugar de un servidor externo S3 (comparativa en § 8, D-1).
> 2. **Dependencias nuevas en `pubspec.yaml`:** `firebase_storage` (alineada al mismo `firebase-ios-sdk` 13.2.0 del resto de plugins FlutterFire) e `image_picker` (paquete oficial de Flutter para galería/cámara en Android/iOS y selector de archivos en Web).
> 3. **Nueva colección de Firestore y reglas de seguridad:** colección `shopProducts/{id}`, adición de reglas en `firestore.rules`, creación de `storage.rules` y registro de `"storage": {"rules": "storage.rules"}` en `firebase.json`.

---

## 1. Qué parte de la spec ya existe en el código

- **Panel de admin y navegación base:** `AdminDashboardView` (`lib/features/admin/presentation/admin_dashboard_view.dart`) y `openAdminPage` (`lib/features/admin/presentation/admin_navigation.dart`).
- **Router dual Web / Android-iOS y guardas de admin:** `lib/core/router/app_router.dart` y `lib/core/router/redirect_logic.dart`. `_isAdminPage` y `_isAccountPage` ya protegen cualquier ruta bajo `/admin/...` en Web (RF-3). Solo falta añadir las rutas de tienda a `_webRoutes()`, `_mobileRoutes()` y `safeNext`.
- **Utilidades puras reutilizables:**
  - `formatPrice(cents)` en `lib/features/services/logic/price_list_view_logic.dart` (formato `R$ 129,90` / `R$ 1.200`).
  - `foldText(text)` en `lib/features/booking/logic/recipient.dart` (plegado sin mayúsculas ni acentos para ordenar y buscar).
  - `toSalon(DateTime)` en `lib/features/booking/logic/salon_time.dart` (hora de Curitiba `−3 h`).
- **Informe de errores y pruebas:** `ErrorReporter` (`lib/core/errors/error_reporting.dart`, `lib/data/error_reporter.dart`) y `pumpApp` / `pumpWebApp` / `pumpMobileApp` (`test/helpers/`).
- **UUID v4:** paquete `uuid` ya presente en `pubspec.yaml`.

Nada de productos de tienda, imágenes ni Firebase Storage existe todavía.

---

## 2. Arquitectura y archivos (capas `features → data → Firebase`)

Solo `lib/data/` toca Firebase (`cloud_firestore`, `firebase_storage`) y `image_picker`. Toda la lógica de negocio vive en `lib/features/shop/logic/` sin imports de Flutter ni Firebase.

### Archivos nuevos
- `storage.rules` — reglas de seguridad de Firebase Storage para `shopProducts/{productId}/{fileName}` (RF-2, RF-19, RNF-5).
- `specs/017-shop-admin/rules-check.md` — lista de casos para verificar `firestore.rules` y `storage.rules` en el simulador de Firebase (RF-2, RNF-5).
- `lib/data/models/shop_product_model.dart` — `ShopGender`, `ShopProductImage`, `ShopProductModel` (`fromMap`, `toMap`, `copyWith`) (RF-4, RF-5, RF-11, RF-22).
- `lib/data/repositories/shop_product_repository.dart` — lectura en vivo y CRUD en Firestore `shopProducts`, comprobación de código único activo y excepciones tipadas `DuplicateTagCodeException` / `ShopProductNotFoundException` (RF-2, RF-4, RF-10, RF-12, RF-16, RF-17, RF-23 a RF-26).
- `lib/data/repositories/shop_image_repository.dart` — `PendingShopImage` y subida/borrado en Firebase Storage (RF-18, RF-21, RF-25).
- `lib/data/repositories/shop_image_picker.dart` — interfaz `ShopImagePicker` (`ShopImageSource`) e implementación `DeviceShopImagePicker` con `image_picker` (RF-18).
- `lib/features/shop/logic/shop_product_rules.dart` — constantes de límites, `normalizeTagCode`, `parseShopPriceCents`, `parseShopStock`, `validateShopProductForm`, `hasDuplicateActiveTagCode`, `filterPickedImages`, `promoteCoverImage`, `removeImageAt` (RF-11 a RF-14, RF-18 a RF-20, RF-24).
- `lib/features/shop/logic/shop_catalog_logic.dart` — `ShopAvailabilityFilter`, `ShopStatusFilter`, `ShopCatalogFilter`, `ShopInventorySummary`, `summarizeActiveInventory`, `filterAndSortShopProducts`, `shopDisplayTime` (RF-4 a RF-8, RF-22).
- `lib/features/shop/providers/shop_provider.dart` — providers de repositorios, streams, filtros, resumen, `shopNetworkImageBuilderProvider` y controlador `ShopProductActions` (RF-4 a RF-26).
- `lib/features/shop/presentation/admin_shop_view.dart` — pantalla de Stock de tienda (resumen, buscador, filtros, lista, estados vacío/sin resultados/error) (RF-1, RF-4 a RF-10, RNF-1 a RNF-6).
- `lib/features/shop/presentation/admin_shop_product_detail_view.dart` — vista de detalle, galería navegable, atributos, fechas en hora del salón, diálogos de desactivar y eliminar, acción reactivar (RF-22 a RF-26, RNF-1 a RNF-6).
- `lib/features/shop/presentation/admin_shop_product_form_view.dart` — formulario crear/editar producto con gestor de hasta 5 imágenes, portada y validaciones por campo (RF-11 a RF-21, RNF-1 a RNF-6).
- `lib/features/shop/presentation/shop_widgets.dart` — `ShopNetworkImage`, `ShopImagePlaceholder`, `ShopGenderLabel` y etiquetas de estado/error reutilizables (RF-5, RF-19, RF-20, RNF-2, RNF-6).
- `test/helpers/fake_shop.dart` — `FakeShopProductRepository`, `FakeShopImageRepository`, `FakeShopImagePicker` y constructor de imagen falso para tests.

### Archivos modificados
- `pubspec.yaml` — añadir `firebase_storage: ">=14.1.0 <14.2.0"` (alineado a `firebase-ios-sdk` 13.2.0 de SPM) e `image_picker` (excepción).
- `ios/Runner/Info.plist` — añadir `NSPhotoLibraryUsageDescription` y `NSCameraUsageDescription` para `image_picker` en iOS (RF-18).
- `firebase.json` — añadir entrada `"storage": { "rules": "storage.rules" }` (excepción).
- `firestore.rules` — añadir `match /shopProducts/{productId}` con validación de rol `admin`, esquema y límites (excepción; RF-2, RNF-5).
- `docs/constitution.md` — ampliar principio 1 con `Storage` tras aprobación del autor.
- `lib/core/router/redirect_logic.dart` — añadir `/admin/shop`, `/admin/shop/new` y el patrón `/admin/shop/<id>(/edit)?` a los destinos seguros de `safeNext` (RF-3).
- `lib/core/router/app_router.dart` — añadir rutas `/admin/shop`, `/admin/shop/new`, `/admin/shop/:id` y `/admin/shop/:id/edit` en `_webRoutes()` (envueltas en `WebAccountPage`) y `_mobileRoutes()` (RF-1, RF-3, RF-22).
- `lib/features/admin/presentation/admin_dashboard_view.dart` — añadir botón **Tienda / Stock** en `_AdminHeader` usando un diseño adaptable (`Wrap` / fila secundaria en anchos estrechos) para que 5 accesos de ≥ 48 px no desborden a 320 px con texto al 200 % (RF-1, RF-27, RNF-3, RNF-4).
- `lib/l10n/app_es.arb` y `lib/l10n/app_pt.arb` (+ regenerar `lib/l10n/app_localizations*.dart` con `flutter gen-l10n`) — textos de la sección de tienda en ES y PT (RNF-1).
- `test/helpers/pump_app.dart` y `test/helpers/pump_web_app.dart` — inyectar por defecto `FakeShopProductRepository`, `FakeShopImageRepository`, `FakeShopImagePicker` y el builder de imágenes sin red.
- `docs/ESPECIFICACION.md` y `CLAUDE.md` — documentar la colección `shopProducts`, Firebase Storage y la fila de la spec 017 al cerrar.

---

## 3. Lógica pura y validaciones (`lib/features/shop/logic/`)

Sin imports de `flutter` ni de Firebase. Todas las funciones son puras y deterministas.

### `shop_product_rules.dart`
- **Constantes:**
  - `shopMaxImages = 5`
  - `shopMaxImageBytes = 5 * 1024 * 1024` (5 MB)
  - `shopMaxPriceCents = 99999999` (`R$ 999.999,99`)
  - `shopMaxStock = 99999`
  - `shopMaxNameLength = 120`, `shopMaxTagCodeLength = 40`, `shopMaxSizeLength = 20`, `shopMaxColorLength = 40`, `shopMaxCategoryLength = 60`, `shopMaxSupplierLength = 100`, `shopMaxNotesLength = 500`
  - `shopAllowedImageMimeTypes = {'image/jpeg', 'image/png', 'image/webp'}`
- `normalizeTagCode(String raw)` → `raw.trim().toLowerCase()`.
- `parseShopPriceCents(String input, {required bool allowZero})`:
  - Quita espacios; valida `^(\d+)(?:[.,](\d{1,2}))?$`.
  - Convierte a céntimos exactos (entero); rechaza `< 1` si `!allowZero`, `< 0` si `allowZero`, o `> shopMaxPriceCents`.
- `parseShopStock(String input)`:
  - `trim()`; valida `^\d+$`; rango `0..shopMaxStock`.
- `hasDuplicateActiveTagCode(String rawTagCode, Iterable<ShopProductModel> products, {String? excludeId})`:
  - `normalized = normalizeTagCode(rawTagCode)`. Devuelve `true` si algún producto de `products` tiene `isActive == true`, `id != excludeId` y `normalizeTagCode(tagCode) == normalized`.
- `validateShopProductForm(ShopProductFormInput input, {required Iterable<ShopProductModel> existingProducts, String? editingId})`:
  - Valida cada campo obligatorio (trim no vacío + longitud máxima), opcionales (si no vacíos tras trim, longitud máxima y coste válido permitiendo `0`), `priceCents > 0`, `stock` entero `0..99999`, `gender != null`, y unicidad de código si `input.isActive` (RF-11 a RF-14).
  - Devuelve `ShopProductFormResult(errors, data)` (`data != null` solo si `errors.isEmpty`).
- `filterPickedImages({required List<PendingShopImage> picked, required int currentCount})`:
  - Comprueba MIME permitido (o extensión `.jpg`/`.jpeg`/`.png`/`.webp` si el SO devuelve MIME vacío) y `bytes.length <= shopMaxImageBytes` (RF-19).
  - Acepta como máximo `max(0, shopMaxImages - currentCount)` imágenes válidas; el exceso de válidas se cuenta en `overflowCount` (RF-18).
- `promoteCoverImage<T>(List<T> images, int index)` y `removeImageAt<T>(List<T> images, int index)` (RF-20).

### `shop_catalog_logic.dart`
- `summarizeActiveInventory(Iterable<ShopProductModel> products)`:
  - Cuenta solo `p.isActive`: `activeProducts`, `totalUnits` (suma de `stock`), `outOfStockProducts` (`stock == 0`) (RF-4).
- `filterAndSortShopProducts(Iterable<ShopProductModel> products, ShopCatalogFilter filter)`:
  - Filtra por `status` (`active` → `isActive == true`; `inactive` → `isActive == false`).
  - Filtra por `gender` (si no es `null`).
  - Filtra por `availability` (`all`, `inStock` → `stock > 0`, `outOfStock` → `stock == 0`).
  - Filtra por `query`: `q = foldText(filter.query.trim())`; si `q.isNotEmpty`, exige `foldText(p.name).contains(q) || foldText(p.tagCode).contains(q)` (RF-7, RF-8).
  - Ordena por `foldText(a.name).compareTo(foldText(b.name))`, desempatando por `a.tagCodeNormalized.compareTo(b.tagCodeNormalized)` y luego `a.id.compareTo(b.id)` (RF-4).
- `shopDisplayTime(DateTime timestamp)` → `toSalon(timestamp)` (RF-22).

---

## 4. Algoritmo en pseudocódigo (guardado, reactivación y borrado seguros)

### Guardar producto (`ShopProductActions.saveProduct`, RF-12, RF-15 a RF-17, RF-21)
```text
entrada: productId (nuevo UUID si es creación), validatedData, isEditing,
         orderedItems (mezcla ordenada de ExistingImage(url, path) y NewImage(pending)),
         removedExistingPaths, existingCreatedAt, now

1. uploadedPaths = []
2. finalImages = []
3. PARA cada item en orderedItems:
     SI item es ExistingImage:
       finalImages.add(item.image)
     SI item es NewImage:
       intentar img = imageRepo.upload(productId, item.pending)
       SI falla:
         para p en uploadedPaths: intentar imageRepo.deleteByPath(p) (best-effort)
         reportar error a ErrorReporter
         devolver ShopActionResult.failed()
       uploadedPaths.add(img.path)
       finalImages.add(img)
4. product = ShopProductModel(..., images: finalImages)
5. intentar:
     SI isEditing: productRepo.update(product)
     SINO:         productRepo.create(product)
   SI captura DuplicateTagCodeException:
     limpiar uploadedPaths (best-effort)
     devolver ShopActionResult.duplicateTagCode()
   SI captura ShopProductNotFoundException:
     limpiar uploadedPaths (best-effort)
     devolver ShopActionResult.notFound()
   SI captura otro error:
     limpiar uploadedPaths (best-effort)
     reportar error a ErrorReporter
     devolver ShopActionResult.failed()
6. SI isEditing Y removedExistingPaths no está vacío:
     para p en removedExistingPaths:
       intentar imageRepo.deleteByPath(p)
       SI falla: reportar error a ErrorReporter (NO revertir el guardado; RF-21)
7. devolver ShopActionResult.ok(productId)
```

### Reactivar producto (`ShopProductActions.reactivateProduct`, RF-24, RF-26)
```text
1. intentar productRepo.setActive(id, isActive: true)
   (dentro del repositorio: lee el doc → si no existe lanza ShopProductNotFoundException;
    consulta activos con mismo tagCodeNormalized y doc.id != id → si hay, lanza DuplicateTagCodeException;
    escribe isActive = true y updatedAt = serverTimestamp())
2. mapear excepción a notFound / duplicateTagCode / failed; si OK, devolver ok(id).
```

### Eliminar producto (`ShopProductActions.deleteProduct`, RF-25, RF-26)
```text
1. intentar productRepo.delete(product.id)
   (verifica existencia → si no existe lanza ShopProductNotFoundException; borra doc)
   SI falla: devolver notFound o failed sin tocar las imágenes.
2. para img en product.images:
     intentar imageRepo.deleteByPath(img.path)
     SI falla: reportar error a ErrorReporter (el doc ya fue borrado)
3. devolver ShopActionResult.ok(product.id)
```

---

## 5. Interfaz, providers y rutas

### Rutas (`go_router`)
- `/admin/shop` → `AdminShopView`
- `/admin/shop/new` → `AdminShopProductFormView(productId: null)`
- `/admin/shop/:id` → `AdminShopProductDetailView(productId: id)`
- `/admin/shop/:id/edit` → `AdminShopProductFormView(productId: id)`

En **Web**, las 4 rutas viven dentro del `ShellRoute` envueltas en `WebAccountPage` (igual que `/admin/services/...`), usando `openAdminPage` (`go` en Web, `push` en Android/iOS). Al volver tras guardar/eliminar: en móvil `context.pop()` si `canPop()`; en Web `context.go(fallback)` (`/admin/shop` tras crear o eliminar, `/admin/shop/$id` tras editar).
En `redirect_logic.dart`, `_isAdminPage` ya redirige visitantes a `/login?next=...` y no-admins a `/` para cualquier `/admin/...`. Se añaden `/admin/shop`, `/admin/shop/new` y el regex `/admin/shop/<id>(/edit)?` a `safeNext` para que volver tras login funcione con estas direcciones (RF-3).

### Pantallas y comportamiento responsive (Web < 900 px / ≥ 900 px y Android/iOS)
1. **Acceso en `AdminDashboardView` (RF-1, RF-27):**
   - Nuevo `IconButton` (`Key('admin-open-shop')`, `Icons.storefront_outlined`, `tooltip: l10n.adminShopTitle`).
   - La fila superior de `_AdminHeader` agrupa los 5 iconos de sección (Tienda, Cierres, Servicios, Clientas, Horarios) en un `Wrap` adaptable (si el ancho es reducido o con texto al 200 %, bajan ordenadamente debajo del título sin desbordar en 320 px, RNF-4).
2. **`AdminShopView` (RF-4 a RF-10):**
   - Cabecera/AppBar con título `adminShopTitle` y botón `adminShopAddAction` (`Key('shop-add-product')`, ≥ 48 px).
   - Tarjeta de resumen de inventario activo (`Key('shop-summary')`): 3 métricas (`activeProducts`, `totalUnits`, `outOfStockProducts`) en `Wrap` para escalar al 200 %.
   - Buscador (`TextField` con `Key('shop-search-field')` y botón limpiar `Key('shop-search-clear')`).
   - Filtros en `Wrap`: selector de estado (`Activos` / `Desactivados`), sexo (`Todos` / `Femenino` / `Masculino` / `Unisex`) y disponibilidad (`Todos` / `En stock` / `Agotados`), cada chip/botón con mínimo 48 px de altura táctil.
   - Lista de tarjetas (`Key('shop-product-<id>')`): miniatura de portada (`ShopNetworkImage` o marcador sin foto), nombre, código de etiqueta, talla, color, sexo, categoría, precio `formatPrice(priceCents)` y stock (o chip "Agotado" con contraste AA si `stock == 0`, y chip "Desactivado" si `!isActive`). Cada tarjeta envuelta en `Semantics(container: true)` con frase descriptiva.
   - Estados: carga, error con `adminShopLoadError` y botón `adminShopRetry` (`Key('shop-retry')`), vacío sin productos con botón para crear el primero (`Key('shop-empty-add')`, en vista de activos), y sin resultados de filtro con botón `adminShopClearFilters` (`Key('shop-clear-filters')`).
3. **`AdminShopProductDetailView` (RF-22 a RF-26):**
   - Galería de imágenes con vista principal, indicador `N / M` y botones anterior/siguiente (`Key('shop-gallery-prev')`, `Key('shop-gallery-next')`) si hay > 1 imagen; marcador si 0 imágenes.
   - Todos los atributos (precio de venta, stock + marca "Agotado", código de etiqueta, talla, color, sexo, categoría; y precio de costo, proveedor y notas si existen) más fechas de creación y actualización formateadas con `toSalon(...)`.
   - Acciones (`Wrap` de botones ≥ 48 px): **Editar** (`Key('shop-detail-edit')`), **Desactivar** (`Key('shop-detail-deactivate')`) o **Reactivar** (`Key('shop-detail-reactivate')`), y **Eliminar** (`Key('shop-detail-delete')`).
   - Diálogo de desactivar (`Key('shop-deactivate-dialog')`): muestra nombre y código, explica que dejará de aparecer en activos y puede reactivarse; botones confirmar (`Key('shop-deactivate-confirm')`) y cancelar (`Key('shop-dialog-cancel')`).
   - Diálogo de eliminar (`Key('shop-delete-dialog')`): muestra nombre y código, advierte que borra permanentemente el producto y sus imágenes; botones confirmar (`Key('shop-delete-confirm')`) y cancelar (`Key('shop-dialog-cancel')`).
   - Mientras corre una acción, deshabilita los botones de acción y muestra indicador de progreso; muestra `SnackBar` accesible en éxito o error (con mensaje específico si reactivar falla por código duplicado o si el producto ya no existe).
4. **`AdminShopProductFormView` (RF-11 a RF-21):**
   - Campos en `SingleChildScrollView` + `Column`: nombre, código de etiqueta, categoría, talla, color, selector de sexo (`Femenino`, `Masculino`, `Unisex`), precio de venta (`R$`), cantidad en stock, precio de costo opcional (`R$`), proveedor opcional y notas opcionales. Todos con `errorText` individual (con `errorStyle` en `brand.danger`).
   - Sección **Imágenes (N / 5)**:
     - Botón añadir foto (`Key('shop-form-add-image')`): deshabilitado cuando hay 5 imágenes, acompañado de aviso `adminShopImagesLimitReached`. En móvil abre opciones Galería (`Key('shop-pick-gallery')`) / Cámara (`Key('shop-pick-camera')`); en Web llama directamente a `pickFromGallery(limit: remaining)`.
     - Lista/cuadrícula de vistas previas (`Key('shop-form-image-<i>')`): la posición 0 muestra etiqueta `adminShopCoverBadge` ("Portada"); las posiciones `> 0` muestran botón "Hacer portada" (`Key('shop-form-make-cover-<i>')`); todas muestran botón quitar (`Key('shop-form-remove-image-<i>')`).
   - Botón Guardar (`Key('shop-form-save')`): deshabilitado con `CircularProgressIndicator` mientras guarda. En error mantiene los valores del formulario y muestra aviso legible (o error en el campo código si `duplicateTagCode`).

---

## 6. Datos en Firestore y Storage (Excepción — requiere aprobación del autor)

### Nueva colección `shopProducts/{id}`
Compatible al 100 % con los documentos existentes (no toca ninguna colección anterior).

| Campo | Tipo Firestore | Regla |
| --- | --- | --- |
| `name` | `string` | 1..120 |
| `tagCode` | `string` | 1..40 |
| `tagCodeNormalized` | `string` | 1..40 (igual a `tagCode` en minúsculas sin espacios externos) |
| `priceCents` | `int` | 1..99999999 |
| `costCents` | `int` o `null` | opcional; si existe, 0..99999999 |
| `size` | `string` | 1..20 |
| `color` | `string` | 1..40 |
| `gender` | `string` | `'female'` \| `'male'` \| `'unisex'` |
| `category` | `string` | 1..60 |
| `stock` | `int` | 0..99999 |
| `supplier` | `string` o `null` | opcional; si existe, 1..100 |
| `notes` | `string` o `null` | opcional; si existe, 1..500 |
| `images` | `list<map>` | 0..5 elementos `{url: string, path: string}` |
| `isActive` | `bool` | `true` / `false` |
| `createdAt` | `timestamp` | `request.time` al crear; inmutable al editar |
| `updatedAt` | `timestamp` | `request.time` en cada escritura |

### `firestore.rules` (adición)
- Helper `validShopProductData()` validando exactamente las claves permitidas, tipos, rangos y longitudes anteriores.
- `match /shopProducts/{productId}`:
  - `allow get, list: if isAdmin();`
  - `allow create: if isAdmin() && validShopProductData() && request.resource.data.createdAt == request.time && request.resource.data.updatedAt == request.time;`
  - `allow update: if isAdmin() && validShopProductData() && request.resource.data.createdAt == resource.data.createdAt && request.resource.data.updatedAt == request.time;`
  - `allow delete: if isAdmin();`

### Índices (`firestore.indexes.json`)
- No se requieren índices compuestos nuevos: la consulta de unicidad usa dos filtros de igualdad (`isActive == true` y `tagCodeNormalized == ...`) sin `orderBy`, que Firestore resuelve automáticamente con los índices de campo único.

### `storage.rules` (nuevo, registrado en `firebase.json`)
```text
rules_version = '2';
service firebase.storage {
  match /b/{bucket}/o {
    function isAdmin() {
      return request.auth != null
        && firestore.get(/databases/(default)/documents/users/$(request.auth.uid)).data.role == 'admin';
    }

    match /shopProducts/{productId}/{fileName} {
      allow read: if isAdmin();
      allow write: if isAdmin()
        && request.resource != null
        && request.resource.size <= 5 * 1024 * 1024
        && request.resource.contentType in ['image/jpeg', 'image/png', 'image/webp'];
      allow delete: if isAdmin();
    }

    match /{allPaths=**} {
      allow read, write: if false;
    }
  }
}
```

### Cloud Functions
- Esta spec (017) **no añade ni modifica Cloud Functions** (ni Dart/TS compartidos). *(En la spec 018 se evaluará si las transacciones de facturas + stock se ejecutan en transacción desde app o en Cloud Function.)*

---

## 7. Textos nuevos en `.arb` (ES y PT, RNF-1)

Se añaden al final de `lib/l10n/app_es.arb` y `lib/l10n/app_pt.arb` como texto (nunca con `json.dump`), seguidos de `flutter gen-l10n`.

| Clave | Español (`app_es.arb`) | Portugués (`app_pt.arb`) |
| --- | --- | --- |
| `adminShopTitle` | `Stock de tienda` | `Estoque da loja` |
| `adminShopAddAction` | `Nuevo producto` | `Novo produto` |
| `adminShopSummaryProducts` | `{count, plural, =1{1 producto} other{{count} productos}}` | `{count, plural, =1{1 produto} other{{count} produtos}}` |
| `adminShopSummaryUnits` | `{count, plural, =1{1 unidad} other{{count} unidades}}` | `{count, plural, =1{1 unidade} other{{count} unidades}}` |
| `adminShopSummaryOutOfStock` | `{count, plural, =1{1 agotado} other{{count} agotados}}` | `{count, plural, =1{1 esgotado} other{{count} esgotados}}` |
| `adminShopSearchHint` | `Buscar por nombre o código de etiqueta` | `Buscar por nome ou código da etiqueta` |
| `adminShopSearchClear` | `Limpiar búsqueda` | `Limpar busca` |
| `adminShopStatusActive` | `Activos` | `Ativos` |
| `adminShopStatusInactive` | `Desactivados` | `Desativados` |
| `adminShopFilterGenderAll` | `Todos` | `Todos` |
| `adminShopGenderFemale` | `Femenino` | `Feminino` |
| `adminShopGenderMale` | `Masculino` | `Masculino` |
| `adminShopGenderUnisex` | `Unisex` | `Unissex` |
| `adminShopAvailabilityAll` | `Todo el stock` | `Todo o estoque` |
| `adminShopAvailabilityInStock` | `En stock` | `Em estoque` |
| `adminShopAvailabilityOutOfStock` | `Agotados` | `Esgotados` |
| `adminShopOutOfStockBadge` | `Agotado` | `Esgotado` |
| `adminShopInactiveBadge` | `Desactivado` | `Desativado` |
| `adminShopStockUnits` | `Stock: {count}` | `Estoque: {count}` |
| `adminShopEmptyActive` | `Aún no hay productos en el stock.` | `Ainda não há produtos no estoque.` |
| `adminShopEmptyInactive` | `No hay productos desactivados.` | `Não há produtos desativados.` |
| `adminShopEmptyAddAction` | `Añadir primer producto` | `Adicionar primeiro produto` |
| `adminShopNoResults` | `Ningún producto coincide con tu búsqueda o filtros.` | `Nenhum produto corresponde à busca ou aos filtros.` |
| `adminShopClearFilters` | `Limpiar filtros` | `Limpar filtros` |
| `adminShopLoadError` | `No se pudo cargar el stock. Inténtalo de nuevo.` | `Não foi possível carregar o estoque. Tente novamente.` |
| `adminShopRetry` | `Reintentar` | `Tentar novamente` |
| `adminShopFormCreateTitle` | `Nuevo producto` | `Novo produto` |
| `adminShopFormEditTitle` | `Editar producto` | `Editar produto` |
| `adminShopFieldName` | `Nombre` | `Nome` |
| `adminShopFieldTagCode` | `Código de etiqueta` | `Código da etiqueta` |
| `adminShopFieldCategory` | `Categoría` | `Categoria` |
| `adminShopFieldSize` | `Talla` | `Tamanho` |
| `adminShopFieldColor` | `Color` | `Cor` |
| `adminShopFieldGender` | `Sexo` | `Gênero` |
| `adminShopFieldPrice` | `Precio de venta (R$)` | `Preço de venda (R$)` |
| `adminShopFieldCost` | `Precio de costo (R$, opcional)` | `Preço de custo (R$, opcional)` |
| `adminShopFieldStock` | `Cantidad en stock` | `Quantidade em estoque` |
| `adminShopFieldSupplier` | `Proveedor (opcional)` | `Fornecedor (opcional)` |
| `adminShopFieldNotes` | `Notas (opcional)` | `Observações (opcional)` |
| `adminShopErrorRequired` | `Este campo es obligatorio.` | `Este campo é obrigatório.` |
| `adminShopErrorTooLong` | `Como mucho {max} caracteres.` | `No máximo {max} caracteres.` |
| `adminShopErrorInvalidPrice` | `Escribe un precio mayor que 0 (ej. 89,90).` | `Informe um preço maior que 0 (ex.: 89,90).` |
| `adminShopErrorInvalidCost` | `Escribe un costo válido (0 o más).` | `Informe um custo válido (0 ou mais).` |
| `adminShopErrorInvalidStock` | `Escribe un número entero entre 0 y 99.999.` | `Informe um número inteiro entre 0 e 99.999.` |
| `adminShopErrorDuplicateTagCode` | `Este código de etiqueta ya está en uso por otro producto activo.` | `Este código da etiqueta já está em uso por outro produto ativo.` |
| `adminShopImagesTitle` | `Imágenes ({count}/{max})` | `Imagens ({count}/{max})` |
| `adminShopAddImage` | `Añadir foto` | `Adicionar foto` |
| `adminShopPickGallery` | `Elegir de la galería` | `Escolher da galeria` |
| `adminShopPickCamera` | `Tomar foto` | `Tirar foto` |
| `adminShopImagesLimitReached` | `Máximo de 5 imágenes alcanzado.` | `Máximo de 5 imagens atingido.` |
| `adminShopImagesOverflow` | `Solo se añadieron las imágenes que cabían hasta el máximo de 5.` | `Foram adicionadas apenas as imagens que cabiam até o máximo de 5.` |
| `adminShopImageInvalidFormat` | `Formato no admitido. Usa JPG, PNG o WebP.` | `Formato não suportado. Use JPG, PNG ou WebP.` |
| `adminShopImageTooLarge` | `La imagen supera el máximo de 5 MB.` | `A imagem ultrapassa o limite de 5 MB.` |
| `adminShopCoverBadge` | `Portada` | `Capa` |
| `adminShopMakeCover` | `Usar como portada` | `Usar como capa` |
| `adminShopRemoveImage` | `Quitar imagen` | `Remover imagem` |
| `adminShopSaveAction` | `Guardar producto` | `Salvar produto` |
| `adminShopCreated` | `Producto creado.` | `Produto criado.` |
| `adminShopUpdated` | `Producto actualizado.` | `Produto atualizado.` |
| `adminShopSaveError` | `No se pudo guardar el producto. Inténtalo de nuevo.` | `Não foi possível salvar o produto. Tente novamente.` |
| `adminShopNotFound` | `Este producto ya no existe.` | `Este produto não existe mais.` |
| `adminShopDetailTitle` | `Detalle del producto` | `Detalhes do produto` |
| `adminShopDetailEdit` | `Editar` | `Editar` |
| `adminShopDetailDeactivate` | `Desactivar` | `Desativar` |
| `adminShopDetailReactivate` | `Reactivar` | `Reativar` |
| `adminShopDetailDelete` | `Eliminar` | `Excluir` |
| `adminShopDetailCreatedAt` | `Creado el {date}` | `Criado em {date}` |
| `adminShopDetailUpdatedAt` | `Actualizado el {date}` | `Atualizado em {date}` |
| `adminShopGalleryPrev` | `Imagen anterior` | `Imagem anterior` |
| `adminShopGalleryNext` | `Imagen siguiente` | `Próxima imagem` |
| `adminShopDeactivateTitle` | `¿Desactivar producto?` | `Desativar produto?` |
| `adminShopDeactivateBody` | `{name} ({code}) dejará de aparecer en el stock activo. Podrás reactivarlo más adelante.` | `{name} ({code}) deixará de aparecer no estoque ativo. Você poderá reativá-lo depois.` |
| `adminShopDeactivateConfirm` | `Sí, desactivar` | `Sim, desativar` |
| `adminShopDeleteTitle` | `¿Eliminar producto?` | `Excluir produto?` |
| `adminShopDeleteBody` | `{name} ({code}) y sus imágenes se eliminarán permanentemente. Esta acción no se puede deshacer.` | `{name} ({code}) e suas imagens serão excluídos permanentemente. Esta ação não pode ser desfeita.` |
| `adminShopDeleteConfirm` | `Sí, eliminar` | `Sim, excluir` |
| `adminShopDeactivated` | `Producto desactivado.` | `Produto desativado.` |
| `adminShopReactivated` | `Producto reactivado.` | `Produto reativado.` |
| `adminShopReactivateConflict` | `Ya existe un producto activo con este código de etiqueta. Edita el código antes de reactivarlo.` | `Já existe um produto ativo com este código da etiqueta. Edite o código antes de reativá-lo.` |
| `adminShopDeleted` | `Producto eliminado.` | `Produto excluído.` |
| `adminShopActionError` | `No se pudo completar la acción. Inténtalo de nuevo.` | `Não foi possível concluir a ação. Tente novamente.` |
| `adminShopNoImageLabel` | `Sin foto` | `Sem foto` |

---

## 8. Decisiones técnicas (y alternativas descartadas)

- **D-1. Almacenamiento de imágenes: Firebase Storage frente a Amazon S3 (Excepción).**
  - *Decisión propuesta:* **Firebase Storage** (`firebase_storage` + `storage.rules`), ampliando el principio 1 de la constitución con `Storage`.
  - *Por qué:* el proyecto ya está en Firebase (plan Blaze, `shaddai-68df1`, `southamerica-east1`); Storage comparte autenticación y permite validar el rol `admin` directamente contra Firestore en `storage.rules` sin Cloud Functions intermedias, sin cuenta AWS, sin llaves IAM en Secret Manager ni cliente HTTP extra; el tramo gratuito (5 GB almacenados, 1 GB/día de descarga) cubre con holgura el inventario interno de una sola admin.
  - *Alternativa descartada:* Amazon S3 / Cloudflare R2 (exige backend adicional en Cloud Functions para URLs prefirmadas y borrado, credenciales AWS, bucket + CORS + IAM y nueva dependencia HTTP). Si el autor prefiere S3 de todos modos, se adapta el plan antes de crear tareas.
- **D-2. Selector de imágenes: `image_picker` (Excepción).**
  - *Decisión propuesta:* `image_picker` (paquete oficial Flutter) envuelto en la interfaz `ShopImagePicker` en `lib/data/repositories/shop_image_picker.dart`.
  - *Por qué:* funciona en Android, iOS (galería y cámara) y Web (selector de archivos), sin permisos complejos extra y fácilmente sustituible por `FakeShopImagePicker` en tests.
  - *Alternativa descartada:* `file_picker` (no ofrece cámara nativa directa en Android/iOS).
- **D-3. Precios en céntimos (`int`).**
  - *Decisión:* almacenar `priceCents` y `costCents` como enteros en céntimos y reutilizar `formatPrice`, exactamente igual que `priceList` y `deposit` (spec 004 y 014). Evita errores de coma flotante.
- **D-4. Unicidad de código de etiqueta entre productos activos.**
  - *Decisión:* guardar `tagCodeNormalized = tagCode.trim().toLowerCase()` junto a `tagCode`. La comprobación se hace primero en la validación pura (feedback inmediato) y de nuevo en el repositorio antes de escribir en Firestore (protege ante cambios concurrentes). Solo se compara entre `isActive == true`, permitiendo reutilizar el código de un producto desactivado y detectando conflictos al reactivarlo (RF-12, RF-24).
- **D-5. Imágenes como `{url, path}` dentro del documento del producto.**
  - *Decisión:* guardar la lista ordenada de objetos `{url, path}` (0..5) en el propio documento `shopProducts/{id}`: el índice 0 es siempre la portada.
  - *Por qué:* lectura en un único snapshot sin subcolecciones ni llamadas extra a `getDownloadURL`, y `path` permite borrar el archivo exacto en Storage al quitarlo o al eliminar el producto (RF-20, RF-21, RF-25).
- **D-6. Builder inyectable de imágenes de red (`shopNetworkImageBuilderProvider`).**
  - *Decisión:* encapsular `Image.network` tras un provider ligero para que los tests de pantalla y aceptación puedan renderizar productos con URLs sin fallar por HTTP real bloqueado en `TestWidgetsFlutterBinding`, y a la vez probar el fallback de error.
- **D-7. Cabecera de `AdminDashboardView` adaptable en 320 px al 200 %.**
  - *Decisión:* mover o envolver los 5 botones de sección del panel de admin en un `Wrap` cuando el espacio horizontal no alcance para convivir con el título en la misma línea, manteniendo las teclas/tooltips actuales y sin romper tests de specs anteriores (RF-1, RF-27, RNF-4).

---

## 9. Interfaces para los tests (contrato para QA)

> Todo lo que los tests de aceptación (`test/acceptance/017-shop-admin/`) pueden importar y usar. QA no lee `lib/`.

### 9.1 Modelos (`package:shaddai/data/models/shop_product_model.dart`)
```dart
enum ShopGender {
  female,
  male,
  unisex;

  static ShopGender? fromWire(Object? value);
}

class ShopProductImage {
  const ShopProductImage({required this.url, required this.path});
  final String url;
  final String path;

  factory ShopProductImage.fromMap(Map<String, dynamic> map);
  Map<String, dynamic> toMap();
}

class ShopProductModel {
  const ShopProductModel({
    required this.id,
    required this.name,
    required this.tagCode,
    required this.priceCents,
    this.costCents,
    required this.size,
    required this.color,
    required this.gender,
    required this.category,
    required this.stock,
    this.supplier,
    this.notes,
    this.images = const [],
    this.isActive = true,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String tagCode;
  final int priceCents;
  final int? costCents;
  final String size;
  final String color;
  final ShopGender gender;
  final String category;
  final int stock;
  final String? supplier;
  final String? notes;
  final List<ShopProductImage> images;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get tagCodeNormalized;
  String? get coverUrl;
  bool get isOutOfStock;

  factory ShopProductModel.fromMap(String id, Map<String, dynamic> map);
  Map<String, dynamic> toMap();
  ShopProductModel copyWith({
    String? name,
    String? tagCode,
    int? priceCents,
    int? Function()? costCents,
    String? size,
    String? color,
    ShopGender? gender,
    String? category,
    int? stock,
    String? Function()? supplier,
    String? Function()? notes,
    List<ShopProductImage>? images,
    bool? isActive,
    DateTime? createdAt,
    DateTime? updatedAt,
  });
}
```

### 9.2 Repositorios y excepciones
- `package:shaddai/data/repositories/shop_product_repository.dart`:
  ```dart
  class DuplicateTagCodeException implements Exception {
    const DuplicateTagCodeException();
  }

  class ShopProductNotFoundException implements Exception {
    const ShopProductNotFoundException();
  }

  class ShopProductRepository {
    Stream<List<ShopProductModel>> watchAll();
    Stream<ShopProductModel?> watchById(String id);
    Future<ShopProductModel?> fetchById(String id);
    Future<bool> hasActiveTagCode(String normalizedTagCode, {String? excludeId});
    Future<void> create(ShopProductModel product);
    Future<void> update(ShopProductModel product);
    Future<void> setActive(String id, {required bool isActive});
    Future<void> delete(String id);
  }
  ```
- `package:shaddai/data/repositories/shop_image_repository.dart`:
  ```dart
  class PendingShopImage {
    const PendingShopImage({
      required this.fileName,
      required this.mimeType,
      required this.bytes,
    });
    final String fileName;
    final String mimeType;
    final Uint8List bytes;
  }

  class ShopImageRepository {
    Future<ShopProductImage> upload({
      required String productId,
      required PendingShopImage image,
    });
    Future<void> deleteByPath(String path);
  }
  ```
- `package:shaddai/data/repositories/shop_image_picker.dart`:
  ```dart
  enum ShopImageSource { gallery, camera }

  abstract class ShopImagePicker {
    Future<List<PendingShopImage>> pickFromGallery({required int limit});
    Future<PendingShopImage?> pickFromCamera();
  }
  ```

### 9.3 Lógica pura
- `package:shaddai/features/shop/logic/shop_product_rules.dart`:
  ```dart
  const int shopMaxImages = 5;
  const int shopMaxImageBytes = 5 * 1024 * 1024;
  const int shopMaxPriceCents = 99999999;
  const int shopMaxStock = 99999;
  const int shopMaxNameLength = 120;
  const int shopMaxTagCodeLength = 40;
  const int shopMaxSizeLength = 20;
  const int shopMaxColorLength = 40;
  const int shopMaxCategoryLength = 60;
  const int shopMaxSupplierLength = 100;
  const int shopMaxNotesLength = 500;

  String normalizeTagCode(String raw);
  int? parseShopPriceCents(String input, {required bool allowZero});
  int? parseShopStock(String input);
  bool hasDuplicateActiveTagCode(
    String rawTagCode,
    Iterable<ShopProductModel> products, {
    String? excludeId,
  });

  enum ShopProductField {
    name, tagCode, price, cost, size, color, gender, category, stock, supplier, notes,
  }

  enum ShopFieldError {
    required, invalidPrice, invalidCost, invalidStock, tooLong, duplicateTagCode,
  }

  class ShopProductFormInput {
    const ShopProductFormInput({
      required this.name,
      required this.tagCode,
      required this.price,
      this.cost = '',
      required this.size,
      required this.color,
      required this.gender,
      required this.category,
      required this.stock,
      this.supplier = '',
      this.notes = '',
      this.isActive = true,
    });
    // campos públicos con el mismo nombre
  }

  class ValidatedShopProductData {
    const ValidatedShopProductData({
      required this.name,
      required this.tagCode,
      required this.priceCents,
      this.costCents,
      required this.size,
      required this.color,
      required this.gender,
      required this.category,
      required this.stock,
      this.supplier,
      this.notes,
      required this.isActive,
    });
    // campos públicos con el mismo nombre
  }

  class ShopProductFormResult {
    const ShopProductFormResult({required this.errors, this.data});
    final Map<ShopProductField, ShopFieldError> errors;
    final ValidatedShopProductData? data;
    bool get isValid;
  }

  ShopProductFormResult validateShopProductForm(
    ShopProductFormInput input, {
    required Iterable<ShopProductModel> existingProducts,
    String? editingId,
  });

  enum ShopImageRejection { invalidFormat, tooLarge }

  class ShopImageSelectionResult {
    const ShopImageSelectionResult({
      required this.accepted,
      required this.rejections,
      required this.overflowCount,
    });
    final List<PendingShopImage> accepted;
    final List<ShopImageRejection> rejections;
    final int overflowCount;
  }

  ShopImageSelectionResult filterPickedImages({
    required List<PendingShopImage> picked,
    required int currentCount,
  });

  List<T> promoteCoverImage<T>(List<T> images, int index);
  List<T> removeImageAt<T>(List<T> images, int index);
  ```
- `package:shaddai/features/shop/logic/shop_catalog_logic.dart`:
  ```dart
  enum ShopAvailabilityFilter { all, inStock, outOfStock }
  enum ShopStatusFilter { active, inactive }

  class ShopCatalogFilter {
    const ShopCatalogFilter({
      this.query = '',
      this.gender,
      this.availability = ShopAvailabilityFilter.all,
      this.status = ShopStatusFilter.active,
    });
    final String query;
    final ShopGender? gender;
    final ShopAvailabilityFilter availability;
    final ShopStatusFilter status;
    bool get hasActiveFilters;
    ShopCatalogFilter copyWith({
      String? query,
      ShopGender? Function()? gender,
      ShopAvailabilityFilter? availability,
      ShopStatusFilter? status,
    });
  }

  class ShopInventorySummary {
    const ShopInventorySummary({
      required this.activeProducts,
      required this.totalUnits,
      required this.outOfStockProducts,
    });
    final int activeProducts;
    final int totalUnits;
    final int outOfStockProducts;
  }

  ShopInventorySummary summarizeActiveInventory(
    Iterable<ShopProductModel> products,
  );

  List<ShopProductModel> filterAndSortShopProducts(
    Iterable<ShopProductModel> products,
    ShopCatalogFilter filter,
  );

  DateTime shopDisplayTime(DateTime timestamp);
  ```

### 9.4 Providers (`package:shaddai/features/shop/providers/shop_provider.dart`)
- `shopProductRepositoryProvider` (`Provider<ShopProductRepository>`)
- `shopImageRepositoryProvider` (`Provider<ShopImageRepository>`)
- `shopImagePickerProvider` (`Provider<ShopImagePicker>`)
- `shopNetworkImageBuilderProvider` (`Provider<Widget Function(BuildContext context, String url, {BoxFit fit})>`)
- `shopProductsStreamProvider` (`StreamProvider<List<ShopProductModel>>`)
- `shopProductByIdProvider` (`StreamProvider.family<ShopProductModel?, String>`)
- `shopCatalogFilterProvider` (`NotifierProvider<ShopCatalogFilterController, ShopCatalogFilter>`)
- `shopInventorySummaryProvider` (`Provider<ShopInventorySummary>`)
- `filteredShopProductsProvider` (`Provider<AsyncValue<List<ShopProductModel>>>`)
- `shopProductActionsProvider` (`Provider<ShopProductActions>`)

### 9.5 Rutas y `Key` de widgets
- **Rutas:** `/admin/shop`, `/admin/shop/new`, `/admin/shop/:id`, `/admin/shop/:id/edit`.
- **Keys:**
  - Acceso en panel de admin: `ValueKey('admin-open-shop')`
  - Lista de stock: `ValueKey('shop-summary')`, `ValueKey('shop-add-product')`, `ValueKey('shop-search-field')`, `ValueKey('shop-search-clear')`, `ValueKey('shop-filter-status-active')`, `ValueKey('shop-filter-status-inactive')`, `ValueKey('shop-filter-gender-all')`, `ValueKey('shop-filter-gender-female')`, `ValueKey('shop-filter-gender-male')`, `ValueKey('shop-filter-gender-unisex')`, `ValueKey('shop-filter-availability-all')`, `ValueKey('shop-filter-availability-inStock')`, `ValueKey('shop-filter-availability-outOfStock')`, `ValueKey('shop-product-<id>')`, `ValueKey('shop-empty-add')`, `ValueKey('shop-clear-filters')`, `ValueKey('shop-retry')`
  - Detalle: `ValueKey('shop-gallery-prev')`, `ValueKey('shop-gallery-next')`, `ValueKey('shop-detail-edit')`, `ValueKey('shop-detail-deactivate')`, `ValueKey('shop-detail-reactivate')`, `ValueKey('shop-detail-delete')`, `ValueKey('shop-deactivate-dialog')`, `ValueKey('shop-deactivate-confirm')`, `ValueKey('shop-delete-dialog')`, `ValueKey('shop-delete-confirm')`, `ValueKey('shop-dialog-cancel')`
  - Formulario: `ValueKey('shop-field-name')`, `ValueKey('shop-field-tagCode')`, `ValueKey('shop-field-category')`, `ValueKey('shop-field-size')`, `ValueKey('shop-field-color')`, `ValueKey('shop-field-gender-female')`, `ValueKey('shop-field-gender-male')`, `ValueKey('shop-field-gender-unisex')`, `ValueKey('shop-field-price')`, `ValueKey('shop-field-stock')`, `ValueKey('shop-field-cost')`, `ValueKey('shop-field-supplier')`, `ValueKey('shop-field-notes')`, `ValueKey('shop-form-add-image')`, `ValueKey('shop-pick-gallery')`, `ValueKey('shop-pick-camera')`, `ValueKey('shop-form-image-<i>')`, `ValueKey('shop-form-make-cover-<i>')`, `ValueKey('shop-form-remove-image-<i>')`, `ValueKey('shop-form-save')`

### 9.6 Helpers y Fakes (`test/helpers/fake_shop.dart`, `pump_app.dart`, `pump_web_app.dart`)
```dart
class FakeShopProductRepository extends ShopProductRepository {
  FakeShopProductRepository({List<ShopProductModel>? initial});

  List<ShopProductModel> get currentProducts;
  Object? loadError;
  Object? saveError;
  Object? setActiveError;
  Object? deleteError;
  Completer<void>? saveCompleter;
  Completer<void>? actionCompleter;

  void emit(List<ShopProductModel> products);
  void emitError(Object error);
}

class FakeShopImageRepository extends ShopImageRepository {
  final List<({String productId, PendingShopImage image, ShopProductImage result})> uploaded;
  final List<String> deletedPaths;
  Object? uploadError;
  int? failUploadAtIndex; // falla en la subida N-ésima (0-based)
  Object? deleteError;
  Completer<void>? uploadCompleter;
}

class FakeShopImagePicker implements ShopImagePicker {
  FakeShopImagePicker({this.galleryResult = const [], this.cameraResult});
  List<PendingShopImage> galleryResult;
  PendingShopImage? cameraResult;
}
```
`pumpApp`, `pumpWebApp` y `pumpMobileApp` aceptan además los parámetros opcionales `ShopProductRepository? shopProductRepository`, `ShopImageRepository? shopImageRepository` y `ShopImagePicker? shopImagePicker`.

---

## 10. Estrategia de tests

- **Tests de aceptación (`test/acceptance/017-shop-admin/`):** escritos por QA antes del código (después de crear solo los stubs/fakes base si hace falta, o tras T1 de modelos/fakes), cubriendo CA-1 a CA-22 con `FakeShopProductRepository`, `FakeShopImageRepository` y `FakeShopImagePicker`.
  - `shop_access_and_catalog_test.dart`: CA-1 a CA-8, CA-21 (acceso Web y móvil, redirección no-admin/visitante, resumen, orden, búsqueda, filtros combinados, vacío, sin resultados, error con reintentar, actualización en vivo).
  - `shop_product_form_and_images_test.dart`: CA-9 a CA-16 (crear con opcionales y stock 0, duplicado normalizado, edición sin conflicto propio, validaciones por campo y decimales, estado en curso y error sin perder formulario, hasta 5 fotos, límite/exceso, formato/tamaño, portada, limpieza al quitar fotos y al fallar guardado).
  - `shop_product_detail_and_lifecycle_test.dart`: CA-17 a CA-20 (detalle con galería y fechas en hora del salón, desactivar con confirmación y cancelación, reactivar libre y con conflicto, eliminar producto e imágenes con confirmación y cancelación, producto inexistente).
  - `shop_accessibility_and_l10n_test.dart`: CA-22 (ES/PT, tema claro/oscuro, contraste WCAG AA, área táctil ≥ 48 px, texto al 200 % en 320 px, Web < 900 px y ≥ 900 px).
- **Tests unitarios y de widget de cada tarea (`test/` replicando `lib/`):**
  - `test/data/models/shop_product_model_test.dart`
  - `test/features/shop/logic/shop_product_rules_test.dart`
  - `test/features/shop/logic/shop_catalog_logic_test.dart`
  - `test/features/shop/providers/shop_provider_test.dart`
  - `test/core/router/redirect_logic_test.dart` (ampliado con rutas `/admin/shop...`)
  - `test/features/shop/presentation/admin_shop_view_test.dart`, `admin_shop_product_detail_view_test.dart`, `admin_shop_product_form_view_test.dart`
- **Sin Firebase real:** nunca se instancia `FirebaseFirestore.instance` ni `FirebaseStorage.instance` en los tests.

---

## 11. Pasos manuales para el autor (al finalizar la implementación)

1. **Consola de Firebase (`shaddai-68df1`):** activar **Firebase Storage** en la región `southamerica-east1` (si aún no está habilitado).
2. **Simulador de reglas:** ejecutar los casos de `specs/017-shop-admin/rules-check.md` tanto para `firestore.rules` (`shopProducts`) como para `storage.rules` (`shopProducts/{id}/{file}`).
3. **Compilación iOS SPM:** comprobar `flutter build ios --simulator --debug` tras añadir `firebase_storage` e `image_picker` (por la alineación de `firebase-ios-sdk` en Swift Package Manager).
4. **Orden de despliegue (manual por el autor):**
   1. Desplegar reglas (`firebase deploy --only firestore:rules,storage`).
   2. Compilar y subir la app (Web en Hostinger, Android/iOS).
5. **Recorrido manual:** en Web (`flutter run -d chrome --web-port 5050`, ancho < 900 px y ≥ 900 px) y en Android/iOS (`flutter run`), en claro/oscuro y ES/PT: crear producto con fotos reales (galería/cámara en móvil y archivos en Web), cambiar portada, buscar/filtrar, editar quitando una foto, desactivar/reactivar (incluyendo conflicto de código) y eliminar confirmando que las imágenes se borran en la consola de Storage.
