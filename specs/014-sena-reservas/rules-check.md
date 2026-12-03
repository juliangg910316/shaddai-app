# Comprobación manual de las reglas de Firestore (spec 014)

Las reglas no tienen tests automáticos de lo que permiten: la autora las comprueba a mano en el simulador, como en las specs 004 a 012. `test/core/firestore_rules_test.dart` solo fija su estructura. La seña de cada turno la calculan y guardan las funciones de la agenda, y tiene sus tests en `functions/test/` (`npm test`).

Cubre el plan § 2:
- **`users/{uid}.depositRequired`** (RF-30 a RF-33): si falta, la seña está activada. La clienta no la cambia ni crea su ficha con ella desactivada. La admin la cambia, siempre como `bool`.
- **`settings/payment`** (RF-26 a RF-29, RF-33): lo lee cualquiera con sesión y solo lo escribe la admin, con estas validaciones:
  - porcentaje entero de 0 a 100;
  - tipo de clave conocido;
  - clave de 77 caracteres como mucho, nombre de 25 y ciudad de 15;
  - ningún campo más.

  No se borra.
- **`settings/calendar`** (RF-39): lo lee cualquiera, también sin sesión. La escritura no cambia.
- **`appointments/{id}.deposit`** (RF-18): las reglas de los turnos no cambian. Desde la app solo se cambia el estado (más `cancelledBy` o `clientPhone` en el caso de la clienta), así que nadie toca la seña.

La sintaxis se comprobó con el validador de reglas de Firebase (sin errores); lo que permiten se comprueba aquí.

## 1. Orden de despliegue

El mismo que en la spec 012:
1. Las funciones (T9).
2. La app nueva: Web y tiendas.
3. Las reglas (§ 3).

Con las reglas antiguas, `settings/payment` está denegado para todos. La admin guarda la seña y los datos de Pix cuando las reglas nuevas ya están publicadas. Hasta entonces nadie paga seña, porque sin datos de Pix no se pide (RF-28).

## 2. Antes de publicar

1. Abre la [consola de Firebase](https://console.firebase.google.com/project/shaddai-68df1/firestore/rules), proyecto `shaddai-68df1`, en **Firestore Database → Reglas**.
2. Copia las reglas que hay ahora en un archivo aparte, para poder volver a ellas.
3. Apunta estos UID de **Authentication → Usuarios**, con su ficha en `users/<uid>`:
   - la **admin** (`role: 'admin'`);
   - una **clienta A** (`role: 'cliente'`) con un turno activo, que aquí se llama `appointments/<turnoA>`.
4. Elige un UID inventado, `nueva`, para probar la creación de una ficha.

## 3. Publicar

Elige una de estas dos formas:
- **Desde la consola:** pega `firestore.rules` en el editor de Reglas y pulsa **Publicar**. No hay índices nuevos.
- **Desde la terminal:** `firebase deploy --only firestore:rules --project shaddai-68df1`, en la raíz del repositorio.

## 4. Simulador de reglas

Usa **Reglas → Área de pruebas de reglas**. En los `update`, «Datos» es el documento entero tal como queda: copia el de la consola y cambia solo lo que se indica.

«Pix válido» es:
- `depositPercent: 30` (entero);
- `pixKeyType: 'cnpj'`;
- `pixKey: '12345678000195'`;
- `pixName: 'Studio Shaddai'`;
- `pixCity: 'Curitiba'`.

### 4.1 La marca de cada ficha (RF-30 a RF-33)

| # | Tipo | Ubicación | Autenticación | Datos | Resultado esperado |
| --- | --- | --- | --- | --- | --- |
| 1 | `create` | `users/nueva` | `nueva` | `email`, `displayName`, `role: 'cliente'`, `isBlocked: false` | **Permitido** (sin el campo: seña activada) |
| 2 | `create` | `users/nueva` | `nueva` | como el 1, con `depositRequired: true` | **Permitido** |
| 3 | `create` | `users/nueva` | `nueva` | como el 1, con `depositRequired: false` | **Denegado** |
| 4 | `update` | `users/<A>` | clienta A | `depositRequired: false` | **Denegado** |
| 5 | `update` | `users/<A>` | clienta A | `displayName` distinto | **Permitido** (sin cambios) |
| 6 | `update` | `users/<A>` | admin | `depositRequired: false` | **Permitido** |
| 7 | `update` | `users/<A>` | admin | `depositRequired: 'no'` | **Denegado** (no es bool) |
| 8 | `update` | `users/<A>` | admin | `isBlocked: true` (sin tocar `depositRequired`) | **Permitido** (sin cambios) |

### 4.2 `settings/payment` (RF-26 a RF-29, RF-33)

| # | Tipo | Ubicación | Autenticación | Datos | Resultado esperado |
| --- | --- | --- | --- | --- | --- |
| 9 | `get` | `settings/payment` | clienta A | — | **Permitido** |
| 10 | `get` | `settings/payment` | sin autenticar | — | **Denegado** |
| 11 | `create` | `settings/payment` | admin | Pix válido | **Permitido** |
| 12 | `create` | `settings/payment` | clienta A | Pix válido | **Denegado** |
| 13 | `create` | `settings/payment` | admin | Pix válido con `depositPercent: 0`, sin `pixKeyType`, con `pixKey`, `pixName` y `pixCity` vacíos | **Permitido** (sin seña) |
| 14 | `create` | `settings/payment` | admin | Pix válido con `depositPercent: 101` | **Denegado** |
| 15 | `create` | `settings/payment` | admin | Pix válido con `depositPercent: -1` | **Denegado** |
| 16 | `create` | `settings/payment` | admin | Pix válido con `depositPercent: 30.5` | **Denegado** (no es entero) |
| 17 | `create` | `settings/payment` | admin | Pix válido con `depositPercent: '30'` | **Denegado** (texto) |
| 18 | `create` | `settings/payment` | admin | Pix válido con `pixKeyType: 'iban'` | **Denegado** |
| 19 | `create` | `settings/payment` | admin | Pix válido con `pixName` de 26 caracteres | **Denegado** |
| 20 | `create` | `settings/payment` | admin | Pix válido con `pixName: 'Beidis Viera Gonçalves Ar'` (25 caracteres, uno con acento) | **Permitido** (ver la nota) |
| 21 | `create` | `settings/payment` | admin | Pix válido con `pixCity: 'São José dos Pi'` (15) | **Permitido** |
| 22 | `create` | `settings/payment` | admin | Pix válido con `pixCity: 'São José dos Pin'` (16) | **Denegado** |
| 23 | `create` | `settings/payment` | admin | Pix válido con `pixKey: 12345678000195` (número) | **Denegado** |
| 24 | `create` | `settings/payment` | admin | Pix válido y `otro: 1` | **Denegado** (campo de más) |
| 25 | `delete` | `settings/payment` | admin | — | **Denegado** |

**Nota del caso 20:** las reglas cuentan los caracteres con `size()`. Si cuentan bytes en lugar de caracteres, una letra con acento valdría por dos y este caso saldría **Denegado**. Si es así, apúntalo en «Resultado». En ese caso habría que guardar el nombre y la ciudad sin acentos o subir los límites de las reglas, y eso lo decide la autora.

### 4.3 El calendario público (RF-39)

| # | Tipo | Ubicación | Autenticación | Datos | Resultado esperado |
| --- | --- | --- | --- | --- | --- |
| 26 | `get` | `settings/calendar` | sin autenticar | — | **Permitido** |
| 27 | `update` | `settings/calendar` | sin autenticar | `editMarginMinutes: 0` | **Denegado** |
| 28 | `update` | `settings/calendar` | clienta A | `editMarginMinutes: 0` | **Denegado** |

### 4.4 La seña del turno (RF-18)

| # | Tipo | Ubicación | Autenticación | Datos | Resultado esperado |
| --- | --- | --- | --- | --- | --- |
| 29 | `update` | `appointments/<turnoA>` | clienta A | `deposit: {percent: 30, cents: 0, dueCents: 0}` | **Denegado** |
| 30 | `update` | `appointments/<turnoA>` | admin | `deposit: {percent: 30, cents: 0, dueCents: 0}` | **Denegado** |
| 31 | `update` | `appointments/<turnoA>` | admin | `status: 'confirmed'` (sin tocar `deposit`) | **Permitido** (sin cambios) |

### 4.5 Limpieza

El simulador no guarda nada: no hay nada que borrar.

## Resultado

Para la autora: marca cada caso y apunta lo que no salió como se esperaba.

- [ ] Despliegue en orden: funciones, app, reglas.
- [ ] Simulador: casos 1 a 31.
- Notas:
