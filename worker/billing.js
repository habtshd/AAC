// Shared pricing for clinic and personal (independent caregiver) plans.
//
// Standard price: 1200 Birr per month (per caregiver seat for a clinic, per
// account for an independent caregiver). It is only a default: the app owner
// can change it in the admin portal and the server setting always wins.
//
// Yearly plan: 10 months are charged for 12 ("2 months free"), 12,000 Birr at
// the standard price (-16.7% vs 14,400 for twelve monthly payments).
// Why 10: a round, easy-to-explain number; it rewards commitment; and because
// every payment is a manual receipt that the owner verifies by hand, one yearly
// payment replaces twelve monthly ones for both sides.
//
// No payment is ever taken here. Every payment is a receipt reference that the
// app owner verifies and confirms.

export const STANDARD_MONTHLY_BIRR = 1200;
export const YEARLY_MONTHS_CHARGED = 10;
export const CYCLES = { monthly: 30, yearly: 365 };

export const PERSONAL_PRICE_KEY = 'personal_price_birr';
export const SEAT_PRICE_KEY = 'clinic_seat_price_birr';
export const YEARLY_MONTHS_KEY = 'yearly_months_charged';
export const METHODS_KEY = 'payment_methods';
export const PAY_INSTRUCTIONS_KEY = 'clinic_payment_instructions';

// Instructions stay empty: the owner fills in real account numbers. Nothing
// here is an invented account.
export const DEFAULT_METHODS = [
  { id: 'telebirr', label: 'Telebirr', enabled: true, instructions: '' },
  { id: 'cbe_birr', label: 'CBE Birr', enabled: true, instructions: '' },
  { id: 'cbe_transfer', label: 'Commercial Bank of Ethiopia transfer', enabled: true, instructions: '' },
  { id: 'awash', label: 'Awash Bank transfer', enabled: true, instructions: '' },
  { id: 'dashen', label: 'Dashen Bank transfer', enabled: true, instructions: '' },
  { id: 'abyssinia', label: 'Bank of Abyssinia transfer', enabled: true, instructions: '' },
  { id: 'cash', label: 'Cash deposit / in person', enabled: true, instructions: '' },
];

export function normalizeCycle(v, fallback = 'monthly') {
  const c = String(v ?? '').toLowerCase();
  return c in CYCLES ? c : fallback;
}

export function cycleDays(cycle) {
  return CYCLES[normalizeCycle(cycle)];
}

/** Amount for ONE unit (seat or account) for a billing cycle. */
export function unitAmount(monthly, cycle, yearlyMonths = YEARLY_MONTHS_CHARGED) {
  return normalizeCycle(cycle) === 'yearly' ? monthly * yearlyMonths : monthly;
}

export function parseMethods(raw) {
  let list;
  try {
    list = JSON.parse(raw);
  } catch (_) {
    list = null;
  }
  if (!Array.isArray(list)) return DEFAULT_METHODS.map((m) => ({ ...m }));
  return list.map(cleanMethod).filter(Boolean);
}

export function cleanMethod(m) {
  if (!m || typeof m !== 'object') return null;
  const id = String(m.id ?? '').toLowerCase().replace(/[^a-z0-9_]/g, '').slice(0, 30);
  const label = String(m.label ?? '').trim().slice(0, 60);
  if (!id || !label) return null;
  return {
    id,
    label,
    enabled: m.enabled !== false,
    instructions: String(m.instructions ?? '').trim().slice(0, 400),
  };
}

function posInt(v) {
  const x = Number.parseInt(String(v ?? ''), 10);
  return Number.isFinite(x) && x > 0 ? x : null;
}

/** All pricing settings in one read. `q(text, params)` runs SQL. */
export async function loadPricing(env, q) {
  const keys = [PERSONAL_PRICE_KEY, SEAT_PRICE_KEY, YEARLY_MONTHS_KEY, METHODS_KEY, PAY_INSTRUCTIONS_KEY];
  const res = await q(
    'SELECT key, value FROM aac_app_settings WHERE key IN ($1, $2, $3, $4, $5);',
    keys,
  );
  const map = Object.fromEntries((res.rows || []).map((r) => [r.key, r.value]));
  const seat = posInt(map[SEAT_PRICE_KEY] ?? env.CLINIC_SEAT_PRICE_BIRR) ?? STANDARD_MONTHLY_BIRR;
  const personal = posInt(map[PERSONAL_PRICE_KEY]) ?? STANDARD_MONTHLY_BIRR;
  const months = posInt(map[YEARLY_MONTHS_KEY]) ?? YEARLY_MONTHS_CHARGED;
  return {
    seat_price_birr: seat,
    personal_price_birr: personal,
    yearly_months_charged: Math.min(12, months),
    methods: map[METHODS_KEY] ? parseMethods(map[METHODS_KEY]) : parseMethods(null),
    payment_instructions: map[PAY_INSTRUCTIONS_KEY] ?? String(env.CLINIC_PAYMENT_INSTRUCTIONS ?? ''),
  };
}

/** Price table for one unit price: monthly, yearly and what yearly saves. */
export function priceTable(monthly, yearlyMonths) {
  const yearly = monthly * yearlyMonths;
  const list = monthly * 12;
  return {
    monthly_birr: monthly,
    yearly_birr: yearly,
    yearly_list_birr: list,
    yearly_saving_birr: list - yearly,
    yearly_saving_percent: list ? Math.round(((list - yearly) / list) * 1000) / 10 : 0,
    yearly_months_free: 12 - yearlyMonths,
  };
}

export function enabledMethods(pricing) {
  return pricing.methods.filter((m) => m.enabled);
}

export function findMethod(pricing, id) {
  const key = String(id ?? '').toLowerCase();
  return enabledMethods(pricing).find((m) => m.id === key) || null;
}

/** Owner settings update (shared by clinic and personal settings routes). */
export function parseOwnerSettings(body) {
  const out = {};
  const intIn = (v, min, max, msg) => {
    const x = Number(v);
    if (!Number.isInteger(x) || x < min || x > max) throw new Error(msg);
    return x;
  };
  if (body.seat_price_birr !== undefined) {
    out[SEAT_PRICE_KEY] = String(intIn(body.seat_price_birr, 1, 1000000, 'Seat price must be a whole number of birr (1 or more).'));
  }
  if (body.personal_price_birr !== undefined) {
    out[PERSONAL_PRICE_KEY] = String(intIn(body.personal_price_birr, 1, 1000000, 'Personal price must be a whole number of birr (1 or more).'));
  }
  if (body.yearly_months_charged !== undefined) {
    out[YEARLY_MONTHS_KEY] = String(intIn(body.yearly_months_charged, 1, 12, 'Yearly plan charges between 1 and 12 months.'));
  }
  if (body.payment_instructions !== undefined) {
    out[PAY_INSTRUCTIONS_KEY] = String(body.payment_instructions ?? '').trim().slice(0, 600);
  }
  if (body.payment_methods !== undefined) {
    if (!Array.isArray(body.payment_methods) || body.payment_methods.length > 20) {
      throw new Error('payment_methods must be a list of up to 20 methods.');
    }
    const list = body.payment_methods.map(cleanMethod).filter(Boolean);
    if (new Set(list.map((m) => m.id)).size !== list.length) throw new Error('Payment method ids must be unique.');
    out[METHODS_KEY] = JSON.stringify(list);
  }
  return out;
}

export async function saveSettings(q, map) {
  for (const [key, value] of Object.entries(map)) {
    await q(
      `INSERT INTO aac_app_settings (key, value, updated_at) VALUES ($1, $2, $3)
       ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = EXCLUDED.updated_at;`,
      [key, value, Date.now()],
    );
  }
}

export function pricingPublic(p) {
  return {
    currency: 'ETB',
    standard_monthly_birr: STANDARD_MONTHLY_BIRR,
    yearly_months_charged: p.yearly_months_charged,
    personal: priceTable(p.personal_price_birr, p.yearly_months_charged),
    clinic_seat: priceTable(p.seat_price_birr, p.yearly_months_charged),
    methods: enabledMethods(p),
    payment_instructions: p.payment_instructions,
  };
}

// Receipt photos are private payment records, so they live in the database and
// only an app Admin can read them back (never in the public media bucket).
export const RECEIPT_TABLE_SQL = `CREATE TABLE IF NOT EXISTS aac_payment_receipts (
  kind TEXT NOT NULL,
  payment_id BIGINT NOT NULL,
  image TEXT NOT NULL,
  created_at BIGINT NOT NULL,
  PRIMARY KEY (kind, payment_id)
);`;

const MAX_RECEIPT_CHARS = 2000000; // about 1.4 MB of picture

/** The optional photo sent with a reference: a data URL, or null when absent. */
export function parseReceiptImage(value) {
  if (value === undefined || value === null || value === '') return null;
  const s = String(value);
  if (s.length > MAX_RECEIPT_CHARS) throw new Error('The receipt picture is too large. Choose a smaller one.');
  if (!/^data:image\/(jpeg|png|webp);base64,[A-Za-z0-9+/]+={0,2}$/.test(s)) {
    throw new Error('The receipt must be a JPG, PNG or WEBP picture.');
  }
  return s;
}

/** `kind` is 'user' or 'org': the two payment tables number separately. */
export async function saveReceipt(q, kind, paymentId, image) {
  await q(
    `INSERT INTO aac_payment_receipts (kind, payment_id, image, created_at) VALUES ($1, $2, $3, $4)
     ON CONFLICT (kind, payment_id) DO UPDATE SET image = EXCLUDED.image, created_at = EXCLUDED.created_at;`,
    [kind, paymentId, image, Date.now()],
  );
}

/**
 * Optional call to the Python QR/image receipt verifier service.
 * Never throws: returns null when RECEIPT_VERIFIER_URL is not configured or unreachable.
 */
export async function verifyReceiptWithPython(env, { image, expectedReference, expectedAmountBirr }) {
  const baseUrl = String(env.RECEIPT_VERIFIER_URL || '').trim().replace(/\/+$/, '');
  if (!baseUrl || !image) return null;
  try {
    const headers = { 'Content-Type': 'application/json' };
    if (env.RECEIPT_VERIFIER_SECRET) {
      headers.Authorization = `Bearer ${env.RECEIPT_VERIFIER_SECRET}`;
    }
    const resp = await fetch(`${baseUrl}/verify`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        receipt_image: image,
        expected_reference: expectedReference || null,
        expected_amount_birr: expectedAmountBirr ?? null,
      }),
      signal: AbortSignal.timeout(12000),
    });
    if (!resp.ok) return null;
    return await resp.json();
  } catch {
    return null;
  }
}
