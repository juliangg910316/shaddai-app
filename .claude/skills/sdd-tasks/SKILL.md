---
name: sdd-tasks
description: SDD · Divide el plan en tareas pequeñas y verificables
argument-hint: <NNN-nombre>
disable-model-invocation: true
---

Si specs/$0/plan.md no está en "Estado: listo" (o "aprobada" en las specs anteriores a la 016), para y avísame. No modifiques código.

A partir de specs/$0/spec.md y specs/$0/plan.md, genera specs/$0/tasks.md
con "Estado: borrador", siguiendo el formato de la skill sdd:
- Tareas pequeñas (máx. 20-30 min cada una), en orden de dependencia.
- Si los tests de aceptación necesitan helpers o fakes nuevos en test/helpers/, la primera tarea los crea.
- Cada una con los RF que cubre, sus tests unitarios o de widget (tests primero) y una línea
  "Hecho cuando:" verificable.
- Indica qué tareas pueden ir en paralelo y cuáles no (tocan los .arb, firestore.rules, los
  fixtures compartidos, el router o los mismos archivos).
- Checkboxes.
- Intenta que no sean más de 10: si salen más, propón dividir la spec.

Pon tasks.md en "Estado: listo" y muéstrame las tareas, sin esperar aprobación. Si al dividir
aparece una excepción de la skill sdd, ponlo en "Estado: pendiente-autor" y espera.
