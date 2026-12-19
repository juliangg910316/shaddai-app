---
name: sdd
description: Úsala siempre que trabajes con Spec-Driven Development en este proyecto (docs/constitution.md, docs/ESPECIFICACION.md o cualquier archivo dentro de specs/, test/acceptance/ o functions/test/acceptance/) - redactar, revisar o cambiar specs, planes y tareas, escribir tests de aceptación, o implementar y validar tareas de una spec.
---

# Spec-Driven Development (SDD)

## Flujo
Constitución → Spec → Clarificación → Plan → Tareas → Tests de aceptación → Implementación → Validación → Cambio.
- **El autor solo aprueba la spec** (incluida su lista de casos de aceptación). Sin spec aprobada no empieza nada más.
- Con la spec aprobada, plan, tareas, tests e implementación siguen **sin esperar aprobación**, salvo las **excepciones** (abajo). Al final el autor revisa el informe de validación, prueba a mano y hace los pasos manuales (despliegue, simulador de reglas, consola, tiendas).
- La spec manda: si algo no está en la spec, no se implementa. Si falta una decisión que la spec no resuelve, para y pregunta.
- Un cambio de requisitos se hace primero en la spec, luego en el plan, las tareas y los tests, y por último en el código.
- Cada spec vive en su carpeta: `specs/NNN-nombre/` con `spec.md`, `plan.md` y `tasks.md` (y `rules-check.md` o `release-check.md` cuando hay pasos manuales). Sus tests de aceptación, en `test/acceptance/NNN-nombre/` y, si toca las Cloud Functions, en `functions/test/acceptance/NNN-nombre/`.
- `docs/ESPECIFICACION.md` es la visión global del producto (decisiones, roles, modelo de datos, glosario, alcance y **requisitos comunes**, que aplican a todas las specs). Los requisitos de cada funcionalidad viven solo en su spec: no los dupliques.
- `AGENTS.md` y `CLAUDE.md` describen la arquitectura y las reglas del código; `docs/constitution.md`, los principios innegociables.
- Antes de planificar, revisa qué parte de la spec ya existe en el código: el plan parte de ahí, no lo rehace.
- Al terminar cada fase, actualiza `MEMORY.md` (con el agente PM, solo él).

## Excepciones: siempre paran y preguntan al autor
Aunque la spec esté aprobada, para y pregunta antes de:
- añadir una **dependencia** nueva (en `pubspec.yaml` o en `functions/package.json`);
- cambiar **colecciones o campos de Firestore**, **`firestore.rules`** o los **índices** (están en juego los datos reales de las clientas);
- cambiar el **contrato de una Cloud Function** (petición, respuesta o motivos de rechazo);
- cambiar la **arquitectura** o la **constitución**;
- cambiar un **test de aceptación** ya escrito;
- **desviarte del plan** o tomar una decisión que ni la spec ni el plan resuelven.

Y nunca, ni con la spec aprobada: **desplegar** (`firebase deploy`), tocar la consola de Firebase o las tiendas, hacer push ni abrir un PR. Los despliegues los hace el autor, en el orden funciones → app → reglas.

## Roles
| Rol | Quién | Qué hace |
| --- | --- | --- |
| **PM** | Agente de sesión `pm` (`SDD_ROL=pm agy --agent pm --model gemini-4-neon-high`, `.agents/agents/pm/agent.md`) | Spec, plan, tareas; lanza los subagentes; integra y propone qué hacer con cada fallo. **No escribe en `lib/`, `test/` ni `functions/`** (salvo `functions/README.md`). Único que actualiza `MEMORY.md` y los estados |
| **QA** | Worker de Orca (`--worktree current --agent antigravity --model gemini-4-neon-high`) o subagente `qa-aceptacion` (`.agents/agents/qa-aceptacion/agent.md`) | Escribe los tests de aceptación desde `spec.md` y las "Interfaces para los tests" de `plan.md`. **No lee `lib/` ni `functions/src/`** |
| **Dev** | Subagente `dev` (`.agents/agents/dev/agent.md`, `flash` / Gemini 4 Hydrogen Medium) que lanza el PM, o un worker de Orca por tarea | Implementa una tarea, tests primero. **No toca los tests de aceptación** ni puede lanzar a QA; sus dudas vuelven al PM |
| **Validador** | Worker de Orca (`--worktree current --agent antigravity --model claude-opus-5-5-high`, fallback `gemini-4-carbon-high`) o subagente `validador` (`.agents/agents/validador/agent.md`) | Valida RF por RF contra la spec. **Solo lectura** |

- **Modelos** (optimizado para cuotas de Antigravity con auditoría *cross-model*):
  - **PM**: **Gemini 4 Neon (High)** (`SDD_ROL=pm agy --agent pm --model gemini-4-neon-high`).
  - **QA**: **Gemini 4 Neon (High)** (vía Orca `--worktree current --agent antigravity --model gemini-4-neon-high`; fallback subagente `pro`).
  - **Dev**: **Gemini 4 Hydrogen (Medium)** (`model: flash` en `dev/agent.md`; worker de Orca con `--agent antigravity --model gemini-4-hydrogen-medium`).
  - **Validador**: **Claude Opus 5.5 (High)** (vía Orca `--worktree current --agent antigravity --model claude-opus-5-5-high`; fallback automático a **`gemini-4-carbon-high`** si el bucket de terceros alcanza el límite de 5 h).
- **`MEMORY.md` solo lo actualiza el PM** (al cerrar cada fase o spec). Así dos ramas en paralelo no chocan en ese archivo. Sin agente PM (sesión normal), lo actualiza esa sesión.
- **Escalado:** si un Dev con Gemini 4 Hydrogen (Medium) falla dos veces la misma tarea, o el validador encuentra el mismo bug en dos rondas, el PM repite esa tarea con **Gemini 4 Neon (High)** (`Model: "pro"` en `invoke_subagent`, o `orca orchestration worker-start --retry-of <dispatchId> --model gemini-4-neon-high`). El validador usa **Claude Opus 5.5 (High)** (o **`gemini-4-carbon-high`** si el bucket de terceros está en límite).
- **QA trabaja para la spec, no para quien lo lanza:** solo acepta cuatro encargos (tests nuevos, tests retroactivos, revisar tests concretos que el validador clasificó como "test mal", o una **adaptación mecánica** de imports y nombres fijada en el plan tras una dependencia o un renombre aprobados por el autor) y rechaza cualquier otro, como "cambia este test para que espere X". Si un test molesta a quien implementa, el camino es el validador o `/sdd-change`, nunca pedírselo a QA.
- Los subagentes empiezan sin la conversación. Al lanzarlos (`invoke_subagent`), pasa **solo rutas** de archivos y la tarea: nunca resúmenes ni lo que "quiso decir" el autor, porque les contagiarías tus puntos ciegos.
- El hook `.agents/hooks/proteger_tests_aceptacion.py` (configurado en `.agents/hooks.json`) impone los roles según el agente activo o `SDD_ROL` (`qa`, `validador` o `pm`): QA solo escribe tests en las carpetas de aceptación de una spec, con `write_file`/`edit_file` (nunca desde la terminal), y no lee la implementación; el validador no escribe; el PM no escribe en `lib/`, `test/` ni `functions/src|test/`; el resto (Dev, sesión normal, worker de Orca) no toca los tests de aceptación; **solo el PM puede lanzar a `qa-aceptacion`**; y **nadie ejecuta `firebase deploy`**.
- **Workers de Orca:** no pueden arrancar como `dev`; la tarea les indica leer `.agents/agents/dev/agent.md`. Trabajan en un worktree hijo, hacen commit en su rama y el PM integra (detalles en `pm/agent.md`). Nunca en paralelo dos tareas que toquen los `.arb`, `firestore.rules`, los fixtures compartidos o el router.

## Estados
`spec.md`, `plan.md` y `tasks.md` empiezan con una línea `Estado:`.
- **spec.md:** `borrador` → `aprobada` (**solo cuando el autor la apruebe explícitamente**; nunca por tu cuenta) → `implementada` (cuando el autor confirma la validación y sus pruebas).
- **plan.md y tasks.md:** `borrador` → `listo` (los pones tú cuando los has revisado contra la spec y la constitución) o `pendiente-autor` (si contienen una excepción; pasan a `listo` cuando el autor la aprueba). Las specs 001–015 usaban `aprobada` en plan y tareas: se leen como `listo`.
- Una fase solo empieza si la anterior lo permite: el plan exige la spec `aprobada`; las tareas, el plan `listo`; los tests y la implementación, las tareas `listo`.
- Si cambia la spec (`/sdd-change`), vuelve a `borrador`, y `plan.md` y `tasks.md` (si existen) también, hasta que se revisen.

## Plantilla de spec (spec.md)
```
# Spec NNN — <Nombre>
Estado: borrador | aprobada | implementada
## Resumen (máx. una página: qué cambia para la clienta o la admin, RF principales y lo que queda fuera)
## Contexto y objetivo
## Usuarios (clienta, admin, visitante sin sesión…)
## Historias de usuario
- HU-1. Como <rol>, quiero <acción> para <beneficio>.
## Definiciones (solo si hay términos que puedan interpretarse de varias formas)
## Requisitos funcionales
## Requisitos no funcionales
## Plataformas (qué cambia en Web y qué en Android/iOS, si algo cambia)
## Navegación (desde dónde se llega a esta funcionalidad y a dónde se puede ir)
## Casos límite
## Casos de aceptación
- CA-1 (RF-x): Dado <situación>, cuando <acción>, entonces <resultado observable>.
## Fuera de alcance
## Criterios de finalización
## Dudas abiertas
- [NECESITA ACLARACIÓN] <duda>
```
La spec describe el QUÉ y el POR QUÉ. Nada de stack, arquitectura ni nombres de archivos. Cada spec define su propia navegación. La UI se separa por plataforma (Web = landing con scroll; Android/iOS = barra de navegación inferior): si la funcionalidad se ve distinta en cada una, dilo en "Plataformas". Los **casos de aceptación** son la lista de lo que QA va a probar: cada RF tiene al menos uno, y los casos límite importantes también (rol, clienta bloqueada, sin sesión, Web frente a móvil, idioma). Lo que solo se puede comprobar a mano (notificaciones reales, tiendas, consola) se marca como **"recorrido manual"** en su CA. El autor los aprueba junto con la spec.

## Requisitos en EARS (en español)
- RF-x: CUANDO <evento>, EL SISTEMA <respuesta>.
- RF-x: SI <condición no deseada>, ENTONCES EL SISTEMA <respuesta>.
- RF-x: MIENTRAS <estado>, EL SISTEMA <respuesta>.
- RF-x: EL SISTEMA <comportamiento permanente>.

Una frase = un comportamiento. Cada RF debe ser verificable (casi un test): nada de "rápido", "intenso" o "bonito" sin un criterio medible.

## Plan (plan.md)
`Estado: borrador` · Qué parte de la spec ya existe en el código · Archivos que se crean o modifican y su responsabilidad, respetando las capas de `CLAUDE.md` (`features → data → Firebase`; solo `lib/data/` toca Firebase) · Funciones puras de lógica y validaciones (sin imports de Flutter ni Firebase, con "ahora" como parámetro) · Algoritmo en pseudocódigo · Interfaz: pantallas en Web y en Android/iOS, providers y controladores Riverpod, rutas de `go_router` y guardas · Datos: colecciones y campos de Firestore, compatibilidad con los documentos existentes, `firestore.rules` e índices (**excepción**) · Cloud Functions: contrato y reglas en Dart y TypeScript con sus casos en `test/fixtures/` · Textos nuevos en los `.arb` (ES y PT) · Decisiones justificadas con su alternativa descartada · **Interfaces para los tests** · Estrategia de tests (qué test cubre cada RF) · Pasos manuales para el autor. Indica qué RF cubre cada parte. Una dependencia nueva es siempre decisión del autor.

**Interfaces para los tests:** las firmas públicas exactas que usarán los tests de aceptación: funciones puras con sus parámetros y tipos, modelos (constructores, `fromMap`/`toMap`), métodos de repositorio y de los fakes de `test/helpers/` que haya que añadir o cambiar, providers y controladores (con sus estados y resultados), rutas, las **claves de los `.arb`** y los `Key` de los widgets que el test busca, los parámetros de `pumpApp`/`pumpWebApp`/`pumpMobileApp` que hagan falta y, si cambian las funciones, las funciones exportadas de `functions/src/` y su petición/respuesta. Es lo único del código que QA conoce: si falta algo, QA no puede escribir el test. Si los tests de aceptación necesitan un helper o un fake nuevo, el plan lo pone en una tarea del Dev **antes** de lanzar a QA.

**Adaptación mecánica de los tests de aceptación** (solo si una dependencia o un renombre aprobados por el autor obligan a cambiar imports o nombres en los tests de aceptación): la lista exacta de sustituciones y las carpetas afectadas. La aplica QA (encargo 4), nunca el Dev; el validador comprueba que el diff de esas carpetas no cambia nada más.

## Tareas (tasks.md)
```
Estado: borrador

- [ ] **Tn. <Descripción>.** RF-x, RF-y
  - Tests: <tests unitarios o de widget de la tarea, en test/ replicando lib/ (o en functions/test/)>.
  - Hecho cuando: <comprobación verificable; si la tarea completa un RF, sus casos de aceptación en verde>.
```
Máximo 20-30 min por tarea, en orden de dependencia. Si salen más de 10, propón dividir la spec. Marca qué tareas pueden ir en paralelo y cuáles no (`.arb`, reglas, fixtures, router, mismos archivos).

## Tests de aceptación (`/sdd-tests`, subagente `qa-aceptacion`)
- App: un archivo por área en `test/acceptance/NNN-nombre/`, terminado en `_test.dart`. Funciones: `functions/test/acceptance/NNN-nombre/*.test.ts`. Cada test lleva el id del caso en el nombre (`'CA-3 (RF-5): ...'`).
- A partir de los casos de aceptación de la spec y de las "Interfaces para los tests" del plan. Sin leer la implementación. Montan la app con los helpers de `test/helpers/` (ver `test/acceptance/README.md`).
- **Tests nuevos:** deben fallar antes de implementar (en rojo).
- **Tests retroactivos** (spec ya `implementada`, opcionales): se ejecutan y se informa de cuáles fallan, sin "arreglarlos" para que pasen. Las specs 001–015 no tienen "Interfaces para los tests" ni casos de aceptación: antes de lanzar a QA, **otra sesión** (no la de QA) añade al `plan.md` esa sección con las firmas públicas que ya existen (solo firmas) y a `spec.md` los casos de aceptación derivados de sus RF. Esos casos los revisa el autor, porque son nuevos.
- Nunca Firebase real, "ahora" fijado, fakes escritos a mano, sin dependencias nuevas.

## Implementación (tests primero)
Una sola tarea cada vez:
1. Escribe primero los tests de la tarea (en `test/` replicando `lib/`, o en `functions/test/`) y ejecútalos: deben fallar (rojo).
2. Escribe el código hasta que pasen (verde). Prohibido avanzar con tests en rojo.
3. Si cambian los `.arb`, añade las claves al final como texto y ejecuta `flutter gen-l10n`. Si cambia una regla compartida, Dart y TypeScript a la vez, con su caso en `test/fixtures/`. Si cambian las reglas (excepción: pregunta antes), actualiza `rules-check.md`.
4. `dart format lib test` → `flutter analyze` sin errores ni avisos → `flutter test` (los de la tarea y los de aceptación de los RF que completa, en verde) → si tocó `functions/`, `npm test` y `npm run build`.
5. Marca la tarea y PARA.

Nunca modifiques los tests de aceptación. Si uno te parece incorrecto, para y dilo. Firebase en los tests: los repositorios reciben `FirebaseFirestore`/`FirebaseAuth` por constructor; en los tests se inyectan fakes.

## Validación (`/sdd-validate`, subagente `validador`)
La hace el subagente `validador`, nunca la sesión que implementó. Cada RF se verifica:
- con `flutter test` y, si aplica, `npm test` (todos en verde), revisando que cada caso de aceptación tiene su test;
- revisando el código contra el RF y sus casos límite (y que Dart y TypeScript digan lo mismo);
- **interfaz**: con un recorrido manual con los pasos exactos para que el autor lo ejecute y confirme: en Android/iOS con `flutter run`, en Web con `flutter run -d chrome --web-port 5050`. Incluye tema claro y oscuro, español y portugués, y ancho menor y mayor de 900 px en Web cuando la spec lo afecte.

Además:
- Revisa los cambios en las carpetas de aceptación desde que QA las escribió (`git log`/`git diff`): señala tests borrados, saltados (`skip`), debilitados o con un fake que sustituye justo el código que se prueba.
- Clasifica cada test que falla: **(1) bug** en la implementación, **(2) test mal** (QA entendió mal la spec) o **(3) spec ambigua** (propón la aclaración con `/sdd-change`).
- Máximo 3 rondas de corrección (el PM decide: bug → Dev, test mal → QA, spec ambigua → `/sdd-change`); si no se cierra, para y pregunta.
- El validador termina con un informe para el autor: veredicto por RF, fallos clasificados, los recorridos manuales y los pasos manuales pendientes (despliegue, `rules-check.md`, consola).
