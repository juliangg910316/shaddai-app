Estado: listo

# Tareas 019 — Migración a la UI desacoplada de Flutter (material_ui)

Spec: `spec.md` (aprobada; enmienda del 2026-12-22). Plan: `plan.md` (listo). Rama sugerida: `spec/019-material-ui`.

**Orden de la spec:** `/sdd-tests 019-material-ui` (QA escribe `test/acceptance/019-material-ui/`; CA-1, CA-4 a CA-7 y CA-9 deben salir en rojo) → T1 → T2 (con la adaptación mecánica de QA en el mismo paso) → T3 → `/sdd-validate`.

No hacen falta helpers ni fakes nuevos en `test/helpers/` (plan § 8): QA puede escribir los tests de aceptación desde el principio.

> **T1 y T2 forman un solo paso (2026-12-22), con una única puerta al final de T2**, como la secuencia del plan § 4. Al declarar `material_ui`, `flutter pub get` regenera solo `lib/l10n/app_localizations.dart` y 30 tests de 7 archivos que montan el `MaterialApp` antiguo fallan hasta que T2 migra los imports. No se commitea nada entre T1 y T2.

- [x] **T1. Dependencias y puente del calendario.** RF-1, RF-3, RF-8, RNF-1 (plan § 2, D-1, D-4, D-5)
  - Tests (primero, en rojo): `test/core/widgets/legacy_material_bridge_test.dart`, que monta un `MaterialApp` de `material_ui` con un `TableCalendar` (sus flechas son el `InkWell` del Material antiguo) dentro de `LegacyMaterialBridge`, en tema claro y oscuro y en ES y PT, y comprueba que no hay excepciones y que tocar las flechas cambia el mes. El test importa solo `material_ui`, nunca el Material antiguo.
  - Código: `material_ui: ^1.14.0` y `cupertino_ui: ^1.1.8` en `pubspec.yaml`, con su comentario. Después `flutter pub get`: en `pubspec.lock` solo cambian esos dos paquetes, de `transitive` a `direct main`. Crear `lib/core/widgets/legacy_material_bridge.dart` como en D-5, con el comentario de por qué existe y cuándo borrarlo. Esta tarea no lo usa todavía en el calendario: lo conecta T2, porque en la app aún antigua el puente copiaría un tema por defecto.
  - Hecho cuando: el test nuevo está en verde, el diff de `pubspec.lock` es solo el de esos dos paquetes, `flutter analyze` no da ningún aviso nuevo (siguen los 217 «info» conocidos) y `flutter test` solo falla en `test/acceptance/019-material-ui/` y en los 30 tests de la nota de arriba, que se resuelven en T2. T1 y T2 se marcan juntas al pasar la puerta de T2.

- [x] **T2. Migración del proyecto + avisos duplicados del cierre.** RF-1, RF-2, RF-3, RF-4, RF-6, RF-8, RNF-2 (plan § 2, § 4 pasos 2–6, § 9, D-2, D-3, D-5, D-7) · *Más larga (~45 min): no se puede partir sin dejar el repositorio en rojo entre medias.*
  - Tests (primero): `test/features/booking/booking_calendar_arrows_test.dart`, con el calendario de Reservas en la app real, en Android (`pumpMobileApp`) y en Web (`pumpWebApp`): las flechas de mes se ven y, al tocarlas, cambia el mes, sin excepciones. Hoy pasa en verde. Es la red, junto con los 287 tests existentes que fallaban en la prueba en seco.
  - Código:
    1. En los `.dart` de `lib/`, de `test/` (salvo `test/acceptance/`) y de `tool/`, sustituir la línea exacta `import 'package:flutter/material.dart';` por `import 'package:material_ui/material_ui.dart';`. Nada más.
    2. `lib/main.dart`: los imports de las localizaciones según D-3, con la misma lista y el mismo orden.
    3. `flutter gen-l10n`; en `lib/l10n/app_localizations.dart` solo cambia el import.
    4. Envolver el `TableCalendar` de `booking_calendar.dart` en `LegacyMaterialBridge`.
    5. **D-7:** encontrar por qué el aviso sale dos veces en `admin_closures_view_test.dart` (3 tests) y corregirlo en la app sin cambiar lo que se ve. Ese test no se toca. Si la corrección exige cambiar una comprobación, o es un cambio visible de `material_ui`, **parar y avisar al PM**, que pregunta al autor.
  - **En el mismo paso, QA** (encargo 4, lo lanza el PM, nunca el Dev) aplica la sustitución de § 9 en los 8 tests de aceptación de 017 y 018. Hasta entonces esos tests, todavía con el import antiguo, pueden fallar contra la app migrada: la puerta se pasa con los dos cambios juntos.
  - Hecho cuando:
    - `grep` de `package:flutter/material.dart` en `lib/`, `test/` y `tool/` solo encuentra `lib/core/widgets/legacy_material_bridge.dart`.
    - `dart format lib test` no deja cambios y `flutter analyze` da «No issues found!».
    - `flutter gen-l10n` + `git diff --exit-code lib/l10n` no da diferencias.
    - `flutter test` está en verde, incluidos los 3 de D-7 sin tocarlos y CA-1 a CA-6 y CA-8 de `test/acceptance/019-material-ui/`. Solo pueden quedar en rojo CA-7 y CA-9, hasta T3.
    - El diff de `test/` (fuera de aceptación) solo cambia líneas de import, más los dos tests nuevos.

- [x] **T3. CI estricto y documentación.** RF-5, RF-7 (plan § 2, D-6)
  - Tests: los de aceptación CA-7 (`ci.yml`) y CA-9 (constitución) de `test/acceptance/019-material-ui/`. Están en rojo hasta esta tarea.
  - Código y documentos:
    - `.github/workflows/ci.yml`: `flutter analyze` sin `--no-fatal-infos`, y el comentario actualizado.
    - `docs/constitution.md`: principio 1 con `material_ui` y `cupertino_ui`, y la enmienda en la cabecera.
    - `CLAUDE.md`: imports de `material_ui`; `GlobalCupertinoLocalizations` de `cupertino_ui`; la puerta y el CI sin «info»; nota del puente de `table_calendar` y cuándo borrarlo; nota de que las páginas cambian sin animación a propósito (`AppTheme`, `pageTransitionsTheme`; plan D-7).
    - `docs/ESPECIFICACION.md` § 8: añadir la spec 019.
  - Hecho cuando: CA-7 y CA-9 están en verde y `flutter test` está entero en verde. Toda la carpeta `test/acceptance/019-material-ui/` pasa.

## Paralelismo
- **T1 → T2** en serie y en el mismo paso: T2 necesita las dependencias y el puente de T1, y la puerta es común.
- **T2 no admite nada en paralelo** que toque archivos `.dart` de `lib/`, `test/` o `tool/` (toca casi todos), ni `lib/l10n/`.
- **T3 puede ir en paralelo con T2**: solo toca `ci.yml` y documentación, no código.
- La adaptación de QA va **dentro** de T2, nunca antes de que existan las dependencias (T1) ni después de pasar la puerta.

## Después de las tareas
- `/sdd-validate 019-material-ui`. El validador comprueba CA-2, CA-3, CA-8 y CA-10 con comandos y `git diff`.
- Recorridos manuales del autor (plan § 11):
  - CA-11: la app completa en Android/iOS y Web, con tema claro y oscuro, ES y PT, y por debajo y por encima de 900 px; fijarse sobre todo en las flechas del calendario.
  - CA-12: los generadores de `tool/` sin diferencias.
  - CA-7 manual: un «info» frena un PR de prueba.
