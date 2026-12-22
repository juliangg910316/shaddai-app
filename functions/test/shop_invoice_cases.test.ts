import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, test } from 'node:test';

import {
  computeShopInvoiceTotals,
  evaluateInvoiceCreation,
  evaluateInvoiceVoid,
  isFutureSalonDay,
  resolveInvoiceDate,
} from '../src/shop_invoice_rules.ts';
import type {
  ShopInvoiceRecord,
  ShopInvoiceType,
  ShopPaymentMethod,
  ShopProductRecord,
} from '../src/shop_invoice_write.ts';

interface FixtureProduct {
  id: string;
  name: string;
  tagCode: string;
  priceCents: number;
  costCents: number | null;
  size: string;
  color: string;
  stock: number;
  isActive: boolean;
}

const fixture = JSON.parse(
  readFileSync(
    new URL('../../test/fixtures/shop_invoice_cases.json', import.meta.url),
    'utf8',
  ),
) as {
  totals: Array<{
    name: string;
    type: ShopInvoiceType;
    items: Array<{ quantity: number; unitPriceCents: number }>;
    returnedItems: Array<{ quantity: number; unitPriceCents: number }>;
    discountCents: number;
    expected: {
      itemsTotalCents: number;
      returnedTotalCents: number;
      grossTotalCents: number;
      discountCents: number;
      finalTotalCents: number;
      requiresPaymentMethod: boolean;
      exchangeDirection: string | null;
    };
  }>;
  dates: Array<{
    name: string;
    candidate: string;
    now: string;
    isFuture: boolean;
    resolved: string | null;
  }>;
  create: Array<{
    name: string;
    now: string;
    products: FixtureProduct[];
    request: {
      id: string;
      type: ShopInvoiceType;
      invoiceDate: string;
      items?: Array<{ productId: string; quantity: number; unitPriceCents?: number }>;
      itemsCount?: number;
      returnedItems: Array<{ productId: string; quantity: number }>;
      discountCents: number;
      paymentMethod: ShopPaymentMethod | null;
      clientId: string | null;
      clientName: string | null;
      clientPhone: string | null;
      supplier: string | null;
      notes: string | null;
    };
    verdict: string;
    expectedStocks?: Record<string, number>;
    expectedReactivated?: string[];
    expectedFinalCents?: number;
    errorProductId?: string;
  }>;
  void: Array<{
    name: string;
    now: string;
    products: FixtureProduct[];
    invoice: {
      id: string;
      type: ShopInvoiceType;
      status: 'active' | 'voided';
      items: Array<{ productId: string; quantity: number; unitPriceCents: number }>;
      returnedItems: Array<{ productId: string; quantity: number; unitPriceCents: number }>;
    };
    reason: string | null;
    verdict: string;
    expectedStocks?: Record<string, number>;
    errorProductId?: string;
  }>;
};

function toProductRecord(raw: FixtureProduct): ShopProductRecord {
  return {
    id: raw.id,
    name: raw.name,
    tagCode: raw.tagCode,
    tagCodeNormalized: raw.tagCode.trim().toLowerCase(),
    priceCents: raw.priceCents,
    costCents: raw.costCents,
    size: raw.size,
    color: raw.color,
    stock: raw.stock,
    supplier: null,
    isActive: raw.isActive,
    hasInvoices: false,
  };
}

describe('totales compartidos (TypeScript)', () => {
  for (const c of fixture.totals) {
    test(c.name, () => {
      const totals = computeShopInvoiceTotals({
        type: c.type,
        items: c.items,
        returnedItems: c.returnedItems,
        discountCents: c.discountCents,
      });
      assert.deepEqual(totals, c.expected);
    });
  }
});

describe('fechas compartidas (TypeScript)', () => {
  for (const c of fixture.dates) {
    test(c.name, () => {
      const candidate = new Date(c.candidate);
      const now = new Date(c.now);
      const isFuture = isFutureSalonDay(candidate, now);
      assert.equal(isFuture, c.isFuture);
      if (!isFuture) {
        assert.equal(resolveInvoiceDate(candidate, now).toISOString(), c.resolved);
      }
    });
  }
});

describe('creacion atomica compartida (TypeScript)', () => {
  for (const c of fixture.create) {
    test(c.name, () => {
      const now = new Date(c.now);
      const products = new Map<string, ShopProductRecord>();
      for (const p of c.products) {
        products.set(p.id, toProductRecord(p));
      }

      const duplicateTagProductIds = new Set<string>();
      for (const p of products.values()) {
        if (p.isActive) continue;
        for (const other of products.values()) {
          if (
            other.isActive &&
            other.id !== p.id &&
            other.tagCodeNormalized === p.tagCodeNormalized
          ) {
            duplicateTagProductIds.add(p.id);
          }
        }
      }

      const items =
        c.request.itemsCount !== undefined
          ? Array.from({ length: c.request.itemsCount }, (_, i) => ({
              productId: `p${i}`,
              quantity: 1,
            }))
          : (c.request.items ?? []);

      const evaluation = evaluateInvoiceCreation(
        {
          id: c.request.id,
          type: c.request.type,
          invoiceDate: new Date(c.request.invoiceDate),
          items,
          returnedItems: c.request.returnedItems,
          discountCents: c.request.discountCents,
          paymentMethod: c.request.paymentMethod,
          clientId: c.request.clientId,
          clientName: c.request.clientName,
          clientPhone: c.request.clientPhone,
          supplier: c.request.supplier,
          notes: c.request.notes,
        },
        products,
        duplicateTagProductIds,
        now,
      );

      if (c.verdict === 'ok') {
        assert.equal(evaluation.ok, true);
        if (!evaluation.ok) return;
        for (const [id, stock] of Object.entries(c.expectedStocks ?? {})) {
          assert.equal(evaluation.productUpdates.get(id)?.stock, stock);
        }
        for (const id of c.expectedReactivated ?? []) {
          assert.equal(evaluation.productUpdates.get(id)?.isActive, true);
        }
        assert.equal(evaluation.invoice.finalTotalCents, c.expectedFinalCents);
      } else {
        assert.equal(evaluation.ok, false);
        if (evaluation.ok) return;
        assert.equal(evaluation.error.reason, c.verdict);
        if (c.errorProductId !== undefined) {
          assert.equal(evaluation.error.details.productId, c.errorProductId);
        }
      }
    });
  }
});

describe('anulacion atomica compartida (TypeScript)', () => {
  for (const c of fixture.void) {
    test(c.name, () => {
      const now = new Date(c.now);
      const products = new Map<string, ShopProductRecord>();
      for (const p of c.products) {
        products.set(p.id, toProductRecord(p));
      }

      const invoice: ShopInvoiceRecord = {
        id: c.invoice.id,
        type: c.invoice.type,
        status: c.invoice.status,
        invoiceDate: now,
        items: c.invoice.items.map((l) => ({
          productId: l.productId,
          name: 'Prod',
          tagCode: 'ETQ',
          size: 'M',
          color: 'Azul',
          quantity: l.quantity,
          unitPriceCents: l.unitPriceCents,
          lineTotalCents: l.quantity * l.unitPriceCents,
        })),
        returnedItems: c.invoice.returnedItems.map((l) => ({
          productId: l.productId,
          name: 'Prod',
          tagCode: 'ETQ',
          size: 'M',
          color: 'Azul',
          quantity: l.quantity,
          unitPriceCents: l.unitPriceCents,
          lineTotalCents: l.quantity * l.unitPriceCents,
        })),
        itemsTotalCents: 0,
        returnedTotalCents: 0,
        grossTotalCents: 0,
        discountCents: 0,
        finalTotalCents: 0,
        paymentMethod: null,
        clientId: null,
        clientName: null,
        clientPhone: null,
        supplier: null,
        notes: null,
        createdAt: now,
        voidedAt: null,
        voidReason: null,
      };

      const evaluation = evaluateInvoiceVoid(invoice, products, c.reason, now);
      if (c.verdict === 'ok') {
        assert.equal(evaluation.ok, true);
        if (!evaluation.ok) return;
        for (const [id, stock] of Object.entries(c.expectedStocks ?? {})) {
          assert.equal(evaluation.productUpdates.get(id), stock);
        }
      } else {
        assert.equal(evaluation.ok, false);
        if (evaluation.ok) return;
        assert.equal(evaluation.error.reason, c.verdict);
        if (c.errorProductId !== undefined) {
          assert.equal(evaluation.error.details.productId, c.errorProductId);
        }
      }
    });
  }
});
