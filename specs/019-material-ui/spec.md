# Spec 019 — Migración a la UI desacoplada de Flutter (material_ui)
Estado: implementada

> Enmienda aprobada por el autor el 2026-12-22 (durante el plan): RF-1 y CA-1 admiten un único puente aislado hacia el Material antiguo para el calendario de Reservas (ver «Casos límite»).
>
> Segunda enmienda aprobada por el autor el 2026-12-22 (durante la implementación): RF-8 admite que cambie la pantalla de dirección desconocida (ver «Casos límite»).

## Resumen
Desde Flutter 3.47 los widgets Material y Cupertino ya no forman parte del núcleo del SDK: viven en los paquetes oficiales `material_ui` y `cupertino_ui`, y los imports antiguos (`package:flutter/material.dart` y las localizaciones Material/Cupertino del SDK) están marcados como obsoletos. Con Flutter 3.50.2 el análisis estático da 217 avisos por eso (93 en el código de la app, 120 en los tests, 4 en las herramientas), y el CI tuvo que dejar de fallar por los avisos de tipo «info».

Esta spec migra todo el proyecto a los paquetes nuevos **sin ningún cambio visible ni de comportamiento** para la clienta, la admin o la visitante: misma apariencia, mismos textos, mismos idiomas, mismas pantallas en Web y en Android/iOS.

- **RF principales:** la app usa solo la UI desacoplada (RF-1, RF-2); las localizaciones Material y Cupertino se siguen registrando en español y portugués (RF-3); el análisis queda sin avisos (RF-4); el CI vuelve a fallar con cualquier aviso, también los «info» (RF-5); los tests de aceptación de las specs 016–018 solo cambian su import (RF-6); la constitución nombra los paquetes nuevos (RF-7).
- **Fuera:** adoptar componentes o estilos nuevos de `material_ui`, actualizar otras dependencias, cambiar la versión de Flutter.

## Contexto y objetivo
Los imports obsoletos seguirán funcionando un tiempo, pero Flutter los eliminará en una versión futura; entonces la app dejaría de compilar. Además, con 217 avisos de fondo, un aviso nuevo y relevante pasa desapercibido, y el CI tolera los «info» desde el commit «CI con Flutter 3.50.2 y flutter analyze sin fallar por infos». El objetivo es dejar el proyecto al día, con el análisis a cero y la puerta del CI otra vez estricta, sin que nadie que use la app note la diferencia.

Decisiones del autor (2026-12-21):
- Migración **solo técnica** (sin componentes nuevos).
- Se añaden **`material_ui` y `cupertino_ui`** (dos dependencias nuevas, aprobadas con esta spec): aunque la app no usa widgets Cupertino, se mantienen sus localizaciones para que ningún texto del sistema salga en inglés en iOS.
- El CI vuelve a ser estricto (sin tolerar «info»).
- QA aplica la adaptación mecánica del import en los tests de aceptación de las specs 016–018 (encargo 4), y solo eso.
- El principio 1 de la constitución nombra `material_ui` y `cupertino_ui` dentro del stack.

## Usuarios
- **Clienta, admin y visitante sin sesión:** no notan ningún cambio.
- **Autor / desarrolladores:** el proyecto compila sin APIs obsoletas y el CI les avisa de cualquier aviso nuevo.

## Historias de usuario
- HU-1. Como autor, quiero que el proyecto use los paquetes de UI que Flutter separó del núcleo, para que siga compilando cuando Flutter quite los imports antiguos.
- HU-2. Como autor, quiero que el análisis estático quede sin avisos y que el CI falle con cualquiera, para ver enseguida un aviso nuevo.
- HU-3. Como clienta o admin, quiero que la app se vea y funcione exactamente igual tras la migración.

## Definiciones
- **UI desacoplada:** los paquetes oficiales `material_ui` y `cupertino_ui`, que contienen lo que antes eran las bibliotecas Material y Cupertino del SDK de Flutter.
- **Import obsoleto:** cualquier uso de una biblioteca o símbolo del SDK que el análisis marca como obsoleto con la indicación de usar `material_ui` o `cupertino_ui` en su lugar.
- **Proyecto:** el código de la app, sus tests (incluidos los de aceptación y los helpers) y las herramientas de generación de imágenes del repositorio. Las Cloud Functions no se ven afectadas.

## Requisitos funcionales
- RF-1: EL SISTEMA no contiene ningún import obsoleto de la biblioteca Material del SDK en el proyecto, salvo un único puente aislado que solo usa el calendario de Reservas; todo uso de Material en el código propio viene de `material_ui`.
- RF-2: EL SISTEMA no usa ningún símbolo obsoleto que el análisis indique sustituir por su equivalente de `material_ui` o `cupertino_ui` (incluidos los archivos de localización generados), salvo dentro del puente aislado del calendario, donde el uso está silenciado y explicado.
- RF-3: EL SISTEMA registra las localizaciones Material y Cupertino de `material_ui` y `cupertino_ui` para español y portugués, de modo que los textos propios de los widgets del sistema (selector de fecha, diálogos, tooltips, menús) salen en el idioma elegido, igual que antes de la migración.
- RF-4: CUANDO se ejecuta el análisis estático sobre el proyecto, EL SISTEMA no informa de ningún error, aviso ni «info».
- RF-5: CUANDO el CI analiza un PR, EL SISTEMA hace fallar el paso de análisis si hay cualquier error, aviso o «info».
- RF-6: EL SISTEMA mantiene los tests de aceptación de las specs 016, 017 y 018 idénticos salvo la línea del import de Material, sustituida por la de `material_ui`.
- RF-7: EL SISTEMA (la constitución) nombra `material_ui` y `cupertino_ui` como parte de Flutter en el principio 1, «Stack mínimo».
- RF-8: EL SISTEMA conserva la apariencia y el comportamiento de todas las pantallas (salvo la de dirección desconocida, ver «Casos límite») en Web y en Android/iOS, en tema claro y oscuro y en español y portugués: toda la batería de tests existente pasa sin cambiar ninguna comprobación.

## Requisitos no funcionales
- RNF-1: Sin más dependencias nuevas que `material_ui` y `cupertino_ui`, en versiones compatibles con Flutter 3.50.2 y con las dependencias actuales (sin forzar actualizaciones de otros paquetes).
- RNF-2: El cambio en los tests (de la app y de aceptación) es mecánico: imports y, solo si el análisis lo exige, nombres de símbolos; ninguna comprobación se añade, se quita ni se debilita.
- RNF-3: La puerta de cada tarea sigue siendo: `dart format lib test` sin cambios, análisis sin errores ni avisos (y ahora sin «info»), todos los tests en verde.
- RNF-4: Se sigue cumpliendo el contraste WCAG AA y la prohibición de colores y fuentes fijos en las vistas (sus tests siguen en verde).

## Plataformas
Ningún cambio visible ni en Web ni en Android/iOS. La migración afecta igual a las dos.

## Navegación
Sin cambios: mismas rutas, misma barra inferior en Android/iOS, misma landing con barra superior en Web.

## Casos límite
- **Localizaciones generadas:** los archivos de localización que genera Flutter también usan una localización obsoleta; tras regenerarlos (al cambiar un `.arb`) no deben volver a aparecer avisos.
- **Herramientas del repositorio** (generadores de icono, splash, imagen OG, capturas de tienda): también se migran; deben seguir generando las mismas imágenes.
- **Dependencias de terceros con el Material antiguo** (decisión del autor, 2026-12-22): el calendario de Reservas viene de un paquete que aún usa el Material antiguo y, sin un ancestro de ese Material, sus flechas de mes fallan. Se envuelve solo ese calendario en un puente aislado (un único archivo con el único import antiguo del proyecto, silenciado y explicado), que se retirará cuando ese paquete publique una versión migrada. Ningún otro paquete de terceros que pinte la app lo necesita.
- **Pantalla de dirección desconocida** (decisión del autor, 2026-12-22): al abrir una dirección que no existe se ve la pantalla por defecto de `go_router`, que al reconocer la app migrada pasa a su versión Material («Page Not Found» en una barra superior y un botón de texto «Home»). Se acepta ese cambio; sigue en inglés y llevando al inicio, como antes.
- **Símbolos sin equivalente directo:** si algún símbolo del SDK obsoleto no tiene un sustituto con el mismo comportamiento en `material_ui`/`cupertino_ui`, se para y se pregunta al autor (no se cambia el comportamiento para esquivarlo).
- **Tests de aceptación de specs anteriores a la 016:** no existen carpetas de aceptación previas; los tests de la app anteriores los migra el Dev como cualquier otro archivo.
- **Rama con trabajo en paralelo:** un archivo nuevo que alguien añada con el import antiguo hará fallar el CI estricto (comportamiento esperado, RF-5).

## Casos de aceptación
- CA-1 (RF-1): Dado el proyecto migrado, cuando se busca el import de la biblioteca Material del SDK en el código de la app, los tests y las herramientas, entonces solo aparece en el archivo del puente aislado del calendario (exactamente uno).
- CA-2 (RF-2, RF-4): Dado el proyecto migrado, cuando se ejecuta el análisis estático, entonces termina con «No issues found» (0 errores, 0 avisos, 0 «info»).
- CA-3 (RF-2, caso límite): Dado el proyecto migrado, cuando se regeneran las localizaciones desde los `.arb` y se vuelve a ejecutar el análisis, entonces sigue sin informar de nada.
- CA-4 (RF-3): Dada la app con el idioma en español, cuando se abre el selector de fecha de la agenda de la admin, entonces sus textos propios (botones de aceptar y cancelar, encabezado) están en español.
- CA-5 (RF-3): Dada la app con el idioma en portugués, cuando se abre el mismo selector de fecha, entonces sus textos propios están en portugués.
- CA-6 (RF-3): Dada la app montada en español y en portugués, cuando se piden las localizaciones Material y Cupertino del contexto, entonces ambas existen y corresponden al idioma elegido.
- CA-7 (RF-5): Dado el flujo del CI, cuando se lee el paso de análisis, entonces no tolera los «info» (ya no ejecuta el análisis con la opción que los ignora). *(Comprobación por lectura del flujo; que un «info» haga fallar el PR es **recorrido manual**.)*
- CA-8 (RF-6): Dado el historial de git, cuando se compara cada test de aceptación de las specs 016–018 con su versión anterior a esta spec, entonces la única diferencia es la línea del import de Material.
- CA-9 (RF-7): Dada la constitución, cuando se lee el principio 1, entonces nombra `material_ui` y `cupertino_ui` como parte de Flutter.
- CA-10 (RF-8): Dado el proyecto migrado, cuando se ejecuta toda la batería de tests, entonces pasa entera, y el diff de los tests existentes solo cambia imports (y nombres de símbolos si el análisis lo exige).
- CA-11 (RF-8, **recorrido manual**): Dada la app en Android/iOS y en Web (`--web-port 5050`), en tema claro y oscuro, en español y portugués, y en Web por debajo y por encima de 900 px, cuando el autor recorre Inicio/landing, Servicios, Reservas (reservar y editar), Perfil y el panel de la admin (agenda con su selector de fecha, clientas, ajustes, cierres, tienda y facturas), entonces todo se ve y se comporta igual que antes (salvo la pantalla de dirección desconocida, ver «Casos límite»).
- CA-12 (caso límite, **recorrido manual**): Dadas las herramientas de generación de imágenes, cuando el autor las ejecuta, entonces producen las mismas imágenes que antes (sin diff en los archivos generados).

## Fuera de alcance
- Adoptar componentes, estilos o temas nuevos de `material_ui`.
- Actualizar Flutter, Dart u otras dependencias (incluidos `cupertino_icons` y `flutter_localizations`, salvo que sea imprescindible para compilar; si lo fuera, se pregunta).
- Cambios en las Cloud Functions, Firestore, reglas o índices.
- Retirar `dependency_overrides` existentes.

## Criterios de finalización
- Todos los CA automáticos en verde; CA-11 y CA-12 confirmados por el autor.
- Análisis estático sin ningún aviso y CI estricto.
- `CLAUDE.md` y `MEMORY.md` reflejan que la UI viene de `material_ui`/`cupertino_ui` y que el CI no tolera «info».
- Constitución actualizada (principio 1).

## Dudas abiertas
Ninguna.
