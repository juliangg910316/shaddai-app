Estado: listo

> Orden de ejecución: T1 → T2 (secuenciales; T2 depende del arreglo de T1. Ninguna tarea va en paralelo porque solo son 2 y T2 verifica el escenario corregido por T1).

- [x] **T1. Diferir en microtarea coalescida las reacciones de `ref.listen` en `BookingSelectionController` y `RecipientController`.** RF-1, RF-2, RF-3, RF-4, RF-5, RF-6, RF-7
  - Archivos: `lib/features/booking/providers/booking_provider.dart`, `lib/features/booking/providers/admin_booking_provider.dart`.
  - Tests: añadir tests unitarios primero (en rojo) en `test/features/booking/booking_controllers_test.dart` (pausa→reanudación de `bookingSelectionProvider` con cambios de calendario/catálogo/ocupados/hora y comprobación de edición sin mutar estado síncronamente al reanudar, y reconciliación en vivo posterior) y en `test/features/booking/admin_booking_provider_test.dart` (pausa→reanudación de `bookingRecipientProvider` con cambio de cuenta y de usuarias).
  - Hecho cuando: los tests unitarios nuevos, toda la suite existente (`flutter test`) y todos los casos de aceptación en `test/acceptance/016-fix-booking-provider-build/` (CA-1 a CA-13) pasan en verde; `dart format lib test` sin cambios y `flutter analyze` sin avisos.

- [x] **T2. Cubrir la vuelta a `/booking` en `test/features/auth/phone_capture_test.dart` y limpiar la nota de incidencia pendiente.** RF-1, RF-3, RF-6
  - Archivos: `test/features/auth/phone_capture_test.dart`.
  - Tests: actualizar el test de captura de nombre en móvil en `test/features/auth/phone_capture_test.dart` para probar la vuelta a `/booking` (con `bookingScheduleOverrides` y sin Firebase real) manteniendo también la cobertura de vuelta a `/profile`, y retirar el comentario que indicaba el error pendiente en `BookingSelectionController`.
  - Hecho cuando: `test/features/auth/phone_capture_test.dart`, `test/acceptance/016-fix-booking-provider-build/` y todo `flutter test` pasan en verde; `dart format lib test` sin cambios y `flutter analyze` sin avisos.
