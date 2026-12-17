---
name: sdd-status
description: SDD · Dónde estamos - fase actual y siguiente paso de una spec
argument-hint: <NNN-nombre>
disable-model-invocation: true
---

Lee specs/$0/ (spec.md, plan.md y tasks.md, los que existan) y MEMORY.md.
Dime en pocas líneas:
1. En qué fase del flujo SDD está esta spec y su estado.
2. Tareas hechas y pendientes (x de y) y si existen los tests de aceptación
   (test/acceptance/$0/ y, si aplica, functions/test/acceptance/$0/).
3. El siguiente paso exacto, con el comando /sdd-* que debo ejecutar (o, con el agente PM,
   qué hará a continuación), y los pasos manuales pendientes (despliegue, rules-check.md).

No modifiques ningún archivo.
