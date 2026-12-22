// Reglas puras de facturas de tienda (espejo de lib/features/shop/logic/shop_invoice_rules.dart).
// Sintaxis borrable para node --test.

import {
  ShopInvoiceError,
  type CreateShopInvoiceRequest,
  type ShopInvoiceLineRecord,
  type ShopInvoiceProductUpdate,
  type ShopInvoiceRecord,
  type ShopInvoiceType,
  type ShopProductRecord,
} from './shop_invoice_write.ts';

export const SHOP_INVOICE_MAX_LINES = 50;
export const SHOP_MAX_STOCK = 99999;
export const SHOP_MAX_PRICE_CENTS = 99999999;
export const SHOP_MAX_CLIENT_NAME_LENGTH = 120;
export const SHOP_MAX_CLIENT_PHONE_LENGTH = 30;
export const SHOP_MAX_SUPPLIER_LENGTH = 100;
export const SHOP_MAX_NOTES_LENGTH = 500;
export const SHOP_MAX_VOID_REASON_LENGTH = 300;

const SALON_UTC_OFFSET_MS = -3 * 60 * 60 * 1000;

export type ShopExchangeDirection = 'toCollect' | 'even' | 'inClientFavor';

export interface ShopInvoiceLineCalc {
  quantity: number;
  unitPriceCents: number;
}

export interface ShopInvoiceTotals {
  itemsTotalCents: number;
  returnedTotalCents: number;
  grossTotalCents: number;
  discountCents: number;
  finalTotalCents: number;
  requiresPaymentMethod: boolean;
  exchangeDirection: ShopExchangeDirection | null;
}

function salonDayEpochMs(instant: Date): number {
  const wall = new Date(instant.getTime() + SALON_UTC_OFFSET_MS);
  return Date.UTC(wall.getUTCFullYear(), wall.getUTCMonth(), wall.getUTCDate());
}

export function isFutureSalonDay(candidate: Date, now: Date): boolean {
  return salonDayEpochMs(candidate) > salonDayEpochMs(now);
}

export function resolveInvoiceDate(chosenDay: Date, now: Date): Date {
  const dayMs = salonDayEpochMs(chosenDay);
  const todayMs = salonDayEpochMs(now);
  if (dayMs === todayMs) return new Date(now.getTime());
  return new Date(dayMs - SALON_UTC_OFFSET_MS);
}

export function computeShopInvoiceTotals(input: {
  type: ShopInvoiceType;
  items: ShopInvoiceLineCalc[];
  returnedItems?: ShopInvoiceLineCalc[];
  discountCents?: number;
}): ShopInvoiceTotals {
  const returned = input.returnedItems ?? [];
  const rawDiscount = input.discountCents ?? 0;

  let itemsTotalCents = 0;
  for (const line of input.items) {
    itemsTotalCents += line.quantity * line.unitPriceCents;
  }

  let returnedTotalCents = 0;
  if (input.type === 'exchange') {
    for (const line of returned) {
      returnedTotalCents += line.quantity * line.unitPriceCents;
    }
  }

  const grossTotalCents =
    input.type === 'exchange' ? itemsTotalCents - returnedTotalCents : itemsTotalCents;

  const discountCents =
    input.type === 'exchange' && grossTotalCents <= 0 ? 0 : rawDiscount;

  const finalTotalCents = grossTotalCents - discountCents;
  const requiresPaymentMethod = input.type !== 'supplier_return' && finalTotalCents > 0;

  let exchangeDirection: ShopExchangeDirection | null = null;
  if (input.type === 'exchange') {
    if (finalTotalCents > 0) exchangeDirection = 'toCollect';
    else if (finalTotalCents === 0) exchangeDirection = 'even';
    else exchangeDirection = 'inClientFavor';
  }

  return {
    itemsTotalCents,
    returnedTotalCents,
    grossTotalCents,
    discountCents,
    finalTotalCents,
    requiresPaymentMethod,
    exchangeDirection,
  };
}

export function isValidVoidReason(reason: string | null): boolean {
  if (reason === null) return true;
  return reason.trim().length <= SHOP_MAX_VOID_REASON_LENGTH;
}

function normalizeOptional(raw: string | null): string | null {
  if (raw === null) return null;
  const trimmed = raw.trim();
  return trimmed.length === 0 ? null : trimmed;
}

export type InvoiceCreationEvaluation =
  | {
      ok: true;
      invoice: ShopInvoiceRecord;
      productUpdates: Map<string, ShopInvoiceProductUpdate>;
    }
  | {
      ok: false;
      error: ShopInvoiceError;
    };

export function evaluateInvoiceCreation(
  request: CreateShopInvoiceRequest,
  productsById: Map<string, ShopProductRecord>,
  duplicateTagProductIds: Set<string>,
  now: Date,
): InvoiceCreationEvaluation {
  const id = request.id.trim();
  if (id.length === 0 || id.length > 128 || id.includes('/')) {
    return { ok: false, error: new ShopInvoiceError('invalid', 'invalid-argument') };
  }
  if (isFutureSalonDay(request.invoiceDate, now)) {
    return { ok: false, error: new ShopInvoiceError('invalid', 'invalid-argument') };
  }
  if (!Number.isInteger(request.discountCents) || request.discountCents < 0) {
    return { ok: false, error: new ShopInvoiceError('invalid', 'invalid-argument') };
  }
  if (request.type === 'exchange') {
    if (request.returnedItems.length === 0) {
      return { ok: false, error: new ShopInvoiceError('invalid', 'invalid-argument') };
    }
  } else {
    if (request.items.length === 0 || request.returnedItems.length > 0) {
      return { ok: false, error: new ShopInvoiceError('invalid', 'invalid-argument') };
    }
  }
  if (request.items.length + request.returnedItems.length > SHOP_INVOICE_MAX_LINES) {
    return { ok: false, error: new ShopInvoiceError('invalid', 'invalid-argument') };
  }

  const clientName = normalizeOptional(request.clientName);
  const clientPhone = normalizeOptional(request.clientPhone);
  const supplier = normalizeOptional(request.supplier);
  const notes = normalizeOptional(request.notes);

  if (
    (clientName !== null && clientName.length > SHOP_MAX_CLIENT_NAME_LENGTH) ||
    (clientPhone !== null && clientPhone.length > SHOP_MAX_CLIENT_PHONE_LENGTH) ||
    (supplier !== null && supplier.length > SHOP_MAX_SUPPLIER_LENGTH) ||
    (notes !== null && notes.length > SHOP_MAX_NOTES_LENGTH)
  ) {
    return { ok: false, error: new ShopInvoiceError('invalid', 'invalid-argument') };
  }
  if (request.type === 'supplier_return' && request.paymentMethod !== null) {
    return { ok: false, error: new ShopInvoiceError('invalid', 'invalid-argument') };
  }

  const productUpdates = new Map<string, ShopInvoiceProductUpdate>();
  const returnedSnapshots: ShopInvoiceLineRecord[] = [];
  const returnedCalcs: ShopInvoiceLineCalc[] = [];
  const returnedIds = new Set<string>();

  for (const line of request.returnedItems) {
    if (!Number.isInteger(line.quantity) || line.quantity < 1 || returnedIds.has(line.productId)) {
      return { ok: false, error: new ShopInvoiceError('invalid', 'invalid-argument') };
    }
    returnedIds.add(line.productId);
    const product = productsById.get(line.productId);
    if (!product) {
      return {
        ok: false,
        error: new ShopInvoiceError('product_not_found', 'failed-precondition', {
          productId: line.productId,
        }),
      };
    }
    const newStock = product.stock + line.quantity;
    if (newStock > SHOP_MAX_STOCK) {
      return {
        ok: false,
        error: new ShopInvoiceError('stock_overflow', 'failed-precondition', {
          productId: product.id,
          productName: product.name,
          tagCode: product.tagCode,
          availableStock: product.stock,
        }),
      };
    }
    if (!product.isActive && duplicateTagProductIds.has(product.id)) {
      return {
        ok: false,
        error: new ShopInvoiceError('duplicate_tag_code', 'failed-precondition', {
          productId: product.id,
          productName: product.name,
          tagCode: product.tagCode,
        }),
      };
    }
    productUpdates.set(product.id, {
      stock: newStock,
      hasInvoices: true,
      ...(product.isActive ? {} : { isActive: true }),
      updatedAt: now,
    });
    returnedSnapshots.push({
      productId: product.id,
      name: product.name,
      tagCode: product.tagCode,
      size: product.size,
      color: product.color,
      quantity: line.quantity,
      unitPriceCents: product.priceCents,
      lineTotalCents: line.quantity * product.priceCents,
    });
    returnedCalcs.push({
      quantity: line.quantity,
      unitPriceCents: product.priceCents,
    });
  }

  const itemSnapshots: ShopInvoiceLineRecord[] = [];
  const itemCalcs: ShopInvoiceLineCalc[] = [];
  const itemIds = new Set<string>();

  for (const line of request.items) {
    if (
      !Number.isInteger(line.quantity) ||
      line.quantity < 1 ||
      itemIds.has(line.productId) ||
      returnedIds.has(line.productId)
    ) {
      return { ok: false, error: new ShopInvoiceError('invalid', 'invalid-argument') };
    }
    itemIds.add(line.productId);
    const product = productsById.get(line.productId);
    if (!product) {
      return {
        ok: false,
        error: new ShopInvoiceError('product_not_found', 'failed-precondition', {
          productId: line.productId,
        }),
      };
    }
    if (!product.isActive) {
      return {
        ok: false,
        error: new ShopInvoiceError('product_inactive', 'failed-precondition', {
          productId: product.id,
          productName: product.name,
          tagCode: product.tagCode,
        }),
      };
    }
    if (product.stock < line.quantity) {
      return {
        ok: false,
        error: new ShopInvoiceError('insufficient_stock', 'failed-precondition', {
          productId: product.id,
          productName: product.name,
          tagCode: product.tagCode,
          availableStock: product.stock,
        }),
      };
    }

    let unitPriceCents: number;
    if (request.type === 'supplier_return') {
      if (
        line.unitPriceCents === undefined ||
        !Number.isInteger(line.unitPriceCents) ||
        line.unitPriceCents < 0 ||
        line.unitPriceCents > SHOP_MAX_PRICE_CENTS
      ) {
        return { ok: false, error: new ShopInvoiceError('invalid', 'invalid-argument') };
      }
      unitPriceCents = line.unitPriceCents;
    } else {
      unitPriceCents = product.priceCents;
    }

    productUpdates.set(product.id, {
      stock: product.stock - line.quantity,
      hasInvoices: true,
      updatedAt: now,
    });
    itemSnapshots.push({
      productId: product.id,
      name: product.name,
      tagCode: product.tagCode,
      size: product.size,
      color: product.color,
      quantity: line.quantity,
      unitPriceCents,
      lineTotalCents: line.quantity * unitPriceCents,
    });
    itemCalcs.push({
      quantity: line.quantity,
      unitPriceCents,
    });
  }

  const preTotals = computeShopInvoiceTotals({
    type: request.type,
    items: itemCalcs,
    returnedItems: returnedCalcs,
  });

  if (request.type === 'exchange' && preTotals.grossTotalCents <= 0) {
    if (request.discountCents > 0) {
      return { ok: false, error: new ShopInvoiceError('invalid', 'invalid-argument') };
    }
  } else if (request.discountCents > Math.max(0, preTotals.grossTotalCents)) {
    return { ok: false, error: new ShopInvoiceError('invalid', 'invalid-argument') };
  }

  const totals = computeShopInvoiceTotals({
    type: request.type,
    items: itemCalcs,
    returnedItems: returnedCalcs,
    discountCents: request.discountCents,
  });

  if (totals.requiresPaymentMethod && request.paymentMethod === null) {
    return { ok: false, error: new ShopInvoiceError('invalid', 'invalid-argument') };
  }

  const invoice: ShopInvoiceRecord = {
    id,
    type: request.type,
    status: 'active',
    invoiceDate: new Date(request.invoiceDate.getTime()),
    items: itemSnapshots,
    returnedItems: returnedSnapshots,
    itemsTotalCents: totals.itemsTotalCents,
    returnedTotalCents: totals.returnedTotalCents,
    grossTotalCents: totals.grossTotalCents,
    discountCents: totals.discountCents,
    finalTotalCents: totals.finalTotalCents,
    paymentMethod: totals.requiresPaymentMethod ? request.paymentMethod : null,
    clientId: request.type === 'supplier_return' ? null : normalizeOptional(request.clientId),
    clientName: request.type === 'supplier_return' ? null : clientName,
    clientPhone: request.type === 'supplier_return' ? null : clientPhone,
    supplier: request.type === 'supplier_return' ? supplier : null,
    notes,
    createdAt: new Date(now.getTime()),
    voidedAt: null,
    voidReason: null,
  };

  return { ok: true, invoice, productUpdates };
}

export type InvoiceVoidEvaluation =
  | {
      ok: true;
      productUpdates: Map<string, number>;
      voidedAt: Date;
      voidReason: string | null;
    }
  | {
      ok: false;
      error: ShopInvoiceError;
    };

export function evaluateInvoiceVoid(
  invoice: ShopInvoiceRecord,
  productsById: Map<string, ShopProductRecord>,
  reason: string | null,
  now: Date,
): InvoiceVoidEvaluation {
  if (!isValidVoidReason(reason)) {
    return { ok: false, error: new ShopInvoiceError('invalid', 'invalid-argument') };
  }
  if (invoice.status === 'voided') {
    return { ok: false, error: new ShopInvoiceError('already_voided', 'failed-precondition') };
  }

  const productUpdates = new Map<string, number>();

  for (const line of invoice.items) {
    const product = productsById.get(line.productId);
    if (!product) {
      return {
        ok: false,
        error: new ShopInvoiceError('product_not_found', 'failed-precondition', {
          productId: line.productId,
          productName: line.name,
          tagCode: line.tagCode,
        }),
      };
    }
    const newStock = product.stock + line.quantity;
    if (newStock > SHOP_MAX_STOCK) {
      return {
        ok: false,
        error: new ShopInvoiceError('stock_overflow', 'failed-precondition', {
          productId: product.id,
          productName: product.name,
          tagCode: product.tagCode,
          availableStock: product.stock,
        }),
      };
    }
    productUpdates.set(product.id, newStock);
  }

  for (const line of invoice.returnedItems) {
    const product = productsById.get(line.productId);
    if (!product) {
      return {
        ok: false,
        error: new ShopInvoiceError('product_not_found', 'failed-precondition', {
          productId: line.productId,
          productName: line.name,
          tagCode: line.tagCode,
        }),
      };
    }
    const newStock = product.stock - line.quantity;
    if (newStock < 0) {
      return {
        ok: false,
        error: new ShopInvoiceError('insufficient_stock', 'failed-precondition', {
          productId: product.id,
          productName: product.name,
          tagCode: product.tagCode,
          availableStock: product.stock,
        }),
      };
    }
    productUpdates.set(product.id, newStock);
  }

  return {
    ok: true,
    productUpdates,
    voidedAt: new Date(now.getTime()),
    voidReason: normalizeOptional(reason),
  };
}
