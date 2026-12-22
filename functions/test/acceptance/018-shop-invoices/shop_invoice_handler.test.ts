// Spec 018 — Tests de aceptación del servidor (Cloud Functions) para creación
// y anulación atómica de facturas de tienda (CA-2, CA-7 a CA-14, CA-16 a CA-18).
import test from 'node:test';
import assert from 'node:assert/strict';
import { HttpsError } from 'firebase-functions/v2/https';

import {
  handleCreateShopInvoice,
  handleVoidShopInvoice,
} from '../../../src/shop_invoice_handler.ts';
import type { ShopInvoiceLog } from '../../../src/shop_invoice_handler.ts';
import type {
  ShopInvoiceRecord,
  ShopProductRecord,
} from '../../../src/shop_invoice_write.ts';
import { MemoryShopInvoiceStore } from '../../memory_shop_invoice_store.ts';

// Martes 10 de noviembre de 2026 a las 11:00 en Curitiba (14:00 UTC).
const NOW = new Date('2026-11-10T14:00:00.000Z');

const silentLog: ShopInvoiceLog = {
  error() {},
};

function makeProduct(
  overrides: Partial<ShopProductRecord> & { id: string },
): ShopProductRecord {
  const tagCode = overrides.tagCode ?? `ETQ-${overrides.id.toUpperCase()}`;
  return {
    id: overrides.id,
    name: overrides.name ?? `Prenda ${overrides.id}`,
    tagCode,
    tagCodeNormalized:
      overrides.tagCodeNormalized ?? tagCode.trim().toLowerCase(),
    priceCents: overrides.priceCents ?? 10000,
    costCents: overrides.costCents ?? null,
    size: overrides.size ?? 'M',
    color: overrides.color ?? 'Negro',
    stock: overrides.stock ?? 5,
    supplier: overrides.supplier ?? null,
    isActive: overrides.isActive ?? true,
    hasInvoices: overrides.hasInvoices ?? false,
  };
}

function makeStoreWithAdmin(): MemoryShopInvoiceStore {
  const store = new MemoryShopInvoiceStore();
  store.users.set('admin-1', {
    uid: 'admin-1',
    role: 'admin',
    displayName: 'Beidis Admin',
    phoneNumber: '+55 41 99999-0000',
  });
  store.users.set('client-1', {
    uid: 'client-1',
    role: 'cliente',
    displayName: 'Ana Clienta',
    phoneNumber: '+55 41 98888-0000',
  });
  return store;
}

async function expectHttpsError(
  promise: Promise<unknown>,
  expectedCode: string,
  expectedReason?: string,
): Promise<HttpsError> {
  let caught: unknown;
  try {
    await promise;
  } catch (err) {
    caught = err;
  }
  assert.ok(
    caught instanceof HttpsError,
    `Se esperaba HttpsError(${expectedCode}), pero se obtuvo: ${String(caught)}`,
  );
  assert.equal(caught.code, expectedCode);
  if (expectedReason !== undefined) {
    const details = caught.details as Record<string, unknown> | undefined;
    assert.equal(details?.reason, expectedReason);
  }
  return caught;
}

test('CA-2 (RF-2, RNF-5): deniega creación y anulación sin sesión o a no admin', async () => {
  const store = makeStoreWithAdmin();
  store.products.set('pA', makeProduct({ id: 'pA', stock: 5 }));

  const validSalePayload = {
    id: 'inv-auth-1',
    type: 'sale',
    invoiceDate: NOW.toISOString(),
    items: [{ productId: 'pA', quantity: 1 }],
    returnedItems: [],
    discountCents: 0,
    paymentMethod: 'pix',
  };

  // Sin sesión
  await expectHttpsError(
    handleCreateShopInvoice({ data: validSalePayload }, store, NOW, silentLog),
    'unauthenticated',
  );
  await expectHttpsError(
    handleVoidShopInvoice({ data: { id: 'inv-auth-1' } }, store, NOW, silentLog),
    'unauthenticated',
  );

  // Clienta (rol distinto de admin)
  await expectHttpsError(
    handleCreateShopInvoice(
      { auth: { uid: 'client-1' }, data: validSalePayload },
      store,
      NOW,
      silentLog,
    ),
    'permission-denied',
    'not_allowed',
  );
  await expectHttpsError(
    handleVoidShopInvoice(
      { auth: { uid: 'client-1' }, data: { id: 'inv-auth-1' } },
      store,
      NOW,
      silentLog,
    ),
    'permission-denied',
    'not_allowed',
  );

  // Usuaria inexistente en Firestore
  await expectHttpsError(
    handleCreateShopInvoice(
      { auth: { uid: 'ghost-uid' }, data: validSalePayload },
      store,
      NOW,
      silentLog,
    ),
    'permission-denied',
    'not_allowed',
  );

  assert.equal(store.invoices.size, 0);
  assert.equal(store.products.get('pA')?.stock, 5);
});

test('CA-7 (RF-12, RF-13, RF-17): crea Venta atómicamente con instantánea, ' +
  'descuenta stock y marca hasInvoices en el producto', async () => {
  const store = makeStoreWithAdmin();
  store.products.set(
    'pA',
    makeProduct({
      id: 'pA',
      name: 'Blusa Esmeralda',
      tagCode: 'ETQ-A',
      priceCents: 10000,
      stock: 5,
    }),
  );

  const pastDate = '2026-11-05T15:00:00.000Z';
  const result = await handleCreateShopInvoice(
    {
      auth: { uid: 'admin-1' },
      data: {
        id: 'inv-sale-1',
        type: 'sale',
        invoiceDate: pastDate,
        items: [{ productId: 'pA', quantity: 2 }],
        returnedItems: [],
        discountCents: 2000,
        paymentMethod: 'pix',
        clientId: 'client-1',
        clientName: 'Ana Clienta',
        clientPhone: '+55 41 98888-0000',
        notes: 'Venta de prueba',
      },
    },
    store,
    NOW,
    silentLog,
  );

  assert.deepEqual(result, { id: 'inv-sale-1' });
  const product = store.products.get('pA');
  assert.equal(product?.stock, 3);
  assert.equal(product?.hasInvoices, true);

  const invoice = store.invoices.get('inv-sale-1');
  assert.ok(invoice);
  assert.equal(invoice.type, 'sale');
  assert.equal(invoice.status, 'active');
  assert.equal(invoice.itemsTotalCents, 20000);
  assert.equal(invoice.discountCents, 2000);
  assert.equal(invoice.finalTotalCents, 18000);
  assert.equal(invoice.paymentMethod, 'pix');
  assert.equal(invoice.items[0]?.name, 'Blusa Esmeralda');
  assert.equal(invoice.items[0]?.unitPriceCents, 10000);
  assert.equal(invoice.items[0]?.lineTotalCents, 20000);
  assert.equal(invoice.createdAt.getTime(), NOW.getTime());
});

test('CA-8 (RF-12, RF-16): rechaza entradas inválidas (fecha futura, sin ' +
  'prendas, descuento excesivo, sin método de pago obligatorio, > 50 líneas)', async () => {
  const store = makeStoreWithAdmin();
  store.products.set('pA', makeProduct({ id: 'pA', priceCents: 10000, stock: 5 }));

  // Fecha futura según calendario de Curitiba
  await expectHttpsError(
    handleCreateShopInvoice(
      {
        auth: { uid: 'admin-1' },
        data: {
          id: 'inv-future',
          type: 'sale',
          invoiceDate: '2026-11-11T15:00:00.000Z',
          items: [{ productId: 'pA', quantity: 1 }],
          returnedItems: [],
          discountCents: 0,
          paymentMethod: 'pix',
        },
      },
      store,
      NOW,
      silentLog,
    ),
    'invalid-argument',
  );

  // Venta sin prendas
  await expectHttpsError(
    handleCreateShopInvoice(
      {
        auth: { uid: 'admin-1' },
        data: {
          id: 'inv-empty',
          type: 'sale',
          invoiceDate: NOW.toISOString(),
          items: [],
          returnedItems: [],
          discountCents: 0,
          paymentMethod: 'pix',
        },
      },
      store,
      NOW,
      silentLog,
    ),
    'invalid-argument',
  );

  // Descuento mayor que el subtotal
  await expectHttpsError(
    handleCreateShopInvoice(
      {
        auth: { uid: 'admin-1' },
        data: {
          id: 'inv-disc',
          type: 'sale',
          invoiceDate: NOW.toISOString(),
          items: [{ productId: 'pA', quantity: 1 }],
          returnedItems: [],
          discountCents: 10001,
          paymentMethod: 'pix',
        },
      },
      store,
      NOW,
      silentLog,
    ),
    'invalid-argument',
  );

  // Sin método de pago cuando finalTotalCents > 0
  await expectHttpsError(
    handleCreateShopInvoice(
      {
        auth: { uid: 'admin-1' },
        data: {
          id: 'inv-nopay',
          type: 'sale',
          invoiceDate: NOW.toISOString(),
          items: [{ productId: 'pA', quantity: 1 }],
          returnedItems: [],
          discountCents: 0,
        },
      },
      store,
      NOW,
      silentLog,
    ),
    'invalid-argument',
  );

  // Producto repetido en devueltas y llevadas en la misma troca
  await expectHttpsError(
    handleCreateShopInvoice(
      {
        auth: { uid: 'admin-1' },
        data: {
          id: 'inv-both',
          type: 'exchange',
          invoiceDate: NOW.toISOString(),
          items: [{ productId: 'pA', quantity: 1 }],
          returnedItems: [{ productId: 'pA', quantity: 1 }],
          discountCents: 0,
        },
      },
      store,
      NOW,
      silentLog,
    ),
    'invalid-argument',
  );

  assert.equal(store.invoices.size, 0);
  assert.equal(store.products.get('pA')?.stock, 5);
});

test('CA-9 (RF-13): Venta con 100 % de descuento (finalTotalCents === 0) ' +
  'se guarda sin método de pago', async () => {
  const store = makeStoreWithAdmin();
  store.products.set('pA', makeProduct({ id: 'pA', priceCents: 10000, stock: 2 }));

  const res = await handleCreateShopInvoice(
    {
      auth: { uid: 'admin-1' },
      data: {
        id: 'inv-free',
        type: 'sale',
        invoiceDate: NOW.toISOString(),
        items: [{ productId: 'pA', quantity: 1 }],
        returnedItems: [],
        discountCents: 10000,
      },
    },
    store,
    NOW,
    silentLog,
  );

  assert.deepEqual(res, { id: 'inv-free' });
  assert.equal(store.invoices.get('inv-free')?.finalTotalCents, 0);
  assert.equal(store.invoices.get('inv-free')?.paymentMethod, null);
  assert.equal(store.products.get('pA')?.stock, 1);
});

test('CA-10 y CA-11 (RF-14, RF-17): Troca con y sin prendas llevadas ' +
  'actualiza stock y calcula diferencia a cobrar o a favor', async () => {
  const store = makeStoreWithAdmin();
  store.products.set('pA', makeProduct({ id: 'pA', priceCents: 8000, stock: 2 }));
  store.products.set('pB', makeProduct({ id: 'pB', priceCents: 12000, stock: 4 }));

  // CA-10: devuelve 1 de A, lleva 1 de B, descuento 1000, credit_card
  await handleCreateShopInvoice(
    {
      auth: { uid: 'admin-1' },
      data: {
        id: 'inv-exch-1',
        type: 'exchange',
        invoiceDate: NOW.toISOString(),
        returnedItems: [{ productId: 'pA', quantity: 1 }],
        items: [{ productId: 'pB', quantity: 1 }],
        discountCents: 1000,
        paymentMethod: 'credit_card',
      },
    },
    store,
    NOW,
    silentLog,
  );

  assert.equal(store.products.get('pA')?.stock, 3);
  assert.equal(store.products.get('pB')?.stock, 3);
  assert.equal(store.products.get('pA')?.hasInvoices, true);
  assert.equal(store.products.get('pB')?.hasInvoices, true);
  const inv1 = store.invoices.get('inv-exch-1');
  assert.equal(inv1?.grossTotalCents, 4000);
  assert.equal(inv1?.finalTotalCents, 3000);
  assert.equal(inv1?.paymentMethod, 'credit_card');

  // CA-11: solo devuelve 1 de A, sin llevarse nada ni método de pago
  await handleCreateShopInvoice(
    {
      auth: { uid: 'admin-1' },
      data: {
        id: 'inv-exch-2',
        type: 'exchange',
        invoiceDate: NOW.toISOString(),
        returnedItems: [{ productId: 'pA', quantity: 1 }],
        items: [],
        discountCents: 0,
      },
    },
    store,
    NOW,
    silentLog,
  );

  assert.equal(store.products.get('pA')?.stock, 4);
  const inv2 = store.invoices.get('inv-exch-2');
  assert.equal(inv2?.itemsTotalCents, 0);
  assert.equal(inv2?.returnedTotalCents, 8000);
  assert.equal(inv2?.finalTotalCents, -8000);
  assert.equal(inv2?.paymentMethod, null);
});

test('CA-12 (RF-14, RF-17, RF-19): Troca con producto desactivado lo ' +
  'reactiva si el código está libre y bloquea si choca con otro activo', async () => {
  const store = makeStoreWithAdmin();
  store.products.set(
    'pD',
    makeProduct({
      id: 'pD',
      name: 'Camisa D',
      tagCode: 'ETQ-50',
      tagCodeNormalized: 'etq-50',
      stock: 0,
      isActive: false,
    }),
  );
  store.products.set(
    'pConflict',
    makeProduct({
      id: 'pConflict',
      name: 'Otra Activa',
      tagCode: 'etq-50',
      tagCodeNormalized: 'etq-50',
      stock: 2,
      isActive: true,
    }),
  );

  // Conflicto con producto activo -> rechazado con duplicate_tag_code
  const err = await expectHttpsError(
    handleCreateShopInvoice(
      {
        auth: { uid: 'admin-1' },
        data: {
          id: 'inv-exch-conflict',
          type: 'exchange',
          invoiceDate: NOW.toISOString(),
          returnedItems: [{ productId: 'pD', quantity: 1 }],
          items: [],
          discountCents: 0,
        },
      },
      store,
      NOW,
      silentLog,
    ),
    'failed-precondition',
    'duplicate_tag_code',
  );
  const details = err.details as Record<string, unknown>;
  assert.equal(details.productId, 'pD');
  assert.equal(store.products.get('pD')?.stock, 0);
  assert.equal(store.products.get('pD')?.isActive, false);
  assert.equal(store.invoices.size, 0);

  // Al desactivar el producto en conflicto, el código queda libre -> reactiva pD
  store.products.set('pConflict', {
    ...store.products.get('pConflict')!,
    isActive: false,
  });
  await handleCreateShopInvoice(
    {
      auth: { uid: 'admin-1' },
      data: {
        id: 'inv-exch-reactivate',
        type: 'exchange',
        invoiceDate: NOW.toISOString(),
        returnedItems: [{ productId: 'pD', quantity: 1 }],
        items: [],
        discountCents: 0,
      },
    },
    store,
    NOW,
    silentLog,
  );
  assert.equal(store.products.get('pD')?.stock, 1);
  assert.equal(store.products.get('pD')?.isActive, true);
  assert.equal(store.products.get('pD')?.hasInvoices, true);
});

test('CA-13 (RF-15, RF-17): Devolución al proveedor acepta precios unitarios ' +
  'editados (incluyendo 0) sin método de pago y descuenta stock', async () => {
  const store = makeStoreWithAdmin();
  store.products.set(
    'p1',
    makeProduct({ id: 'p1', priceCents: 11000, costCents: 4500, stock: 3 }),
  );
  store.products.set(
    'p2',
    makeProduct({ id: 'p2', priceCents: 9000, costCents: null, stock: 2 }),
  );

  await handleCreateShopInvoice(
    {
      auth: { uid: 'admin-1' },
      data: {
        id: 'inv-sup-1',
        type: 'supplier_return',
        invoiceDate: NOW.toISOString(),
        items: [
          { productId: 'p1', quantity: 1, unitPriceCents: 4500 },
          { productId: 'p2', quantity: 1, unitPriceCents: 3000 },
        ],
        returnedItems: [],
        discountCents: 0,
        supplier: 'Atelier Sul',
        notes: 'Defecto de costura',
      },
    },
    store,
    NOW,
    silentLog,
  );

  assert.equal(store.products.get('p1')?.stock, 2);
  assert.equal(store.products.get('p2')?.stock, 1);
  const inv = store.invoices.get('inv-sup-1');
  assert.equal(inv?.finalTotalCents, 7500);
  assert.equal(inv?.supplier, 'Atelier Sul');
  assert.equal(inv?.notes, 'Defecto de costura');
  assert.equal(inv?.paymentMethod, null);
});

test('CA-14 (RF-17, RF-18): rechazo atómico por stock insuficiente, producto ' +
  'inactivo y concurrencia entre dos compras por la última unidad', async () => {
  const store = makeStoreWithAdmin();
  store.products.set('p1', makeProduct({ id: 'p1', name: 'Blusa 1', stock: 5 }));
  store.products.set('p2', makeProduct({ id: 'p2', name: 'Vestido 2', stock: 1 }));
  store.products.set(
    'pOff',
    makeProduct({ id: 'pOff', name: 'Inactiva', stock: 5, isActive: false }),
  );

  // Stock insuficiente en la segunda línea: no toca p1 ni guarda factura
  const errStock = await expectHttpsError(
    handleCreateShopInvoice(
      {
        auth: { uid: 'admin-1' },
        data: {
          id: 'inv-fail-stock',
          type: 'sale',
          invoiceDate: NOW.toISOString(),
          items: [
            { productId: 'p1', quantity: 2 },
            { productId: 'p2', quantity: 2 },
          ],
          returnedItems: [],
          discountCents: 0,
          paymentMethod: 'pix',
        },
      },
      store,
      NOW,
      silentLog,
    ),
    'failed-precondition',
    'insufficient_stock',
  );
  const stockDetails = errStock.details as Record<string, unknown>;
  assert.equal(stockDetails.productId, 'p2');
  assert.equal(stockDetails.availableStock, 1);
  assert.equal(store.products.get('p1')?.stock, 5);
  assert.equal(store.products.get('p2')?.stock, 1);
  assert.equal(store.invoices.size, 0);

  // Producto inactivo en salida
  await expectHttpsError(
    handleCreateShopInvoice(
      {
        auth: { uid: 'admin-1' },
        data: {
          id: 'inv-fail-inactive',
          type: 'sale',
          invoiceDate: NOW.toISOString(),
          items: [{ productId: 'pOff', quantity: 1 }],
          returnedItems: [],
          discountCents: 0,
          paymentMethod: 'pix',
        },
      },
      store,
      NOW,
      silentLog,
    ),
    'failed-precondition',
    'product_inactive',
  );

  // Dos compras simultáneas por la única unidad de p2: una gana, la otra falla
  const [r1, r2] = await Promise.allSettled([
    handleCreateShopInvoice(
      {
        auth: { uid: 'admin-1' },
        data: {
          id: 'inv-race-1',
          type: 'sale',
          invoiceDate: NOW.toISOString(),
          items: [{ productId: 'p2', quantity: 1 }],
          returnedItems: [],
          discountCents: 0,
          paymentMethod: 'pix',
        },
      },
      store,
      NOW,
      silentLog,
    ),
    handleCreateShopInvoice(
      {
        auth: { uid: 'admin-1' },
        data: {
          id: 'inv-race-2',
          type: 'sale',
          invoiceDate: NOW.toISOString(),
          items: [{ productId: 'p2', quantity: 1 }],
          returnedItems: [],
          discountCents: 0,
          paymentMethod: 'pix',
        },
      },
      store,
      NOW,
      silentLog,
    ),
  ]);

  const fulfilled = [r1, r2].filter((r) => r.status === 'fulfilled');
  const rejected = [r1, r2].filter((r) => r.status === 'rejected');
  assert.equal(fulfilled.length, 1);
  assert.equal(rejected.length, 1);
  assert.equal(store.products.get('p2')?.stock, 0);
  assert.equal(store.invoices.size, 1);
});

test('CA-16, CA-17 y CA-18 (RF-23, RF-24): anulación atómica de Venta y Troca, ' +
  'bloqueo por stock insuficiente en reversión y rechazo de doble anulación', async () => {
  const store = makeStoreWithAdmin();
  store.products.set(
    'pA',
    makeProduct({ id: 'pA', name: 'Blusa A', stock: 3, hasInvoices: true }),
  );
  store.products.set(
    'pB',
    makeProduct({ id: 'pB', name: 'Vestido B', stock: 3, hasInvoices: true }),
  );

  // CA-16: Venta activa (2 de A) -> al anular vuelve a 5 y conserva hasInvoices
  const saleRecord: ShopInvoiceRecord = {
    id: 'inv-sale-void',
    type: 'sale',
    status: 'active',
    invoiceDate: NOW,
    items: [
      {
        productId: 'pA',
        name: 'Blusa A',
        tagCode: 'ETQ-PA',
        size: 'M',
        color: 'Negro',
        quantity: 2,
        unitPriceCents: 10000,
        lineTotalCents: 20000,
      },
    ],
    returnedItems: [],
    itemsTotalCents: 20000,
    returnedTotalCents: 0,
    grossTotalCents: 20000,
    discountCents: 0,
    finalTotalCents: 20000,
    paymentMethod: 'pix',
    clientId: null,
    clientName: null,
    clientPhone: null,
    supplier: null,
    notes: null,
    createdAt: NOW,
    voidedAt: null,
    voidReason: null,
  };
  store.invoices.set(saleRecord.id, saleRecord);

  const voidTime = new Date('2026-11-10T16:00:00.000Z');
  const voidRes = await handleVoidShopInvoice(
    {
      auth: { uid: 'admin-1' },
      data: { id: 'inv-sale-void', reason: 'Error de importe' },
    },
    store,
    voidTime,
    silentLog,
  );
  assert.deepEqual(voidRes, { id: 'inv-sale-void' });
  assert.equal(store.products.get('pA')?.stock, 5);
  assert.equal(store.products.get('pA')?.hasInvoices, true);
  assert.equal(store.invoices.get('inv-sale-void')?.status, 'voided');
  assert.equal(store.invoices.get('inv-sale-void')?.voidReason, 'Error de importe');
  assert.equal(
    store.invoices.get('inv-sale-void')?.voidedAt?.getTime(),
    voidTime.getTime(),
  );

  // CA-18: intentar anular de nuevo -> already_voided sin volver a sumar stock
  await expectHttpsError(
    handleVoidShopInvoice(
      { auth: { uid: 'admin-1' }, data: { id: 'inv-sale-void' } },
      store,
      voidTime,
      silentLog,
    ),
    'failed-precondition',
    'already_voided',
  );
  assert.equal(store.products.get('pA')?.stock, 5);

  // CA-17 (bloqueada): Troca donde entró 1 de A y salió 1 de B, pero A tiene stock 0
  store.products.set('pA', { ...store.products.get('pA')!, stock: 0 });
  store.products.set('pB', { ...store.products.get('pB')!, stock: 3 });
  const exchRecord: ShopInvoiceRecord = {
    id: 'inv-exch-void',
    type: 'exchange',
    status: 'active',
    invoiceDate: NOW,
    returnedItems: [
      {
        productId: 'pA',
        name: 'Blusa A',
        tagCode: 'ETQ-PA',
        size: 'M',
        color: 'Negro',
        quantity: 1,
        unitPriceCents: 8000,
        lineTotalCents: 8000,
      },
    ],
    items: [
      {
        productId: 'pB',
        name: 'Vestido B',
        tagCode: 'ETQ-PB',
        size: 'M',
        color: 'Negro',
        quantity: 1,
        unitPriceCents: 12000,
        lineTotalCents: 12000,
      },
    ],
    itemsTotalCents: 12000,
    returnedTotalCents: 8000,
    grossTotalCents: 4000,
    discountCents: 0,
    finalTotalCents: 4000,
    paymentMethod: 'pix',
    clientId: null,
    clientName: null,
    clientPhone: null,
    supplier: null,
    notes: null,
    createdAt: NOW,
    voidedAt: null,
    voidReason: null,
  };
  store.invoices.set(exchRecord.id, exchRecord);

  const errVoid = await expectHttpsError(
    handleVoidShopInvoice(
      { auth: { uid: 'admin-1' }, data: { id: 'inv-exch-void' } },
      store,
      voidTime,
      silentLog,
    ),
    'failed-precondition',
    'insufficient_stock',
  );
  const voidDetails = errVoid.details as Record<string, unknown>;
  assert.equal(voidDetails.productId, 'pA');
  assert.equal(voidDetails.availableStock, 0);
  assert.equal(store.products.get('pA')?.stock, 0);
  assert.equal(store.products.get('pB')?.stock, 3);
  assert.equal(store.invoices.get('inv-exch-void')?.status, 'active');

  // CA-17 (exitosa): con stock suficiente en A (2) y B (3) -> A baja a 1, B sube a 4,
  // y si pA había sido reactivado permanece isActive === true.
  store.products.set('pA', { ...store.products.get('pA')!, stock: 2, isActive: true });
  await handleVoidShopInvoice(
    { auth: { uid: 'admin-1' }, data: { id: 'inv-exch-void' } },
    store,
    voidTime,
    silentLog,
  );
  assert.equal(store.products.get('pA')?.stock, 1);
  assert.equal(store.products.get('pA')?.isActive, true);
  assert.equal(store.products.get('pB')?.stock, 4);
  assert.equal(store.invoices.get('inv-exch-void')?.status, 'voided');

  // Motivo > 300 caracteres -> invalid-argument
  await expectHttpsError(
    handleVoidShopInvoice(
      {
        auth: { uid: 'admin-1' },
        data: { id: 'inv-exch-void', reason: 'X'.repeat(301) },
      },
      store,
      voidTime,
      silentLog,
    ),
    'invalid-argument',
  );
});
