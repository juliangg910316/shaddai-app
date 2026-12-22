Estado: listo

# Plan 019 — Migración a la UI desacoplada de Flutter (material_ui)

Spec: `specs/019-material-ui/spec.md` (aprobada el 2026-12-21; enmienda de RF-1, RF-2 y CA-1 aprobada el 2026-12-22 para el puente del calendario, D-5). Migración solo técnica: ningún cambio visible ni de comportamiento.

## 1. Qué existe ya

- **Flutter 3.50.2** marca como obsoletos `package:flutter/material.dart` (biblioteca entera), `GlobalMaterialLocalizations` y `GlobalCupertinoLocalizations` de `flutter_localizations`. `flutter analyze` da **217 «info» `deprecated_member_use`**: 214 imports idénticos (`import 'package:flutter/material.dart';`, sin `show`/`hide`/`as`) repartidos en 93 de `lib/`, 117 de `test/` y 4 de `tool/`, más 3 en las localizaciones (`lib/main.dart:122,124` y `lib/l10n/app_localizations.dart:89`).
- **`material_ui` 1.14.0 y `cupertino_ui` 1.1.8 ya están en `pubspec.lock`** como dependencias transitivas (las traen `go_router` 18.2.1, `flutter_riverpod` 3.5.0 y `cupertino_icons` 2.0.0). Declararlas como directas **no baja ni actualiza ningún paquete**: solo cambia `dependency: transitive` → `direct main` en el lock (RNF-1).
- `material_ui` **no es un alias** del Material del SDK: es una copia con tipos propios que reexporta `package:flutter/widgets.dart`. Un widget del Material antiguo busca el `Theme`/`Material`/`MaterialLocalizations` antiguos, y no ve los de `material_ui`.
- Paquetes de terceros que aún usan el Material antiguo y que la app pinta: **`table_calendar` 3.3.0** (calendario de Reservas, `booking_calendar.dart`): las flechas de la cabecera son un `InkWell` antiguo fuera de iOS/macOS (y un `CupertinoButton` en Apple), que exige un `Material` antiguo como ancestro, y lee el `Theme` antiguo para la plataforma. El resto (`qr_flutter` solo usa `Colors`; `google_sign_in_web`, `google_maps_*`, `url_launcher_web`, `image_picker_for_web` no usan `Theme`, `Material` ni `InkWell`) no depende de ancestros Material.
- `flutter gen-l10n` (3.50.2) **elige solo** el import: si `material_ui` es dependencia directa en `pubspec.yaml`, genera `import 'package:material_ui/material_ui.dart' show GlobalMaterialLocalizations;` (comprobado en `flutter_tools`, `gen_l10n.dart`).
- `flutter_test` sigue con el Material antiguo solo para `find.byTooltip` (cae en `RawTooltip`, común a los dos), `pageBack` (`byTooltip('Back')`) e `isInCard` (no se usa). No afecta a los tests de la app.
- CI (`.github/workflows/ci.yml`): `flutter analyze --no-fatal-infos` con un comentario que lo justifica por esta migración pendiente.
- **Prueba en seco** (worktree desechable, 2026-12-22): añadir las dos dependencias + sustituir el import en los 214 archivos + ajustar `main.dart` + `flutter gen-l10n` deja `flutter analyze` en **«No issues found!»**. `flutter test` en esa prueba: **287 fallos** «No Material widget found» (las flechas de `table_calendar` en todas las pantallas con el calendario de Reservas: reservar, editar, admin) **+ 3** en `test/features/admin/admin_closures_view_test.dart`. Con el puente de D-5: **3559 en verde y 3 en rojo**, los tres de D-7. En `main` ese archivo pasa entero (23/23).

## 2. Archivos que se crean o modifican

| Archivo | Cambio | RF |
| --- | --- | --- |
| `pubspec.yaml` | Añadir `material_ui: ^1.14.0` y `cupertino_ui: ^1.1.8` en `dependencies`, con un comentario (spec 019). `flutter_localizations` se queda (da `GlobalWidgetsLocalizations`, no obsoleto, y lo usan `material_ui`/`cupertino_ui`). `cupertino_icons` no cambia. | RF-1, RF-3, RNF-1 |
| `pubspec.lock` | Solo `dependency: transitive` → `direct main` en esos dos paquetes. | RNF-1 |
| `lib/**/*.dart` (93), `test/**/*.dart` salvo `test/acceptance/` (109), `tool/*.dart` (4) | `import 'package:flutter/material.dart';` → `import 'package:material_ui/material_ui.dart';`. Nada más, salvo lo que exija el formateador por el orden de imports (no lo exige: `dart format` no ordena imports). | RF-1, RF-8, RNF-2 |
| `lib/main.dart` | Localizaciones: `GlobalMaterialLocalizations` de `material_ui` (viene con su import), `GlobalCupertinoLocalizations` de `import 'package:cupertino_ui/cupertino_ui.dart' show GlobalCupertinoLocalizations;`, y `import 'package:flutter_localizations/flutter_localizations.dart' show GlobalWidgetsLocalizations;`. Misma lista y mismo orden de delegados. | RF-2, RF-3 |
| `lib/l10n/app_localizations.dart` | Regenerado con `flutter gen-l10n` (cambia solo la línea del import). Se commitea, como siempre. | RF-2, CA-3 |
| `lib/core/widgets/legacy_material_bridge.dart` (**nuevo**) | `LegacyMaterialBridge`: el único archivo con el import antiguo (D-5). | RF-1, RF-2, RF-8 |
| `lib/features/booking/presentation/booking_calendar.dart` | Envolver el `TableCalendar` en `LegacyMaterialBridge`. | RF-8 |
| Lo que resulte de D-7 (app, no tests) | Corregir la causa de los avisos duplicados sin cambiar lo que se ve. | RF-8 |
| `test/acceptance/017-shop-admin/*.dart` (4) y `test/acceptance/018-shop-invoices/*.dart` (4) | Adaptación mecánica de QA (§ 9). `test/acceptance/016-*` no importa Material: no cambia. | RF-6 |
| `.github/workflows/ci.yml` | `flutter analyze --no-fatal-infos` → `flutter analyze`, y el comentario pasa a decir que errores, avisos e «info» hacen fallar el paso (spec 019). | RF-5 |
| `docs/constitution.md` | Principio 1: «Flutter (con `material_ui` y `cupertino_ui`) + Firebase (…) + …», y la línea de cabecera anota la enmienda (2026-12-21, spec 019). | RF-7 |
| `CLAUDE.md` | La UI se importa de `package:material_ui/material_ui.dart` (nunca `package:flutter/material.dart`); `GlobalCupertinoLocalizations` de `cupertino_ui`; la puerta de cada tarea y el CI no admiten «info»; la nota de D-5 sobre `table_calendar`. | — |
| `docs/ESPECIFICACION.md` | § 8: añadir la spec 019 a la lista. | — |
| `MEMORY.md` | Estado (lo actualiza el PM). | — |

Capas: no se toca `lib/data/` ni ningún provider, ruta o guarda. No hay Firebase de por medio.

## 3. Lógica pura

Ninguna: la spec no añade reglas de negocio.

## 4. Algoritmo (orden de trabajo)

```
1. pubspec.yaml += material_ui, cupertino_ui  → flutter pub get  (lock: solo transitive→direct)
2. para cada .dart en lib/, test/ (sin test/acceptance/), tool/:
     sustituir la línea exacta del import antiguo por la de material_ui
3. main.dart: imports de localizaciones como en § 2
4. flutter gen-l10n            (el import del archivo generado cambia solo)
5. LegacyMaterialBridge + booking_calendar.dart (D-5); investigar y corregir D-7
6. dart format lib test → flutter analyze (debe decir "No issues found!") → flutter test
7. QA: adaptación mecánica de test/acceptance/017 y 018 (§ 9)
8. ci.yml, constitución, CLAUDE.md, ESPECIFICACION.md
```

## 5. Interfaz, rutas y providers

Sin cambios en Web ni en Android/iOS: mismas pantallas, mismos providers y controladores, mismas rutas y guardas de `go_router` (RF-8). El único widget que cambia por dentro es el calendario de Reservas (D-5), sin cambio visible: mismas flechas, mismo efecto al pulsar (en Android/Web un `InkWell` circular; en iOS/macOS un `CupertinoButton`), misma semántica.

## 6. Datos, reglas, Cloud Functions y textos

- Firestore, `firestore.rules`, `storage.rules` e índices: **sin cambios**.
- Cloud Functions: **sin cambios** (no hay `functions/test/acceptance/019-*`).
- `.arb`: **sin claves nuevas**. Los textos del sistema (selector de fecha, «Atrás»…) vienen de las localizaciones de `material_ui`/`cupertino_ui`.

## 7. Decisiones

- **D-1. Versiones `material_ui: ^1.14.0` y `cupertino_ui: ^1.1.8`**, las que el lock ya resuelve. *Descartado:* rangos más bajos (`^1.0.0`), que no cambian nada hoy pero permitirían resolver versiones anteriores a las que hemos probado.
- **D-2. Sustitución literal del import**, no `dart fix --apply`. La prueba en seco demuestra que ningún símbolo cambia de nombre entre el Material del SDK y `material_ui` 1.14.0 para este código (análisis a cero sin tocar nada más), y la sustitución literal da un diff revisable línea a línea (RNF-2, CA-10). *Descartado:* `dart fix`, que podría aplicar además otras correcciones de `fix_data` no relacionadas.
- **D-3. Delegados de localización explícitos en `main.dart`**, como hoy (Material, Widgets, Cupertino, cada uno de su paquete). *Descartado:* `...GlobalMaterialLocalizations.delegates` de `material_ui`: equivale, pero esconde que Cupertino sigue registrado (RF-3) y cambia el orden.
- **D-4. `cupertino_ui` como dependencia directa** aunque `material_ui` ya la traiga: `main.dart` la importa y la regla `depend_on_referenced_packages` lo exige (decisión del autor en la spec).
- **D-5. Puente aislado para `table_calendar`** (decisión del autor, 2026-12-22). `table_calendar` 3.3.0 (la última) pinta las flechas de mes con un `InkWell` del Material antiguo, que exige un `Material` antiguo como ancestro y lee el `Theme` antiguo. Nuevo `lib/core/widgets/legacy_material_bridge.dart`:
  ```
  // ignore: deprecated_member_use
  import 'package:flutter/material.dart' as legacy;   // único import antiguo del proyecto (spec 019, RF-1)
  class LegacyMaterialBridge extends StatelessWidget {
    const LegacyMaterialBridge({super.key, required this.child});
    final Widget child;
    build: MaterialUiCompatibilityBridge(          // de material_ui; obsoleto, con su // ignore
             child: legacy.Material(type: legacy.MaterialType.transparency, child: child))
  }
  ```
  El puente oficial copia al `Theme` antiguo el `ColorScheme` (y con él el brillo), el `TextTheme`, la plataforma y la densidad del tema de `material_ui`, y registra las localizaciones antiguas. `AppTheme` no fija colores de pulsación (`splashColor`, `highlightColor`, `splashFactory`), así que el `InkWell` calcula los mismos que hoy a partir del brillo y la plataforma. `Material` transparente no pinta nada. Un comentario explica por qué existe y cuándo borrarlo: cuando `table_calendar` publique una versión con `material_ui` (entonces se borra el archivo y su excepción en CA-1). `CLAUDE.md` lo anota. *Descartado:* cabecera propia con `material_ui` (más código y riesgo de diferencias en el efecto al pulsar, iOS y semántica) y aplazar la spec (decisión del autor).
- **D-7. Avisos duplicados en el formulario de cierre** (`admin_closures_view_test.dart`, 3 tests: «Turno cancelado.», «Este turno ya no está activo.», «No se pudo guardar el cierre…» aparecen dos veces). El aviso sale en dos `Scaffold` registrados en el mismo `ScaffoldMessenger`, cada uno bajo su propia ruta (`_ModalScope`) y los dos sin `Offstage` activo: es decir, la lista de cierres sigue «visible» bajo el formulario al terminar de cerrarse el diálogo de cancelar. Con el Material del SDK no pasa. Hipótesis a comprobar primero: diferencia de `material_ui` 1.14.0 frente al Material del SDK en las transiciones de ruta, el diálogo o el `ScaffoldMessenger` (`scaffold.dart` difiere en ~550 líneas). Regla: el Dev encuentra la causa y la corrige **en la app** sin cambiar lo que se ve. Si la corrección exige cambiar una comprobación de un test, o la causa es un cambio visible de `material_ui` que no se puede neutralizar, **para y se pregunta al autor** (RNF-2). No se toca el test. **Resultado (2026-12-22):** la causa es `go_router` 18, hecho sobre `material_ui`: con el `MaterialApp` del SDK no lo reconocía y cambiaba de página sin animación (`NoTransitionPage`); tras migrar lo reconoce y anima (`MaterialPage`). Se corrige con un `pageTransitionsTheme` sin animación ni duración en `AppTheme` (`test/core/router/page_transitions_test.dart`).
- **D-6. CI estricto:** basta con quitar `--no-fatal-infos` (por defecto `flutter analyze` falla con cualquier «info»). La puerta de cada tarea (CLAUDE.md, RNF-3) pasa a decir «sin errores, avisos ni info».

## 8. Interfaces para los tests

No hay funciones, providers, rutas ni claves de `.arb` nuevas. Lo que usan los tests de aceptación ya existe:

- **Import de la UI en los tests:** `import 'package:material_ui/material_ui.dart';` (nunca `package:flutter/material.dart`). `MaterialLocalizations` se importa de ahí; `CupertinoLocalizations` de `import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoLocalizations;`.
- **Montaje:** `pumpWebApp` / `pumpMobileApp` (`test/helpers/pump_web_app.dart`) con sesión de admin (`FakeWebSession` como en los tests de las specs 017–018) en `/admin`; y `pumpApp` (`test/helpers/pump_app.dart`). El idioma se fija como en los tests existentes (preferencia guardada `language` = `es`/`pt` en las preferencias en memoria de los helpers).
- **Agenda de la admin:** el botón de la fecha tiene `ValueKey('agenda-date')`; al tocarlo se abre el `DatePickerDialog`.
- **Textos esperados del sistema** (de las localizaciones de `material_ui` 1.14.0 y `cupertino_ui` 1.1.8):
  - Selector de fecha: ES «Seleccionar fecha» y «Cancelar»; PT «Selecione a data» y «Cancelar».
  - `MaterialLocalizations.of(context).backButtonTooltip`: ES «Atrás», PT «Voltar».
  - `CupertinoLocalizations.of(context).todayLabel`: ES «Hoy», PT «Hoje».
- **Archivos que leen los tests estáticos** (rutas relativas a la raíz del repo, como `test/core/no_hardcoded_style_test.dart`): `lib/`, `test/`, `tool/` (todos los `.dart`; `lib/l10n/` incluido), `.github/workflows/ci.yml` y `docs/constitution.md`. También leen `analysis_options.yaml`, `pubspec.yaml`, `l10n.yaml` y `.dart_tool/package_config.json` (para localizar el SDK y regenerar las localizaciones en una copia temporal).
- **Excepción de CA-1:** el único archivo que puede contener `package:flutter/material.dart` es `lib/core/widgets/legacy_material_bridge.dart` (exactamente una vez).
- **Fakes y helpers nuevos:** ninguno.

## 9. Adaptación mecánica de los tests de aceptación (encargo 4 de QA, aprobada por el autor en la spec, RF-6)

Sustitución exacta, una por archivo, sin ningún otro cambio:

```
import 'package:flutter/material.dart';   →   import 'package:material_ui/material_ui.dart';
```

Archivos:
- `test/acceptance/017-shop-admin/shop_access_and_listing_test.dart`
- `test/acceptance/017-shop-admin/shop_form_and_images_test.dart`
- `test/acceptance/017-shop-admin/shop_detail_and_lifecycle_test.dart`
- `test/acceptance/017-shop-admin/shop_i18n_theme_a11y_test.dart`
- `test/acceptance/018-shop-invoices/shop_invoice_form_test.dart`
- `test/acceptance/018-shop-invoices/shop_invoices_access_and_history_test.dart`
- `test/acceptance/018-shop-invoices/shop_invoices_i18n_theme_a11y_test.dart`
- `test/acceptance/018-shop-invoices/shop_invoice_detail_void_and_product_protection_test.dart`

El validador comprueba con `git diff` que esas carpetas solo cambian esa línea (CA-8). Se hace después de añadir las dependencias (T1), porque antes el import nuevo no resuelve como dependencia directa.

## 10. Estrategia de tests

| CA | Cómo se comprueba | Quién |
| --- | --- | --- |
| CA-1 (RF-1) | Test estático de aceptación: recorre los `.dart` de `lib/`, `test/` y `tool/` y falla si alguno, salvo `lib/core/widgets/legacy_material_bridge.dart`, contiene `package:flutter/material.dart`; y ese archivo lo contiene exactamente una vez. | QA (`test/acceptance/019-material-ui/`) |
| CA-2 (RF-2, RF-4) | `flutter analyze` → «No issues found!». | Validador (comando) y CI |
| CA-3 (RF-2) | `flutter gen-l10n` + `git diff --exit-code lib/l10n` + `flutter analyze`. El CI ya hace el `diff` de `lib/l10n`. | Validador y CI |
| CA-4, CA-5 (RF-3) | Widget test: admin en `/admin`, idioma ES / PT, toca `agenda-date` y busca los textos del selector (§ 8). | QA |
| CA-6 (RF-3) | Widget test: app montada en ES y en PT; `MaterialLocalizations` y `CupertinoLocalizations` del contexto existen y dan los textos de § 8. | QA |
| CA-7 (RF-5) | Test estático: `.github/workflows/ci.yml` ejecuta `flutter analyze` y no contiene `--no-fatal-infos`. Que un «info» frene un PR: recorrido manual. | QA + autor |
| CA-8 (RF-6) | `git diff` de `test/acceptance/017-*` y `018-*`: solo la línea del import. | Validador |
| CA-9 (RF-7) | Test estático: el principio 1 de `docs/constitution.md` contiene `material_ui` y `cupertino_ui`. | QA |
| CA-10 (RF-8) | `flutter test` entero en verde, incluidos los 3 de D-7 sin tocarlos; `git diff` de `test/` (fuera de aceptación) solo con líneas de import, más los tests nuevos de D-5. | Validador |
| CA-11 (RF-8) | Recorrido manual (§ 11). | Autor |
| CA-12 (caso límite) | Recorrido manual: generar las imágenes y `git status` sin cambios. | Autor |

Además, la tarea de D-5 añade tests de widget: `LegacyMaterialBridge` deja que el `InkWell` antiguo de las flechas de un `TableCalendar` encuentre su `Material` (sin excepción), en tema claro y oscuro (el test no puede leer el `Theme` antiguo sin importar el Material antiguo, que CA-1 prohíbe en los tests); y el calendario de Reservas en Android y en Web muestra las flechas de mes y cambia de mes al tocarlas, sin excepciones. Esos 287 tests existentes que hoy fallarían son la red principal.

Sin Firebase real: todos los tests usan los helpers y fakes actuales.

## 11. Pasos manuales para el autor

- **CA-11:** `flutter run` (Android e iOS) y `flutter run -d chrome --web-port 5050`; tema claro y oscuro; ES y PT; Web por debajo y por encima de 900 px. Recorrer Inicio/landing, Servicios, Reservas (reservar y editar; **las flechas del calendario**, con su efecto al pulsar en Android/Web), Perfil y la admin (agenda con su selector de fecha, clientas, ajustes, cierres, tienda y facturas). Debe verse y comportarse igual que antes, con las páginas cambiando sin animación. Única diferencia aceptada: la pantalla de una dirección que no existe.
- **CA-12:** `flutter test tool/generate_app_icon.dart` y los demás generadores de `tool/`; `git status` sin cambios en los archivos generados (salvo los conocidos de `flutter_launcher_icons`, que no se ejecuta aquí).
- **CA-7 (parte manual):** en un PR de prueba, un «info» hace fallar el paso de análisis.
- Sin despliegues, `rules-check.md` ni consola: no cambia nada de Firebase.
