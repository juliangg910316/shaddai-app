# Tareas — Spec 017: Stock de tienda en el panel de admin

Estado: listo

> **Orden y paralelismo:** T1 crea los fakes y helpers en `test/helpers/` y debe ejecutarse **antes** de lanzar a QA para los tests de aceptación (skill `sdd`). T1 toca `pubspec.yaml`, `firestore.rules` y `test/helpers/`; T4 toca `app_es.arb`/`app_pt.arb`; T5 toca `app_router.dart` y `redirect_logic.dart`. Se ejecutan en orden de dependencia (T6, T7 y T8 no comparten archivos entre sí una vez hecha T5, aunque en este worktree se implementan en orden para evitar conflictos).

- [x] **T1. Dependencias, modelos, repositorios, reglas y fakes de test (preparación para QA).** RF-2, RF-11, RF-18, RF-25, RNF-5
  - Añade `firebase_storage: ">=14.1.0 <14.2.0"` (alineado a `firebase-ios-sdk` 13.2.0 de `firebase_core` 5.2.0 / `cloud_firestore` 7.2.0) e `image_picker` en `pubspec.yaml`, añade `NSPhotoLibraryUsageDescription` y `NSCameraUsageDescription` en `ios/Runner/Info.plist` y ejecuta `flutter pub get`.
  - Crea `lib/data/models/shop_product_model.dart`, `lib/data/repositories/shop_product_repository.dart`, `lib/data/repositories/shop_image_repository.dart` y `lib/data/repositories/shop_image_picker.dart`, más los providers de repositorio/imagen base en `lib/features/shop/providers/shop_provider.dart` (incluyendo `shopNetworkImageBuilderProvider`).
  - Añade `match /shopProducts/{productId}` en `firestore.rules`, crea `storage.rules`, añade `"storage": {"rules": "storage.rules"}` en `firebase.json` y crea `specs/017-shop-admin/rules-check.md`.
  - Crea `test/helpers/fake_shop.dart` y actualiza `test/helpers/pump_app.dart` y `test/helpers/pump_web_app.dart` con los parámetros y overrides por defecto de tienda.
  - Tests: `test/data/models/shop_product_model_test.dart` y `test/data/repositories/fake_shop_test.dart` (o tests del contrato de fakes y serialización `fromMap`/`toMap`/`copyWith`).
  - Hecho cuando: `dart format lib test`, `flutter analyze` y `flutter test` pasan en verde, los modelos y fakes cumplen exactamente § 9 de `plan.md`, y QA puede escribir los tests de aceptación sobre `test/helpers/fake_shop.dart`.

- [x] **T2. Lógica pura de productos, imágenes y catálogo.** RF-4, RF-5, RF-6, RF-7, RF-8, RF-11, RF-12, RF-13, RF-14, RF-18, RF-19, RF-20, RF-22, RF-24
  - Crea `lib/features/shop/logic/shop_product_rules.dart` y `lib/features/shop/logic/shop_catalog_logic.dart` (0 imports de Flutter ni Firebase).
  - Tests: `test/features/shop/logic/shop_product_rules_test.dart` y `test/features/shop/logic/shop_catalog_logic_test.dart` cubriendo todos los límites (longitudes, precios coma/punto/0/negativos/3 decimales, stock 0..99999, código normalizado duplicado y edición propia, selección de hasta 5 imágenes con formato/5 MB/exceso, portada, resumen, orden alfabético con desempate, búsqueda sin acentos y filtros combinados, hora del salón).
  - Hecho cuando: todos los tests unitarios de lógica pura pasan en verde, `dart format lib test` y `flutter analyze` limpios.

- [x] **T3. Providers y controlador de acciones (`ShopProductActions`).** RF-4, RF-7, RF-8, RF-10, RF-12, RF-15, RF-16, RF-17, RF-21, RF-23, RF-24, RF-25, RF-26
  - Completa `lib/features/shop/providers/shop_provider.dart` con `shopProductsStreamProvider`, `shopProductByIdProvider`, `shopCatalogFilterProvider`, `shopInventorySummaryProvider`, `filteredShopProductsProvider` y `shopProductActionsProvider` (`ShopProductActions`: `saveProduct`, `deactivateProduct`, `reactivateProduct`, `deleteProduct`) reportando errores técnicos a `ErrorReporter`.
  - Tests: `test/features/shop/providers/shop_provider_test.dart` (creación/edición con imágenes, rollback best-effort si falla subida o Firestore, limpieza de imágenes quitadas sin revertir guardado si falla delete, desactivar, reactivar libre/conflicto, eliminar borrando doc y luego imágenes, `notFound`).
  - Hecho cuando: todos los tests de providers/controlador pasan en verde, `dart format lib test` y `flutter analyze` limpios.

- [x] **T4. Textos ES/PT en `.arb` y widgets compartidos de tienda.** RF-5, RF-19, RF-20, RNF-1, RNF-2, RNF-6
  - Añade las claves de § 7 de `plan.md` al final de `lib/l10n/app_es.arb` y `lib/l10n/app_pt.arb` como texto y ejecuta `flutter gen-l10n`.
  - Crea `lib/features/shop/presentation/shop_widgets.dart` (`ShopNetworkImage`, `ShopImagePlaceholder`, traducción de `ShopGender` y `ShopFieldError`, etiquetas con contraste AA).
  - Tests: `test/features/shop/presentation/shop_widgets_test.dart` (textos ES/PT, marcador sin foto, fallback de error, sin colores/fuentes hardcodeados).
  - Hecho cuando: `flutter gen-l10n`, `dart format lib test`, `flutter analyze` y `flutter test` (incluyendo `no_hardcoded_style_test.dart`) pasan en verde.

- [x] **T5. Rutas, guardas de acceso y acceso desde el panel de admin.** RF-1, RF-3, RF-27, RNF-3, RNF-4
  - Actualiza `lib/core/router/redirect_logic.dart` (`safeNext` para `/admin/shop`, `/admin/shop/new`, `/admin/shop/:id`, `/admin/shop/:id/edit`).
  - Añade las 4 rutas en `_webRoutes()` (envueltas en `WebAccountPage`) y `_mobileRoutes()` en `lib/core/router/app_router.dart` (creando stubs mínimos para las vistas si aún no existen).
  - Añade el botón `ValueKey('admin-open-shop')` en `AdminDashboardView` (`_AdminHeader`), haciendo la barra de iconos adaptable (`Wrap`) para 320 px al 200 % sin regresiones en el resto del panel.
  - Tests: ampliar `test/core/router/redirect_logic_test.dart` y añadir `test/features/shop/presentation/admin_shop_entry_test.dart` (acceso Web y móvil, redirección visitante y clienta, no regresión de otros botones).
  - Hecho cuando: tests de router/acceso y los casos de aceptación CA-1, CA-2 y CA-21 pasan en verde; `dart format lib test` y `flutter analyze` limpios.

- [x] **T6. Pantalla de Stock de tienda (`AdminShopView`).** RF-4, RF-5, RF-6, RF-7, RF-8, RF-9, RF-10, RNF-1, RNF-2, RNF-3, RNF-4, RNF-6
  - Implementa `lib/features/shop/presentation/admin_shop_view.dart` con resumen de inventario activo, buscador con limpiar, filtros de estado/sexo/disponibilidad, tarjetas con portada/atributos/agotado/desactivado, estados vacío, sin resultados con limpiar filtros, error con reintentar, y actualizaciones en vivo.
  - Tests: `test/features/shop/presentation/admin_shop_view_test.dart`.
  - Hecho cuando: tests de la tarea y los casos de aceptación CA-3 a CA-8 pasan en verde; `dart format lib test` y `flutter analyze` limpios.

- [x] **T7. Formulario de crear y editar producto con imágenes (`AdminShopProductFormView`).** RF-11, RF-12, RF-13, RF-14, RF-15, RF-16, RF-17, RF-18, RF-19, RF-20, RF-21, RNF-1, RNF-2, RNF-3, RNF-4
  - Implementa `lib/features/shop/presentation/admin_shop_product_form_view.dart` con todos los campos, validaciones por campo, detección de código duplicado, selector de hasta 5 fotos (galería/cámara en móvil, archivos en Web), vista previa, portada, quitar foto, estado en curso, conservación en error y limpieza de huérfanas.
  - Tests: `test/features/shop/presentation/admin_shop_product_form_view_test.dart`.
  - Hecho cuando: tests de la tarea y los casos de aceptación CA-9 a CA-16 pasan en verde; `dart format lib test` y `flutter analyze` limpios.

- [x] **T8. Detalle, desactivación, reactivación, borrado y documentación.** RF-22, RF-23, RF-24, RF-25, RF-26, RF-27, RNF-1, RNF-2, RNF-3, RNF-4, RNF-6
  - Implementa `lib/features/shop/presentation/admin_shop_product_detail_view.dart` con galería navegable, atributos completos, fechas en hora del salón, diálogos de confirmación para desactivar y eliminar, reactivación directa con aviso de conflicto de código y manejo de producto eliminado externamente.
  - Actualiza `CLAUDE.md` y `docs/ESPECIFICACION.md` con la colección `shopProducts`, Firebase Storage y la fila de la spec 017.
  - Tests: `test/features/shop/presentation/admin_shop_product_detail_view_test.dart`.
  - Hecho cuando: todos los tests de la tarea y todos los tests de aceptación (`test/acceptance/017-shop-admin/`, CA-1 a CA-22) más toda la suite (`flutter test`) pasan en verde, `dart format lib test` sin cambios y `flutter analyze` con 0 errores ni avisos.
