---
name: sdd-implement
description: SDD · Implementa UNA tarea de una spec con tests primero (uso - /sdd-implement 016-nombre T3)
argument-hint: <NNN-nombre> <Tn>
disable-model-invocation: true
---

Si specs/$0/spec.md no está "aprobada" o specs/$0/tasks.md no está en "Estado: listo" (o "aprobada"
en las specs anteriores a la 016), para y avísame.

Si esta sesión es el PM (`claude --agent pm`), no implementes: lanza el subagente `dev` con la
herramienta Agent pasándole solo `specs/$0/` y la tarea `$1`, y muéstrame su informe. Lo que sigue
es para una sesión normal que implementa ella misma.

Implementa SOLO la tarea $1 de specs/$0/tasks.md, siguiendo specs/$0/plan.md,
docs/constitution.md, CLAUDE.md y la skill sdd.

1. Escribe primero los tests de la tarea (en test/ replicando lib/, o en functions/test/) y
   ejecútalos: muéstrame que fallan (rojo).
2. Escribe el código de la tarea hasta que pasen (verde). Si necesitas desviarte del plan, para y pregúntame.
3. Si cambian los .arb, añade las claves al final como texto y ejecuta `flutter gen-l10n`. Si cambian
   colecciones o campos de Firestore, asegúrate de que los documentos existentes se siguen leyendo y
   actualiza firestore.rules y rules-check.md si el plan lo dice. Si cambia una regla compartida,
   Dart y TypeScript a la vez, con su caso en test/fixtures/.
4. Ejecuta `dart format lib test`, `flutter analyze` y `flutter test` (y, si tocaste functions/,
   `cd functions && npm test && npm run build`), y muéstrame el resultado: sin errores, avisos ni «info», los
   tests de la tarea en verde y los de aceptación de los RF que completa esta tarea también. Nunca
   modifiques test/acceptance/ ni functions/test/acceptance/: si un test de aceptación te parece
   incorrecto, para y dímelo.
5. Marca $1 como hecha en tasks.md e indica qué RF cubre.
6. Actualiza MEMORY.md si hubo una decisión o un error a evitar.

Después PÁRATE. No empieces la siguiente tarea. No despliegues nada.
