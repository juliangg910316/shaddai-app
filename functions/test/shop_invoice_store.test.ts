// Tests unitarios de shop_invoice_store (spec 018, RF-17, RF-19).
import assert from 'node:assert/strict';
import { describe, test } from 'node:test';

import { productOf } from '../src/shop_invoice_store.ts';

describe('shop_invoice_store.productOf', () => {
  test('cuando falta tagCodeNormalized usa trim().toLowerCase() igual que Dart', () => {
    const product = productOf('p1', {
      name: 'Vestido',
      tagCode: '  ETQ-AbC  ',
      priceCents: 10000,
      size: 'M',
      color: 'Negro',
      stock: 2,
      isActive: true,
    });

    assert.equal(product.tagCode, '  ETQ-AbC  ');
    assert.equal(product.tagCodeNormalized, 'etq-abc');
  });

  test('cuando tagCodeNormalized viene informado lo conserva tal cual', () => {
    const product = productOf('p2', {
      name: 'Blusa',
      tagCode: 'ETQ-02',
      tagCodeNormalized: 'etq-02',
      priceCents: 5000,
      size: 'P',
      color: 'Blanco',
      stock: 1,
    });

    assert.equal(product.tagCodeNormalized, 'etq-02');
  });
});
