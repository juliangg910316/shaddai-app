# Tareas 014 — Varios servicios y seña al reservar
Estado: aprobada

Plan: `specs/014-sena-reservas/plan.md` (aprobado el 2026-12-01). Son 14 tareas: más de 10, pero la autora decidió el 2026-12-01 mantener una sola spec (plan § 9). Primero varios servicios (T1–T6), después la seña y la política (T7–T14).

Puerta de cada tarea: tests primero (rojo → verde), `dart format lib test` sin cambios, `flutter analyze` sin avisos, `flutter test` en verde y, si se toca `functions/`, `npm test` y `npm run build` en verde.

## Varios servicios

- [x] **T1. Modelo del turno con varios servicios.** RF-10
  - Tests: `appointment_model_test` lee `bookedItems`, el `booked` antiguo como lista de uno y un turno sin nada como lista vacía; el total y la duración de la lista. En `bookable_catalog_test`: `SelectedItem`, `snapshotsOf` (orden, `null` si algo no está disponible), `totalOfItems` y `durationOfItems` (los adicionales cuentan 0 min, D-6).
  - Hecho cuando: `AppointmentModel.bookedItems` sustituye a `booked`, todo lo que usaba `booked` compila con la lista (sin cambiar aún las pantallas) y los tests pasan.

- [x] **T2. Lógica de selección con varios servicios.** RF-1 a RF-8
  - Tests: en `booking_selection_test`: `toggleItem` (añade, quita con sus adicionales, no cabe → `needsLongerSlot` con la duración total), `toggleAddon` por elemento, `selectSlot` con la duración total, `reconcile` (quita un elemento no disponible y avisa con su nombre, conserva los demás, quita la hora si el total ya no cabe), `requestItem` y `requestItemInEdit` añaden (D-5), `selectionOf` con todos los elementos y `missingParts`. En `booking_edit_test`: `BookingDraft` y `changedFields` con listas.
  - Hecho cuando: `BookingSelection` usa `items` y todos los tests de lógica pasan.

- [x] **T3. Servidor: varios servicios.** RF-11, RF-13
  - Tests: en `functions/test`: `readBookedItems` (nuevo y antiguo), `checkBookedItems` (vacío y repetido → `invalid`, un elemento cambiado → `item_changed`), `bookAppointment` y `editAppointment` con la duración total, la edición sin cambios conserva la copia, la petición antigua sigue valiendo (D-3), `expected` con `bookedItems`; `notify_admins` une los nombres con « + ».
  - Hecho cuando: las funciones escriben `bookedItems` (y borran `booked` al cambiar uno antiguo), `AppointmentModel.toMap` y `appointmentFields` del fixture compartido pasan a `bookedItems` a la vez (hasta aquí siguen con `booked`, como escriben hoy las funciones; nota de T1), y `npm test` y `npm run build` pasan.

- [x] **T4. App: enviar varios servicios.** RF-12, RF-13
  - Tests: `AgendaFunctions` manda `items` y `booked` como listas y `expected.bookedItems`; `FakeAgendaFunctions.linked` escribe `bookedItems`; en los tests de `BookingSubmitter`, `BookingEditor`, `AdminBookingSubmitter` y `AdminEditController`, se reserva y se edita con dos servicios.
  - Hecho cuando: los cuatro flujos guardan la lista y sus tests pasan.

- [x] **T5. Pantallas de la reserva con varios servicios.** RF-1 a RF-9, RF-12
  - Tests: en `booking_form_services_test` y `booking_form_slots_test`: marcar y desmarcar servicios y combos, los adicionales debajo del marcado, desactivados los que no caben y las horas que no alcanzan, el aviso al tocarlos, el aviso del elemento quitado y el resumen con cada elemento, la duración y el total; la reserva y la edición de la admin con dos servicios; accesibilidad (casillas anunciadas, texto al 200 %, dos temas).
  - Hecho cuando: `service_picker`, `addon_picker`, `slot_grid`, `booking_summary` y `edit_changes_dialog` funcionan con la lista en Web y Android/iOS, y los tests pasan. Además (nota de T2): el controlador pasa a `toggleItem`, `toggleAddon(ref, id)` y a añadir en `requestItem`/`requestItemInEdit` sin el atajo que sustituye; se quitan los getters provisionales `BookingSelection.item`/`addonIds`; el aviso `itemUnavailable` con `name` usa `bookingItemRemoved`; se decide qué hacer con `bookingEditNoAddons`.

- [x] **T6. Todos los servicios donde se muestra el turno.** RF-11
  - Tests: `bookedItemsLabel` (lógica); con un turno de dos servicios: el turno activo, el perfil (activo e historial), la tarjeta de la agenda, los diálogos de cancelar (clienta y admin), los conflictos de un cierre, el bloqueo y el buscador de destinataria muestran los dos.
  - Hecho cuando: ninguna vista usa ya `bookedLabel` de un elemento y los tests pasan.

## Seña y política

- [x] **T7. Lógica de la seña y del Pix.** RF-14, RF-15, RF-18 a RF-25, RF-28; RNF-3, RNF-4
  - Tests: `test/fixtures/deposit_cases.json` (sumas, redondeo, cuándo aplica, edición que sube, baja o no tiene seña) leído por `deposit_cases_test.dart` y `functions/test/deposit_cases.test.ts`; `canShowPayment`; `pix_code_test` (el ejemplo oficial del Banco Central da el mismo código y CRC, la normalización de cada tipo de clave, quitar acentos y los límites de nombre y ciudad, `pixTxid`).
  - Hecho cuando: `deposit.dart`, `pix_code.dart` y `functions/src/deposit.ts` pasan los mismos casos.
  - Nota (2026-12-02, decisión de la autora): T7 adelanta de T8 `DepositModel`, `AppointmentModel.deposit`, `PaymentSettingsModel` (`PixKeyType`, `pixReady`, lectura tolerante) y sus tests, porque la lógica los usa.

- [x] **T8. Datos y reglas de la seña.** RF-26, RF-27, RF-30, RF-32, RF-33, RF-39
  - Tests: `PaymentSettingsModel` (por defecto 30, porcentaje inválido → 30, `pixReady`), `UserModel.depositRequired` (falta → `true`, `toMap` no lo escribe), `DepositModel` y `AppointmentModel.deposit` (lectura tolerante); `ConfigRepository.watchPaymentSettings`/`updatePaymentSettings` y `UserRepository.setDepositRequired` con los fakes; `qr_flutter` añadida a `pubspec.yaml`.
  - Hecho cuando: los modelos, los repositorios y los fakes están listos; `firestore.rules` tiene `settings/payment`, la marca protegida y `settings/calendar` público; `specs/014-sena-reservas/rules-check.md` describe los casos del simulador; los tests pasan.

- [x] **T9. Servidor: la seña al reservar y al editar.** RF-18, RF-21 a RF-25, RF-28, RF-29, RF-32
  - Tests: en `functions/test`: la clienta con seña activada recibe `deposit` con el porcentaje vigente; sin seña si está desactivada, si el porcentaje es 0, si faltan los datos de Pix o si reserva la admin; la edición sube (solo la diferencia, con el porcentaje guardado), baja o no tiene seña; la admin edita sin tocar la seña; la respuesta trae `deposit`. En la app: `AgendaWriteResult.deposit` y `FakeAgendaFunctions.linked` escriben y devuelven la seña como el servidor.
  - Hecho cuando: `npm test`, `npm run build` y `flutter test` pasan.

- [ ] **T10. Configuración de la admin.** RF-26 a RF-28, RF-31 a RF-33
  - Tests: en `admin_settings_deposit_test`: el porcentaje (0–100, error si no), el tipo de clave, la clave, el beneficiario y la ciudad con sus errores, guardar y el aviso si faltan los datos de Pix. En `admin_clients_view_test`: el interruptor «Seña al reservar» por clienta, activado sin marca, que guarda y se pinta desde la ficha en vivo. Accesibilidad en los dos temas.
  - Hecho cuando: la sección «Seña» y el interruptor funcionan en Web y Android/iOS y los tests pasan.

- [ ] **T11. La seña al agendar y los datos de pago.** RF-14 a RF-17, RF-21, RF-22, RF-23, RF-25; RNF-2, RNF-5
  - Tests: en `booking_deposit_confirm_test`: la confirmación muestra la seña o no según la marca, el porcentaje y los datos de Pix; tras guardar se abren los datos de pago con el importe devuelto por el servidor. En `deposit_payment_dialog_test`: detalles del turno, importe, QR con su semántica «QR de Pix por R$ X», copiar con aviso. La edición que sube muestra «Diferencia» y la que no sube no abre nada. La admin no ve la seña. `PixQr` añadido a las excepciones de `no_hardcoded_style_test`. Contraste y texto al 200 % en los dos temas.
  - Hecho cuando: el flujo de la clienta reserva y edita con seña en Web y Android/iOS, y los tests pasan.

- [ ] **T12. Volver a ver el pago y la seña en la agenda.** RF-19, RF-20, RF-34 a RF-36
  - Tests: «Ver datos de pago» en el turno activo de Reservas y en el Perfil solo mientras espera confirmación, tiene `dueCents > 0` y hay datos de Pix; desaparece al confirmarlo. En la agenda: «Seña pendiente · R$ X» mientras espera confirmación y «Seña R$ X» si está confirmado o cancelado; sin chip si no tiene seña.
  - Hecho cuando: los tests pasan y los estados del turno siguen siendo tres.

- [ ] **T13. Política de cancelación en la app y en la web.** RF-37 a RF-39; RNF-1
  - Tests: `cancellation_policy_test` (`policyLines` con margen 0, 60, 90 y 1440); `cancellation_policy_text_test` (texto de la spec en ES y PT, «24 horas», «1 hora», «1 hora y 30 minutos», sin las frases del plazo con margen 0); la política en los datos de pago y en el diálogo de cancelar de un turno con seña (no en uno sin seña); en Web, `/cancellation-policy` sin sesión con el margen vigente, y el enlace desde privacidad.
  - Hecho cuando: la política se ve en la app y en la web con el margen y los tests pasan.

- [ ] **T14. Documentos y comprobación final.** Todos
  - Tests: ninguno nuevo; la suite completa en verde (Flutter y `functions/`).
  - Hecho cuando: `CLAUDE.md` (varios servicios, seña, `settings/payment`, `depositRequired`, `settings/calendar` público, la política y el orden de despliegue), `docs/ESPECIFICACION.md` (modelo de datos y estado 014), las notas de D-5 en las specs 005 y 006, el `rules-check.md` de la 012 (lectura pública del calendario) y `MEMORY.md` están al día.
