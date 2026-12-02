# Plan 014 — Varios servicios y seña al reservar
Estado: aprobada

Spec: `specs/014-sena-reservas/spec.md` (aprobada el 2026-12-01).

## 1. Qué existe ya en el código

| Pieza | Dónde | Qué hace hoy | Qué cambia |
|---|---|---|---|
| Copia de lo reservado | `lib/data/models/booked_service_model.dart` (`BookedServiceModel`, `BookedKind`) | Un servicio o combo con sus adicionales y `totalCents` | Se reutiliza tal cual para **cada** elemento de la lista |
| Turno | `appointment_model.dart` | Un campo `booked` (un elemento o `null` antes de la 005) | Lista `bookedItems`; `booked` se sigue leyendo (RF-10) |
| Catálogo reservable | `booking/logic/bookable_catalog.dart` | `BookableRef`, `findBookable`, `availableAddons`, `snapshotOf`, `totalPrice` | Sin cambios; se añaden sumas de una lista |
| Selección | `booking/logic/booking_selection.dart` | `BookingSelection(day, start, item, addonIds)`, `selectItem`, `toggleAddon`, `reconcile`, `requestItem`, `selectionOf`, `requestItemInEdit` | `item`+`addonIds` pasan a una lista de elementos (RF-1 a RF-8) |
| Antes y después de la edición | `booking/logic/booking_edit.dart` (`BookingDraft`, `changedFields`) | Un nombre y sus adicionales | Una lista de elementos |
| Huecos y cobertura | `free_slots.dart`, `fits` | Cobertura de cada hora | Sin cambios: se le pasa la duración total (RF-5, RF-6) |
| Reserva de la clienta, de la admin y ediciones | `BookingSubmitter`, `AdminBookingSubmitter`, `BookingEditor`, `AdminEditController` | Comprueban y llaman a `AgendaFunctions.book/edit` con un `booked` | Mandan la lista; la clienta recibe la seña en la respuesta |
| Funciones de la agenda | `functions/src/agenda_write.ts`, `booked_catalog.ts`, `agenda_handler.ts` | `checkBooked` de un elemento, `bookedAfterEdit`, transacción con candado | Lista de elementos y cálculo de la seña (RF-13, RF-18, RF-22 a RF-25) |
| Avisos push | `notify_admins.ts` (`readServiceName`), `appointment_notice.ts` | El nombre del único servicio | Todos los nombres (RF-11) |
| Ajustes de la admin | `admin_settings_view.dart` (horario y `_MarginSection`), `ConfigRepository` | Horario y margen | Nueva sección «Seña» (RF-26 a RF-28) |
| Lista de clientas | `admin_users_view.dart`, `admin_clients.dart`, `UserRepository` | Bloqueo con diálogo | Interruptor de seña (RF-31) |
| Agenda de la admin | `admin_dashboard_view.dart` (`bookedLabel`) | Etiqueta de un servicio | Todos los servicios y la marca de seña (RF-11, RF-34, RF-35) |
| Margen de edición | `CalendarSettingsModel.editMarginMinutes`, `marginLabel`/`marginParts` | Se ve en los ajustes | Se usa en la política (RF-38, RF-38a) |
| Páginas legales | `legal/logic/legal_links.dart` (`LegalPage`), `LegalPageView`, rutas en `app_router.dart` con `for (final page in LegalPage.values)` | `/privacy`, `/delete-account` | Nueva `/cancellation-policy` (RF-39) |
| Cancelar (clienta) | `booking/presentation/cancel_appointment.dart` | Diálogo de confirmación | Muestra la política si el turno tiene seña (RF-37) |
| Estados del turno | `waiting_confirmation`, `confirmed`, `cancelled` | — | **Sin cambios** (RF-36) |

## 2. Datos en Firestore

### 2.1 `appointments/{id}` (RF-10, RF-18, RF-22 a RF-24)
- **Nuevo `bookedItems`**: lista de mapas con la forma actual de `booked` (`kind`, `id`, `name`, `priceCents`, `priceFrom`, `durationMinutes`, `addons`), en el orden en que se eligieron.
- **`booked` (antiguo)** ya no se escribe en turnos nuevos. Lectura: si hay `bookedItems` (lista) se usa; si no, `booked` se lee como una lista de un elemento; si tampoco, lista vacía (turnos anteriores a la 005). Al editar un turno antiguo cuyo contenido cambia, la función escribe `bookedItems` y borra `booked`.
- **Nuevo `deposit`** (mapa, solo en turnos con seña): `percent` (entero usado), `cents` (seña total pedida hasta ahora) y `dueCents` (lo que pide el último cobro: la seña entera al reservar, la diferencia tras una edición que la sube). Sin el campo: turno sin seña (antiguos, los de la admin, clientas desactivadas, porcentaje 0 o sin datos de Pix).
- `toMap` de la app no escribe ninguno de los dos campos nuevos: solo los escriben las funciones.
- Reglas: sin cambios. Crear y editar ya está denegado desde la app (spec 012); la admin solo cambia `status` y la clienta solo `status`/`cancelledBy`/`clientPhone`, así que nadie puede tocar `deposit` desde la app (RF-18).

### 2.2 `users/{uid}` (RF-30 a RF-33)
- **Nuevo `depositRequired`** (bool). Falta = `true` (RF-30): no hace falta migrar las fichas existentes.
- `UserModel.toMap` no lo escribe (la clienta guarda su ficha con `merge: true` y no lo pisa); solo lo escribe la admin con `update`.
- Reglas: la clienta no lo puede cambiar ni ponerlo en `false` al crear su ficha:
  - `create`: además, `request.resource.data.get('depositRequired', true) == true`.
  - `update` de la propia ficha: `affectedKeys()` no puede incluir `depositRequired` (se añade a `['role', 'isBlocked']`).
  - La admin ya puede actualizar cualquier ficha; se valida que, si cambia, sea `bool`.

### 2.3 Nuevo `settings/payment` (RF-26 a RF-29, RF-33)
- Campos: `depositPercent` (entero 0–100; falta = 30), `pixKeyType` (`cnpj` | `cpf` | `phone` | `email` | `random`), `pixKey`, `pixName`, `pixCity` (textos).
- Lo lee cualquiera con sesión: la clienta necesita el porcentaje para el aviso de RF-14 y los datos de Pix para pintar el QR; la clave Pix va de todos modos dentro del código «copia e cola» que ve cada clienta.
- Solo lo escribe la admin, con validación en las reglas: `depositPercent is int && >= 0 && <= 100`; textos `is string` con tamaño máximo (clave ≤ 77, nombre ≤ 25, ciudad ≤ 15, los límites del BR Code); `pixKeyType` en la lista. Sin `delete`.
- Documento aparte (y no dentro de `settings/calendar`) porque el calendario pasa a ser público (2.4) y los datos de Pix solo los necesita quien tiene sesión.

### 2.4 `settings/calendar` público (RF-39; decisión de la autora, 2026-12-01)
- `allow read: if true` (antes `signedIn()`), para que la página web de la política muestre el margen sin sesión. El documento solo tiene el horario, la duración de la rejilla, las fechas bloqueadas antiguas y el margen: nada personal, y el horario ya está en la landing.
- La escritura no cambia.

### 2.5 Índices
Ninguno nuevo: las consultas son las mismas.

### 2.6 Compatibilidad
- Documentos antiguos: se leen como hoy (2.1, 2.2). Ningún campo existente cambia de tipo.
- **Apps antiguas** (anteriores a esta versión) con turnos nuevos: no ven `booked` y pintan el turno sin servicio, sin fallar. Para que no reserven sin seña, la función sigue aceptando la petición antigua (un `item` y `addonIds`, D-3) y calcula la seña igual; esas apps solo no muestran el QR. Tras publicar en las dos tiendas se sube `settings/app.minBuild` (spec 013).
- Orden de despliegue: funciones → app (web y tiendas) → reglas (igual que la spec 012). Con las reglas antiguas, `settings/payment` está denegado para todos, así que la admin configura la seña después de desplegar las reglas.

## 3. Lógica pura (sin Flutter ni Firebase; «ahora» como parámetro donde aplica)

### 3.1 App — `lib/features/booking/logic/`
- **`bookable_catalog.dart`** (amplía):
  - `class SelectedItem { BookableRef ref; Set<String> addonIds; }` con igualdad por valor.
  - `List<BookedServiceModel>? snapshotsOf(BookableCatalog, List<SelectedItem>)`: la copia de cada elemento, en orden; `null` si alguno ya no está disponible (RF-10).
  - `({int cents, bool from}) totalOfItems(List<BookedServiceModel>)` y `int durationOfItems(List<BookedServiceModel>)` (RF-4, RF-9).
- **`booking_selection.dart`** (cambia; RF-1 a RF-8):
  - `BookingSelection(day, start, items: List<SelectedItem>)` sustituye a `item`/`addonIds`.
  - `BookingContext.durationOfSelection(items)`: suma de servicio/combo + adicionales con la lista actual; `null` si el catálogo no ha llegado.
  - `toggleItem(selection, context, ref)` sustituye a `selectItem`: si ya está, lo quita con sus adicionales (RF-3); si no, lo añade al final sin adicionales (RF-2) salvo que con él la duración total no quepa en la hora elegida (aviso `needsLongerSlot` con la duración total resultante, RF-6).
  - `toggleAddon(selection, context, ref, addonId)`: por elemento, solo entre los adicionales disponibles de ese servicio. Los adicionales no suman duración (D-6), así que no cambian lo que cabe.
  - `selectSlot`: usa la duración total (RF-5).
  - `reconcile`: quita cada elemento no disponible con sus adicionales y avisa con su nombre (`itemUnavailable` con `name`, RF-7); quita adicionales no disponibles; quita la hora si la duración total ya no cabe (RF-8).
  - `requestItem` (llegar desde el detalle o `/booking?service=`): **añade** el elemento si no estaba (D-5); si con él no cabe, quita la hora y avisa como hoy.
  - `selectionOf(original)`: abre la edición con todos los elementos del turno.
  - `requestItemInEdit`: añade el elemento y avisa con el antes y el después (D-5).
  - `missingParts`: falta `item` si la lista está vacía.
- **`booking_edit.dart`**: `BookingDraft` pasa a `items: List<({BilingualText name, List<BilingualText> addons})>`; `changedFields` compara la lista (campo `items` sustituye a `item` y `addons`). `checkEditBeforeSave` y `admin_edit.dart` comparan `bookedItems`.
- **Nuevo `deposit.dart`** (RF-14, RF-15, RF-18, RF-21 a RF-25, RF-28; RNF-4):
  - `int depositCents(int totalCents, int percent)` = `(totalCents * percent + 50) ~/ 100` (redondeo al céntimo, mitad hacia arriba).
  - `bool depositApplies({required bool admin, required bool clientRequired, required PaymentSettings settings})`: no admin, marca activada, porcentaje > 0 y datos de Pix completos (`settings.pixReady`).
  - `DepositChange editDeposit({Deposit? current, required int newTotalCents})`: sin seña → `null` (RF-25); nueva = `depositCents(newTotal, current.percent)` (RF-24); si sube → `cents = nueva`, `dueCents = nueva - current.cents` (RF-22); si no → sin cambios y sin cobro (RF-23).
  - `bool canShowPayment(AppointmentModel a, PaymentSettings s)`: `deposit != null && dueCents > 0 && status == waiting_confirmation && s.pixReady` (RF-19, RF-20).
- **Nuevo `pix_code.dart`** (RF-16, RF-17; RNF-3):
  - `String normalizePixKey(PixKeyType type, String raw)`: CNPJ/CPF solo dígitos; teléfono `+55` + dígitos; correo en minúsculas; aleatoria tal cual en minúsculas.
  - `String? pixKeyError(PixKeyType, String)`, `pixNameError`, `pixCityError`: validaciones del formulario (dígitos y longitudes; nombre ≤ 25 y ciudad ≤ 15 tras quitar acentos).
  - `String pixCopyPaste({key, name, city, amountCents, txid})`: BR Code estático con importe (EMV MPM): `00`=`01`, `26` (`00`=`br.gov.bcb.pix`, `01`=clave), `52`=`0000`, `53`=`986`, `54`=importe con punto y dos decimales, `58`=`BR`, `59`=nombre, `60`=ciudad (sin acentos, mayúsculas), `62` (`05`=txid), `63`=CRC16-CCITT (polinomio 0x1021, inicial 0xFFFF) en hexadecimal en mayúsculas.
  - `String pixTxid(String appointmentId)`: los primeros 25 caracteres alfanuméricos del id del turno, para que la admin pueda reconocer el pago en su banco.
- **Nuevo `cancellation_policy.dart`** en `lib/features/legal/logic/` (RF-38, RF-38a, RF-38b): `List<PolicyLine> policyLines({required int marginMinutes})` devuelve qué frases se muestran (sin las dos del plazo si el margen es 0) y `({int hours, int minutes})` para el texto; el texto en sí lo pone la vista desde los `.arb`.

### 3.2 Servidor — `functions/src/`
- **`booked_catalog.ts`**: `readBookedItems(doc)` (con `bookedItems` o el `booked` antiguo), `checkBookedItems(list, items, sent)` (cada elemento con `checkBooked`; vacío o repetido → `invalid`), `itemsKey` para comparar.
- **Nuevo `deposit.ts`**: `depositCents`, `depositApplies`, `editDeposit` (mismas firmas y casos que la app, RNF-4) y `readPaymentSettings(data)` (porcentaje por defecto 30, `pixReady`).
- **`agenda_write.ts`**:
  - `bookAppointment`: lee también `settings/payment`; duración = suma; si `depositApplies(admin, caller.depositRequired !== false, payment)` y `cents > 0` escribe `deposit = { percent, cents, dueCents: cents }` (RF-18, RF-21, RF-28). Devuelve `{ id, deposit }`.
  - `editAppointment` de la clienta: `editDeposit` con la seña guardada y el porcentaje guardado (RF-22 a RF-25). Solo sube si los datos de Pix están completos; si no, la seña queda como estaba. La admin no toca `deposit`. Devuelve `{ id, deposit }` con `dueCents` del cobro nuevo o `0` si no pide nada.
  - `bookedAfterEdit`: compara la lista entera (RF-13 de la spec 012).
- **`agenda_handler.ts`**: petición nueva `{ id, start, items: [{kind, id, addonIds}], booked: [...] }` y la antigua `{ item, addonIds, booked }` (D-3); `expected` acepta `bookedItems` (y `booked` de apps antiguas).
- **`notify_admins.ts`**: `readServiceName` une los nombres de todos los elementos con « + » (RF-11).

### 3.3 Algoritmo (pseudocódigo)

```
// Clienta toca un servicio (RF-1 a RF-3, RF-6)
toggleItem(sel, ctx, ref):
  if ref in sel.items: return sel sin ref (y sus adicionales)
  total = ctx.durationOfSelection(sel.items + [ref])
  if sel.start != null and ctx.slotAt(sel.start) = slot and !fits(total, slot):
     return sel, aviso needsLongerSlot(total)
  return sel con items + [SelectedItem(ref, {})]

// Al agendar (RF-14 a RF-18)
confirm():
  comprobar como hoy con durationOfItems(snapshots)
  aviso = depositApplies(...) ? depositCents(total, payment.percent) : null
  diálogo de confirmación (con la seña si aviso != null)
  r = agenda.book(id, start, items, snapshots)
  si r.deposit != null y r.deposit.dueCents > 0: abrir datos de pago (r.deposit, id)

// Servidor, editar (RF-22 a RF-25)
edit(current, request):
  ...comprobaciones de hoy con la duración total...
  if !admin and current.deposit and payment.pixReady:
     nueva = depositCents(totalOf(booked), current.deposit.percent)
     if nueva > current.deposit.cents:
        update.deposit = {percent, cents: nueva, dueCents: nueva - current.deposit.cents}
        return {id, deposit: update.deposit}
  return {id, deposit: {..current.deposit, dueCents: 0} o null}
```

## 4. Capa de datos (`lib/data/`)
- `models/appointment_model.dart`: `List<BookedServiceModel> bookedItems` (lectura de 2.1), `DepositModel? deposit` (`percent`, `cents`, `dueCents`; lectura tolerante: enteros ≥ 0, si no `null`). `booked` desaparece del modelo; un getter `totalCents`/`durationMinutes` de la lista.
- Nuevo `models/payment_settings_model.dart`: `PaymentSettingsModel` (`depositPercent`, `PixKeyType`, `pixKey`, `pixName`, `pixCity`, `pixReady`), `fromMap` tolerante (porcentaje fuera de 0–100 o no entero → 30) y `toMap`.
- `models/user_model.dart`: `bool depositRequired` (falta → `true`); `toMap` no lo escribe.
- `repositories/config_repository.dart`: `watchPaymentSettings()` (sin documento → valores por defecto) y `updatePaymentSettings(model)` (`set` con `merge`).
- `repositories/user_repository.dart`: `setDepositRequired(uid, bool)` (`update`).
- `repositories/agenda_functions.dart`: `book`/`edit` reciben `List<BookedServiceModel> items`; `AgendaWriteResult` añade `DepositModel? deposit` leído de la respuesta; `expected` manda `bookedItems`.

## 5. Interfaz

### 5.1 Providers y controladores (Riverpod)
- `paymentSettingsProvider` (`StreamProvider<PaymentSettingsModel>`, en `booking_provider.dart`, sobre `configRepositoryProvider`).
- `bookingSelectionProvider`: los métodos `toggleItem`, `toggleAddon(ref, addonId)`; el resto igual.
- `BookingSubmitter.confirm()` devuelve el resultado y la seña (`BookingSubmitOutcome(result, deposit, id)`); `BookingEditor` igual.
- `selectionDepositProvider` (`Provider<int?>`): la seña que se pediría con la selección actual (para RF-14), `null` si no aplica.
- `AdminDepositSettingsController` (en `admin_provider.dart`): guarda `settings/payment`.
- `ClientDepositToggler` (en `admin_clients_provider.dart`): `setDepositRequired`.

### 5.2 Pantallas (iguales en Web y Android/iOS; la reserva ya es `BookingForm` en las dos)
- **`service_picker.dart`** (RF-1, RF-2, RF-6): cada servicio/combo es una casilla (`CheckboxListTile`-like, anunciada como marcada/no marcada); el marcado muestra debajo sus adicionales (`addon_picker.dart` por elemento). Desactivados los que no caben con lo ya elegido.
- **`slot_grid.dart`** (RF-5): `enabled` con la duración total.
- **`booking_summary.dart`** (RF-9): una fila por elemento con sus adicionales y su precio; duración total y precio total.
- **`book_button.dart`** (RF-14, RF-15): en `_confirm`, si `selectionDepositProvider` no es `null`, un bloque «Seña para asegurar el horario: R$ X (30 % del total). Después de agendar verás el QR de Pix.» en lugar de `bookingConfirmPending`.
- **Nuevo `deposit_payment_dialog.dart`** (RF-16, RF-17, RF-19, RF-22, RF-37): diálogo con scroll: detalles del turno (fecha, hora, servicios, total), importe (`dueCents`; tras una edición, «Diferencia de la seña»), `PixQr`, botón «Copiar código Pix» (`Clipboard.setData` + `SnackBar` «Código copiado»), y `CancellationPolicyText`. Se abre tras guardar y desde «Ver datos de pago».
- **Nuevo `pix_qr.dart`** (RNF-2, RNF-3): el QR en un recuadro blanco con módulos negros en los dos temas (los lectores necesitan ese contraste): excepción de color, en su propio archivo y listada en `no_hardcoded_style_test`. `Semantics(label: 'QR de Pix por R$ X', excludeSemantics: true)`. Necesita la dependencia de D-1.
- **Nuevo `cancellation_policy_text.dart`** en `legal/presentation/` (RF-37, RF-38): pinta las frases de `policyLines` con el margen de `calendarSettingsProvider` y `marginLabel`.
- **`active_appointment_view.dart`** y **`profile_cards.dart`** (`ProfileActiveCard`) (RF-11, RF-19, RF-20): todos los servicios; botón «Ver datos de pago» si `canShowPayment`.
- **`cancel_appointment.dart`** (RF-37): si el turno tiene `deposit`, el diálogo incluye la política.
- **`edit_changes_dialog.dart`** (RF-11): antes y después con la lista.
- **Admin**:
  - `admin_dashboard_view.dart` (RF-11, RF-34, RF-35): `bookedLabel` → `bookedItemsLabel(items, language)` (también en `admin_cancel_dialog.dart`, `admin_closure_form_view.dart`, `client_block_dialog.dart`, `recipient_picker.dart`); chip «Seña pendiente · R$ X» mientras espera confirmación, «Seña R$ X» si está confirmado o cancelado.
  - `admin_settings_view.dart` (RF-26 a RF-28): sección «Seña» bajo el margen: porcentaje (campo numérico 0–100), tipo de clave (desplegable), clave, beneficiario, ciudad, «Guardar»; aviso si el porcentaje es > 0 y faltan datos de Pix.
  - `admin_users_view.dart` (RF-31, RF-32): en cada clienta, un segundo interruptor «Seña al reservar», con su nombre en la semántica. Cambia al instante (sin diálogo: no borra ni cancela nada) y se pinta desde la ficha en vivo.
- **Web, política** (RF-39): `LegalPage.cancellationPolicy('/cancellation-policy')`; la ruta sale sola del bucle de `app_router.dart` (pública, dentro de `WebAccountPage`). `LegalPageView` la pinta con `CancellationPolicyText`; la página de privacidad la enlaza. En móvil, `LegalLink` la abre en el navegador como las otras.

### 5.3 Rutas y guardas
Solo la ruta pública nueva de la web. `resolveRedirect` no cambia (las páginas legales no exigen sesión).

## 6. Textos nuevos en los `.arb` (ES y PT)
Prefijos `booking`, `deposit`, `pix`, `policy`, `admin`:
- Selección: `bookingServicesTitle` («Servicios»), `bookingItemRemoved` («Se quitó {name}: ya no está disponible»), `bookingTotalDuration`, `bookingTotal`.
- Seña en la confirmación: `depositConfirmNote` («Para asegurar el horario se cobra una seña del {percent} % del total: {amount}. Después de agendar verás el QR de Pix.»).
- Datos de pago: `depositPaymentTitle`, `depositAmount`, `depositDifference`, `pixCopyAction`, `pixCopied`, `pixQrLabel` («QR de Pix por {amount}»), `depositViewPayment` («Ver datos de pago»), `depositPendingChip` («Seña pendiente · {amount}»), `depositChip` («Seña {amount}»).
- Política: `policyTitle`, `policyIntro`, `policyConfirmed`, `policyDeadline` («… con al menos {margin} de antelación»), `policyLate` («… con menos de {margin} …»), `policyRefund`, `policyExceptional`, `policyClosing1`, `policyClosing2`, `policyMarginHoursMinutes` y compañía para RF-38a (plurales ICU de horas y minutos), `legalPolicyLink`.
- Admin: `adminDepositSection`, `adminDepositPercent`, `adminDepositPercentError`, `adminPixKeyType` (+ cinco tipos), `adminPixKey`, `adminPixName`, `adminPixCity`, errores de cada uno, `adminDepositMissingPix` (RF-28), `adminDepositSaved`, `adminClientDeposit`.
- Los textos de la política salen literalmente de la spec (PT original, ES traducción).

## 7. Decisiones

- **D-1. QR con `qr_flutter` (^4.1.0). Dependencia nueva aprobada por la autora el 2026-12-01.** Dibujar un QR exige codificarlo (Reed-Solomon, máscaras, versiones): escribirlo a mano son cientos de líneas difíciles de probar. `qr_flutter` es Dart puro, sin código nativo, y funciona en Web, Android e iOS. *Descartadas:* un codificador propio (riesgo y coste); que el servidor genere una imagen (otra dependencia en `functions/`, almacenamiento y lectura de un archivo por turno); solo el «copia e cola» sin QR (la spec y la web, donde se escanea con el teléfono, lo necesitan).
- **D-2. `bookedItems` nuevo en lugar de convertir `booked` en lista.** Un campo con dos tipos confunde a quien lo lee y rompe a las apps antiguas al leerlo; con un campo nuevo, la app antigua solo deja de ver el servicio. *Descartada:* escribir también `booked` con el primer elemento para las apps antiguas (doble verdad que habría que mantener).
- **D-3. El servidor acepta la petición antigua durante la transición.** Así una app sin actualizar sigue reservando (con la seña calculada en el servidor) hasta que se suba `minBuild`. *Descartada:* rechazarla con `invalid` (la clienta vería «no se pudo agendar» sin saber por qué).
- **D-4. La seña la calcula y guarda solo el servidor; la app la calcula para avisar.** Cumple RF-18 (la clienta no puede cambiarla) y la app puede enseñar el importe antes de confirmar. Las dos usan los mismos casos (`test/fixtures/deposit_cases.json`, RNF-4). La respuesta de la función trae la seña guardada, y eso es lo que se muestra tras guardar.
- **D-5. Desde el detalle de un servicio (y en la edición) el servicio se *añade* a la selección.** Con varios servicios, sustituir lo elegido haría perder trabajo a la clienta (RF-3 conserva los demás). Cambia el «sustituye» de las specs 005 (RF-40) y 006 (RF-28): se anota en ellas al implementar. *Descartada:* mantener la sustitución.
- **D-6. Los adicionales cuentan 0 minutos.** RF-4 suma «servicios, combos y adicionales», pero en la lista de precios un adicional no tiene duración: el formulario de la admin no la pide y `PriceItemModel.toMap` solo escribe `durationMinutes` en los servicios (al leerlo, un adicional saldría con los 60 min por defecto, que no son reales). Por eso suman su precio y 0 minutos, igual que hoy con un servicio y sus adicionales. *Descartada:* pedir una duración a cada adicional (cambio en la lista de precios fuera de esta spec).
- **D-7. `settings/payment` aparte y `settings/calendar` público.** Ver 2.3 y 2.4. *Descartada:* copiar el margen a `settings/app` (dos copias del mismo dato que pueden diferir).
- **D-8. La seña se guarda como mapa `deposit` con `cents` y `dueCents`.** `cents` es lo que la agenda muestra (RF-34, RF-35); `dueCents` es lo que pide el último cobro, para que la clienta pueda volver a verlo (RF-19) y para enseñar solo la diferencia tras editar (RF-22). Una edición que no sube la seña deja `dueCents` como estaba: no pide nada al guardar (RF-23), y lo pendiente de antes se sigue pudiendo ver.
- **D-9. El QR se construye en la app con los datos de Pix vigentes.** Si la admin cambia la clave, los datos de pago que se vuelvan a abrir usan la nueva. Si faltan datos de Pix, no se ofrece «Ver datos de pago».
- **D-10. Sin estado nuevo (RF-36).** La marca «Seña pendiente» sale de `deposit` + `waiting_confirmation`.

## 8. Estrategia de tests (tests primero; nunca Firebase real)

| RF | Test | Fakes |
|---|---|---|
| RF-1 a RF-8 | `test/features/booking/logic/booking_selection_test.dart` (toggleItem, toggleAddon, reconcile, requestItem con varios) | — |
| RF-4, RNF-4 | `deposit_cases_test.dart` (Dart) y `functions/test/deposit_cases.test.ts` sobre `test/fixtures/deposit_cases.json` (sumas, redondeo, aplica o no, edición) | — |
| RF-5, RF-6, RF-9 | `booking_form_services_test.dart`, `booking_form_slots_test.dart` (pantalla) | `FakeBookingRepository`, `FakePriceListRepository` |
| RF-10 | `appointment_model_test` (lee `bookedItems`, `booked` antiguo y sin nada) | — |
| RF-11 | tests de perfil, turno activo, agenda (`admin_appointments_booked_test.dart`), edición y `functions/test/notify_admins.test.ts` | fakes actuales |
| RF-12 | `admin_booking_flow_test.dart`, `admin_edit_flow_test.dart` con dos servicios | `FakeAgendaFunctions.linked` |
| RF-13 | `functions/test/agenda_write.test.ts` (lista, repetidos, vacía, petición antigua) | almacén en memoria de `functions/test` |
| RF-14, RF-15 | `booking_deposit_confirm_test.dart` (con y sin seña, porcentaje 0, sin Pix) | `paymentSettingsProvider` sustituido |
| RF-16, RF-17 | `deposit_payment_dialog_test.dart` (importe, QR con su semántica, copiar con `SystemChannels.platform` simulado) | — |
| RF-18, RF-21 a RF-25, RF-28, RF-29, RF-32 | `functions/test/agenda_write.test.ts` (seña al reservar, admin sin seña, edición sube/baja/sin seña, porcentaje guardado) | almacén en memoria |
| RF-19, RF-20 | `active_appointment_deposit_test.dart`, `profile_deposit_test.dart` | `FakeBookingRepository` |
| RF-26 a RF-28 | `admin_settings_deposit_test.dart` | `FakeConfigRepository` |
| RF-30, RF-31 | `user_model_test`, `admin_clients_view_test.dart` | `FakeUserRepository` |
| RF-33 | `specs/014-sena-reservas/rules-check.md` (simulador: clienta no cambia `depositRequired` ni `settings/payment`; admin sí; porcentaje 101 o texto rechazados) | — |
| RF-34, RF-35 | `admin_agenda_deposit_test.dart` | fakes actuales |
| RF-36 | sin cambio en estados: el test de `AppointmentModel` y el de reglas siguen con tres estados | — |
| RF-37, RF-38, RF-38a, RF-38b | `cancellation_policy_test.dart` (lógica: margen 0, 60, 90, 1440) y `cancellation_policy_text_test.dart` (ES/PT) | `calendarSettingsProvider` sustituido |
| RF-39 | `legal_pages_web_test.dart` (ruta sin sesión, enlace desde privacidad) | `pumpWebApp` |
| RNF-2 | tests de accesibilidad (`textContrastGuideline`, `labeledTapTargetGuideline`, texto al 200 %) en la reserva, el diálogo de pago, los ajustes y la lista de clientas, en los dos temas | — |
| RNF-3 | `pix_code_test.dart`: el ejemplo oficial del BCB da el mismo código y CRC; normalización de cada tipo de clave | — |
| RNF-1 | `booking_texts_test.dart` / `admin_texts_test.dart`: las claves nuevas existen en ES y PT | — |

- Los fakes (`FakeConfigRepository`, `FakeUserRepository`, `FakeAgendaFunctions`) ganan los métodos nuevos; `FakeAgendaFunctions.linked` escribe `bookedItems` y `deposit` como el servidor, usando las mismas funciones puras.
- Cambia el `rules-check.md` de la 012 en la parte de `settings/calendar` (lectura sin sesión).

## 9. Tamaño
Salen unas 14 tareas, más del máximo de 10. La autora decidió el 2026-12-01 mantenerlo todo en **una sola spec y una sola lista de tareas**. Las tareas irán en orden: primero varios servicios (RF-1 a RF-13), después la seña y la política (RF-14 a RF-39), para que cada mitad quede probada antes de empezar la siguiente.
