// Tests unitarios del adaptador y casos de uso de facturas de tienda
// (spec 018, RF-2, RF-17 a RF-19, RF-23, RF-24, RNF-5, RNF-6; plan § 4, § 7).
import assert from 'node:assert/strict';
import { describe, test } from 'node:test';

import { HttpsError } from 'firebase-functions/v2/https';

import {
  handleCreateShopInvoice,
  handleVoidShopInvoice,
} from '../src/shop_invoice_handler.ts';
import type { ShopInvoiceLog } from '../src/shop_invoice_handler.ts';
import type { ShopProductRecord } from '../src/shop_invoice_write.ts';
import { MemoryShopInvoiceStore } from './memory_shop_invoice_store.ts';

const NOW = new Date('2026-12-20T18:00:00Z'); // 15:00 Curitiba

class MemoryLog implements ShopInvoiceLog {
  errors: { message: string; details: Record<string, unknown> }[] = [];
  error(message: string, details: Record<string, unknown>) {
    this.errors.push({ message, details });
  }
}

function product(
  id: string,
  overrides: Partial<ShopProductRecord> = {},
): ShopProductRecord {
  return {
    id,
    name: `Prenda ${id}`,
    tagCode: `ETQ-${id}`,
    tagCodeNormalized: `ETQ-${id}`,
    priceCents: 10000,
    costCents: 4500,
    size: 'M',
    color: 'Negro',
    stock: 5,
    supplier: 'Proveedor A',
    isActive: true,
    hasInvoices: false,
    ...overrides,
  };
}

function seedStore() {
  const store = new MemoryShopInvoiceStore();
  store.users.set('admin1', {
    uid: 'admin1',
    role: 'admin',
    displayName: 'Beidis',
    phoneNumber: null,
  });
  store.users.set('client1', {
    uid: 'client1',
    role: 'cliente',
    displayName: 'Ana',
    phoneNumber: '41999990000',
  });
  store.products.set('p1', product('p1', { stock: 5, priceCents: 10000 }));
  store.products.set('p2', product('p2', { stock: 3, priceCents: 15000 }));
  store.products.set(
    'p_inactive',
    product('p_inactive', {
      stock: 0,
      priceCents: 8000,
      isActive: false,
      tagCode: 'ETQ-INACT',
      tagCodeNormalized: 'ETQ-INACT',
    }),
  );
  return store;
}

function salePayload(overrides: Record<string, unknown> = {}) {
  return {
    id: 'inv-1',
    type: 'sale',
    invoiceDate: '2026-12-20T18:00:00.000Z',
    items: [{ productId: 'p1', quantity: 2 }],
    returnedItems: [],
    discountCents: 0,
    paymentMethod: 'pix',
    clientId: null,
    clientName: null,
    clientPhone: null,
    supplier: null,
    notes: null,
    ...overrides,
  };
}

async function expectHttpsError(
  promise: Promise<unknown>,
  code: string,
  reason?: string,
): Promise<HttpsError> {
  try {
    await promise;
  } catch (error) {
    assert.ok(error instanceof HttpsError, String(error));
    assert.equal(error.code, code);
    if (reason !== undefined) {
      assert.equal(
        (error.details as { reason?: string } | undefined)?.reason,
        reason,
      );
    }
    return error;
  }
  assert.fail(`Se esperaba HttpsError(${code})`);
}

describe('auth y rol admin', () => {
  test('sin sesión -> unauthenticated', async () => {
    const store = seedStore();
    await expectHttpsError(
      handleCreateShopInvoice(
        { data: salePayload() },
        store,
        NOW,
        new MemoryLog(),
      ),
      'unauthenticated',
    );
    await expectHttpsError(
      handleVoidShopInvoice(
        { data: { id: 'inv-1', reason: null } },
        store,
        NOW,
        new MemoryLog(),
      ),
      'unauthenticated',
    );
  });

  test('clienta o usuario sin ficha -> permission-denied (not_allowed)', async () => {
    const store = seedStore();
    await expectHttpsError(
      handleCreateShopInvoice(
        { auth: { uid: 'client1' }, data: salePayload() },
        store,
        NOW,
        new MemoryLog(),
      ),
      'permission-denied',
      'not_allowed',
    );
    await expectHttpsError(
      handleVoidShopInvoice(
        { auth: { uid: 'desconocido' }, data: { id: 'inv-1', reason: null } },
        store,
        NOW,
        new MemoryLog(),
      ),
      'permission-denied',
      'not_allowed',
    );
  });
});

describe('validación estricta de esquema -> invalid-argument', () => {
  test('rechaza campos extra o faltantes en createShopInvoice', async () => {
    const store = seedStore();
    await expectHttpsError(
      handleCreateShopInvoice(
        { auth: { uid: 'admin1' }, data: salePayload({ extra: true }) },
        store,
        NOW,
        new MemoryLog(),
      ),
      'invalid-argument',
    );
    await expectHttpsError(
      handleCreateShopInvoice(
        { auth: { uid: 'admin1' }, data: { id: 'inv-1' } },
        store,
        NOW,
        new MemoryLog(),
      ),
      'invalid-argument',
    );
    await expectHttpsError(
      handleCreateShopInvoice(
        {
          auth: { uid: 'admin1' },
          data: salePayload({ items: [{ productId: 'p1', quantity: 1, extra: 1 }] }),
        },
        store,
        NOW,
        new MemoryLog(),
      ),
      'invalid-argument',
    );
  });

  test('rechaza fecha inválida, tipo desconocido o método de pago inválido', async () => {
    const store = seedStore();
    await expectHttpsError(
      handleCreateShopInvoice(
        { auth: { uid: 'admin1' }, data: salePayload({ invoiceDate: 'no-es-fecha' }) },
        store,
        NOW,
        new MemoryLog(),
      ),
      'invalid-argument',
    );
    await expectHttpsError(
      handleCreateShopInvoice(
        { auth: { uid: 'admin1' }, data: salePayload({ type: 'other' }) },
        store,
        NOW,
        new MemoryLog(),
      ),
      'invalid-argument',
    );
    await expectHttpsError(
      handleCreateShopInvoice(
        { auth: { uid: 'admin1' }, data: salePayload({ paymentMethod: 'bitcoin' }) },
        store,
        NOW,
        new MemoryLog(),
      ),
      'invalid-argument',
    );
  });

  test('rechaza campos extra o motivo > 300 en voidShopInvoice', async () => {
    const store = seedStore();
    await expectHttpsError(
      handleVoidShopInvoice(
        { auth: { uid: 'admin1' }, data: { id: 'inv-1', reason: null, extra: 1 } },
        store,
        NOW,
        new MemoryLog(),
      ),
      'invalid-argument',
    );
    await expectHttpsError(
      handleVoidShopInvoice(
        {
          auth: { uid: 'admin1' },
          data: { id: 'inv-1', reason: 'a'.repeat(301) },
        },
        store,
        NOW,
        new MemoryLog(),
      ),
      'invalid-argument',
    );
  });
});

describe('creación de facturas (Venta, Troca, Devolución)', () => {
  test('crea Venta, descuenta stock, marca hasInvoices y resuelve clientId', async () => {
    const store = seedStore();
    const res = await handleCreateShopInvoice(
      {
        auth: { uid: 'admin1' },
        data: salePayload({ clientId: 'client1', discountCents: 2000 }),
      },
      store,
      NOW,
      new MemoryLog(),
    );
    assert.deepEqual(res, { id: 'inv-1' });
    assert.equal(store.products.get('p1')?.stock, 3);
    assert.equal(store.products.get('p1')?.hasInvoices, true);
    const inv = store.invoices.get('inv-1');
    assert.ok(inv);
    assert.equal(inv.finalTotalCents, 18000);
    assert.equal(inv.clientId, 'client1');
    assert.equal(inv.clientName, 'Ana');
    assert.equal(inv.clientPhone, '41999990000');
  });

  test('rechaza clientId inexistente con invalid-argument', async () => {
    const store = seedStore();
    await expectHttpsError(
      handleCreateShopInvoice(
        { auth: { uid: 'admin1' }, data: salePayload({ clientId: 'no-existe' }) },
        store,
        NOW,
        new MemoryLog(),
      ),
      'invalid-argument',
    );
  });

  test('Venta con 100 % descuento sin método de pago', async () => {
    const store = seedStore();
    const res = await handleCreateShopInvoice(
      {
        auth: { uid: 'admin1' },
        data: salePayload({
          items: [{ productId: 'p1', quantity: 1 }],
          discountCents: 10000,
          paymentMethod: null,
        }),
      },
      store,
      NOW,
      new MemoryLog(),
    );
    assert.deepEqual(res, { id: 'inv-1' });
    assert.equal(store.invoices.get('inv-1')?.finalTotalCents, 0);
    assert.equal(store.invoices.get('inv-1')?.paymentMethod, null);
  });

  test('Troca sin llevadas y con reactivación de producto desactivado', async () => {
    const store = seedStore();
    const res = await handleCreateShopInvoice(
      {
        auth: { uid: 'admin1' },
        data: salePayload({
          id: 'inv-troca',
          type: 'exchange',
          items: [],
          returnedItems: [{ productId: 'p_inactive', quantity: 1 }],
          paymentMethod: null,
        }),
      },
      store,
      NOW,
      new MemoryLog(),
    );
    assert.deepEqual(res, { id: 'inv-troca' });
    assert.equal(store.products.get('p_inactive')?.stock, 1);
    assert.equal(store.products.get('p_inactive')?.isActive, true);
    assert.equal(store.products.get('p_inactive')?.hasInvoices, true);
    assert.equal(store.invoices.get('inv-troca')?.finalTotalCents, -8000);
  });

  test('Troca bloquea reactivación si tagCodeNormalized choca con otro activo', async () => {
    const store = seedStore();
    store.products.set(
      'p_conflict',
      product('p_conflict', {
        isActive: true,
        tagCode: 'etq-inact',
        tagCodeNormalized: 'ETQ-INACT',
      }),
    );
    await expectHttpsError(
      handleCreateShopInvoice(
        {
          auth: { uid: 'admin1' },
          data: salePayload({
            id: 'inv-conflict',
            type: 'exchange',
            items: [{ productId: 'p1', quantity: 1 }],
            returnedItems: [{ productId: 'p_inactive', quantity: 1 }],
            paymentMethod: 'cash',
          }),
        },
        store,
        NOW,
        new MemoryLog(),
      ),
      'failed-precondition',
      'duplicate_tag_code',
    );
    assert.equal(store.products.get('p1')?.stock, 5);
    assert.equal(store.products.get('p_inactive')?.isActive, false);
  });

  test('Devolución al proveedor con precio editable en 0 y sin método de pago', async () => {
    const store = seedStore();
    const res = await handleCreateShopInvoice(
      {
        auth: { uid: 'admin1' },
        data: salePayload({
          id: 'inv-dev',
          type: 'supplier_return',
          items: [{ productId: 'p1', quantity: 2, unitPriceCents: 0 }],
          paymentMethod: null,
          supplier: 'Proveedor X',
          notes: 'Defecto',
        }),
      },
      store,
      NOW,
      new MemoryLog(),
    );
    assert.deepEqual(res, { id: 'inv-dev' });
    assert.equal(store.products.get('p1')?.stock, 3);
    assert.equal(store.invoices.get('inv-dev')?.finalTotalCents, 0);
    assert.equal(store.invoices.get('inv-dev')?.supplier, 'Proveedor X');
  });

  test('Rechaza already_exists, insufficient_stock y stock_overflow', async () => {
    const store = seedStore();
    await handleCreateShopInvoice(
      { auth: { uid: 'admin1' }, data: salePayload({ id: 'dup-1' }) },
      store,
      NOW,
      new MemoryLog(),
    );
    await expectHttpsError(
      handleCreateShopInvoice(
        { auth: { uid: 'admin1' }, data: salePayload({ id: 'dup-1' }) },
        store,
        NOW,
        new MemoryLog(),
      ),
      'failed-precondition',
      'already_exists',
    );

    await expectHttpsError(
      handleCreateShopInvoice(
        {
          auth: { uid: 'admin1' },
          data: salePayload({
            id: 'inv-no-stock',
            items: [
              { productId: 'p1', quantity: 1 },
              { productId: 'p2', quantity: 99 },
            ],
          }),
        },
        store,
        NOW,
        new MemoryLog(),
      ),
      'failed-precondition',
      'insufficient_stock',
    );
    assert.equal(store.products.get('p1')?.stock, 3); // sin cambios tras dup-1

    store.products.set('p_full', product('p_full', { stock: 99999 }));
    await expectHttpsError(
      handleCreateShopInvoice(
        {
          auth: { uid: 'admin1' },
          data: salePayload({
            id: 'inv-overflow',
            type: 'exchange',
            items: [],
            returnedItems: [{ productId: 'p_full', quantity: 1 }],
            paymentMethod: null,
          }),
        },
        store,
        NOW,
        new MemoryLog(),
      ),
      'failed-precondition',
      'stock_overflow',
    );
  });
});

describe('anulación de facturas (voidShopInvoice)', () => {
  test('anula Venta, revierte stock y rechaza doble anulación', async () => {
    const store = seedStore();
    await handleCreateShopInvoice(
      { auth: { uid: 'admin1' }, data: salePayload({ id: 'inv-1' }) },
      store,
      NOW,
      new MemoryLog(),
    );
    assert.equal(store.products.get('p1')?.stock, 3);

    const voided = await handleVoidShopInvoice(
      { auth: { uid: 'admin1' }, data: { id: 'inv-1', reason: 'Error de carga' } },
      store,
      NOW,
      new MemoryLog(),
    );
    assert.deepEqual(voided, { id: 'inv-1' });
    assert.equal(store.products.get('p1')?.stock, 5);
    assert.equal(store.invoices.get('inv-1')?.status, 'voided');
    assert.equal(store.invoices.get('inv-1')?.voidReason, 'Error de carga');

    await expectHttpsError(
      handleVoidShopInvoice(
        { auth: { uid: 'admin1' }, data: { id: 'inv-1', reason: null } },
        store,
        NOW,
        new MemoryLog(),
      ),
      'failed-precondition',
      'already_voided',
    );
  });

  test('rechaza not_found e insufficient_stock al anular Troca', async () => {
    const store = seedStore();
    await expectHttpsError(
      handleVoidShopInvoice(
        { auth: { uid: 'admin1' }, data: { id: 'no-existe', reason: null } },
        store,
        NOW,
        new MemoryLog(),
      ),
      'failed-precondition',
      'not_found',
    );

    await handleCreateShopInvoice(
      {
        auth: { uid: 'admin1' },
        data: salePayload({
          id: 'inv-t',
          type: 'exchange',
          items: [{ productId: 'p2', quantity: 1 }],
          returnedItems: [{ productId: 'p1', quantity: 2 }],
          paymentMethod: 'pix',
        }),
      },
      store,
      NOW,
      new MemoryLog(),
    );
    // p1 subió de 5 a 7; bajamos su stock manualmente a 1 para simular venta posterior
    const p1 = store.products.get('p1')!;
    store.products.set('p1', { ...p1, stock: 1 });

    await expectHttpsError(
      handleVoidShopInvoice(
        { auth: { uid: 'admin1' }, data: { id: 'inv-t', reason: null } },
        store,
        NOW,
        new MemoryLog(),
      ),
      'failed-precondition',
      'insufficient_stock',
    );
    assert.equal(store.invoices.get('inv-t')?.status, 'active');
    assert.equal(store.products.get('p2')?.stock, 2);
  });

  test('error inesperado -> internal y se registra en log sin exponer detalles', async () => {
    const store = seedStore();
    store.runTransaction = async () => {
      throw new Error('SECRET_DB_FAILURE');
    };
    const log = new MemoryLog();
    const err = await expectHttpsError(
      handleCreateShopInvoice(
        { auth: { uid: 'admin1' }, data: salePayload() },
        store,
        NOW,
        log,
      ),
      'internal',
    );
    assert.ok(!err.message.includes('SECRET_DB_FAILURE'));
    assert.equal(log.errors.length, 1);
  });
});
