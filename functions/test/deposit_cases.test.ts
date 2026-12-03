// Los casos compartidos de la seña (spec 014, RNF-4, plan D-4), pasados por
// las funciones del servidor. La app pasa los mismos en
// `test/features/booking/deposit_cases_test.dart`: si los dos dan lo mismo,
// la seña que la app anuncia antes de agendar es la que guarda el servidor.
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { describe, test } from 'node:test';

import { readBookedItems, totalOfBooked } from '../src/booked_catalog.ts';
import {
  depositApplies,
  depositCents,
  editDeposit,
  newDeposit,
  readPaymentSettings,
} from '../src/deposit.ts';
import type { Deposit } from '../src/deposit.ts';

interface Cases {
  totals: { name: string; items: unknown[]; cents: number }[];
  depositCents: { name: string; totalCents: number; percent: number; cents: number }[];
  settings: { name: string; data: unknown; percent: number; pixReady: boolean }[];
  newDeposit: {
    name: string;
    admin: boolean;
    clientRequired: boolean;
    settings: unknown;
    totalCents: number;
    deposit: Deposit | null;
  }[];
  editDeposit: {
    name: string;
    current: Deposit | null;
    newTotalCents: number;
    pixReady: boolean;
    result: { deposit: Deposit; chargeCents: number } | null;
  }[];
}

const cases = JSON.parse(
  readFileSync(new URL('../../test/fixtures/deposit_cases.json', import.meta.url), 'utf8'),
) as Cases;

describe('total de lo reservado (RF-4)', () => {
  for (const c of cases.totals) {
    test(c.name, () => {
      assert.equal(totalOfBooked(readBookedItems({ bookedItems: c.items })), c.cents);
    });
  }
});

describe('depositCents: redondeo al céntimo, mitad hacia arriba', () => {
  for (const c of cases.depositCents) {
    test(c.name, () => {
      assert.equal(depositCents(c.totalCents, c.percent), c.cents);
    });
  }
});

describe('lectura de settings/payment (RF-26 a RF-28)', () => {
  for (const c of cases.settings) {
    test(c.name, () => {
      const settings = readPaymentSettings(c.data);
      assert.equal(settings.depositPercent, c.percent);
      assert.equal(settings.pixReady, c.pixReady);
    });
  }

  test('sin documento (undefined o null): 30 % y sin Pix', () => {
    for (const data of [undefined, null, 'x']) {
      const settings = readPaymentSettings(data);
      assert.equal(settings.depositPercent, 30);
      assert.equal(settings.pixReady, false);
    }
  });
});

describe('seña al reservar (RF-14, RF-15, RF-18, RF-21, RF-28)', () => {
  for (const c of cases.newDeposit) {
    test(c.name, () => {
      const settings = readPaymentSettings(c.settings);
      const input = { admin: c.admin, clientRequired: c.clientRequired, settings };
      assert.deepEqual(newDeposit({ ...input, totalCents: c.totalCents }), c.deposit);
      if (c.deposit !== null) assert.equal(depositApplies(input), true);
    });
  }
});

describe('seña al editar (RF-22 a RF-25)', () => {
  for (const c of cases.editDeposit) {
    test(c.name, () => {
      assert.deepEqual(
        editDeposit({ current: c.current, newTotalCents: c.newTotalCents, pixReady: c.pixReady }),
        c.result,
      );
    });
  }
});
