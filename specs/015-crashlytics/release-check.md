# Pasos manuales de los informes de errores (spec 015)

Lo que no se comprueba con `flutter test`: la consola de Firebase, los informes que llegan de verdad y las fichas de las tiendas (plan § 10). Los informes solo salen de Android/iOS en modo publicación (RF-11, RF-14), así que todo se prueba con una compilación de publicación en un dispositivo.

## 1. Activar Crashlytics (RF-1)

- [ ] Firebase Console → proyecto → **Crashlytics** → activarlo para la app de Android y la de iOS. Hasta que llega el primer informe, la consola muestra «Esperando datos».
- [ ] Opcional: **Alertas** de Crashlytics por correo (nuevos problemas, regresiones). Se configuran en la consola, sin código, y no forman parte de la spec.

## 2. Prueba con una compilación de publicación (RF-1 a RF-10, RF-12)

Se hace con una compilación **solo para la prueba**, con un punto temporal que provoca los errores. Ese cambio no se sube a git ni a las tiendas.

1. Punto temporal en `lib/main.dart`, justo después de `installErrorHandlers(reporter);`:

   ```dart
   // PRUEBA 015: no publicar.
   Future<void>.delayed(const Duration(seconds: 20), () {
     reporter.record(StateError('prueba 015 controlado'), StackTrace.current,
         reason: 'prueba 015');                                // controlado
     Future<void>.error(StateError('prueba 015 no controlado')); // no controlado
   });
   Future<void>.delayed(const Duration(seconds: 40), () {
     FirebaseCrashlytics.instance.crash();                     // cierre
   });
   ```

   (`FirebaseCrashlytics` se importa de `package:firebase_crashlytics/firebase_crashlytics.dart` solo para la prueba.)
2. Compilar e instalar en modo publicación en un dispositivo real:
   - **Android:** `flutter run --release` con el teléfono conectado, o la versión de prueba interna de Play.
   - **iOS:** `flutter run --release` en un iPhone, o TestFlight cuando la cuenta de Apple esté lista (spec 013). La fase «Crashlytics dSYM» sube los símbolos al compilar.
3. Entrar con una cuenta de clienta, ir a **Reservas** y esperar: a los 20 s llegan los dos errores; a los 40 s la app se cierra.
4. Volver a abrir la app (Crashlytics envía el cierre al abrirla de nuevo) y esperar unos minutos.
5. En la consola, en Android y en iOS:
   - [ ] Un **cierre** (RF-1), con la versión, la compilación, el sistema, el modelo y la fecha (RF-5).
   - [ ] Un error **no fatal** «prueba 015 no controlado» con la clave `kind = uncaught` (RF-2).
   - [ ] Un error **no fatal** «prueba 015 controlado» con `kind = caught` y `reason = prueba 015` (RF-3).
   - [ ] Identificador del usuario = el uid de la cuenta; claves `role = cliente` y `screen = /booking` (RF-7, RF-9).
   - [ ] En iOS, la traza con nombres de funciones legibles, no solo direcciones (RF-6).
   - [ ] Ningún nombre, correo ni WhatsApp en ningún campo (RF-10).
6. **Sin red (RF-12):** activar el modo avión, provocar otra vez los errores (cambiar el texto, p. ej. «prueba 015 sin red»), volver a abrir la app **con** conexión y comprobar que esos informes llegan.
7. **Cerrar la sesión (RF-8):** salir de la cuenta, provocar el error controlado y comprobar que llega sin identificador de usuario y con `role = none`.
8. Quitar el punto temporal (`git checkout lib/main.dart`) y comprobar que `git status` no lo muestra.

## 3. En desarrollo no llega nada (RF-11)

- [ ] Con el mismo punto temporal, `flutter run` (modo desarrollo) en Android o iOS: los errores salen en la consola de `flutter run` y **no** aparecen en Crashlytics al cabo de unos minutos.
- [ ] En la web (`flutter run -d chrome --web-port 5050`), igual: solo en la consola del navegador (RF-14).

## 4. Fichas de las tiendas (RF-15)

Está en `specs/013-publicacion/release-check.md` § 8: «Seguridad de los datos» de Play (registros de fallos y diagnóstico) y App Privacy de Apple (Crash Data y Other Diagnostic Data).

## Resultado

| Comprobación | Android | iOS | Fecha |
| --- | --- | --- | --- |
| Cierre | ✅ | pendiente | 2026-12-09 |
| No controlado | ✅ | pendiente | 2026-12-09 |
| Controlado | ✅ | pendiente | 2026-12-09 |
| Cuenta, rol y pantalla | ✅ | pendiente | 2026-12-09 |
| Nombres legibles (iOS) | — | pendiente | |
| Sin datos personales | ✅ | pendiente | 2026-12-09 |
| Sin red | sin confirmar | pendiente | |
| Desarrollo: nada | sin confirmar | pendiente | |

Android se probó con `flutter run --release` en un dispositivo (2026-12-09), no desde la prueba interna de Play: falta repetirla con esa versión. iOS queda pendiente hasta tener la cuenta de Apple y TestFlight (spec 013). La spec se dio por implementada el 2026-12-09 con estos pendientes, por decisión de la autora.
