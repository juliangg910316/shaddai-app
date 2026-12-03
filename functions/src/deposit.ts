// La seña al reservar y al editar (spec 014, RF-14, RF-15, RF-18 a RF-25,
// RF-28; RNF-4; plan § 3.2, D-4, D-8).
//
// Traducción de `lib/features/booking/logic/deposit.dart` y de
// `PaymentSettingsModel.fromMap` de la app: las dos pasan los casos de
// `test/fixtures/deposit_cases.json`. Sin Firebase.

/** La seña guardada en el turno (`appointments/{id}.deposit`). */
export interface Deposit {
  percent: number;
  cents: number;
  dueCents: number;
}

export type PixKeyType = 'cnpj' | 'cpf' | 'phone' | 'email' | 'random';

/** Lo que importa de `settings/payment`. */
export interface PaymentSettings {
  depositPercent: number;
  pixReady: boolean;
}

/** El porcentaje sin documento o con uno inválido. */
export const DEFAULT_DEPOSIT_PERCENT = 30;

const PIX_KEY_TYPES: readonly string[] = ['cnpj', 'cpf', 'phone', 'email', 'random'];

type Data = Record<string, unknown>;

const isRecord = (value: unknown): value is Data =>
  typeof value === 'object' && value !== null && !Array.isArray(value);

const filled = (value: unknown): boolean =>
  typeof value === 'string' && value.trim().length > 0;

/**
 * `settings/payment` con lectura tolerante: un porcentaje que no es un
 * entero de 0 a 100 vale 30; `pixReady` exige tipo conocido, clave, nombre y
 * ciudad no vacíos (RF-28).
 */
export function readPaymentSettings(data: unknown): PaymentSettings {
  const doc = isRecord(data) ? data : {};
  const percent = doc.depositPercent;
  return {
    depositPercent:
      typeof percent === 'number' && Number.isInteger(percent) && percent >= 0 && percent <= 100
        ? percent
        : DEFAULT_DEPOSIT_PERCENT,
    pixReady:
      typeof doc.pixKeyType === 'string' &&
      PIX_KEY_TYPES.includes(doc.pixKeyType) &&
      filled(doc.pixKey) &&
      filled(doc.pixName) &&
      filled(doc.pixCity),
  };
}

/** El [percent] % de [totalCents], redondeado al céntimo (mitad hacia arriba). */
export const depositCents = (totalCents: number, percent: number): number =>
  Math.floor((totalCents * percent + 50) / 100);

export interface DepositInput {
  admin: boolean;
  clientRequired: boolean;
  settings: PaymentSettings;
}

/**
 * Si se pide seña al reservar: no la admin (RF-21), la clienta la tiene
 * activada (RF-15), el porcentaje es mayor que 0 (RF-15) y están los datos
 * de Pix (RF-28).
 */
export const depositApplies = ({ admin, clientRequired, settings }: DepositInput): boolean =>
  !admin && clientRequired && settings.depositPercent > 0 && settings.pixReady;

/** La seña de un turno nuevo (RF-14, RF-18): `null` si no aplica o sale 0. */
export function newDeposit(input: DepositInput & { totalCents: number }): Deposit | null {
  if (!depositApplies(input)) return null;
  const cents = depositCents(input.totalCents, input.settings.depositPercent);
  if (cents <= 0) return null;
  return { percent: input.settings.depositPercent, cents, dueCents: cents };
}

/** La seña guardada tras una edición y lo que se pide al guardar. */
export interface DepositChange {
  deposit: Deposit;
  chargeCents: number;
}

/**
 * La seña de un turno editado: sin seña, `null` (RF-25); con el porcentaje
 * guardado (RF-24), si sube y están los datos de Pix, pide solo la
 * diferencia (RF-22); si no, queda como estaba y no pide nada (RF-23, D-8).
 */
export function editDeposit(input: {
  current: Deposit | null;
  newTotalCents: number;
  pixReady: boolean;
}): DepositChange | null {
  const { current } = input;
  if (current === null) return null;
  const cents = depositCents(input.newTotalCents, current.percent);
  if (!input.pixReady || cents <= current.cents) {
    return { deposit: current, chargeCents: 0 };
  }
  const due = cents - current.cents;
  return { deposit: { percent: current.percent, cents, dueCents: due }, chargeCents: due };
}

const isWhole = (value: unknown): value is number =>
  typeof value === 'number' && Number.isInteger(value);

/**
 * La seña guardada en un turno, como la lee la app (`DepositModel.fromMap`):
 * `null` si no es un mapa con los tres enteros ≥ 0 y el porcentaje ≤ 100.
 */
export function readDeposit(value: unknown): Deposit | null {
  if (!isRecord(value)) return null;
  const { percent, cents, dueCents } = value;
  if (!isWhole(percent) || !isWhole(cents) || !isWhole(dueCents)) return null;
  if (percent < 0 || percent > 100 || cents < 0 || dueCents < 0) return null;
  return { percent, cents, dueCents };
}
