# Tests de aceptación

Una carpeta por spec (`NNN-nombre/`), con los tests que prueban sus casos de aceptación (CA-n). Si la spec cambia las Cloud Functions, sus tests de aceptación van en `functions/test/acceptance/NNN-nombre/`.

- Los escribe **solo el subagente `qa-aceptacion`** (`/sdd-tests NNN-nombre`, desde `claude --agent pm`), o una sesión lanzada a mano con `SDD_ROL=qa claude`.
- Se escriben a partir de `specs/NNN-nombre/spec.md` y de las "Interfaces para los tests" de su `plan.md`, sin leer la implementación (`lib/`, `functions/src/`).
- Quien implementa **no los modifica** (constitución, principio 7). El hook `.claude/hooks/proteger_tests_aceptacion.py` lo bloquea en Claude Code.
- QA solo escribe tests dentro de la carpeta de una spec y solo acepta encargos de esa spec (tests nuevos, retroactivos, revisar tests que el validador marcó como "test mal" o una adaptación mecánica de imports y nombres fijada en el plan tras una dependencia aprobada).
- Los tests de las specs 001–015 siguen donde estaban (`test/features/`, `test/core/`…): los escribió quien implementó, antes de que existiera este rol.

## Cómo montar la app en un test (para QA)
- **Nunca Firebase real.** Los repositorios y las funciones se sustituyen por los dobles de `test/helpers/` (`fake_auth.dart`, `fake_session.dart`, `fake_booking.dart`, `fake_config.dart`, `fake_price_list.dart`, `fake_agenda.dart`, `fake_push.dart`, `fake_error_reporter.dart`).
- **Pantallas:** `pumpApp` (`test/helpers/pump_app.dart`) monta la app real con preferencias en memoria; `pumpWebApp` y `pumpMobileApp` (`test/helpers/pump_web_app.dart`) usan el router real en Web o en móvil, empiezan en la dirección pedida, cargan las fuentes reales y piden reducir el movimiento. Los tres inyectan por defecto `FakePushRepository`, `FakeAgendaFunctions.linked` y `FakeErrorReporter` (parámetros `pushRepository:`, `agendaFunctions:`, `errorReporter:`).
- **Sin pantalla:** un `ProviderContainer` que reserve, edite o guarde un cierre necesita `agendaFunctionsProvider.overrideWith(FakeAgendaFunctions.linked)`; sin él llama a la función real y da `failed` (y un test que espera `failed` pasaría por accidente).
- **"Ahora" fijo:** `clockProvider` / `salonNowProvider`; nunca `DateTime.now()`. El salón está en Curitiba (−3 h).
- **Plataforma:** los tests corren como Android; para ver lo de Apple, sustituye el provider que fije el plan.
- **Casos compartidos** entre Dart y TypeScript: `test/fixtures/*.json`.
- Un caso por test: volver a montar la app con otras sustituciones dentro del mismo test no las aplica.
