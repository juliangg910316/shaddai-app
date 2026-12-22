// Almacén Firestore Admin SDK para facturas de tienda (spec 018, plan § 4, D-1).
// Serializa escrituras mediante el candado `locks/shop` dentro de cada
// transacción y ejecuta la query de `tagCodeNormalized` activo dentro de la
// misma transacción.
import { Timestamp } from 'firebase-admin/firestore';
import type { DocumentData, Firestore, Transaction } from 'firebase-admin/firestore';

import type {
  ShopInvoiceLineRecord,
  ShopInvoiceProductUpdate,
  ShopInvoiceRecord,
  ShopInvoiceStatus,
  ShopInvoiceStore,
  ShopInvoiceTransaction,
  ShopInvoiceType,
  ShopInvoiceVoidUpdate,
  ShopPaymentMethod,
  ShopProductRecord,
  ShopUserProfile,
} from './shop_invoice_write.ts';

const textOr = (value: unknown, fallback: string): string =>
  typeof value === 'string' ? value : fallback;

const textOrNull = (value: unknown): string | null =>
  typeof value === 'string' ? value : null;

const intOr = (value: unknown, fallback: number): number =>
  typeof value === 'number' && Number.isFinite(value)
    ? Math.trunc(value)
    : fallback;

const intOrNull = (value: unknown): number | null =>
  typeof value === 'number' && Number.isFinite(value)
    ? Math.trunc(value)
    : null;

const dateOf = (value: unknown): Date =>
  value instanceof Timestamp ? value.toDate() : new Date(0);

const optionalDateOf = (value: unknown): Date | null =>
  value instanceof Timestamp ? value.toDate() : null;

function userOf(uid: string, data: DocumentData): ShopUserProfile {
  return {
    uid,
    role: textOr(data.role, 'cliente'),
    displayName: textOrNull(data.displayName),
    phoneNumber: textOrNull(data.phoneNumber),
  };
}

export function productOf(id: string, data: DocumentData): ShopProductRecord {
  const tagCode = textOr(data.tagCode, '');
  const normalized = textOr(
    data.tagCodeNormalized,
    tagCode.trim().toLowerCase(),
  );
  return {
    id,
    name: textOr(data.name, ''),
    tagCode,
    tagCodeNormalized: normalized,
    priceCents: intOr(data.priceCents, 0),
    costCents: intOrNull(data.costCents),
    size: textOr(data.size, ''),
    color: textOr(data.color, ''),
    stock: intOr(data.stock, 0),
    supplier: textOrNull(data.supplier),
    isActive: data.isActive !== false,
    hasInvoices: data.hasInvoices === true,
  };
}

function lineOf(raw: unknown): ShopInvoiceLineRecord {
  const data = (
    typeof raw === 'object' && raw !== null ? raw : {}
  ) as DocumentData;
  return {
    productId: textOr(data.productId, ''),
    name: textOr(data.name, ''),
    tagCode: textOr(data.tagCode, ''),
    size: textOr(data.size, ''),
    color: textOr(data.color, ''),
    quantity: intOr(data.quantity, 0),
    unitPriceCents: intOr(data.unitPriceCents, 0),
    lineTotalCents: intOr(data.lineTotalCents, 0),
  };
}

function linesOf(raw: unknown): ShopInvoiceLineRecord[] {
  return Array.isArray(raw) ? raw.map(lineOf) : [];
}

function invoiceOf(id: string, data: DocumentData): ShopInvoiceRecord {
  return {
    id,
    type: textOr(data.type, 'sale') as ShopInvoiceType,
    status: textOr(data.status, 'active') as ShopInvoiceStatus,
    invoiceDate: dateOf(data.invoiceDate),
    items: linesOf(data.items),
    returnedItems: linesOf(data.returnedItems),
    itemsTotalCents: intOr(data.itemsTotalCents, 0),
    returnedTotalCents: intOr(data.returnedTotalCents, 0),
    grossTotalCents: intOr(data.grossTotalCents, 0),
    discountCents: intOr(data.discountCents, 0),
    finalTotalCents: intOr(data.finalTotalCents, 0),
    paymentMethod: textOrNull(data.paymentMethod) as ShopPaymentMethod | null,
    clientId: textOrNull(data.clientId),
    clientName: textOrNull(data.clientName),
    clientPhone: textOrNull(data.clientPhone),
    supplier: textOrNull(data.supplier),
    notes: textOrNull(data.notes),
    createdAt: dateOf(data.createdAt),
    voidedAt: optionalDateOf(data.voidedAt),
    voidReason: textOrNull(data.voidReason),
  };
}

class FirestoreShopInvoiceTransaction implements ShopInvoiceTransaction {
  private readonly db: Firestore;
  private readonly tx: Transaction;

  constructor(db: Firestore, tx: Transaction) {
    this.db = db;
    this.tx = tx;
  }

  private get lock() {
    return this.db.collection('locks').doc('shop');
  }

  async readLock() {
    await this.tx.get(this.lock);
  }

  writeLock(now: Date) {
    this.tx.set(this.lock, { updatedAt: Timestamp.fromDate(now) });
  }

  async user(uid: string) {
    const doc = await this.tx.get(this.db.collection('users').doc(uid));
    const data = doc.data();
    return data === undefined ? null : userOf(uid, data);
  }

  async product(id: string) {
    const doc = await this.tx.get(this.db.collection('shopProducts').doc(id));
    const data = doc.data();
    return data === undefined ? null : productOf(id, data);
  }

  async hasActiveTagCode(tagCodeNormalized: string, excludeId: string) {
    const query = await this.tx.get(
      this.db
        .collection('shopProducts')
        .where('isActive', '==', true)
        .where('tagCodeNormalized', '==', tagCodeNormalized),
    );
    return query.docs.some((doc) => doc.id !== excludeId);
  }

  async invoice(id: string) {
    const doc = await this.tx.get(this.db.collection('shopInvoices').doc(id));
    const data = doc.data();
    return data === undefined ? null : invoiceOf(id, data);
  }

  updateProduct(id: string, update: ShopInvoiceProductUpdate) {
    const fields: DocumentData = {
      stock: update.stock,
      hasInvoices: update.hasInvoices,
      updatedAt: Timestamp.fromDate(update.updatedAt),
    };
    if (update.isActive !== undefined) {
      fields.isActive = update.isActive;
    }
    this.tx.update(this.db.collection('shopProducts').doc(id), fields);
  }

  createInvoice(invoice: ShopInvoiceRecord) {
    this.tx.create(this.db.collection('shopInvoices').doc(invoice.id), {
      type: invoice.type,
      status: invoice.status,
      invoiceDate: Timestamp.fromDate(invoice.invoiceDate),
      items: invoice.items.map((line) => ({ ...line })),
      returnedItems: invoice.returnedItems.map((line) => ({ ...line })),
      itemsTotalCents: invoice.itemsTotalCents,
      returnedTotalCents: invoice.returnedTotalCents,
      grossTotalCents: invoice.grossTotalCents,
      discountCents: invoice.discountCents,
      finalTotalCents: invoice.finalTotalCents,
      paymentMethod: invoice.paymentMethod,
      clientId: invoice.clientId,
      clientName: invoice.clientName,
      clientPhone: invoice.clientPhone,
      supplier: invoice.supplier,
      notes: invoice.notes,
      createdAt: Timestamp.fromDate(invoice.createdAt),
      voidedAt:
        invoice.voidedAt === null ? null : Timestamp.fromDate(invoice.voidedAt),
      voidReason: invoice.voidReason,
    });
  }

  voidInvoice(id: string, update: ShopInvoiceVoidUpdate) {
    this.tx.update(this.db.collection('shopInvoices').doc(id), {
      status: update.status,
      voidedAt: Timestamp.fromDate(update.voidedAt),
      voidReason: update.voidReason,
    });
  }
}

export function shopInvoiceStore(db: Firestore): ShopInvoiceStore {
  return {
    runTransaction: (fn) =>
      db.runTransaction((tx) =>
        fn(new FirestoreShopInvoiceTransaction(db, tx)),
      ),
  };
}
