# Comprobación manual de las reglas de Firestore (spec 018)

Las reglas no tienen tests automáticos de lo que permiten: el autor las comprueba a mano en el simulador de Firebase, como en las specs anteriores.

Cubre el plan § 6 y § 12 (RF-2, RF-26, RNF-5):
- **`shopInvoices/{invoiceId}`:** lectura (`get`, `list`) exclusiva de `admin`; escritura (`create`, `update`, `delete`) denegada para todos, incluida `admin` (solo escriben las Cloud Functions).
- **`shopProducts/{productId}`:** protección de `hasInvoices` (no se puede fijar al crear ni cambiar al actualizar desde el cliente) y bloqueo de `delete` cuando `hasInvoices == true` (permitido si falta o es `false`).
- **`locks/shop`:** sin regla, denegado a cualquier cliente.

## 1. Orden de despliegue

1. Desplegar funciones (`firebase deploy --only functions:createShopInvoice,functions:voidShopInvoice --project shaddai-68df1`).
2. Compilar y publicar la app (Web, Android, iOS).
3. Desplegar reglas (`firebase deploy --only firestore:rules --project shaddai-68df1`).

## 2. Antes de probar

1. Abre la [consola de Firebase](https://console.firebase.google.com/project/shaddai-68df1/firestore/rules), proyecto `shaddai-68df1`.
2. Ten a mano el UID de una **admin** (`role: 'admin'`) y el de una **clienta** (`role: 'cliente'`).

## 3. Simulador de Firestore (`firestore.rules`)

| # | Tipo | Ubicación | Autenticación | Estado previo / datos | Resultado esperado |
| --- | --- | --- | --- | --- | --- |
| 1 | `get` / `list` | `shopInvoices/inv1` | Sin sesión | — | **Denegado** |
| 2 | `get` / `list` | `shopInvoices/inv1` | Clienta | — | **Denegado** |
| 3 | `get` / `list` | `shopInvoices/inv1` | Admin | — | **Permitido** |
| 4 | `create` | `shopInvoices/inv1` | Admin | Factura de prueba | **Denegado** |
| 5 | `update` | `shopInvoices/inv1` | Admin | Cambia `status: 'voided'` | **Denegado** |
| 6 | `delete` | `shopInvoices/inv1` | Admin | — | **Denegado** |
| 7 | `create` | `shopProducts/p1` | Admin | Producto válido con `hasInvoices: false` | **Denegado** |
| 8 | `update` | `shopProducts/p1` | Admin | Producto sin `hasInvoices` → añade `hasInvoices: true` | **Denegado** |
| 9 | `update` | `shopProducts/p1` | Admin | Producto con `hasInvoices: true` → cambia `hasInvoices: false` | **Denegado** |
| 10 | `update` | `shopProducts/p1` | Admin | Producto con `hasInvoices: true` → cambia `stock: 2`, mantiene `hasInvoices: true`, `updatedAt: request.time` | **Permitido** |
| 11 | `delete` | `shopProducts/p1` | Admin | Producto con `hasInvoices: true` | **Denegado** |
| 12 | `delete` | `shopProducts/p2` | Admin | Producto sin `hasInvoices` (017) o `hasInvoices: false` | **Permitido** |
| 13 | `get` / `create` | `locks/shop` | Admin | `{ updatedAt: request.time }` | **Denegado** |
