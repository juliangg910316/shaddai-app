# Tareas — Spec 018: Facturas de tienda en el panel de admin

Estado: listo

> **Orden y paralelismo:** **T1** prepara los modelos, repositorios, reglas, fakes y helpers (`test/helpers/` y `functions/test/memory_shop_invoice_store.ts`) y se ejecuta **antes** de lanzar a QA para los tests de aceptación (skill `sdd`). T1 toca `firestore.rules` y `test/helpers/`; T2 toca el fixture compartido `test/fixtures/shop_invoice_cases.json`; T3 toca `functions/src/`; T5 toca `app_es.arb`/`app_pt.arb`, `app_router.dart` y `redirect_logic.dart`. Todas las tareas se ejecutan secuencialmente en orden de dependencia (T6, T7 y T8 comparten archivos de `lib/features/shop/presentation/` solo a través de `shop_invoice_widgets.dart` y `admin_shop_view.dart`, pero se ejecutan en orden para evitar conflictos y validar cada bloque de CA progresivamente).

- [x] **T1. Modelos, repositorios, reglas Firestore y fakes/helpers de test (preparación para QA).** RF-2, RF-17, RF-21, RF-26, RF-28, RNF-5
  - Actualiza `lib/data/models/shop_product_model.dart` añadiendo `hasInvoices` (`false` por defecto en `fromMap`, en `copyWith`, **sin** escribirlo en `toMap()`), y `lib/data/repositories/shop_product_repository.dart` añadiendo `ShopProductInUseException` y su detección en `delete(id)`.
  - Crea `lib/data/models/shop_invoice_model.dart`, `lib/data/repositories/shop_invoice_repository.dart`, `lib/data/repositories/shop_invoice_rejection.dart`, `lib/data/repositories/shop_invoice_functions.dart`, y los providers base (`shopInvoiceRepositoryProvider`, `shopInvoiceFunctionsProvider`) en `lib/features/shop/providers/shop_invoice_provider.dart`, además de `ShopActionStatus.inUse` / `ShopActionResult.inUse()` en `lib/features/shop/providers/shop_provider.dart`.
  - Actualiza `firestore.rules` (regla `shopInvoices/{invoiceId}` solo lectura `admin`, sin escritura cliente; protección de `hasInvoices` y `allow delete` en `shopProducts/{productId}`) y crea `specs/018-shop-invoices/rules-check.md`.
  - Crea `test/helpers/fake_shop_invoices.dart` (`FakeShopInvoiceRepository` y `FakeShopInvoiceFunctions`), actualiza `test/helpers/fake_shop.dart` (`hasInvoices` en `delete` y `applyServerProductUpdate`), `test/helpers/pump_app.dart` y `test/helpers/pump_web_app.dart` con `shopInvoiceRepository` y `shopInvoiceFunctions`.
  - Crea los contratos de `functions/src/shop_invoice_write.ts` (tipos + `ShopInvoiceStore` + funciones placeholder que fallan como no implementadas), `functions/src/shop_invoice_handler.ts` (`handleCreateShopInvoice`, `handleVoidShopInvoice`) y `functions/test/memory_shop_invoice_store.ts` para que QA pueda escribir también `functions/test/acceptance/018-shop-invoices/`.
  - Tests: `test/data/models/shop_invoice_model_test.dart`, ampliación de `test/data/models/shop_product_model_test.dart` (`hasInvoices` retrocompatible y omitido en `toMap`), y `test/data/repositories/fake_shop_invoices_test.dart`.
  - Hecho cuando: `dart format lib test`, `flutter analyze`, `flutter test` y `cd functions && npm test && npm run build` pasan en verde; todas las firmas coinciden exactamente con § 10 de `plan.md`; QA puede escribir y ejecutar en rojo los tests de aceptación.

- [x] **T2. Lógica pura de facturas (Dart + TypeScript) y fixture compartido.** RF-4, RF-5, RF-7, RF-8, RF-12, RF-13, RF-14, RF-15, RF-16, RF-17, RF-18, RF-19, RF-23, RF-24, RNF-6
  - Crea `lib/features/shop/logic/shop_invoice_rules.dart` y `lib/features/shop/logic/shop_invoice_history_logic.dart` (0 imports de Flutter ni Firebase, `now` como parámetro).
  - Crea `functions/src/shop_invoice_rules.ts` (espejo exacto en TypeScript con sintaxis borrable) y el fixture compartido `test/fixtures/shop_invoice_cases.json`.
  - Tests: `test/features/shop/logic/shop_invoice_rules_test.dart`, `test/features/shop/logic/shop_invoice_history_logic_test.dart`, `test/features/shop/logic/shop_invoice_cases_test.dart` y `functions/test/shop_invoice_cases.test.ts`.
  - Hecho cuando: todos los casos del fixture pasan igual en Dart y TypeScript, todos los tests de lógica pura pasan en verde, `dart format lib test`, `flutter analyze`, `cd functions && npm test && npm run build` limpios.

- [x] **T3. Cloud Functions atómicas (`createShopInvoice` y `voidShopInvoice`) y `FakeShopInvoiceFunctions.linked`.** RF-2, RF-17, RF-18, RF-19, RF-23, RF-24, RF-26, RNF-5, RNF-6
  - Implementa `functions/src/shop_invoice_write.ts`, `functions/src/shop_invoice_store.ts` (transacción con candado `locks/shop`, query de `tagCodeNormalized` activo dentro de la transacción, marcado atómico `hasInvoices: true`), `functions/src/shop_invoice_handler.ts` (validación estricta sin campos extra y traducción a `HttpsError`) y exporta `createShopInvoice` y `voidShopInvoice` en `functions/src/index.ts`.
  - Completa `FakeShopInvoiceFunctions.linked` en `test/helpers/fake_shop_invoices.dart` ejecutando la misma lógica pura sobre `FakeShopProductRepository` y `FakeShopInvoiceRepository`.
  - Tests: `functions/test/shop_invoice_handler.test.ts` (auth, rol admin, los 3 tipos, descuento 100 %, troca sin llevadas, reactivación y conflicto de código, stock insuficiente atómico, overflow, anulación exitosa y bloqueada por stock insuficiente / ya anulada) y tests de `FakeShopInvoiceFunctions.linked`.
  - Hecho cuando: todos los tests unitarios de `functions/` y los tests de aceptación de `functions/test/acceptance/018-shop-invoices/` pasan en verde; `cd functions && npm test && npm run build`, `dart format lib test`, `flutter analyze` y `flutter test` limpios.

- [x] **T4. Providers y controladores de facturas + protección `inUse` en productos.** RF-4, RF-7, RF-8, RF-10, RF-17, RF-20, RF-23, RF-25, RF-26, RF-28
  - Completa `lib/features/shop/providers/shop_invoice_provider.dart` (`shopInvoicesStreamProvider`, `shopInvoiceByIdProvider`, `shopInvoiceFilterProvider`, `filteredShopInvoicesProvider`, `shopInvoiceSummaryProvider`, `shopInvoiceActionsProvider` con reporte a `ErrorReporter` solo en fallos inesperados).
  - Actualiza `ShopProductActions.deleteProduct` en `lib/features/shop/providers/shop_provider.dart` para devolver `ShopActionResult.inUse()` ante `ShopProductInUseException` sin reportarlo como fallo técnico.
  - Tests: `test/features/shop/providers/shop_invoice_provider_test.dart` y ampliación de `test/features/shop/providers/shop_provider_test.dart`.
  - Hecho cuando: todos los tests de providers/controladores pasan en verde, `dart format lib test` y `flutter analyze` limpios.

- [x] **T5. Textos ES/PT en `.arb`, widgets compartidos, rutas, guardas y pestañas en `AdminShopView`.** RF-1, RF-3, RF-29, RNF-1, RNF-2, RNF-3, RNF-4
  - Añade todas las claves de § 10.6 de `plan.md` al final de `lib/l10n/app_es.arb` y `lib/l10n/app_pt.arb` como texto y ejecuta `flutter gen-l10n`.
  - Crea `lib/features/shop/presentation/shop_invoice_widgets.dart` (etiquetas localizadas, badges WCAG AA, traducción de rechazos).
  - Actualiza `lib/core/router/redirect_logic.dart` y `lib/core/router/app_router.dart` añadiendo `/admin/shop/invoices`, `/admin/shop/invoices/new` y `/admin/shop/invoices/:invoiceId` (siempre **antes** de `:id`, envueltos en `WebAccountPage` en Web), con stubs mínimos para las pantallas de T6–T8.
  - Actualiza `lib/features/shop/presentation/admin_shop_view.dart` para incluir las pestañas `Stock` (`shop-tab-stock`, por defecto) y `Facturas` (`shop-tab-invoices`) y el botón `+` contextual (`shop-add-product` / `shop-invoice-add`) sin romper los tests de la 017.
  - Tests: ampliación de `test/core/router/redirect_logic_test.dart`, `test/features/shop/presentation/shop_invoice_widgets_test.dart` y test de pestañas/acceso Web y móvil.
  - Hecho cuando: `flutter gen-l10n`, `dart format lib test`, `flutter analyze`, `no_hardcoded_style_test.dart`, los 60 tests de aceptación de la 017 y los casos de aceptación CA-1, CA-2 y CA-20 de la 018 pasan en verde.

- [x] **T6. Historial de facturas (`AdminShopInvoicesTab`).** RF-4, RF-5, RF-6, RF-7, RF-8, RF-9, RF-10, RNF-1, RNF-2, RNF-3, RNF-4
  - Implementa `lib/features/shop/presentation/admin_shop_invoices_tab.dart` con resumen de facturas activas (neto ventas/trocas + devoluciones al proveedor aparte + nota en `Anuladas`), buscador con limpiar, filtros combinados de estado/tipo/período, tarjetas con badges y accesibilidad, estados vacío / sin resultados con limpiar / error con reintentar, y actualización en vivo.
  - Tests: `test/features/shop/presentation/admin_shop_invoices_tab_test.dart`.
  - Hecho cuando: tests de la tarea y los casos de aceptación CA-3 a CA-6 pasan en verde; `dart format lib test` y `flutter analyze` limpios.

- [x] **T7. Formulario de nueva factura (`AdminShopInvoiceFormView`).** RF-11, RF-12, RF-13, RF-14, RF-15, RF-16, RF-17, RF-18, RF-19, RF-20, RNF-1, RNF-2, RNF-3, RNF-4, RNF-6
  - Implementa `lib/features/shop/presentation/admin_shop_invoice_form_view.dart` para Venta, Troca (devueltas con activos y desactivados + llevadas opcionales, conflicto de código, diferencia «A cobrar» / «Sin diferencia» / «A favor») y Devolución al proveedor (costo precargado o `R$ 0,00` editable, proveedor sugerido), selector de fecha en hora del salón sin días futuros, descuento, método de pago condicional, clienta opcional (registrada sin admins con botón quitar o libre), notas, validaciones por campo, progreso en envío y manejo de rechazos del servidor conservando el formulario.
  - Tests: `test/features/shop/presentation/admin_shop_invoice_form_view_test.dart`.
  - Hecho cuando: tests de la tarea y los casos de aceptación CA-7 a CA-14 pasan en verde; `dart format lib test` y `flutter analyze` limpios.

- [x] **T8. Detalle y anulación de factura (`AdminShopInvoiceDetailView`) + protección de borrado en producto (`AdminShopProductDetailView`).** RF-21, RF-22, RF-23, RF-24, RF-25, RF-26, RF-27, RF-28, RNF-1, RNF-2, RNF-3, RNF-4
  - Implementa `lib/features/shop/presentation/admin_shop_invoice_detail_view.dart` en modo solo lectura, mostrando instantáneas, fechas en hora del salón, totales, datos de anulación si anulada, y acción «Anular factura» con diálogo de confirmación y motivo opcional (manejando bloqueo por stock insuficiente y ya anulada).
  - Actualiza `lib/features/shop/presentation/admin_shop_product_detail_view.dart` para ocultar `shop-detail-delete` y mostrar `shop-detail-has-invoices-note` cuando `product.hasInvoices == true` (conservando Editar y Desactivar/Reactivar), y manejar `ShopActionStatus.inUse` por concurrencia.
  - Tests: `test/features/shop/presentation/admin_shop_invoice_detail_view_test.dart` y ampliación de `test/features/shop/presentation/admin_shop_product_detail_view_test.dart`.
  - Hecho cuando: tests de la tarea y los casos de aceptación CA-15 a CA-19 y CA-21 pasan en verde; `dart format lib test` y `flutter analyze` limpios.

- [x] **T9. Documentación y verificación integral.** RF-29, RNF-1 a RNF-6
  - Actualiza `CLAUDE.md` (colección `shopInvoices`, campo `hasInvoices` en `shopProducts`, callables `createShopInvoice`/`voidShopInvoice`, rutas `/admin/shop/invoices*`), `docs/ESPECIFICACION.md` (modelo de datos y fila de la spec 018) y `functions/README.md` (despliegue de las nuevas funciones).
  - Ejecuta `dart format lib test`, `flutter analyze`, `flutter test` y `cd functions && npm test && npm run build`.
  - Hecho cuando: todos los tests de aceptación (app y functions, CA-1 a CA-21) y toda la suite existente pasan en verde, `dart format lib test` no produce cambios y `flutter analyze` + `npm run build` terminan sin errores ni avisos.
