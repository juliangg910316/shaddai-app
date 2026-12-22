// Adaptador de las callables de facturas de tienda (spec 018, plan § 7, § 10.7).
import { HttpsError } from 'firebase-functions/v2/https';

import { isValidVoidReason } from './shop_invoice_rules.ts';
import {
  ShopInvoiceError,
  createShopInvoice,
  voidShopInvoice,
} from './shop_invoice_write.ts';
import type {
  CreateShopInvoiceLineInput,
  CreateShopInvoiceRequest,
  ShopInvoiceStore,
  ShopInvoiceType,
  ShopPaymentMethod,
  VoidShopInvoiceRequest,
} from './shop_invoice_write.ts';

export interface ShopInvoiceCall {
  auth?: { uid: string };
  data?: unknown;
}

export interface ShopInvoiceLog {
  error(message: string, details: Record<string, unknown>): void;
}

class InvalidData extends Error {}

type Data = Record<string, unknown>;

function record(value: unknown, keys: string[], optional: string[] = []): Data {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    throw new InvalidData();
  }
  const data = value as Data;
  for (const key of Object.keys(data)) {
    if (!keys.includes(key) && !optional.includes(key)) {
      throw new InvalidData();
    }
  }
  for (const key of keys) {
    if (!(key in data) || data[key] === undefined) {
      throw new InvalidData();
    }
  }
  return data;
}

function text(value: unknown): string {
  if (typeof value !== 'string') throw new InvalidData();
  return value;
}

function nullableText(value: unknown): string | null {
  return value === null ? null : text(value);
}

function integer(value: unknown): number {
  if (typeof value !== 'number' || !Number.isInteger(value)) {
    throw new InvalidData();
  }
  return value;
}

function instant(value: unknown): Date {
  const date = new Date(text(value));
  if (Number.isNaN(date.getTime())) throw new InvalidData();
  return date;
}

function docId(value: unknown): string {
  const id = text(value).trim();
  if (id.length === 0 || id.length > 128 || id.includes('/')) {
    throw new InvalidData();
  }
  return id;
}

function nullableDocId(value: unknown): string | null {
  return value === null ? null : docId(value);
}

function invoiceType(value: unknown): ShopInvoiceType {
  if (value !== 'sale' && value !== 'exchange' && value !== 'supplier_return') {
    throw new InvalidData();
  }
  return value;
}

function paymentMethod(value: unknown): ShopPaymentMethod | null {
  if (value === null) return null;
  if (
    value !== 'pix' &&
    value !== 'cash' &&
    value !== 'debit_card' &&
    value !== 'credit_card'
  ) {
    throw new InvalidData();
  }
  return value;
}

function lineInput(
  value: unknown,
  allowUnitPrice: boolean,
): CreateShopInvoiceLineInput {
  const data = record(
    value,
    ['productId', 'quantity'],
    allowUnitPrice ? ['unitPriceCents'] : [],
  );
  const result: CreateShopInvoiceLineInput = {
    productId: docId(data.productId),
    quantity: integer(data.quantity),
  };
  if (allowUnitPrice && data.unitPriceCents !== undefined) {
    result.unitPriceCents = integer(data.unitPriceCents);
  }
  return result;
}

function lineList(
  value: unknown,
  allowUnitPrice: boolean,
): CreateShopInvoiceLineInput[] {
  if (!Array.isArray(value)) throw new InvalidData();
  return value.map((item) => lineInput(item, allowUnitPrice));
}

function parseCreateRequest(value: unknown): CreateShopInvoiceRequest {
  const data = record(
    value,
    ['id', 'type', 'invoiceDate'],
    [
      'items',
      'returnedItems',
      'discountCents',
      'paymentMethod',
      'clientId',
      'clientName',
      'clientPhone',
      'supplier',
      'notes',
    ],
  );
  const type = invoiceType(data.type);
  return {
    id: docId(data.id),
    type,
    invoiceDate: instant(data.invoiceDate),
    items:
      data.items === undefined
        ? []
        : lineList(data.items, type === 'supplier_return'),
    returnedItems:
      data.returnedItems === undefined ? [] : lineList(data.returnedItems, false),
    discountCents:
      data.discountCents === undefined ? 0 : integer(data.discountCents),
    paymentMethod:
      data.paymentMethod === undefined ? null : paymentMethod(data.paymentMethod),
    clientId:
      data.clientId === undefined ? null : nullableDocId(data.clientId),
    clientName:
      data.clientName === undefined ? null : nullableText(data.clientName),
    clientPhone:
      data.clientPhone === undefined ? null : nullableText(data.clientPhone),
    supplier: data.supplier === undefined ? null : nullableText(data.supplier),
    notes: data.notes === undefined ? null : nullableText(data.notes),
  };
}

function parseVoidRequest(value: unknown): VoidShopInvoiceRequest {
  const data = record(value, ['id'], ['reason']);
  const reason = data.reason === undefined ? null : nullableText(data.reason);
  if (!isValidVoidReason(reason)) {
    throw new InvalidData();
  }
  return {
    id: docId(data.id),
    reason,
  };
}

async function handle<R, T>(
  name: string,
  call: ShopInvoiceCall,
  parse: (data: unknown) => R,
  run: (uid: string, request: R) => Promise<T>,
  log: ShopInvoiceLog,
): Promise<T> {
  const uid = call.auth?.uid;
  if (uid === undefined) {
    throw new HttpsError('unauthenticated', 'unauthenticated');
  }
  let request: R;
  try {
    request = parse(call.data);
  } catch (error) {
    if (error instanceof InvalidData) {
      throw new HttpsError('invalid-argument', 'invalid', { reason: 'invalid' });
    }
    throw error;
  }
  try {
    return await run(uid, request);
  } catch (error) {
    if (error instanceof ShopInvoiceError) {
      throw new HttpsError(error.code, error.reason, {
        reason: error.reason,
        ...error.details,
      });
    }
    log.error(`Error inesperado al ${name} factura de tienda`, {
      uid,
      error: error instanceof Error ? error.message : String(error),
    });
    throw new HttpsError('internal', 'internal');
  }
}

export const handleCreateShopInvoice = (
  call: ShopInvoiceCall,
  store: ShopInvoiceStore,
  now: Date,
  log: ShopInvoiceLog,
): Promise<{ id: string }> =>
  handle(
    'crear',
    call,
    parseCreateRequest,
    (uid, request) => createShopInvoice(store, uid, request, now),
    log,
  );

export const handleVoidShopInvoice = (
  call: ShopInvoiceCall,
  store: ShopInvoiceStore,
  now: Date,
  log: ShopInvoiceLog,
): Promise<{ id: string }> =>
  handle(
    'anular',
    call,
    parseVoidRequest,
    (uid, request) => voidShopInvoice(store, uid, request, now),
    log,
  );
