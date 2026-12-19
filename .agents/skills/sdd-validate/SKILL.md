---
name: sdd-validate
description: SDD · Valida la spec RF por RF con el subagente validador (tests + recorrido en Web y en Android o iOS)
---

Usa la skill sdd. No valides tú: valida el subagente `validador`, que no participó en la implementación.

1. Lanza al **`validador`** con **Claude Opus 5.5 (High)** vía Orca en `--worktree current`
   (`--agent antigravity --model claude-opus-5-5-high`, ver cabecera en `.agents/agents/pm/agent.md`;
   si el bucket de terceros llega al límite de 5 h, relanza con `--model gemini-4-carbon-high`),
   o con `invoke_subagent` (`TypeName: "validador"`) si no estás en Orca. En el prompt pasa **solo**
   la carpeta de la spec (`specs/$0/`). Nada de resúmenes ni de lo que se hizo.
2. Muéstrame su informe tal cual: veredicto, RF por RF, fallos clasificados (bug / test mal /
   spec ambigua), cambios sospechosos en los tests de aceptación, los recorridos manuales que debo
   hacer (Web y Android/iOS) y los pasos manuales pendientes (despliegue, rules-check.md, consola).
3. Para cada fallo, propón el siguiente paso: bug → corregir el código (sin tocar los tests de
   aceptación); test mal → lanzar `qa-aceptacion` con el encargo "revisar los tests <nombres> de
   specs/$0/, clasificados como test mal por el validador" (solo eso: QA decide con la spec si los
   cambia); spec ambigua → `/sdd-change`. Máximo 3 rondas; si no se cierra, para y pregúntame.
   NO arregles nada sin que yo lo diga.
4. Cuando el veredicto sea CUMPLIDA (o PENDIENTE DE RECORRIDO MANUAL) y yo confirme mis pruebas
   manuales, cambia el estado de la spec a "implementada" y actualiza MEMORY.md.

Specs anteriores a la 016 (sin tests de aceptación): el validador lo indica y valida con los tests
que ya existen en test/ y functions/test/.
