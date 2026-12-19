# Plan técnico — Spec 016: Corrección de la vuelta desde captura de perfil a Reservas
Estado: listo

## 1. Qué parte de la spec ya existe en el código
- **Redirecciones y captura de perfil (RF-1, RF-2, RF-4, RF-6):** `resolveRedirect` (`lib/core/router/redirect_logic.dart`) ya redirige en Android/iOS y Web a `/capture_phone?next=<destino>` (conservando `/booking?service=<id>` y `/booking?combo=<id>`) y vuelve al destino al completarse la ficha (`needsProfileCompletion`). `PhoneCaptureView` (`lib/features/auth/presentation/phone_capture_view.dart`) ya comprueba `if (!mounted) return;` tras `completeProfile` cuando la ficha nueva llega en vivo antes de terminar el guardado (RF-4).
- **Vistas según rol y estado (RF-3):** `bookingScreenProvider` (`lib/features/booking/providers/booking_provider.dart`) y `BookingView` (`lib/features/booking/presentation/booking_view.dart`) ya resuelven las vistas de formulario de clienta, turno activo, clienta bloqueada y formulario de administradora.
- **Preselección desde detalle (RF-2):** `BookingView._applyRequest()` ya aplica `requestItem` en `addPostFrameCallback`, y `BookingSelectionController.requestItem` añade el servicio o combo y reconcilia.
- **Reconciliación en vivo (RF-5):** `BookingSelectionController` y `RecipientController` ya escuchan el catálogo, calendario, turnos ocupados, cierres, ventana, hora del salón, ficha y turnos de la clienta.
- **Informes de error (RF-7):** `ErrorReportingObserver` y `installErrorHandlers` (`lib/core/errors/error_reporting.dart`) registran errores en `errorReporterProvider` (`FakeErrorReporter` en tests).

### Causa raíz del fallo en Android/iOS
En Android/iOS, `/booking` vive dentro de `StatefulShellRoute.indexedStack` mientras `/capture_phone` es una ruta de primer nivel fuera del shell. Cuando una usuaria con perfil incompleto entra en `/booking`:
1. En el primer fotograma (mientras `authStateProvider`/`currentUserProvider` cargan), el router móvil no redirige sin sesión (`resolveRedirect` devuelve `null`), por lo que `BookingView` llega a montarse e inicializa `bookingSelectionProvider` y `bookingRecipientProvider`.
2. Al llegar la ficha incompleta, el router redirige a `/capture_phone?next=...`, desmonta `BookingView` y Riverpod 3 **pausa** ambos controladores y sus suscripciones `ref.listen(...)`.
3. Mientras la persona está en `/capture_phone`, uno o más providers escuchados cambian (p. ej. llegan el catálogo, el calendario, los turnos ocupados, los cierres, `currentUserProvider`, `bookingWindowDaysProvider` o un tick de `salonNowProvider`).
4. Al guardar el perfil y volver a `/booking`, `BookingView.build()` vuelve a escuchar `bookingSelectionProvider` y `bookingRecipientProvider`. Riverpod 3 los **reanuda síncronamente dentro de `Widget.build()`**, ejecutando de inmediato las devoluciones de llamada pendientes de `ref.listen` (`onChange` → `_apply`, `_checkEdit`, `_reconcile`, reset de `RecipientController`), que escriben `state = ...` mientras el árbol de widgets se está construyendo y lanzan `StateError: Tried to modify a provider while the widget tree was building`.

## 2. Archivos que se modifican y responsabilidad
Capas respetadas (`features → data → Firebase`; ningún cambio en `lib/data/` ni `lib/core/`):

| Archivo | Cambio y responsabilidad | RF |
| --- | --- | --- |
| `lib/features/booking/providers/booking_provider.dart` | En `BookingSelectionController`, diferir en microtarea coalescida (con guarda `ref.mounted`) las reacciones de los `ref.listen` de fuentes reactivas (`bookableCatalogProvider`, `calendarSettingsProvider`, `busyRangesProvider`, `closureRangesProvider`, `bookingWindowDaysProvider`, `salonNowProvider`, `currentUserProvider`, `myAppointmentsProvider`), evitando modificar `state` o `editTargetProvider` durante `Widget.build()`. Saltar escrituras no-op en `_apply`. | RF-1, RF-2, RF-3, RF-4, RF-5, RF-6, RF-7 |
| `lib/features/booking/providers/admin_booking_provider.dart` | En `RecipientController`, diferir en microtarea coalescida (con guarda `ref.mounted`) las reacciones de `ref.listen(adminUsersProvider, ...)` y `ref.listen(currentUserProvider.select(...), ...)`, evitando modificar `state` durante `Widget.build()` al reanudarse. Saltar reset no-op cuando el estado ya está vacío. | RF-1, RF-3, RF-4, RF-5, RF-6, RF-7 |
| `test/features/booking/booking_controllers_test.dart` | Tests unitarios de pausa→reanudación con cambios en vivo y reconciliación posterior sin fallos. | RF-1, RF-5, RF-7 |
| `test/features/booking/admin_booking_provider_test.dart` | Tests unitarios de pausa→reanudación de `RecipientController` con cambio de cuenta y de usuarias. | RF-3, RF-5, RF-7 |
| `test/features/auth/phone_capture_test.dart` | Ampliar el test móvil de vuelta tras captura de nombre/WhatsApp para probar también el regreso a `/booking` (inyectando `bookingScheduleOverrides` para no tocar Firebase), eliminando el comentario de incidencia pendiente. | RF-1, RF-3, RF-6 |

## 3. Funciones puras de lógica y validaciones
No se crean ni cambian funciones puras. Se siguen usando tal cual (sin Flutter ni Firebase, con `"ahora"` como parámetro):
- `reconcile`, `selectionOf`, `requestItem`, `requestItemInEdit` (`lib/features/booking/logic/booking_selection.dart`)
- `reconcileRecipient` (`lib/features/booking/logic/recipient.dart`)
- `resolveRedirect`, `safeNext` (`lib/core/router/redirect_logic.dart`)
- `needsProfileCompletion`, `needsName` (`lib/features/auth/logic/profile_completion.dart`)

## 4. Algoritmo en pseudocódigo

### `BookingSelectionController` (`booking_provider.dart`)
```text
campos privados:
  _reconcileScheduled = false
  _checkEditScheduled = false

_scheduleReconcile():
  si _reconcileScheduled -> return
  _reconcileScheduled = true
  Future.microtask(() {
    _reconcileScheduled = false
    si !ref.mounted -> return
    _apply(reconcile(selection, _context()))
    _retryEditRequest()
  })

_scheduleCheckEdit():
  si _checkEditScheduled -> return
  _checkEditScheduled = true
  Future.microtask(() {
    _checkEditScheduled = false
    si !ref.mounted -> return
    _checkEdit()
  })

_apply(update):
  si update.notices.isEmpty y update.selection == selection -> return
  state = BookingSelectionState(update.selection, [...state.notices, ...update.notices])

build():
  ref.listen(bookableCatalogProvider, (_, _) => _scheduleReconcile())
  ref.listen(calendarSettingsProvider, (_, _) => _scheduleReconcile())
  ref.listen(busyRangesProvider, (_, _) => _scheduleReconcile())
  ref.listen(closureRangesProvider, (_, _) => _scheduleReconcile())
  ref.listen(bookingWindowDaysProvider, (_, _) => _scheduleReconcile())
  ref.listen(salonNowProvider, (_, _) {
    _scheduleReconcile()
    _scheduleCheckEdit()
  })
  ref.listen<EditOriginal?>(editTargetProvider, _onEditTarget) // síncrono (ver D-2)
  ref.listen(currentUserProvider, (_, _) => _scheduleCheckEdit())
  ref.listen(myAppointmentsProvider, (_, _) => _scheduleCheckEdit())
  return BookingSelectionState(
    reconcile(BookingSelection.empty, _context()).selection,
  )
```

Orden al volver a `/booking?service=<id>` tras la captura:
1. `BookingView.initState()` registra `addPostFrameCallback` para `requestItem(request)`.
2. `BookingView.build()` reanuda `bookingSelectionProvider` y `bookingRecipientProvider`; sus `ref.listen` pendientes solo programan microtareas (sin modificar ningún provider durante `build()`).
3. Al finalizar `build()`, antes del `postFrameCallback`, se ejecuta la microtarea: `reconcile` fija el primer día disponible con el catálogo y calendario ya cargados.
4. En el `postFrameCallback` se ejecuta `requestItem(request)`, que añade el servicio/combo pedido sobre la selección ya reconciliada (o avisa si no está disponible).

### `RecipientController` (`admin_booking_provider.dart`)
```text
campos privados:
  _reconcileScheduled = false
  _resetScheduled = false

_scheduleReconcile():
  si _reconcileScheduled -> return
  _reconcileScheduled = true
  Future.microtask(() {
    _reconcileScheduled = false
    si !ref.mounted -> return
    _reconcile(ref.read(adminUsersProvider))
  })

_scheduleReset():
  si _resetScheduled -> return
  _resetScheduled = true
  Future.microtask(() {
    _resetScheduled = false
    si !ref.mounted -> return
    si state.recipient == null y state.query.isEmpty y state.notices.isEmpty -> return
    state = const RecipientState()
  })

build():
  ref.listen(adminUsersProvider, (_, _) => _scheduleReconcile())
  ref.listen(currentUserProvider.select((user) => user.value?.uid), (prev, next) {
    si prev != next -> _scheduleReset()
  })
  return const RecipientState()
```

## 5. Interfaz, providers y rutas
- **Pantallas Web y Android/iOS:** sin cambios visuales (RNF-1, RNF-2). `BookingView`, `BookingForm`, `PhoneCaptureView`, `WebShell` y `MainScaffold` no cambian.
- **Providers y controladores Riverpod:** las firmas públicas de `bookingSelectionProvider`, `BookingSelectionController`, `bookingRecipientProvider`, `RecipientController`, `bookingScreenProvider` y `editTargetProvider` no cambian.
- **Rutas y guardas de `go_router`:** sin cambios (`app_router.dart` y `redirect_logic.dart` intactos).

## 6. Firestore, Cloud Functions y textos `.arb`
- **Firestore (colecciones, campos, `firestore.rules`, índices):** sin cambios.
- **Cloud Functions y fixtures compartidos:** sin cambios.
- **Textos `.arb` (ES y PT):** sin claves nuevas ni cambios (RNF-1).

## 7. Decisiones técnicas
- **D-1 — Diferir `ref.listen` reactivos en microtarea coalescida (con `ref.mounted`):** evita cualquier mutación síncrona de providers durante `Widget.build()` tanto al reanudarse tras pausa en Riverpod 3 como ante recomputaciones perezosas de providers derivados, y coalesca ráfagas de varios streams en una sola reconciliación.
  - *Alternativa descartada 1:* sustituir `ref.listen` por `ref.watch` + `stateOrNull` en `BookingSelectionController.build()`. Descartada porque `_checkEdit()` modifica `editTargetProvider` (lo cual sigue prohibido dentro de `build()`), porque obligaría a reconstruir todo el controlador cada 30 s en cada tick de `salonNowProvider`, y porque complicaría la preservación de `_pendingEditRequest` y avisos pendientes.
  - *Alternativa descartada 2:* mantener `bookingSelectionProvider` siempre escuchado desde el nivel raíz de la app para que nunca se pause. Descartada porque mantendría abiertas escuchas de calendario/turnos/cierres fuera de Reservas (incluso sin sesión o en la landing web).
- **D-2 — Mantener `_onEditTarget` síncrono:** `AdminEditController.end()` depende de que `editTargetProvider.notifier.end()` limpie el estado antes de ejecutar `selector.restore(_savedSelection)` en la línea siguiente. `editTargetProvider` solo muta en respuestas a acciones explícitas (nunca desde streams ni durante `Widget.build()`).
- **D-3 — Proteger también `RecipientController`:** `BookingView.build()` escucha `bookingRecipientProvider` justo antes de `bookingSelectionProvider`; cuando `currentUserProvider.uid` pasa de `null` a un `uid` mientras está pausado (en `/capture_phone`), su `ref.listen` también se reanuda dentro de `BookingView.build()`.
- **D-4 — Evitar escrituras no-op en `_apply` y reset de `RecipientController`:** si tras reconciliar la selección no cambió y no hay avisos nuevos, no reasigna `state` ni provoca reconstrucciones innecesarias.

## 8. Interfaces para los tests
Firmas públicas exactas existentes que usarán los tests de aceptación en `test/acceptance/016-fix-booking-provider-build/`. No se añade ningún helper ni fake nuevo.

### Helpers de montaje de app (`test/helpers/pump_web_app.dart`, `test/helpers/pump_app.dart`)
- `Future<FakeWebSession> pumpMobileApp(WidgetTester tester, {String location = '/home', UserModel? user, FakeWebSession? session, AuthRepository? authRepository, UserRepository? userRepository, Map<String, Object> stored = const {'language': 'es'}, double width = 412, double height = 900, bool reduceMotion = true, List<Override> overrides = const [], PriceListRepository? priceListRepository, List<AppointmentModel>? appointments = const [], PushRepository? pushRepository, AgendaFunctions? agendaFunctions, Future<int?> Function()? fetchMinBuild, FakeErrorReporter? errorReporter})`
- `Future<FakeWebSession> pumpWebApp(WidgetTester tester, {String location = '/', UserModel? user, FakeWebSession? session, AuthRepository? authRepository, UserRepository? userRepository, Map<String, Object> stored = const {'language': 'es'}, double width = 1280, double height = 900, bool reduceMotion = true, List<Override> overrides = const [], PriceListRepository? priceListRepository, List<AppointmentModel>? appointments = const [], PushRepository? pushRepository, AgendaFunctions? agendaFunctions, Future<int?> Function()? fetchMinBuild, FakeErrorReporter? errorReporter})`
- `Future<void> settleWeb(WidgetTester tester)`
- `GoRouter webRouter(WidgetTester tester)`
- `Uri webLocation(WidgetTester tester)`
- `ProviderContainer appContainer(WidgetTester tester)` (en `test/helpers/pump_app.dart`)
- `class FakeWebSession`: constructor `FakeWebSession([UserModel? user])`, campo `UserModel? user`, métodos `void signIn(UserModel user)`, `void signOut()`.

### Datos y overrides de sesión y agenda (`test/helpers/fake_session.dart`, `test/helpers/pump_web_app.dart`)
- `final UserModel testClient` (`uid: 'u1'`, `displayName: 'Ana Herrera'`, `phoneNumber: '+55 41 99999-0000'`)
- `final UserModel testClientWithoutPhone` (`uid: 'u2'`, `displayName: 'Bia Souza'`, `phoneNumber: null`) (en `pump_web_app.dart`)
- `final UserModel testAdmin` (`testClient.copyWith(role: 'admin')`) (en `pump_web_app.dart`)
- `AppointmentModel testAppointment(DateTime start, {String status = 'confirmed', String id = 'a1'})`
- `final DateTime bookingTestNow` (`DateTime.utc(2026, 11, 10, 10)`, martes 10/11/2026 a las 7:00 hora de Curitiba)
- `List<Override> bookingScheduleOverrides({required FakeBookingRepository bookings, FakeConfigRepository? config, CalendarSettingsModel? settings, DateTime? now, Duration deviceOffset = salonUtcOffset, Stream<DateTime> Function()? nowStream, Stream<CalendarSettingsModel> Function()? settingsStream})`
  - **Importante:** pasar siempre `overrides: bookingScheduleOverrides(...)` en tests con `BookingView` para que `bookingRepositoryProvider` y `configRepositoryProvider` nunca toquen `FirebaseFirestore.instance` (evitando falsos errores en `FakeErrorReporter`). Para emitir cambios en vivo de calendario con `config.emitSettings(...)`, pasar `settingsStream: config.getCalendarSettings`. Para emitir cambios de hora en vivo, pasar `nowStream: () => controller.stream` (en hora de pared del salón, usando `toSalon(...)` de `package:shaddai/features/booking/logic/salon_time.dart`).

### Fakes (`test/helpers/`)
- `FakeBookingRepository({List<BusySlot> busy = const [], List<AppointmentModel> mine = const [], List<AppointmentModel> active = const []})` (`test/helpers/fake_booking.dart`): `void emitBusy(List<BusySlot> value)`, `void emitMine(List<AppointmentModel> value)`.
- `FakeConfigRepository({CalendarSettingsModel? settings, List<ClosureModel> closures = const [], PaymentSettingsModel payment = const PaymentSettingsModel()})` (`test/helpers/fake_config.dart`): `void emitSettings(CalendarSettingsModel value)`, `void emitClosures(List<ClosureModel> value)`, `Stream<CalendarSettingsModel> getCalendarSettings()`.
- `FakePriceListRepository({PriceListModel? stored, bool autoEmit = true})` (`test/helpers/fake_price_list.dart`): `void change(PriceListModel? list)`, `void emit(PriceListSnapshot snapshot)`, `PriceListModel testPriceList()` (incluye servicio visible `id: 'spa'`, nombre ES `'Spa de manos'`, 45 min; combo visible `id: 'full-gel'`, nombre ES `'Gel Completo'`, 150 min).
- `FakeUserRepository({UserModel? stored, Object? error, List<UserModel> users = const [], List<UserModel>? serverUsers})` (`test/helpers/fake_auth.dart`): `Future<void> completeProfile(String uid, {required String phone, String? name})` (se puede extender en un test para simular la llegada en vivo de la ficha a `FakeWebSession` antes de completar el `Completer`, ver CA-9).
- `FakeErrorReporter` (`test/helpers/fake_error_reporter.dart`): `List<FakeErrorRecord> records`, `List<FlutterErrorDetails> flutterErrors`, `List<String> get reasons`.

### Modelos, providers y lógica pública relevantes
- `UserModel.copyWith({String? displayName, String? phoneNumber, String? role, bool? isBlocked, ...})` (`package:shaddai/data/models/user_model.dart`).
- `BusySlot({required String id, required DateTime start, required DateTime end})` (`package:shaddai/data/models/busy_slot_model.dart`).
- `ClosureModel({required String id, required DateTime start, required DateTime end})` (`package:shaddai/data/models/closure_model.dart`).
- `CalendarSettingsModel.defaultSettings()` (`package:shaddai/data/models/calendar_settings_model.dart`).
- `fromSalon(DateTime)` / `toSalon(DateTime)` (`package:shaddai/features/booking/logic/salon_time.dart`): las horas de pared del salón (como `BookingSelection.start`, `BookingSelection.day` y las emisiones de `salonNowProvider`) se representan siempre con `DateTime.utc(...)` (por tanto `.isUtc` es `true` aunque sea hora de pared de Curitiba). Para pasar una hora de pared del salón a instante UTC real (para `BusySlot.start`/`end` o `ClosureModel.start`/`end`) se llama siempre a `fromSalon(wallTime)` sin comprobar `.isUtc`; y para emitir al reloj `nowStream` se pasa directamente la hora de pared del salón (`DateTime.utc(...)`, nunca `toSalon` sobre algo que ya es hora de pared).
- **Nota sobre `SnackBar` secuenciales en tests:** cada aviso (`SnackBar`) dura 4 segundos; si un mismo test dispara dos avisos seguidos (p. ej. cambio de día y luego retirada de servicio), hay que avanzar el reloj al menos 5 s (`tester.pump(const Duration(seconds: 5))`) tras el primero para que el siguiente salga de la cola.
- `BookableRef(BookedKind kind, String id)` (`package:shaddai/features/booking/logic/bookable_catalog.dart`), `BookedKind.service`, `BookedKind.combo` (`package:shaddai/data/models/booked_service_model.dart`).
- `bookingSelectionProvider` (`package:shaddai/features/booking/providers/booking_provider.dart`): `BookingSelectionState` con `BookingSelection selection` (`day`, `start`, `items`) y `List<BookingNotice> notices`. Helper de tests `selection.refs` en `test/helpers/selection_refs.dart`.
- **Fuentes upstream vs. providers derivados:** en la app real, otras vistas escuchan las fuentes upstream (`currentPriceListProvider` en `package:shaddai/features/services/providers/price_list_provider.dart`, `currentUserProvider` en `package:shaddai/features/auth/providers/auth_provider.dart`, `busySlotsProvider` y `closuresProvider` en `booking_provider.dart`), mientras que los providers derivados (`bookableCatalogProvider`, `busyRangesProvider`, `closureRangesProvider`, `bookingWindowDaysProvider`) solo los escucha Reservas. Si un test mantiene escuchados los providers **derivados** mientras está en `/capture_phone`, estos se recalculan antes de volver a `BookingView.build()` y no reproducen el recálculo sucio en plena fase de build; para reproducirlo, se mantienen escuchadas solo las fuentes upstream (p. ej. `currentPriceListProvider`, `busySlotsProvider`, `closuresProvider`), nunca los derivados ni `bookingSelectionProvider`.

### Rutas, widgets, claves `.arb` y `Key`
- **Rutas:**
  - `/capture_phone` y `/capture_phone?next=<encoded>`
  - `/booking`, `/booking?service=<id>`, `/booking?combo=<id>`
  - `/services/service/<id>`, `/services/combo/<id>`
  - `/home`, `/services`, `/profile`
- **Widgets buscables:** `PhoneCaptureView`, `BookingView`, `BookingForm`, `ActiveAppointmentView`, `BookingSignInPrompt`, `HomeView`, `ServicesView`, `ProfileView`.
- **`Key`:**
  - `ValueKey('capture-name')` — campo «Tu nombre» en `PhoneCaptureView` cuando falta el nombre.
- **Claves `.arb` (valores ES con `stored: {'language': 'es'}`):**
  - `saveAndContinueAction`: `'GUARDAR Y CONTINUAR'`
  - `captureNameLabel`: `'Tu nombre'`
  - `landingHeroCtaReserve`: `'Reservar cita'`
  - `bookAppointment`: `'Reservar Turno'`
  - `bookingAdminTitle`: `'Agendar un turno'`
  - `bookingActiveTitle`: `'Tu turno'`
  - `bookingBlocked`: `'Tu cuenta no puede reservar turnos. Si crees que es un error, escríbenos por WhatsApp.'`
  - `bookingItemUnavailable`: `'El servicio elegido ya no está disponible.'` (cuando el servicio nunca estuvo en el catálogo cargado).
  - `bookingItemRemoved(String name)`: `'Se quitó {name}: ya no está disponible.'` (cuando el servicio sí estaba en el catálogo previamente cargado y deja de estarlo; spec 014, RF-7).
  - `bookingSlotGone`: `'La hora elegida ya no está disponible. Elige otra.'`

## 9. Estrategia de tests
- **Tests de aceptación (`test/acceptance/016-fix-booking-provider-build/`, escritos por QA antes del código):**
  - Cubren CA-1 a CA-13 (RF-1 a RF-7) montando la app real con `pumpMobileApp` y `pumpWebApp` + `bookingScheduleOverrides` + `FakePriceListRepository` + `FakeErrorReporter`, comprobando además que `tester.takeException()` es `null` y que `reporter.records` y `reporter.flutterErrors` están vacíos.
  - Para reproducir fielmente el escenario del fallo antes de la corrección, los tests deben garantizar que los streams (`calendarSettingsProvider`, `bookableCatalogProvider`, `busySlotsProvider`, `closuresProvider`, `salonNowProvider`, `currentUserProvider`) emitan o cambien mientras la usuaria pasa por `/capture_phone` (p. ej. arrancando con `location: '/booking'` y usuario incompleto y/o emitiendo cambios de calendario/catálogo/hora mientras está en `/capture_phone`).
- **Tests unitarios y de regresión (`test/features/`):**
  - `booking_controllers_test.dart`: pausa y reanudación de `bookingSelectionProvider` con cambios en vivo pendientes; verificación de que las acciones posteriores y reconciliaciones siguen funcionando.
  - `admin_booking_provider_test.dart`: pausa y reanudación de `bookingRecipientProvider` con cambio de `uid` y de `adminUsersProvider`.
  - `phone_capture_test.dart`: verificación en móvil de la vuelta desde captura a `/booking` (además de `/profile`).
- **Puerta de calidad:** `dart format lib test` sin cambios, `flutter analyze` sin avisos, `flutter test` en verde.

## 10. Pasos manuales para el autor
- No requiere despliegue de Cloud Functions ni cambios en `firestore.rules` ni índices ni consola de Firebase.
- **Recorrido manual (CA-14):** comprobar en Android/iOS (`flutter run`) y Web (`flutter run -d chrome --web-port 5050`, < 900 px y ≥ 900 px), en español y portugués y tema claro/oscuro, el flujo de perfil incompleto → captura → vuelta a Reservas (directo y desde el detalle de un servicio) sin errores en consola ni cambios visuales.
- Si se publica versión nueva: compilar/desplegar solo la app/web (no hay funciones ni reglas nuevas).
