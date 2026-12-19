# AGENTS.md — Studio Shaddai (`shaddai-app`)

Guía de entrada para agentes de **Antigravity (`agy`)** y workers de **Orca** (`--agent antigravity`).

## Documentación de referencia
- **`CLAUDE.md`**: arquitectura detallada, convenciones, providers, modelo de datos de Firestore, Cloud Functions y comandos. Léelo antes de implementar (excepción: el subagente `qa-aceptacion` **no** debe usar `CLAUDE.md` para decidir qué espera un test).
- **`docs/constitution.md`**: principios innegociables del proyecto.
- **`docs/ESPECIFICACION.md`**: visión global del producto y requisitos comunes.
- **`MEMORY.md`**: estado actual, decisiones y errores a evitar (con el agente PM, solo el PM lo actualiza).

## Reglas esenciales de arquitectura y calidad
- **Capas (`features → data → Firebase`)**: solo `lib/data/` toca Firebase. Nunca `FirebaseFirestore.instance` desde una vista.
- **Lógica pura**: reglas de negocio en `logic/` o `core/`, sin Flutter ni Firebase, recibiendo `"ahora"` como parámetro. Hora del salón: Curitiba (`-3 h`, `salon_time.dart`).
- **UI separada por plataforma**: Web (landing con scroll y `WebTopBar`) vs. Android/iOS (`NavigationBar` de 4 pestañas) sobre los mismos providers. Sin colores ni fuentes hardcodeados (`context.brand` y `AppText`, contraste WCAG AA).
- **Idiomas**: todos los textos en `lib/l10n/app_es.arb` y `app_pt.arb` (editar como texto, nunca con `json.dump`) y ejecutar `flutter gen-l10n`. Docs, comentarios y commits en español; código en inglés.
- **Paridad Dart / TypeScript**: si cambia una regla de agenda o seña, actualizar ambos lados y añadir el caso en `test/fixtures/*.json`.
- **Verificación obligatoria**:
  - `dart format lib test` (nunca `dart format .`)
  - `flutter analyze` (cero errores ni avisos)
  - `flutter test`
  - Si cambia `functions/`: `cd functions && npm test && npm run build`
- **Nunca desplegar**: ningún agente ejecuta `firebase deploy`, `firestore:delete` ni `functions:delete`. El orden de despliegue (`funciones → app → reglas`) lo sigue el autor.

## Equipo SDD en Antigravity y Orca
Configuración en `.agents/` (`.claude/` se conserva como respaldo para Claude Code):

| Rol | Agente | Frontmatter (`model`) | Modelo CLI / Orca | Uso |
| --- | --- | --- | --- | --- |
| **PM** | `.agents/agents/pm/agent.md` | `pro` | `gemini-4-neon-high` | Sesión principal (`SDD_ROL=pm agy --agent pm --model gemini-4-neon-high`), coordina spec/plan/tareas e integra |
| **QA** | `.agents/agents/qa-aceptacion/agent.md` | `pro` | `gemini-4-neon-high` | Worker de Orca en `--worktree current` (`--agent antigravity --model gemini-4-neon-high`) o subagente: tests de aceptación sin leer `lib/` ni `functions/src/` |
| **Dev** | `.agents/agents/dev/agent.md` | `flash` | `gemini-4-hydrogen-medium` | Subagente o worker de Orca (`--agent antigravity --model gemini-4-hydrogen-medium`); escala a `pro` / `gemini-4-neon-high` tras 2 fallos |
| **Validador** | `.agents/agents/validador/agent.md` | `pro` | `claude-opus-5-5-high` (fallback `gemini-4-carbon-high`) | Worker de Orca en `--worktree current` (`--agent antigravity --model claude-opus-5-5-high`; si el bucket de terceros llega al límite, `gemini-4-carbon-high`) o subagente de solo lectura: valida RF por RF contra `spec.md` |

- Skills SDD en `.agents/skills/sdd*/SKILL.md`.
- Hook de protección en `.agents/hooks.json` → `.agents/hooks/proteger_tests_aceptacion.py`.
