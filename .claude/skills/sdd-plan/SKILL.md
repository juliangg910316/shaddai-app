---
name: sdd-plan
description: SDD · Genera el plan técnico de una spec aprobada
argument-hint: <NNN-nombre>
disable-model-invocation: true
---

Lee docs/constitution.md, CLAUDE.md, MEMORY.md, docs/ESPECIFICACION.md y specs/$0/spec.md, y el código relacionado. Usa la skill sdd.
NO escribas código.

Si la spec no está en "Estado: aprobada" o tiene dudas abiertas, para y avísame.

Genera specs/$0/plan.md con "Estado: borrador" y: qué parte de la spec ya existe en el código,
archivos que se crean o modifican y la responsabilidad de cada uno (capas features → data → Firebase),
funciones puras de lógica y validaciones (sin Flutter ni Firebase, con "ahora" como parámetro),
algoritmo en pseudocódigo, cómo se pinta en la interfaz (pantallas en Web y en Android/iOS,
providers y controladores Riverpod, rutas y guardas de go_router), cambios en Firestore
(colecciones, campos, compatibilidad con los documentos existentes, firestore.rules e índices),
cambios en las Cloud Functions (contrato, reglas en Dart y TypeScript con sus casos en test/fixtures/),
textos nuevos en los .arb (ES y PT), decisiones técnicas justificadas (con su alternativa descartada),
la sección "Interfaces para los tests" (firmas públicas exactas, claves de los .arb, Key de los widgets,
helpers y fakes de test/helpers/ que se añaden), estrategia de tests (qué test cubre cada RF y qué fakes
se usan para Firebase) y los pasos manuales para el autor (despliegue, rules-check.md, consola).

Todo debe respetar la constitución y cubrir todos los RF, los casos de aceptación y los requisitos
comunes. Marca qué RF cubre cada parte.

Revisa tú mismo el plan contra la spec y la constitución. Si incluye una excepción de la skill sdd
(dependencia nueva; cambio de colecciones, campos, firestore.rules o índices; cambio del contrato de
una Cloud Function; cambio de arquitectura o de la constitución), ponlo en "Estado: pendiente-autor",
explícame la excepción y espera. Si no, ponlo en "Estado: listo" y dame un resumen de 3-5 líneas,
sin esperar aprobación.
