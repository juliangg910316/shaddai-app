// Almacén en memoria de facturas de tienda para tests (spec 018, plan § 10.7).
// Imita las transacciones con candado `locks/shop` de Firestore.
import type {
  ShopInvoiceProductUpdate,
  ShopInvoiceRecord,
  ShopInvoiceStore,
  ShopInvoiceTransaction,
  ShopInvoiceVoidUpdate,
  ShopProductRecord,
  ShopUserProfile,
} from '../src/shop_invoice_write.ts';

export class MemoryShopInvoiceStore implements ShopInvoiceStore {
  users = new Map<string, ShopUserProfile>();
  products = new Map<string, ShopProductRecord>();
  invoices = new Map<string, ShopInvoiceRecord>();
  lockVersion = 0;
  lockUpdatedAt: Date | null = null;
  retries = 0;

  async runTransaction<T>(
    fn: (tx: ShopInvoiceTransaction) => Promise<T>,
  ): Promise<T> {
    for (;;) {
      const tx = new MemoryShopInvoiceTransaction(this);
      const result = await fn(tx);
      await new Promise((resolve) => setImmediate(resolve));
      if (tx.lockRead !== this.lockVersion) {
        this.retries++;
        continue;
      }
      tx.apply();
      return result;
    }
  }
}

class MemoryShopInvoiceTransaction implements ShopInvoiceTransaction {
  lockRead: number | null = null;
  private readonly writes: (() => void)[] = [];
  private readonly store: MemoryShopInvoiceStore;

  constructor(store: MemoryShopInvoiceStore) {
    this.store = store;
  }

  private async tick() {
    await new Promise((resolve) => setImmediate(resolve));
  }

  async readLock() {
    await this.tick();
    this.lockRead = this.store.lockVersion;
  }

  writeLock(now: Date) {
    this.writes.push(() => {
      this.store.lockVersion++;
      this.store.lockUpdatedAt = now;
    });
  }

  async user(uid: string) {
    await this.tick();
    const found = this.store.users.get(uid);
    return found ? { ...found } : null;
  }

  async product(id: string) {
    await this.tick();
    const found = this.store.products.get(id);
    return found ? { ...found } : null;
  }

  async hasActiveTagCode(tagCodeNormalized: string, excludeId: string) {
    await this.tick();
    for (const product of this.store.products.values()) {
      if (
        product.isActive &&
        product.id !== excludeId &&
        product.tagCodeNormalized === tagCodeNormalized
      ) {
        return true;
      }
    }
    return false;
  }

  async invoice(id: string) {
    await this.tick();
    const found = this.store.invoices.get(id);
    return found
      ? {
          ...found,
          items: found.items.map((l) => ({ ...l })),
          returnedItems: found.returnedItems.map((l) => ({ ...l })),
        }
      : null;
  }

  updateProduct(id: string, update: ShopInvoiceProductUpdate) {
    this.writes.push(() => {
      const current = this.store.products.get(id);
      if (!current) return;
      this.store.products.set(id, {
        ...current,
        stock: update.stock,
        hasInvoices: update.hasInvoices,
        isActive:
          update.isActive !== undefined ? update.isActive : current.isActive,
      });
    });
  }

  createInvoice(invoice: ShopInvoiceRecord) {
    this.writes.push(() => {
      this.store.invoices.set(invoice.id, {
        ...invoice,
        items: invoice.items.map((l) => ({ ...l })),
        returnedItems: invoice.returnedItems.map((l) => ({ ...l })),
      });
    });
  }

  voidInvoice(id: string, update: ShopInvoiceVoidUpdate) {
    this.writes.push(() => {
      const current = this.store.invoices.get(id);
      if (!current) return;
      this.store.invoices.set(id, {
        ...current,
        status: update.status,
        voidedAt: update.voidedAt,
        voidReason: update.voidReason,
      });
    });
  }

  apply() {
    for (const write of this.writes) {
      write();
    }
  }
}
