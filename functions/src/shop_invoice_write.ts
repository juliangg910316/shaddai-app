// Contratos de escritura de facturas de tienda (spec 018, plan § 4, § 7, § 10.7).
// En T1 define tipos, ShopInvoiceStore y funciones placeholder; en T3 se
// implementan createShopInvoice y voidShopInvoice sobre las reglas puras.

import {
  evaluateInvoiceCreation,
  evaluateInvoiceVoid,
} from './shop_invoice_rules.ts';

export type ShopInvoiceType = 'sale' | 'exchange' | 'supplier_return';
export type ShopInvoiceStatus = 'active' | 'voided';
export type ShopPaymentMethod = 'pix' | 'cash' | 'debit_card' | 'credit_card';

export type ShopInvoiceReason =
  | 'not_allowed'
  | 'invalid'
  | 'already_exists'
  | 'product_not_found'
  | 'product_inactive'
  | 'insufficient_stock'
  | 'stock_overflow'
  | 'duplicate_tag_code'
  | 'not_found'
  | 'already_voided';

export class ShopInvoiceError extends Error {
  readonly reason: ShopInvoiceReason;
  readonly code: 'failed-precondition' | 'permission-denied' | 'invalid-argument';
  readonly details: Record<string, unknown>;

  constructor(
    reason: ShopInvoiceReason,
    code: 'failed-precondition' | 'permission-denied' | 'invalid-argument' = 'failed-precondition',
    details: Record<string, unknown> = {},
  ) {
    super(reason);
    this.name = 'ShopInvoiceError';
    this.reason = reason;
    this.code = code;
    this.details = details;
  }
}

export interface ShopUserProfile {
  uid: string;
  role: string;
  displayName?: string | null;
  phoneNumber?: string | null;
}

export interface ShopProductRecord {
  id: string;
  name: string;
  tagCode: string;
  tagCodeNormalized: string;
  priceCents: number;
  costCents: number | null;
  size: string;
  color: string;
  stock: number;
  supplier: string | null;
  isActive: boolean;
  hasInvoices: boolean;
}

export interface ShopInvoiceLineRecord {
  productId: string;
  name: string;
  tagCode: string;
  size: string;
  color: string;
  quantity: number;
  unitPriceCents: number;
  lineTotalCents: number;
}

export interface ShopInvoiceRecord {
  id: string;
  type: ShopInvoiceType;
  status: ShopInvoiceStatus;
  invoiceDate: Date;
  items: ShopInvoiceLineRecord[];
  returnedItems: ShopInvoiceLineRecord[];
  itemsTotalCents: number;
  returnedTotalCents: number;
  grossTotalCents: number;
  discountCents: number;
  finalTotalCents: number;
  paymentMethod: ShopPaymentMethod | null;
  clientId: string | null;
  clientName: string | null;
  clientPhone: string | null;
  supplier: string | null;
  notes: string | null;
  createdAt: Date;
  voidedAt: Date | null;
  voidReason: string | null;
}

export interface CreateShopInvoiceLineInput {
  productId: string;
  quantity: number;
  unitPriceCents?: number;
}

export interface CreateShopInvoiceRequest {
  id: string;
  type: ShopInvoiceType;
  invoiceDate: Date;
  items: CreateShopInvoiceLineInput[];
  returnedItems: CreateShopInvoiceLineInput[];
  discountCents: number;
  paymentMethod: ShopPaymentMethod | null;
  clientId: string | null;
  clientName: string | null;
  clientPhone: string | null;
  supplier: string | null;
  notes: string | null;
}

export interface VoidShopInvoiceRequest {
  id: string;
  reason: string | null;
}

export interface ShopInvoiceProductUpdate {
  stock: number;
  hasInvoices: true;
  isActive?: boolean;
  updatedAt: Date;
}

export interface ShopInvoiceVoidUpdate {
  status: 'voided';
  voidedAt: Date;
  voidReason: string | null;
}

export interface ShopInvoiceTransaction {
  readLock(): Promise<void>;
  writeLock(now: Date): void;
  user(uid: string): Promise<ShopUserProfile | null>;
  product(id: string): Promise<ShopProductRecord | null>;
  hasActiveTagCode(
    tagCodeNormalized: string,
    excludeId: string,
  ): Promise<boolean>;
  invoice(id: string): Promise<ShopInvoiceRecord | null>;
  updateProduct(id: string, update: ShopInvoiceProductUpdate): void;
  createInvoice(invoice: ShopInvoiceRecord): void;
  voidInvoice(id: string, update: ShopInvoiceVoidUpdate): void;
}

export interface ShopInvoiceStore {
  runTransaction<T>(fn: (tx: ShopInvoiceTransaction) => Promise<T>): Promise<T>;
}

/** Crea una factura de tienda de forma atómica (spec 018, RF-17 a RF-19). */
export async function createShopInvoice(
  store: ShopInvoiceStore,
  uid: string,
  request: CreateShopInvoiceRequest,
  now: Date,
): Promise<{ id: string }> {
  return store.runTransaction(async (tx) => {
    await tx.readLock();

    const caller = await tx.user(uid);
    if (!caller || caller.role !== 'admin') {
      throw new ShopInvoiceError('not_allowed', 'permission-denied');
    }

    const trimmedId = request.id.trim();
    if (trimmedId.length === 0 || trimmedId.length > 128 || trimmedId.includes('/')) {
      throw new ShopInvoiceError('invalid', 'invalid-argument');
    }

    const existing = await tx.invoice(trimmedId);
    if (existing !== null) {
      throw new ShopInvoiceError('already_exists', 'failed-precondition');
    }

    let effectiveClientId =
      request.clientId === null ? null : request.clientId.trim() || null;
    let effectiveClientName = request.clientName;
    let effectiveClientPhone = request.clientPhone;

    if (request.type !== 'supplier_return' && effectiveClientId !== null) {
      const client = await tx.user(effectiveClientId);
      if (!client) {
        throw new ShopInvoiceError('invalid', 'invalid-argument');
      }
      const profileName = client.displayName?.trim() ?? '';
      const profilePhone = client.phoneNumber?.trim() ?? '';
      if (profileName.length > 0) {
        effectiveClientName = profileName;
      }
      if (profilePhone.length > 0) {
        effectiveClientPhone = profilePhone;
      }
    } else if (request.type === 'supplier_return') {
      effectiveClientId = null;
    }

    const productIds = new Set<string>();
    for (const line of request.returnedItems) {
      productIds.add(line.productId);
    }
    for (const line of request.items) {
      productIds.add(line.productId);
    }

    const productsById = new Map<string, ShopProductRecord>();
    for (const productId of productIds) {
      const product = await tx.product(productId);
      if (product !== null) {
        productsById.set(productId, product);
      }
    }

    const duplicateTagProductIds = new Set<string>();
    if (request.type === 'exchange') {
      for (const line of request.returnedItems) {
        const product = productsById.get(line.productId);
        if (product && !product.isActive) {
          const conflict = await tx.hasActiveTagCode(
            product.tagCodeNormalized,
            product.id,
          );
          if (conflict) {
            duplicateTagProductIds.add(product.id);
          }
        }
      }
    }

    const evaluation = evaluateInvoiceCreation(
      {
        ...request,
        id: trimmedId,
        clientId: effectiveClientId,
        clientName: effectiveClientName,
        clientPhone: effectiveClientPhone,
      },
      productsById,
      duplicateTagProductIds,
      now,
    );

    if (!evaluation.ok) {
      throw evaluation.error;
    }

    tx.writeLock(now);
    for (const [productId, update] of evaluation.productUpdates) {
      tx.updateProduct(productId, update);
    }
    tx.createInvoice(evaluation.invoice);

    return { id: evaluation.invoice.id };
  });
}

/** Anula una factura de tienda de forma atómica (spec 018, RF-23, RF-24). */
export async function voidShopInvoice(
  store: ShopInvoiceStore,
  uid: string,
  request: VoidShopInvoiceRequest,
  now: Date,
): Promise<{ id: string }> {
  return store.runTransaction(async (tx) => {
    await tx.readLock();

    const caller = await tx.user(uid);
    if (!caller || caller.role !== 'admin') {
      throw new ShopInvoiceError('not_allowed', 'permission-denied');
    }

    const trimmedId = request.id.trim();
    if (trimmedId.length === 0 || trimmedId.length > 128 || trimmedId.includes('/')) {
      throw new ShopInvoiceError('invalid', 'invalid-argument');
    }

    const invoice = await tx.invoice(trimmedId);
    if (!invoice) {
      throw new ShopInvoiceError('not_found', 'failed-precondition');
    }
    if (invoice.status === 'voided') {
      throw new ShopInvoiceError('already_voided', 'failed-precondition');
    }

    const productIds = new Set<string>();
    for (const line of invoice.items) {
      productIds.add(line.productId);
    }
    for (const line of invoice.returnedItems) {
      productIds.add(line.productId);
    }

    const productsById = new Map<string, ShopProductRecord>();
    for (const productId of productIds) {
      const product = await tx.product(productId);
      if (product !== null) {
        productsById.set(productId, product);
      }
    }

    const evaluation = evaluateInvoiceVoid(
      invoice,
      productsById,
      request.reason,
      now,
    );

    if (!evaluation.ok) {
      throw evaluation.error;
    }

    tx.writeLock(now);
    for (const [productId, stock] of evaluation.productUpdates) {
      tx.updateProduct(productId, {
        stock,
        hasInvoices: true,
        updatedAt: now,
      });
    }
    tx.voidInvoice(invoice.id, {
      status: 'voided',
      voidedAt: evaluation.voidedAt,
      voidReason: evaluation.voidReason,
    });

    return { id: invoice.id };
  });
}
