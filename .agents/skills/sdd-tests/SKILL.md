---
name: sdd-tests
description: SDD · Tests de aceptación de una spec con el subagente QA, que no lee la implementación (uso - /sdd-tests 016-nombre)
---

Usa la skill sdd. No escribas tú los tests: los escribe el subagente `qa-aceptacion`.
Solo el PM puede lanzarlo (`agy --agent pm`, o una sesión con `SDD_ROL=pm`): en otra sesión el hook lo bloquea.

1. Si specs/$0/spec.md no está "aprobada" ni "implementada", para y avísame.
2. Si la spec no tiene casos de aceptación o plan.md no tiene la sección "Interfaces para los
   tests" (pasa en las specs anteriores a la 016), para y dímelo: hay que añadirlos antes
   (ver "Tests retroactivos" en la skill sdd).
3. Lanza a **`qa-aceptacion`** con **Claude Sonnet 5.5 (High)** vía Orca en `--worktree current`
   (`--agent antigravity --model claude-sonnet-5-5-high`, ver cabecera en `.agents/agents/pm/agent.md`),
   o con `invoke_subagent` (`TypeName: "qa-aceptacion"`) si no estás en Orca. En el prompt pasa
   **solo** la carpeta de la spec (`specs/$0/`) y si los tests son nuevos (spec "aprobada") o
   retroactivos (spec "implementada"). Nada de resúmenes ni explicaciones tuyas.
4. Muéstrame su informe tal cual y, debajo, tu propuesta para cada fallo o hueco que señale
   (también lo que eche en falta en `test/helpers/`, que lo añade un `dev`).
   No cambies los tests ni el código sin que yo lo diga.
