# Comprobación manual de las reglas de Firestore y Storage (spec 017)

Las reglas no tienen tests automáticos de lo que permiten: el autor las comprueba a mano en el simulador de Firebase, como en las specs anteriores.

Cubre el plan § 6 (RF-2, RF-19, RNF-5):
- **`shopProducts/{productId}` (Firestore):** lectura, listado, creación, edición y borrado exclusivos de `admin`, con validación de esquema, tipos, longitudes máximas, rangos (`priceCents` 1..99999999, `costCents` null o 0..99999999, `stock` 0..99999, `images` ≤ 5) e inmutabilidad de `createdAt`.
- **`shopProducts/{productId}/{fileName}` (Storage):** lectura, subida (≤ 5 MB, solo `image/jpeg`, `image/png`, `image/webp`) y borrado exclusivos de `admin`.

## 1. Orden de despliegue

1. Desplegar reglas (`firebase deploy --only firestore:rules,storage --project shaddai-68df1`).
2. Compilar y publicar la app (Web, Android, iOS).

## 2. Antes de probar

1. Abre la [consola de Firebase](https://console.firebase.google.com/project/shaddai-68df1/firestore/rules), proyecto `shaddai-68df1`.
2. Ten a mano el UID de una **admin** (`role: 'admin'`) y el de una **clienta** (`role: 'cliente'`).

## 3. Simulador de Firestore (`firestore.rules`)

Producto válido base para `create`:
- `name`: `'Vestido Lino'`, `tagCode`: `'AB-12'`, `tagCodeNormalized`: `'ab-12'`, `priceCents`: `18990`, `costCents`: `null`, `size`: `'M'`, `color`: `'Beige'`, `gender`: `'female'`, `category`: `'Vestidos'`, `stock`: `5`, `supplier`: `null`, `notes`: `null`, `images`: `[]`, `isActive`: `true`, `createdAt`: `request.time`, `updatedAt`: `request.time`.

| # | Tipo | Ubicación | Autenticación | Datos | Resultado esperado |
| --- | --- | --- | --- | --- | --- |
| 1 | `get` / `list` | `shopProducts/p1` | Sin sesión | — | **Denegado** |
| 2 | `get` / `list` | `shopProducts/p1` | Clienta | — | **Denegado** |
| 3 | `get` / `list` | `shopProducts/p1` | Admin | — | **Permitido** |
| 4 | `create` | `shopProducts/p1` | Clienta | Producto válido | **Denegado** |
| 5 | `create` | `shopProducts/p1` | Admin | Producto válido | **Permitido** |
| 6 | `create` | `shopProducts/p1` | Admin | Producto válido con `priceCents: 0` | **Denegado** |
| 7 | `create` | `shopProducts/p1` | Admin | Producto válido con `stock: -1` o `100000` | **Denegado** |
| 8 | `create` | `shopProducts/p1` | Admin | Producto válido con `gender: 'other'` | **Denegado** |
| 9 | `create` | `shopProducts/p1` | Admin | Producto válido con 6 elementos en `images` | **Denegado** |
| 10 | `create` | `shopProducts/p1` | Admin | Producto válido con campo extra `foo: 1` | **Denegado** |
| 11 | `update` | `shopProducts/p1` | Admin | Cambia `stock: 3`, `updatedAt: request.time`, mantiene `createdAt` | **Permitido** |
| 12 | `update` | `shopProducts/p1` | Admin | Cambia `createdAt` | **Denegado** |
| 13 | `delete` | `shopProducts/p1` | Clienta | — | **Denegado** |
| 14 | `delete` | `shopProducts/p1` | Admin | — | **Permitido** |

## 4. Simulador de Storage (`storage.rules`)

| # | Tipo | Ruta | Autenticación | Metadatos / tamaño | Resultado esperado |
| --- | --- | --- | --- | --- | --- |
| 1 | `read` | `shopProducts/p1/foto.jpg` | Sin sesión | — | **Denegado** |
| 2 | `read` | `shopProducts/p1/foto.jpg` | Clienta | — | **Denegado** |
| 3 | `read` | `shopProducts/p1/foto.jpg` | Admin | — | **Permitido** |
| 4 | `write` | `shopProducts/p1/foto.jpg` | Clienta | `image/jpeg`, 1 MB | **Denegado** |
| 5 | `write` | `shopProducts/p1/foto.jpg` | Admin | `image/jpeg`, 1 MB | **Permitido** |
| 6 | `write` | `shopProducts/p1/foto.png` | Admin | `image/png`, 5 MB | **Permitido** |
| 7 | `write` | `shopProducts/p1/foto.webp` | Admin | `image/webp`, 2 MB | **Permitido** |
| 8 | `write` | `shopProducts/p1/foto.gif` | Admin | `image/gif`, 1 MB | **Denegado** |
| 9 | `write` | `shopProducts/p1/foto.jpg` | Admin | `image/jpeg`, > 5 MB | **Denegado** |
| 10 | `delete` | `shopProducts/p1/foto.jpg` | Clienta | — | **Denegado** |
| 11 | `delete` | `shopProducts/p1/foto.jpg` | Admin | — | **Permitido** |
| 12 | `read` / `write` | `other/file.jpg` | Admin | `image/jpeg`, 1 MB | **Denegado** |
