// Clinical Organization API: organizations that buy caregiver seats, manage
// caregivers through one-time access codes, and pay monthly.
//
//   /api/org/*              public (plans, register, login, caregiver activation)
//                           and signed-in org routes
//   /api/org/admin/*        Clinical Admin only, always scoped to the org stored
//                           on the caller's account row
//   /api/admin/orgs*        the app owner's Admin portal (payment verification,
//                           seat price)
//
// Security model
//   * The organization id, role and seat counts are NEVER read from the client:
//     every org query uses the org_id on the authenticated account row.
//   * Invitation codes are stored as HMAC-SHA256 hashes (lookup) plus an
//     AES-GCM sealed copy (so the admin can view/copy an UNUSED code). The sealed
//     copy is deleted the moment a code is used or revoked.
//   * Seats are fixed rows. A code can only be claimed with a single atomic
//     UPDATE ... WHERE status = 'pending', so two concurrent activations can
//     never exceed capacity or reuse a code.
//   * Payments are never trusted from the app. A clinic submits a receipt
//     reference; only an app Admin can confirm it. Confirmation (payment,
//     org status and billing date) is one atomic statement.

import { runSchema } from './schema.js';
import {
  cycleDays,
  findMethod,
  loadPricing,
  normalizeCycle,
  parseOwnerSettings,
  pricingPublic,
  saveSettings,
  unitAmount,
  parseReceiptImage,
  RECEIPT_TABLE_SQL,
  saveReceipt,
  verifyReceiptWithPython,
} from './billing.js';

const DAY_MS = 86400000;
export const BILLING_DAYS = 30;
export const GRACE_DAYS = 7;
export const MIN_SEATS = 1;
export const MAX_SEATS = 500;
const MIN_PASSWORD = 8;
const MAX_PASSWORD = 64;
const RESET_TTL_MS = 48 * 3600 * 1000;
const ACCESS_STATUSES = ['active', 'past_due'];

const enc = new TextEncoder();
const dec = new TextDecoder();

const EMAIL_RE = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;
const USERNAME_RE = /^[A-Za-z0-9._-]{3,30}$/;
// 32 symbols (no 0/1/I/O) so `byte & 31` has no modulo bias.
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';

// ----------------------------------------------------------------- helpers

export function generateCode(prefix = 'CLN') {
  const bytes = crypto.getRandomValues(new Uint8Array(12));
  const chars = [...bytes].map((b) => CODE_ALPHABET[b & 31]);
  return `${prefix}-${chars.slice(0, 4).join('')}-${chars.slice(4, 8).join('')}-${chars.slice(8, 12).join('')}`;
}

/** Upper-cases, strips separators and the CLN-/RST- prefix. */
export function normalizeCode(raw) {
  const s = String(raw ?? '').toUpperCase().replace(/[^A-Z0-9]/g, '');
  return s.length === 15 && (s.startsWith('CLN') || s.startsWith('RST')) ? s.slice(3) : s;
}

function toHex(bytes) {
  return [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function b64(bytes) {
  let s = '';
  for (const b of new Uint8Array(bytes)) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function unb64(str) {
  const pad = str.length % 4 === 0 ? '' : '='.repeat(4 - (str.length % 4));
  const bin = atob(str.replace(/-/g, '+').replace(/_/g, '/') + pad);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

async function codeHash(env, code) {
  const key = await crypto.subtle.importKey('raw', enc.encode(env.AUTH_SECRET), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  return toHex(await crypto.subtle.sign('HMAC', key, enc.encode(`org-invite:${normalizeCode(code)}`)));
}

async function sealKey(env) {
  const digest = await crypto.subtle.digest('SHA-256', enc.encode(`${env.AUTH_SECRET}:org-invite-seal`));
  return crypto.subtle.importKey('raw', digest, 'AES-GCM', false, ['encrypt', 'decrypt']);
}

async function sealCode(env, code) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const ct = await crypto.subtle.encrypt({ name: 'AES-GCM', iv }, await sealKey(env), enc.encode(code));
  return `${b64(iv)}.${b64(ct)}`;
}

async function openCode(env, sealed) {
  try {
    const [iv, ct] = String(sealed || '').split('.');
    if (!iv || !ct) return null;
    const pt = await crypto.subtle.decrypt({ name: 'AES-GCM', iv: unb64(iv) }, await sealKey(env), unb64(ct));
    return dec.decode(pt);
  } catch (_) {
    return null;
  }
}

/** Status after applying the billing calendar (active -> past_due -> expired). */
export function effectiveStatus(org, now = Date.now()) {
  const stored = org.status;
  if (stored !== 'active' && stored !== 'past_due') return stored;
  const due = Number(org.next_billing_at || 0);
  if (!due || now <= due) return 'active';
  if (org.cancel_at_period_end === true || org.cancel_at_period_end === 't') return 'cancelled';
  return now > due + GRACE_DAYS * DAY_MS ? 'expired' : 'past_due';
}

export const orgHasAccess = (status) => ACCESS_STATUSES.includes(status);

function n(v) {
  return v == null ? 0 : Number(v);
}

function nOrNull(v) {
  return v == null ? null : Number(v);
}

function cleanText(v, max) {
  return String(v ?? '').replace(/\s+/g, ' ').trim().slice(0, max);
}

function friendlyConflict(err) {
  const t = String(err?.message ?? err);
  if (t.includes('aac_accounts_username_uq')) return 'That username is already taken.';
  if (t.includes('aac_accounts_org_email_uq')) return 'That email is already used by another account.';
  if (t.includes('aac_orgs_email_uq')) return 'An organization with this email is already registered.';
  if (t.includes('aac_org_payments_ref_uq')) return 'This receipt reference has already been used.';
  if (t.includes('aac_org_payments_open_uq')) return 'Finish or cancel your open payment first.';
  return null;
}

// ------------------------------------------------------------------ schema

let _orgSchemaReady = false;

export async function ensureOrgSchema(env, sql) {
  if (_orgSchemaReady) return;
  const statements = [];
  const run = (text) => statements.push(text);
  run('ALTER TABLE aac_accounts ALTER COLUMN phone DROP NOT NULL;');
  run('ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS username TEXT;');
  run('ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS email TEXT;');
  run('ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS org_id TEXT;');
  run(`CREATE TABLE IF NOT EXISTS aac_app_settings (
    key TEXT PRIMARY KEY, value TEXT NOT NULL, updated_at BIGINT NOT NULL);`);
  run(`CREATE TABLE IF NOT EXISTS aac_orgs (
    id TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    email TEXT NOT NULL,
    phone TEXT NOT NULL,
    address TEXT NOT NULL DEFAULT '',
    status TEXT NOT NULL DEFAULT 'pending_payment',
    seats INT NOT NULL CHECK (seats BETWEEN ${MIN_SEATS} AND ${MAX_SEATS}),
    price_per_seat_birr INT NOT NULL DEFAULT 0,
    created_at BIGINT NOT NULL,
    subscription_started_at BIGINT,
    next_billing_at BIGINT,
    cancel_at_period_end BOOLEAN NOT NULL DEFAULT false,
    admin_account_id TEXT
  );`);
  run("ALTER TABLE aac_orgs ADD COLUMN IF NOT EXISTS billing_cycle TEXT NOT NULL DEFAULT 'monthly';");
  run('CREATE UNIQUE INDEX IF NOT EXISTS aac_orgs_email_uq ON aac_orgs (lower(email));');
  run(`DO $$ BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'aac_accounts_org_fk') THEN
      ALTER TABLE aac_accounts ADD CONSTRAINT aac_accounts_org_fk
        FOREIGN KEY (org_id) REFERENCES aac_orgs(id);
    END IF;
  END $$;`);
  run('CREATE UNIQUE INDEX IF NOT EXISTS aac_accounts_username_uq ON aac_accounts (lower(username)) WHERE username IS NOT NULL;');
  run('CREATE UNIQUE INDEX IF NOT EXISTS aac_accounts_org_email_uq ON aac_accounts (lower(email)) WHERE email IS NOT NULL;');
  run('CREATE INDEX IF NOT EXISTS aac_accounts_org_idx ON aac_accounts (org_id);');
  run(`CREATE TABLE IF NOT EXISTS aac_org_seats (
    id BIGSERIAL PRIMARY KEY,
    org_id TEXT NOT NULL REFERENCES aac_orgs(id) ON DELETE CASCADE,
    seat_no INT NOT NULL,
    status TEXT NOT NULL DEFAULT 'available',
    code_hash TEXT,
    code_cipher TEXT,
    label TEXT NOT NULL DEFAULT '',
    issued_at BIGINT,
    activated_at BIGINT,
    UNIQUE (org_id, seat_no)
  );`);
  run('CREATE UNIQUE INDEX IF NOT EXISTS aac_org_seats_code_uq ON aac_org_seats (code_hash) WHERE code_hash IS NOT NULL;');
  run(`CREATE TABLE IF NOT EXISTS aac_org_members (
    id BIGSERIAL PRIMARY KEY,
    org_id TEXT NOT NULL REFERENCES aac_orgs(id) ON DELETE CASCADE,
    account_id TEXT NOT NULL REFERENCES aac_accounts(id) ON DELETE CASCADE,
    seat_id BIGINT REFERENCES aac_org_seats(id) ON DELETE SET NULL,
    full_name TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'active',
    joined_at BIGINT NOT NULL,
    removed_at BIGINT,
    reset_hash TEXT,
    reset_cipher TEXT,
    reset_expires BIGINT
  );`);
  run('CREATE UNIQUE INDEX IF NOT EXISTS aac_org_members_account_uq ON aac_org_members (account_id);');
  run('CREATE INDEX IF NOT EXISTS aac_org_members_org_idx ON aac_org_members (org_id, status);');
  run(`CREATE TABLE IF NOT EXISTS aac_org_payments (
    id BIGSERIAL PRIMARY KEY,
    org_id TEXT NOT NULL REFERENCES aac_orgs(id) ON DELETE CASCADE,
    kind TEXT NOT NULL,
    seats INT NOT NULL,
    seats_delta INT NOT NULL DEFAULT 0,
    price_per_seat_birr INT NOT NULL,
    amount_birr INT NOT NULL,
    reference TEXT NOT NULL DEFAULT '',
    status TEXT NOT NULL DEFAULT 'awaiting_payment',
    created_at BIGINT NOT NULL,
    submitted_at BIGINT,
    decided_at BIGINT,
    decided_by TEXT,
    note TEXT NOT NULL DEFAULT '',
    period_start BIGINT,
    period_end BIGINT
  );`);
  run("ALTER TABLE aac_org_payments ADD COLUMN IF NOT EXISTS cycle TEXT NOT NULL DEFAULT 'monthly';");
  run("ALTER TABLE aac_org_payments ADD COLUMN IF NOT EXISTS method TEXT NOT NULL DEFAULT '';");
  run('ALTER TABLE aac_org_payments ADD COLUMN IF NOT EXISTS period_days INT NOT NULL DEFAULT 30;');
  run(`CREATE UNIQUE INDEX IF NOT EXISTS aac_org_payments_open_uq ON aac_org_payments (org_id)
    WHERE status IN ('awaiting_payment', 'submitted');`);
  run(`CREATE UNIQUE INDEX IF NOT EXISTS aac_org_payments_ref_uq ON aac_org_payments (lower(reference))
    WHERE reference <> '' AND status IN ('submitted', 'confirmed');`);
  run(RECEIPT_TABLE_SQL);
  run(`CREATE TABLE IF NOT EXISTS aac_org_sub_history (
    id BIGSERIAL PRIMARY KEY,
    org_id TEXT NOT NULL REFERENCES aac_orgs(id) ON DELETE CASCADE,
    at BIGINT NOT NULL,
    event TEXT NOT NULL,
    seats INT NOT NULL,
    status TEXT NOT NULL,
    amount_birr INT NOT NULL DEFAULT 0,
    detail TEXT NOT NULL DEFAULT ''
  );`);
  run('CREATE INDEX IF NOT EXISTS aac_org_sub_history_idx ON aac_org_sub_history (org_id, id DESC);');
  run(`CREATE TABLE IF NOT EXISTS aac_org_log (
    id BIGSERIAL PRIMARY KEY,
    org_id TEXT NOT NULL REFERENCES aac_orgs(id) ON DELETE CASCADE,
    at BIGINT NOT NULL,
    actor_id TEXT NOT NULL DEFAULT '',
    actor_name TEXT NOT NULL DEFAULT '',
    action TEXT NOT NULL,
    target TEXT NOT NULL DEFAULT '',
    detail TEXT NOT NULL DEFAULT ''
  );`);
  run('CREATE INDEX IF NOT EXISTS aac_org_log_idx ON aac_org_log (org_id, id DESC);');
  run(`CREATE TABLE IF NOT EXISTS aac_org_attempts (
    id BIGSERIAL PRIMARY KEY, key TEXT NOT NULL, at BIGINT NOT NULL);`);
  run('CREATE INDEX IF NOT EXISTS aac_org_attempts_idx ON aac_org_attempts (key, at);');
  await runSchema(env, sql, statements);
  _orgSchemaReady = true;
}

// ----------------------------------------------------------------- queries

const getSettings = (env, q) => loadPricing(env, q);

async function loadOrg(q, orgId) {
  const res = await q('SELECT * FROM aac_orgs WHERE id = $1;', [orgId]);
  return (res.rows || [])[0] || null;
}

async function recordHistory(q, orgId, event, org, amount = 0, detail = '') {
  await q(
    'INSERT INTO aac_org_sub_history (org_id, at, event, seats, status, amount_birr, detail) VALUES ($1, $2, $3, $4, $5, $6, $7);',
    [orgId, Date.now(), event, n(org.seats), org.status, amount, String(detail).slice(0, 300)],
  );
}

/** Loads an org and persists lazy billing transitions (past_due / expired). */
async function loadOrgSynced(q, orgId) {
  const org = await loadOrg(q, orgId);
  if (!org) return null;
  const eff = effectiveStatus(org);
  if (eff !== org.status) {
    const upd = await q('UPDATE aac_orgs SET status = $2 WHERE id = $1 AND status = $3 RETURNING *;', [orgId, eff, org.status]);
    const next = (upd.rows || [])[0];
    if (next) {
      await recordHistory(q, orgId, `became_${eff}`, next, 0, `Billing date passed (${org.status} -> ${eff})`);
      return next;
    }
    return (await loadOrg(q, orgId)) || org;
  }
  return org;
}

async function logOrg(q, orgId, actor, action, target = '', detail = '') {
  try {
    await q(
      'INSERT INTO aac_org_log (org_id, at, actor_id, actor_name, action, target, detail) VALUES ($1, $2, $3, $4, $5, $6, $7);',
      [orgId, Date.now(), actor?.id || '', cleanText(actor?.display_name || actor?.name, 60), action, target, String(detail).slice(0, 300)],
    );
  } catch (_) {
    // Logging must never break a request.
  }
}

function orgSummary(o, yearlyMonths) {
  const now = Date.now();
  const status = effectiveStatus(o, now);
  const due = nOrNull(o.next_billing_at);
  const seats = n(o.seats);
  const price = n(o.price_per_seat_birr);
  return {
    id: o.id,
    name: o.name,
    email: o.email,
    phone: o.phone,
    address: o.address,
    status,
    seats,
    price_per_seat_birr: price,
    monthly_amount_birr: seats * price,
    billing_cycle: normalizeCycle(o.billing_cycle),
    cycle_amount_birr: seats * unitAmount(price, o.billing_cycle, yearlyMonths),
    created_at: n(o.created_at),
    subscription_started_at: nOrNull(o.subscription_started_at),
    next_billing_at: due,
    grace_ends_at: due ? due + GRACE_DAYS * DAY_MS : null,
    cancel_at_period_end: o.cancel_at_period_end === true || o.cancel_at_period_end === 't',
    has_access: orgHasAccess(status),
  };
}

function paymentRow(r) {
  return {
    id: n(r.id),
    kind: r.kind,
    seats: n(r.seats),
    seats_delta: n(r.seats_delta),
    price_per_seat_birr: n(r.price_per_seat_birr),
    amount_birr: n(r.amount_birr),
    reference: r.reference,
    cycle: normalizeCycle(r.cycle),
    method: r.method || '',
    period_days: n(r.period_days) || 30,
    status: r.status,
    created_at: n(r.created_at),
    submitted_at: nOrNull(r.submitted_at),
    decided_at: nOrNull(r.decided_at),
    note: r.note,
    period_start: nOrNull(r.period_start),
    period_end: nOrNull(r.period_end),
  };
}

async function seatCounts(q, orgId) {
  const res = await q(
    `SELECT
       count(*) FILTER (WHERE status = 'active') AS occupied,
       count(*) FILTER (WHERE status = 'pending') AS pending,
       count(*) FILTER (WHERE status = 'available') AS unissued,
       count(*) AS total
     FROM aac_org_seats WHERE org_id = $1;`,
    [orgId],
  );
  const r = (res.rows || [])[0] || {};
  const mem = await q(
    `SELECT count(*) FILTER (WHERE status = 'active') AS active,
            count(*) FILTER (WHERE status = 'suspended') AS suspended
     FROM aac_org_members WHERE org_id = $1;`,
    [orgId],
  );
  const m = (mem.rows || [])[0] || {};
  return {
    occupied: n(r.occupied),
    pending: n(r.pending),
    unissued: n(r.unissued),
    total: n(r.total),
    active_caregivers: n(m.active),
    suspended_caregivers: n(m.suspended),
  };
}

/** Creates any missing seat rows 1..total, each with a fresh invitation code. */
async function ensureSeats(env, q, orgId, total) {
  const have = await q('SELECT seat_no FROM aac_org_seats WHERE org_id = $1;', [orgId]);
  const present = new Set((have.rows || []).map((r) => n(r.seat_no)));
  const rows = [];
  const now = Date.now();
  for (let i = 1; i <= total; i++) {
    if (present.has(i)) continue;
    const code = generateCode('CLN');
    rows.push([orgId, i, await codeHash(env, code), await sealCode(env, code), now]);
  }
  if (!rows.length) return 0;
  const params = [];
  const values = rows.map((r, idx) => {
    params.push(...r);
    const b = idx * 5;
    return `($${b + 1}, $${b + 2}, 'pending', $${b + 3}, $${b + 4}, $${b + 5})`;
  });
  await q(
    `INSERT INTO aac_org_seats (org_id, seat_no, status, code_hash, code_cipher, issued_at)
     VALUES ${values.join(', ')} ON CONFLICT (org_id, seat_no) DO NOTHING;`,
    params,
  );
  return rows.length;
}

// ---------------------------------------------------------------- throttle

async function throttled(request, q, scope, limit = 15) {
  const ip = request.headers.get('CF-Connecting-IP') || 'unknown';
  const key = `${scope}:${ip}`;
  const res = await q('SELECT count(*) AS c FROM aac_org_attempts WHERE key = $1 AND at > $2;', [key, Date.now() - 15 * 60000]);
  return { key, blocked: n((res.rows || [])[0]?.c) >= limit };
}

async function recordFailure(q, key) {
  await q('INSERT INTO aac_org_attempts (key, at) VALUES ($1, $2);', [key, Date.now()]);
  await q('DELETE FROM aac_org_attempts WHERE at < $1;', [Date.now() - 24 * 3600 * 1000]);
}

// --------------------------------------------------------- caregiver access

/** Used by auth.js on every request from an org caregiver. */
export async function caregiverAccess(env, sql, account) {
  const q = (text, params = []) => sql(env.DATABASE_URL, text, params);
  const res = await q(
    `SELECT m.status AS member_status, o.id AS org_id FROM aac_org_members m
     JOIN aac_orgs o ON o.id = m.org_id WHERE m.account_id = $1;`,
    [account.id],
  );
  const row = (res.rows || [])[0];
  if (!row) return { allowed: false, reason: 'not_member' };
  if (row.member_status === 'removed') return { allowed: false, reason: 'removed' };
  if (row.member_status === 'suspended') return { allowed: false, reason: 'suspended' };
  const org = await loadOrgSynced(q, row.org_id);
  if (!org || !orgHasAccess(org.status)) return { allowed: false, reason: 'subscription_inactive' };
  return { allowed: true, reason: '', org };
}

export const ACCESS_MESSAGES = {
  not_member: 'This account is not linked to a clinical organization.',
  removed: 'You were removed from this clinical organization. Contact your clinic administrator.',
  suspended: 'Your access is suspended. Contact your clinic administrator.',
  subscription_inactive: "Your clinic's subscription is not active. Contact your clinic administrator.",
};

// ------------------------------------------------------------ public routes

async function plans(env, q, h, core) {
  const p = await getSettings(env, q);
  return core.json(
    {
      ...pricingPublic(p),
      seat_price_birr: p.seat_price_birr,
      billing_days: cycleDays('monthly'),
      yearly_days: cycleDays('yearly'),
      grace_days: GRACE_DAYS,
      min_seats: MIN_SEATS,
      max_seats: MAX_SEATS,
    },
    200,
    h,
  );
}

function validatePassword(pw) {
  return pw.length >= MIN_PASSWORD && pw.length <= MAX_PASSWORD;
}

async function registerOrg(request, env, q, h, core) {
  const body = await core.readJson(request);
  if (!body) return core.json({ error: 'invalid JSON' }, 400, h);
  const org = body.organization && typeof body.organization === 'object' ? body.organization : {};
  const adm = body.admin && typeof body.admin === 'object' ? body.admin : {};
  const orgName = cleanText(org.name, 80);
  const orgEmail = cleanText(org.email, 120).toLowerCase();
  const orgPhone = core.normalizePhone(org.phone);
  const address = cleanText(org.address, 200);
  const fullName = cleanText(adm.full_name, 60);
  const username = cleanText(adm.username, 30);
  const adminEmail = cleanText(adm.email, 120).toLowerCase();
  const password = String(adm.password ?? '');
  const seats = Number(body.seats);
  const cycle = normalizeCycle(body.billing_cycle);

  if (orgName.length < 2) return core.json({ error: 'Enter the organization name.' }, 400, h);
  if (!EMAIL_RE.test(orgEmail)) return core.json({ error: 'Enter a valid organization email.' }, 400, h);
  if (!orgPhone) return core.json({ error: 'Enter a valid contact phone number (7-15 digits).' }, 400, h);
  if (address.length < 3) return core.json({ error: 'Enter the organization address.' }, 400, h);
  if (fullName.length < 2) return core.json({ error: "Enter the administrator's full name." }, 400, h);
  if (!USERNAME_RE.test(username)) {
    return core.json({ error: 'Username must be 3-30 letters, numbers, dots, dashes or underscores.' }, 400, h);
  }
  if (!EMAIL_RE.test(adminEmail)) return core.json({ error: 'Enter a valid administrator email.' }, 400, h);
  if (!validatePassword(password)) {
    return core.json({ error: `Password must be ${MIN_PASSWORD}-${MAX_PASSWORD} characters.` }, 400, h);
  }
  if (!Number.isInteger(seats) || seats < MIN_SEATS || seats > MAX_SEATS) {
    return core.json({ error: `Choose between ${MIN_SEATS} and ${MAX_SEATS} caregiver seats.` }, 400, h);
  }

  const settings = await getSettings(env, q);
  if (!settings.seat_price_birr) {
    return core.json({ error: 'Clinic pricing has not been configured yet. Please contact the app owner.' }, 503, h);
  }
  const price = settings.seat_price_birr;
  const termUnit = unitAmount(price, cycle, settings.yearly_months_charged);

  const taken = await q('SELECT 1 FROM aac_accounts WHERE lower(username) = lower($1) OR lower(email) = lower($2);', [username, adminEmail]);
  if ((taken.rows || []).length) return core.json({ error: 'That username or email is already in use.' }, 409, h);

  const now = Date.now();
  const orgId = `ORG${crypto.randomUUID().replace(/-/g, '').slice(0, 10).toUpperCase()}`;
  const accountId = `AC${crypto.randomUUID().replace(/-/g, '').slice(0, 12).toUpperCase()}`;
  const hash = await core.hashPin(password);
  const deviceId = String(request.headers.get('X-AAC-User-Id') || '').slice(0, 64);
  let res;
  try {
    res = await q(
      `WITH org AS (
         INSERT INTO aac_orgs (id, name, email, phone, address, status, seats, price_per_seat_birr, created_at, admin_account_id, billing_cycle)
         VALUES ($1::text, $2::text, $3::text, $4::text, $5::text, 'pending_payment', $6::int, $7::int, $8::bigint, $9::text, $15::text)
         RETURNING id),
       acct AS (
         INSERT INTO aac_accounts (id, phone, pin_hash, role, status, display_name, device_user_id, created_at, last_login_at, username, email, org_id)
         SELECT $9::text, NULL, $10::text, 'org_admin', 'active', $11::text, $12::text, $8::bigint, $8::bigint, $13::text, $14::text, org.id FROM org
         RETURNING id),
       link_dev AS (
         UPDATE aac_users SET account_id = $9::text
         WHERE $12::text <> '' AND (id = $12::text OR legacy_id = $12::text) AND account_id IS NULL
         RETURNING id),
       pay AS (
         INSERT INTO aac_org_payments (org_id, kind, seats, seats_delta, price_per_seat_birr, amount_birr, created_at, cycle, period_days)
         SELECT org.id, 'initial', $6::int, $6::int, $7::int, $6::int * $16::int, $8::bigint, $15::text, $17::int FROM org
         RETURNING id)
       SELECT (SELECT id FROM pay) AS payment_id;`,
      [orgId, orgName, orgEmail, orgPhone, address, seats, price, now, accountId, hash, fullName, deviceId, username, adminEmail, cycle, termUnit, cycleDays(cycle)],
    );
  } catch (err) {
    const msg = friendlyConflict(err);
    if (msg) return core.json({ error: msg }, 409, h);
    throw err;
  }
  void res;
  await logOrg(q, orgId, { id: accountId, display_name: fullName }, 'org_registered', orgId, `${seats} seats requested`);
  await core.audit(env, core.sql, accountId, 'org_register', orgId, `seats=${seats}`);
  const orgRow = await loadOrg(q, orgId);
  const acct = await q('SELECT * FROM aac_accounts WHERE id = $1;', [accountId]);
  await core.touchActivity(env, core.sql, accountId, null, now);
  const token = await core.signToken(env, accountId);
  return core.json(
    {
      token,
      account: core.publicAccount((acct.rows || [])[0]),
      organization: orgSummary(orgRow, settings.yearly_months_charged),
      payment: await currentPayment(q, orgId),
      payment_instructions: settings.payment_instructions,
    },
    201,
    h,
  );
}

async function currentPayment(q, orgId) {
  const res = await q(
    `SELECT * FROM aac_org_payments WHERE org_id = $1 AND status IN ('awaiting_payment', 'submitted')
     ORDER BY id DESC LIMIT 1;`,
    [orgId],
  );
  const r = (res.rows || [])[0];
  return r ? paymentRow(r) : null;
}

/** Shared sign-in for Clinical Admins and clinical caregivers. */
async function orgLogin(request, env, q, h, core) {
  const body = await core.readJson(request);
  if (!body) return core.json({ error: 'invalid JSON' }, 400, h);
  const identifier = cleanText(body.identifier, 120).toLowerCase();
  const password = String(body.password ?? '');
  const wantRole = body.as === 'admin' ? 'org_admin' : body.as === 'caregiver' ? 'org_caregiver' : '';
  const generic = () => core.json({ error: 'Username/email or password is not correct.' }, 401, h);
  if (!identifier || !password || password.length > MAX_PASSWORD) return generic();

  const gate = await throttled(request, q, 'login', 30);
  if (gate.blocked) return core.json({ error: 'Too many attempts. Try again in a few minutes.' }, 429, h);

  const res = await q(
    `SELECT * FROM aac_accounts WHERE role IN ('org_admin', 'org_caregiver')
       AND (lower(username) = $1 OR lower(email) = $1) LIMIT 1;`,
    [identifier],
  );
  const row = (res.rows || [])[0];
  if (!row) {
    await core.dummyVerify(password);
    await recordFailure(q, gate.key);
    return generic();
  }
  const now = Date.now();
  if (n(row.locked_until) > now) {
    const minutes = Math.ceil((n(row.locked_until) - now) / 60000);
    return core.json({ error: `Too many wrong attempts. Try again in ${minutes} minute(s).` }, 429, h);
  }
  if (!(await core.verifyPin(password, row.pin_hash))) {
    const failed = n(row.failed_attempts) + 1;
    const lock = failed >= core.MAX_FAILED ? now + core.LOCK_MS : 0;
    await q('UPDATE aac_accounts SET failed_attempts = $2, locked_until = $3 WHERE id = $1;', [row.id, lock ? 0 : failed, lock]);
    await recordFailure(q, gate.key);
    await core.audit(env, core.sql, row.id, lock ? 'login_locked' : 'login_failed', row.id);
    return generic();
  }
  if (wantRole && wantRole !== row.role) {
    const msg =
      row.role === 'org_admin'
        ? 'This is a Clinical Administrator account. Choose "Clinical Administrator" to sign in.'
        : 'This is a caregiver account. Choose "Caregiver" to sign in.';
    return core.json({ error: msg }, 403, h);
  }

  let org = null;
  if (row.role === 'org_caregiver') {
    const access = await caregiverAccess(env, core.sql, row);
    if (!access.allowed) return core.json({ error: ACCESS_MESSAGES[access.reason] }, 403, h);
    org = access.org;
  } else if (row.status === 'suspended') {
    return core.json({ error: 'This account is suspended. Contact the app owner.' }, 403, h);
  } else {
    org = await loadOrgSynced(q, row.org_id);
  }
  const upd = await q(
    'UPDATE aac_accounts SET failed_attempts = 0, locked_until = 0, last_login_at = $2 WHERE id = $1 RETURNING *;',
    [row.id, now],
  );
  await core.audit(env, core.sql, row.id, 'login_ok', row.id);
  await core.touchActivity(env, core.sql, row.id, null, now);
  if (org) await logOrg(q, org.id, row, row.role === 'org_admin' ? 'admin_login' : 'caregiver_login', row.id);
  const token = await core.signToken(env, row.id);
  const pricing = org ? await getSettings(env, q) : null;
  return core.json(
    {
      token,
      account: core.publicAccount((upd.rows || [])[0] || row),
      organization: org ? orgSummary(org, pricing?.yearly_months_charged) : null,
    },
    200,
    h,
  );
}

async function activateCaregiver(request, env, q, h, core) {
  const body = await core.readJson(request);
  if (!body) return core.json({ error: 'invalid JSON' }, 400, h);
  const fullName = cleanText(body.full_name, 60);
  const username = cleanText(body.username, 30);
  const code = String(body.code ?? '');
  const password = String(body.password ?? '');
  if (fullName.length < 2) return core.json({ error: 'Enter your full name.' }, 400, h);
  if (!USERNAME_RE.test(username)) {
    return core.json({ error: 'Username must be 3-30 letters, numbers, dots, dashes or underscores.' }, 400, h);
  }
  if (normalizeCode(code).length !== 12) return core.json({ error: 'Enter the clinical access code you were given.' }, 400, h);
  if (!validatePassword(password)) {
    return core.json({ error: `Choose a password of ${MIN_PASSWORD}-${MAX_PASSWORD} characters for future sign-ins.` }, 400, h);
  }

  const gate = await throttled(request, q, 'activate');
  if (gate.blocked) return core.json({ error: 'Too many attempts. Try again in a few minutes.' }, 429, h);

  const hash = await codeHash(env, code);
  const seatRes = await q('SELECT id, org_id, status FROM aac_org_seats WHERE code_hash = $1;', [hash]);
  const seat = (seatRes.rows || [])[0];
  if (!seat) {
    await recordFailure(q, gate.key);
    return core.json({ error: 'This access code is not valid.' }, 401, h);
  }
  if (seat.status !== 'pending') {
    await recordFailure(q, gate.key);
    return core.json({ error: 'This access code has already been used.' }, 409, h);
  }
  const org = await loadOrgSynced(q, seat.org_id);
  if (!org || !orgHasAccess(org.status)) {
    return core.json({ error: "This organization's subscription is not active. Contact your clinic administrator." }, 403, h);
  }
  const dup = await q('SELECT 1 FROM aac_accounts WHERE lower(username) = lower($1);', [username]);
  if ((dup.rows || []).length) return core.json({ error: 'That username is already taken. Choose another.' }, 409, h);

  const now = Date.now();
  const accountId = `AC${crypto.randomUUID().replace(/-/g, '').slice(0, 12).toUpperCase()}`;
  const pinHash = await core.hashPin(password);
  const deviceId = String(request.headers.get('X-AAC-User-Id') || '').slice(0, 64);
  let res;
  try {
    // One statement: claim the seat, create the account, link the membership.
    // If any part fails (e.g. a username race) the whole statement rolls back,
    // so the code is not burned.
    res = await q(
      `WITH claim AS (
         UPDATE aac_org_seats s SET status = 'active', activated_at = $2::bigint, code_cipher = NULL
         FROM aac_orgs o
         WHERE s.code_hash = $1::text AND s.status = 'pending' AND o.id = s.org_id AND o.status IN ('active', 'past_due')
         RETURNING s.id AS seat_id, s.org_id AS org_id, s.seat_no AS seat_no),
       acct AS (
         INSERT INTO aac_accounts (id, phone, pin_hash, role, status, display_name, device_user_id, created_at, username, org_id)
         SELECT $3::text, NULL, $4::text, 'org_caregiver', 'active', $5::text, $6::text, $2::bigint, $7::text, claim.org_id FROM claim
         RETURNING id),
       mem AS (
         INSERT INTO aac_org_members (org_id, account_id, seat_id, full_name, status, joined_at)
         SELECT claim.org_id, $3::text, claim.seat_id, $5::text, 'active', $2::bigint FROM claim
         RETURNING id)
       SELECT claim.org_id AS org_id, claim.seat_no AS seat_no, (SELECT id FROM mem) AS member_id FROM claim;`,
      [hash, now, accountId, pinHash, fullName, deviceId, username],
    );
  } catch (err) {
    const msg = friendlyConflict(err);
    if (msg) return core.json({ error: msg }, 409, h);
    throw err;
  }
  const claimed = (res.rows || [])[0];
  if (!claimed) {
    // Lost a race with another activation of the same code.
    return core.json({ error: 'This access code has already been used.' }, 409, h);
  }
  const acct = await q('SELECT * FROM aac_accounts WHERE id = $1;', [accountId]);
  await logOrg(q, claimed.org_id, { id: accountId, display_name: fullName }, 'caregiver_activated', accountId, `${fullName} joined seat ${claimed.seat_no}`);
  await core.audit(env, core.sql, accountId, 'org_caregiver_activate', claimed.org_id, `seat=${claimed.seat_no}`);
  await core.touchActivity(env, core.sql, accountId, null, now);
  const token = await core.signToken(env, accountId);
  const orgRow = await loadOrg(q, claimed.org_id);
  const pricing = await getSettings(env, q);
  return core.json({
    token,
    account: core.publicAccount((acct.rows || [])[0]),
    organization: orgSummary(orgRow, pricing.yearly_months_charged),
  }, 201, h);
}

/** A caregiver who lost their password uses the one-time reset code from their admin. */
async function recoverCaregiver(request, env, q, h, core) {
  const body = await core.readJson(request);
  if (!body) return core.json({ error: 'invalid JSON' }, 400, h);
  const username = cleanText(body.username, 30);
  const code = String(body.code ?? '');
  const password = String(body.password ?? '');
  if (!username || normalizeCode(code).length !== 12) return core.json({ error: 'Enter your username and reset code.' }, 400, h);
  if (!validatePassword(password)) return core.json({ error: `Choose a password of ${MIN_PASSWORD}-${MAX_PASSWORD} characters.` }, 400, h);
  const gate = await throttled(request, q, 'recover');
  if (gate.blocked) return core.json({ error: 'Too many attempts. Try again in a few minutes.' }, 429, h);

  const hash = await codeHash(env, code);
  const res = await q(
    `UPDATE aac_org_members m SET reset_hash = NULL, reset_cipher = NULL, reset_expires = NULL
     FROM aac_accounts a
     WHERE a.id = m.account_id AND lower(a.username) = lower($1) AND m.reset_hash = $2 AND m.reset_expires > $3
       AND m.status = 'active'
     RETURNING m.account_id AS account_id, m.org_id AS org_id;`,
    [username, hash, Date.now()],
  );
  const row = (res.rows || [])[0];
  if (!row) {
    await recordFailure(q, gate.key);
    return core.json({ error: 'That reset code is not valid or has expired.' }, 401, h);
  }
  await q(
    'UPDATE aac_accounts SET pin_hash = $2, failed_attempts = 0, locked_until = 0, token_valid_after = $3 WHERE id = $1;',
    [row.account_id, await core.hashPin(password), Date.now()],
  );
  await logOrg(q, row.org_id, { id: row.account_id, display_name: username }, 'caregiver_password_reset', row.account_id);
  await core.audit(env, core.sql, row.account_id, 'org_caregiver_recover', row.org_id);
  return core.json({ ok: true }, 200, h);
}

// ------------------------------------------------------------ signed-in org

async function orgMe(env, q, h, core, account) {
  const now = Date.now();
  if (account.role === 'org_caregiver') {
    const access = await caregiverAccess(env, core.sql, account);
    const m = await q('SELECT * FROM aac_org_members WHERE account_id = $1;', [account.id]);
    const member = (m.rows || [])[0];
    const org = access.org || (member ? await loadOrg(q, member.org_id) : null);
    return core.json(
      {
        account: core.publicAccount(account),
        organization: org ? { id: org.id, name: org.name, status: effectiveStatus(org, now) } : null,
        access: { allowed: access.allowed, reason: access.reason, message: access.allowed ? '' : ACCESS_MESSAGES[access.reason] },
        member: member ? { id: n(member.id), status: member.status, joined_at: n(member.joined_at) } : null,
      },
      200,
      h,
    );
  }
  const [org, pricing] = await Promise.all([
    loadOrgSynced(q, account.org_id),
    getSettings(env, q),
  ]);
  return core.json(
    {
      account: core.publicAccount(account),
      organization: org ? orgSummary(org, pricing.yearly_months_charged) : null,
      access: { allowed: true, reason: '', message: '' },
      payment: org ? await currentPayment(q, org.id) : null,
    },
    200,
    h,
  );
}

async function changePassword(request, env, q, h, core, account) {
  const body = await core.readJson(request);
  if (!body) return core.json({ error: 'invalid JSON' }, 400, h);
  const oldPw = String(body.old_password ?? '');
  const newPw = String(body.new_password ?? '');
  if (!validatePassword(newPw)) return core.json({ error: `New password must be ${MIN_PASSWORD}-${MAX_PASSWORD} characters.` }, 400, h);
  if (!(await core.verifyPin(oldPw, account.pin_hash))) {
    return core.json({ error: 'Current password is not correct.' }, 401, h);
  }
  await q('UPDATE aac_accounts SET pin_hash = $2, token_valid_after = $3 WHERE id = $1;', [
    account.id,
    await core.hashPin(newPw),
    Date.now(),
  ]);
  if (account.org_id) await logOrg(q, account.org_id, account, 'password_changed', account.id);
  return core.json({ ok: true, token: await core.signToken(env, account.id) }, 200, h);
}

// ------------------------------------------------------------- admin routes

async function overview(env, q, org, account) {
  await ensureSeatsIfActive(env, q, org);
  const [counts, pricing] = await Promise.all([
    seatCounts(q, org.id),
    getSettings(env, q),
  ]);
  const o = orgSummary(org, pricing.yearly_months_charged);
  const todayIdx = dayIndexOf(Date.now());
  const [joins, activity, recent, payment] = await Promise.all([
    q(
      `SELECT floor((joined_at + 10800000) / 86400000)::int AS day, count(*) AS c FROM aac_org_members
       WHERE org_id = $1 AND joined_at >= $2 GROUP BY 1 ORDER BY 1;`,
      [org.id, (todayIdx - 29) * DAY_MS - 10800000],
    ),
    q(
      `SELECT d.day AS day, count(*) AS c FROM aac_activity_days d
       JOIN aac_org_members m ON m.account_id = d.account_id
       WHERE m.org_id = $1 AND d.day >= $2 GROUP BY d.day ORDER BY d.day;`,
      [org.id, todayIdx - 13],
    ),
    q('SELECT * FROM aac_org_log WHERE org_id = $1 ORDER BY id DESC LIMIT 8;', [org.id]),
    currentPayment(q, org.id),
  ]);
  return {
    organization: o,
    seats: {
      purchased: o.seats,
      active_caregivers: counts.active_caregivers,
      suspended_caregivers: counts.suspended_caregivers,
      occupied: counts.occupied,
      available: Math.max(0, o.seats - counts.occupied),
      pending_invitations: counts.pending,
      unissued: counts.unissued,
    },
    today: todayIdx,
    joins_by_day: (joins.rows || []).map((r) => ({ day: n(r.day), count: n(r.c) })),
    activity_by_day: (activity.rows || []).map((r) => ({ day: n(r.day), count: n(r.c) })),
    recent: (recent.rows || []).map(logRow),
    open_payment: payment,
    admin: { id: account.id, name: account.display_name },
  };
}

function dayIndexOf(ms) {
  return Math.floor((ms + 180 * 60000) / DAY_MS);
}

/** Self-heals seat rows for a paid org (e.g. if a request died after confirming a payment). */
async function ensureSeatsIfActive(env, q, org) {
  if (org.subscription_started_at) await ensureSeats(env, q, org.id, n(org.seats));
}

function logRow(r) {
  return { id: n(r.id), at: n(r.at), actor_id: r.actor_id, actor_name: r.actor_name, action: r.action, target: r.target, detail: r.detail };
}

async function listSeats(env, q, org) {
  const res = await q(
    `SELECT s.id, s.seat_no, s.status, s.label, s.code_cipher, s.issued_at, s.activated_at,
            m.id AS member_id, m.full_name, m.status AS member_status, m.joined_at, m.reset_expires,
            a.username, a.last_seen_at, a.last_login_at
     FROM aac_org_seats s
     LEFT JOIN aac_org_members m ON m.seat_id = s.id AND m.status IN ('active', 'suspended')
     LEFT JOIN aac_accounts a ON a.id = m.account_id
     WHERE s.org_id = $1 ORDER BY s.seat_no;`,
    [org.id],
  );
  const seats = [];
  for (const r of res.rows || []) {
    const lastActive = Math.max(n(r.last_seen_at), n(r.last_login_at)) || null;
    seats.push({
      id: n(r.id),
      seat_no: n(r.seat_no),
      status: r.status, // available | pending | active
      label: r.label,
      code: r.status === 'pending' ? await openCode(env, r.code_cipher) : null,
      issued_at: nOrNull(r.issued_at),
      activated_at: nOrNull(r.activated_at),
      member: r.member_id
        ? {
            id: n(r.member_id),
            full_name: r.full_name,
            username: r.username,
            status: r.member_status, // active | suspended
            joined_at: n(r.joined_at),
            last_active_at: lastActive,
            reset_pending: n(r.reset_expires) > Date.now(),
          }
        : null,
    });
  }
  return seats;
}

async function issueSeat(request, env, q, h, core, org, account, seatId) {
  if (!orgHasAccess(effectiveStatus(org))) {
    return core.json({ error: 'Your subscription is not active. Renew it to issue new invitations.' }, 403, h);
  }
  const body = (await core.readJson(request)) || {};
  const label = cleanText(body.label, 60);
  const code = generateCode('CLN');
  const res = await q(
    `UPDATE aac_org_seats SET status = 'pending', code_hash = $3, code_cipher = $4, label = $5, issued_at = $6
     WHERE id = $1 AND org_id = $2 AND status = 'available' RETURNING seat_no;`,
    [seatId, org.id, await codeHash(env, code), await sealCode(env, code), label, Date.now()],
  );
  const row = (res.rows || [])[0];
  if (!row) return core.json({ error: 'That seat is not available for a new invitation.' }, 409, h);
  await logOrg(q, org.id, account, 'invitation_issued', `seat ${row.seat_no}`, label);
  return core.json({ seat_no: n(row.seat_no), code }, 200, h);
}

async function revokeSeat(env, q, h, core, org, account, seatId) {
  const res = await q(
    `UPDATE aac_org_seats SET status = 'available', code_hash = NULL, code_cipher = NULL, label = '', issued_at = NULL
     WHERE id = $1 AND org_id = $2 AND status = 'pending' RETURNING seat_no;`,
    [seatId, org.id],
  );
  const row = (res.rows || [])[0];
  if (!row) return core.json({ error: 'Only unused invitations can be revoked.' }, 409, h);
  await logOrg(q, org.id, account, 'invitation_revoked', `seat ${row.seat_no}`);
  return core.json({ ok: true }, 200, h);
}

async function memberAction(request, env, q, h, core, org, account, memberId) {
  const body = await core.readJson(request);
  const action = String(body?.action ?? '');
  const found = await q(
    `SELECT m.*, a.username FROM aac_org_members m JOIN aac_accounts a ON a.id = m.account_id
     WHERE m.id = $1 AND m.org_id = $2;`,
    [memberId, org.id],
  );
  const m = (found.rows || [])[0];
  if (!m || m.status === 'removed') return core.json({ error: 'Caregiver not found.' }, 404, h);

  if (action === 'suspend') {
    await q(
      `WITH m AS (UPDATE aac_org_members SET status = 'suspended' WHERE id = $1 AND org_id = $2 AND status = 'active' RETURNING account_id)
       UPDATE aac_accounts SET status = 'suspended' WHERE id IN (SELECT account_id FROM m);`,
      [memberId, org.id],
    );
    await logOrg(q, org.id, account, 'caregiver_suspended', m.account_id, `${m.full_name} (${m.username})`);
    return core.json({ ok: true, status: 'suspended' }, 200, h);
  }
  if (action === 'activate') {
    if (!orgHasAccess(effectiveStatus(org))) {
      return core.json({ error: 'Your subscription is not active. Renew it to restore access.' }, 403, h);
    }
    await q(
      `WITH m AS (UPDATE aac_org_members SET status = 'active' WHERE id = $1 AND org_id = $2 AND status = 'suspended' RETURNING account_id)
       UPDATE aac_accounts SET status = 'active' WHERE id IN (SELECT account_id FROM m);`,
      [memberId, org.id],
    );
    await logOrg(q, org.id, account, 'caregiver_reactivated', m.account_id, `${m.full_name} (${m.username})`);
    return core.json({ ok: true, status: 'active' }, 200, h);
  }
  if (action === 'remove') {
    // Frees the seat (no code on it until the admin issues a new one) but keeps
    // the account row and the history.
    await q(
      `WITH m AS (
         UPDATE aac_org_members SET status = 'removed', removed_at = $3, reset_hash = NULL, reset_cipher = NULL, reset_expires = NULL
         WHERE id = $1 AND org_id = $2 AND status IN ('active', 'suspended') RETURNING account_id, seat_id),
       a AS (UPDATE aac_accounts SET status = 'suspended' WHERE id IN (SELECT account_id FROM m)),
       s AS (
         UPDATE aac_org_seats SET status = 'available', code_hash = NULL, code_cipher = NULL, label = '', issued_at = NULL, activated_at = NULL
         WHERE org_id = $2 AND id IN (SELECT seat_id FROM m))
       SELECT count(*) FROM m;`,
      [memberId, org.id, Date.now()],
    );
    await logOrg(q, org.id, account, 'caregiver_removed', m.account_id, `${m.full_name} (${m.username}) removed; seat released`);
    return core.json({ ok: true, status: 'removed' }, 200, h);
  }
  if (action === 'reset_access') {
    if (m.status !== 'active') return core.json({ error: 'Reactivate the caregiver before resetting access.' }, 409, h);
    const code = generateCode('RST');
    const expires = Date.now() + RESET_TTL_MS;
    await q(
      'UPDATE aac_org_members SET reset_hash = $3, reset_cipher = $4, reset_expires = $5 WHERE id = $1 AND org_id = $2;',
      [memberId, org.id, await codeHash(env, code), await sealCode(env, code), expires],
    );
    await logOrg(q, org.id, account, 'caregiver_reset_issued', m.account_id, `${m.full_name} (${m.username})`);
    return core.json({ ok: true, code, expires_at: expires }, 200, h);
  }
  return core.json({ error: 'unknown action' }, 400, h);
}

async function billingView(env, q, org) {
  const [payments, history, settings, open] = await Promise.all([
    q('SELECT * FROM aac_org_payments WHERE org_id = $1 ORDER BY id DESC LIMIT 100;', [org.id]),
    q('SELECT * FROM aac_org_sub_history WHERE org_id = $1 ORDER BY id DESC LIMIT 100;', [org.id]),
    getSettings(env, q),
    currentPayment(q, org.id),
  ]);
  return {
    organization: orgSummary(org, settings.yearly_months_charged),
    current_price_per_seat_birr: settings.seat_price_birr,
    pricing: pricingPublic(settings),
    payment_instructions: settings.payment_instructions,
    open_payment: open,
    payments: (payments.rows || []).map(paymentRow),
    history: (history.rows || []).map((r) => ({
      id: n(r.id),
      at: n(r.at),
      event: r.event,
      seats: n(r.seats),
      status: r.status,
      amount_birr: n(r.amount_birr),
      detail: r.detail,
    })),
  };
}

async function newCheckout(request, env, q, h, core, org, account) {
  const body = (await core.readJson(request)) || {};
  const eff = effectiveStatus(org);
  const kind = eff === 'pending_payment' ? 'initial' : 'renewal';
  if (eff === 'suspended') return core.json({ error: 'This organization is suspended. Contact the app owner.' }, 403, h);
  if (body.kind && body.kind !== kind) return core.json({ error: 'That payment is not available right now.' }, 409, h);
  const settings = await getSettings(env, q);
  if (!settings.seat_price_birr) return core.json({ error: 'Clinic pricing has not been configured yet.' }, 503, h);
  const seats = n(org.seats);
  const cycle = normalizeCycle(body.billing_cycle, normalizeCycle(org.billing_cycle));
  const unit = unitAmount(settings.seat_price_birr, cycle, settings.yearly_months_charged);
  try {
    await q(
      `INSERT INTO aac_org_payments (org_id, kind, seats, seats_delta, price_per_seat_birr, amount_birr, created_at, cycle, period_days)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9);`,
      [org.id, kind, seats, kind === 'initial' ? seats : 0, settings.seat_price_birr, seats * unit, Date.now(), cycle, cycleDays(cycle)],
    );
  } catch (err) {
    const msg = friendlyConflict(err);
    if (msg) return core.json({ error: msg }, 409, h);
    throw err;
  }
  await logOrg(q, org.id, account, kind === 'initial' ? 'payment_started' : 'renewal_started', org.id);
  return core.json(await billingView(env, q, org), 201, h);
}

async function submitReference(request, env, q, h, core, org, account, paymentId) {
  const body = await core.readJson(request);
  const reference = cleanText(body?.reference, 64);
  const pricing = await getSettings(env, q);
  const method = findMethod(pricing, body?.method);
  if (!method) return core.json({ error: 'Choose how you paid (one of the listed payment methods).' }, 400, h);
  let image;
  try {
    image = parseReceiptImage(body?.receipt_image);
  } catch (err) {
    return core.json({ error: err.message }, 400, h);
  }
  if (!reference && !image) {
    return core.json({ error: 'Enter the receipt or transaction reference, or attach a receipt picture.' }, 400, h);
  }
  if (reference && (reference.length < 4 || !/^[A-Za-z0-9 _./-]+$/.test(reference))) {
    return core.json({ error: 'Enter the receipt or transaction reference (at least 4 letters or numbers).' }, 400, h);
  }
  const pyCheck = image
    ? await verifyReceiptWithPython(env, {
        image,
        expectedReference: reference || null,
        expectedAmountBirr: null,
      })
    : null;
  const effectiveRef = reference || pyCheck?.extracted_reference || `IMG-${paymentId}`;
  let res;
  try {
    res = await q(
      `UPDATE aac_org_payments SET reference = $3, status = 'submitted', submitted_at = $4, method = $5
       WHERE id = $1 AND org_id = $2 AND status = 'awaiting_payment' RETURNING *;`,
      [paymentId, org.id, effectiveRef, Date.now(), method.id],
    );
  } catch (err) {
    const msg = friendlyConflict(err);
    if (msg) return core.json({ error: msg }, 409, h);
    throw err;
  }
  const row = (res.rows || [])[0];
  if (!row) return core.json({ error: 'This payment cannot accept a reference.' }, 409, h);
  if (image) await saveReceipt(q, 'org', paymentId, image);
  await logOrg(q, org.id, account, 'payment_reference_submitted', `payment ${paymentId}`, `${method.label} ref ${effectiveRef}, ${row.amount_birr} ETB`);
  return core.json(await billingView(env, q, org), 200, h);
}

async function cancelPayment(env, q, h, core, org, account, paymentId) {
  const res = await q(
    `DELETE FROM aac_org_payments WHERE id = $1 AND org_id = $2 AND status = 'awaiting_payment' RETURNING id;`,
    [paymentId, org.id],
  );
  if (!(res.rows || []).length) return core.json({ error: 'Only unpaid payments can be cancelled.' }, 409, h);
  await logOrg(q, org.id, account, 'payment_cancelled', `payment ${paymentId}`);
  return core.json(await billingView(env, q, org), 200, h);
}

async function changeSeats(request, env, q, h, core, org, account) {
  const body = await core.readJson(request);
  const target = Number(body?.seats);
  if (!Number.isInteger(target) || target < MIN_SEATS || target > MAX_SEATS) {
    return core.json({ error: `Choose between ${MIN_SEATS} and ${MAX_SEATS} seats.` }, 400, h);
  }
  const eff = effectiveStatus(org);
  if (eff === 'pending_payment') return core.json({ error: 'Complete your first payment before changing seats.' }, 409, h);
  if (eff === 'suspended') return core.json({ error: 'This organization is suspended.' }, 403, h);
  const open = await currentPayment(q, org.id);
  if (open) return core.json({ error: 'Finish or cancel your open payment before changing seats.' }, 409, h);
  const current = n(org.seats);
  if (target === current) return core.json({ error: 'That is already your seat count.' }, 400, h);

  if (target > current) {
    if (!orgHasAccess(eff)) return core.json({ error: 'Renew your subscription before adding seats.' }, 403, h);
    const settings = await getSettings(env, q);
    if (!settings.seat_price_birr) return core.json({ error: 'Clinic pricing has not been configured yet.' }, 503, h);
    const delta = target - current;
    // Extra seats are charged for the rest of the current term only
    // (whole days, rounded up), never more than a full term.
    const cycle = normalizeCycle(org.billing_cycle);
    const term = cycleDays(cycle);
    const left = Math.min(term, Math.max(1, Math.ceil((n(org.next_billing_at) - Date.now()) / DAY_MS)));
    const fullUnit = unitAmount(settings.seat_price_birr, cycle, settings.yearly_months_charged);
    const amount = Math.ceil((delta * fullUnit * left) / term);
    try {
      await q(
        `INSERT INTO aac_org_payments (org_id, kind, seats, seats_delta, price_per_seat_birr, amount_birr, created_at, cycle, period_days)
         VALUES ($1, 'seat_increase', $2, $3, $4, $5, $6, $7, $8);`,
        [org.id, target, delta, settings.seat_price_birr, amount, Date.now(), cycle, left],
      );
    } catch (err) {
      const msg = friendlyConflict(err);
      if (msg) return core.json({ error: msg }, 409, h);
      throw err;
    }
    await logOrg(q, org.id, account, 'seat_increase_requested', org.id, `${current} -> ${target} seats`);
    return core.json({ ...(await billingView(env, q, org)), outcome: 'payment_required' }, 201, h);
  }

  // Reduce: never below the seats that are occupied right now.
  const counts = await seatCounts(q, org.id);
  if (target < counts.occupied) {
    return core.json(
      { error: `${counts.occupied} caregiver seats are in use. Remove caregivers first to go below ${counts.occupied}.` },
      409,
      h,
    );
  }
  const drop = counts.total - target;
  if (drop > 0) {
    await q(
      `DELETE FROM aac_org_seats WHERE org_id = $1 AND status <> 'active' AND id IN (
         SELECT id FROM aac_org_seats WHERE org_id = $1 AND status <> 'active'
         ORDER BY (status = 'available') DESC, seat_no DESC LIMIT $2);`,
      [org.id, drop],
    );
  }
  const left = await seatCounts(q, org.id);
  const upd = await q('UPDATE aac_orgs SET seats = GREATEST($2::int, 1) WHERE id = $1 RETURNING *;', [org.id, left.total]);
  const next = (upd.rows || [])[0];
  await recordHistory(q, org.id, 'seats_reduced', next, 0, `${current} -> ${left.total} seats; new price applies at the next renewal`);
  await logOrg(q, org.id, account, 'seats_reduced', org.id, `${current} -> ${left.total} seats`);
  return core.json({ ...(await billingView(env, q, next)), outcome: 'reduced' }, 200, h);
}

async function setCancel(request, env, q, h, core, org, account) {
  const body = await core.readJson(request);
  const cancel = body?.cancel === true;
  const eff = effectiveStatus(org);
  if (!orgHasAccess(eff)) return core.json({ error: 'There is no active subscription to change.' }, 409, h);
  const upd = await q('UPDATE aac_orgs SET cancel_at_period_end = $2 WHERE id = $1 RETURNING *;', [org.id, cancel]);
  const next = (upd.rows || [])[0];
  await recordHistory(q, org.id, cancel ? 'cancel_scheduled' : 'cancel_withdrawn', next, 0, cancel ? 'Ends at the next billing date' : 'Cancellation withdrawn');
  await logOrg(q, org.id, account, cancel ? 'subscription_cancel_scheduled' : 'subscription_cancel_withdrawn', org.id);
  return core.json(await billingView(env, q, next), 200, h);
}

async function updateOrgSettings(request, env, q, h, core, org, account) {
  const body = await core.readJson(request);
  if (!body) return core.json({ error: 'invalid JSON' }, 400, h);
  const name = cleanText(body.name, 80);
  const email = cleanText(body.email, 120).toLowerCase();
  const phone = core.normalizePhone(body.phone);
  const address = cleanText(body.address, 200);
  if (name.length < 2) return core.json({ error: 'Enter the organization name.' }, 400, h);
  if (!EMAIL_RE.test(email)) return core.json({ error: 'Enter a valid organization email.' }, 400, h);
  if (!phone) return core.json({ error: 'Enter a valid contact phone number.' }, 400, h);
  if (address.length < 3) return core.json({ error: 'Enter the organization address.' }, 400, h);
  let res;
  try {
    res = await q(
      'UPDATE aac_orgs SET name = $2, email = $3, phone = $4, address = $5 WHERE id = $1 RETURNING *;',
      [org.id, name, email, phone, address],
    );
  } catch (err) {
    const msg = friendlyConflict(err);
    if (msg) return core.json({ error: msg }, 409, h);
    throw err;
  }
  await logOrg(q, org.id, account, 'org_settings_updated', org.id);
  const pricing = await getSettings(env, q);
  return core.json({ organization: orgSummary((res.rows || [])[0], pricing.yearly_months_charged) }, 200, h);
}

async function activityLog(url, q, org) {
  const page = Math.max(1, Number.parseInt(url.searchParams.get('page') || '1', 10) || 1);
  const size = Math.min(100, Math.max(5, Number.parseInt(url.searchParams.get('page_size') || '25', 10) || 25));
  const search = cleanText(url.searchParams.get('q'), 60);
  const params = [org.id];
  let where = 'org_id = $1';
  if (search) {
    params.push(`%${search.replace(/[%_\\]/g, (c) => `\\${c}`)}%`);
    where += ` AND (action ILIKE $2 OR detail ILIKE $2 OR actor_name ILIKE $2 OR target ILIKE $2)`;
  }
  const total = await q(`SELECT count(*) AS c FROM aac_org_log WHERE ${where};`, params);
  const rows = await q(
    `SELECT * FROM aac_org_log WHERE ${where} ORDER BY id DESC LIMIT ${size} OFFSET ${(page - 1) * size};`,
    params,
  );
  return { total: n((total.rows || [])[0]?.c), page, page_size: size, entries: (rows.rows || []).map(logRow) };
}

async function handleOrgAdmin(request, env, url, h, q, core, account) {
  const path = url.pathname;
  const method = request.method;
  if (account.role !== 'org_admin' || !account.org_id || account.status !== 'active') {
    await core.audit(env, core.sql, account.id, 'org_admin_denied', path);
    return core.json({ error: 'Clinical Administrator access required.' }, 403, h);
  }
  // The organization always comes from the account row, never from the request.
  const org = await loadOrgSynced(q, account.org_id);
  if (!org) return core.json({ error: 'Organization not found.' }, 404, h);

  if (path === '/api/org/admin/overview' && method === 'GET') return core.json(await overview(env, q, org, account), 200, h);
  if (path === '/api/org/admin/seats' && method === 'GET') {
    await ensureSeatsIfActive(env, q, org);
    const pricing = await getSettings(env, q);
    return core.json({ organization: orgSummary(org, pricing.yearly_months_charged), seats: await listSeats(env, q, org) }, 200, h);
  }
  let m = /^\/api\/org\/admin\/seats\/(\d+)\/(issue|revoke)$/.exec(path);
  if (m && method === 'POST') {
    return m[2] === 'issue'
      ? issueSeat(request, env, q, h, core, org, account, Number(m[1]))
      : revokeSeat(env, q, h, core, org, account, Number(m[1]));
  }
  m = /^\/api\/org\/admin\/members\/(\d+)$/.exec(path);
  if (m && method === 'POST') return memberAction(request, env, q, h, core, org, account, Number(m[1]));
  if (path === '/api/org/admin/billing' && method === 'GET') return core.json(await billingView(env, q, org), 200, h);
  if (path === '/api/org/admin/billing/checkout' && method === 'POST') return newCheckout(request, env, q, h, core, org, account);
  m = /^\/api\/org\/admin\/billing\/payments\/(\d+)\/(reference|cancel)$/.exec(path);
  if (m && method === 'POST') {
    return m[2] === 'reference'
      ? submitReference(request, env, q, h, core, org, account, Number(m[1]))
      : cancelPayment(env, q, h, core, org, account, Number(m[1]));
  }
  if (path === '/api/org/admin/billing/seats' && method === 'POST') return changeSeats(request, env, q, h, core, org, account);
  if (path === '/api/org/admin/billing/cancel' && method === 'POST') return setCancel(request, env, q, h, core, org, account);
  if (path === '/api/org/admin/activity' && method === 'GET') return core.json(await activityLog(url, q, org), 200, h);
  if (path === '/api/org/admin/settings' && method === 'GET') {
    const pricing = await getSettings(env, q);
    return core.json({ organization: orgSummary(org, pricing.yearly_months_charged) }, 200, h);
  }
  if (path === '/api/org/admin/settings' && method === 'POST') return updateOrgSettings(request, env, q, h, core, org, account);
  return core.json({ error: 'not found' }, 404, h);
}

/**
 * Handles /api/org/*. Returns a Response, or null when the path is not ours.
 * `core` carries the shared auth helpers from auth.js.
 */
export async function handleOrgRoutes(request, env, url, headers, sql, core) {
  const path = url.pathname;
  if (!path.startsWith('/api/org/')) return null;
  const q = (text, params = []) => sql(env.DATABASE_URL, text, params);
  const method = request.method;

  if (path === '/api/org/plans' && method === 'GET') return plans(env, q, headers, core);
  if (path === '/api/org/register' && method === 'POST') return registerOrg(request, env, q, headers, core);
  if (path === '/api/org/login' && method === 'POST') return orgLogin(request, env, q, headers, core);
  if (path === '/api/org/caregiver/activate' && method === 'POST') return activateCaregiver(request, env, q, headers, core);
  if (path === '/api/org/caregiver/recover' && method === 'POST') return recoverCaregiver(request, env, q, headers, core);

  const account = await core.authenticate(request, env, sql);
  if (!account) return core.unauthorized(request, headers);
  if (account.role !== 'org_admin' && account.role !== 'org_caregiver') {
    return core.json({ error: 'This area is for clinical organization accounts.' }, 403, headers);
  }
  if (path === '/api/org/me' && method === 'GET') return orgMe(env, q, headers, core, account);
  if (path === '/api/org/change-password' && method === 'POST') return changePassword(request, env, q, headers, core, account);
  if (path.startsWith('/api/org/admin/')) return handleOrgAdmin(request, env, url, headers, q, core, account);
  return core.json({ error: 'not found' }, 404, headers);
}

// --------------------------------------------------- app owner (Admin portal)

function adminOrgRow(r, yearlyMonths) {
  return {
    ...orgSummary(r, yearlyMonths),
    admin_name: r.admin_name ?? '',
    admin_username: r.admin_username ?? '',
    seats_occupied: n(r.occupied),
    seats_pending: n(r.pending),
    open_payment: r.pay_id
      ? {
          id: n(r.pay_id),
          kind: r.pay_kind,
          status: r.pay_status,
          amount_birr: n(r.pay_amount),
          reference: r.pay_reference,
          seats: n(r.pay_seats),
          cycle: normalizeCycle(r.pay_cycle),
          method: r.pay_method || '',
          submitted_at: nOrNull(r.pay_submitted_at),
        }
      : null,
  };
}

const ADMIN_ORG_SELECT = `
  SELECT o.*, a.display_name AS admin_name, a.username AS admin_username,
         (SELECT count(*) FROM aac_org_seats s WHERE s.org_id = o.id AND s.status = 'active') AS occupied,
         (SELECT count(*) FROM aac_org_seats s WHERE s.org_id = o.id AND s.status = 'pending') AS pending,
         p.id AS pay_id, p.kind AS pay_kind, p.status AS pay_status, p.amount_birr AS pay_amount,
         p.reference AS pay_reference, p.seats AS pay_seats, p.submitted_at AS pay_submitted_at,
         p.cycle AS pay_cycle, p.method AS pay_method
  FROM aac_orgs o
  LEFT JOIN aac_accounts a ON a.id = o.admin_account_id
  LEFT JOIN LATERAL (
    SELECT * FROM aac_org_payments WHERE org_id = o.id AND status IN ('awaiting_payment', 'submitted')
    ORDER BY id DESC LIMIT 1) p ON true`;

async function decidePayment(request, env, q, h, core, admin, orgId, paymentId) {
  const body = await core.readJson(request);
  const action = String(body?.action ?? '');
  const note = cleanText(body?.note, 200);
  const now = Date.now();
  if (action === 'reject') {
    const res = await q(
      `UPDATE aac_org_payments SET status = 'rejected', decided_at = $3, decided_by = $4, note = $5
       WHERE id = $1 AND org_id = $2 AND status = 'submitted' RETURNING *;`,
      [paymentId, orgId, now, admin.id, note],
    );
    const row = (res.rows || [])[0];
    if (!row) return core.json({ error: 'That payment is not waiting for review.' }, 409, h);
    const org = await loadOrg(q, orgId);
    await recordHistory(q, orgId, 'payment_rejected', org, n(row.amount_birr), note || `Reference ${row.reference} rejected`);
    await logOrg(q, orgId, admin, 'payment_rejected', `payment ${paymentId}`, note);
    await core.audit(env, core.sql, admin.id, 'admin_org_payment_reject', orgId, `payment ${paymentId}`);
    return core.json({ ok: true }, 200, h);
  }
  if (action !== 'confirm') return core.json({ error: 'unknown action' }, 400, h);

  // One statement: mark the payment confirmed AND apply its effect to the org.
  const res = await q(
    `WITH p AS (
       UPDATE aac_org_payments SET status = 'confirmed', decided_at = $3::bigint, decided_by = $4::text, note = $5::text,
              period_start = CASE WHEN kind = 'seat_increase' THEN NULL ELSE $3::bigint END,
              period_end = CASE WHEN kind = 'seat_increase' THEN NULL
                           ELSE GREATEST($3::bigint, COALESCE((SELECT next_billing_at FROM aac_orgs WHERE id = $2::text), 0)) + period_days::bigint * $6::bigint END
       WHERE id = $1::bigint AND org_id = $2::text AND status = 'submitted' RETURNING *),
     o AS (
       UPDATE aac_orgs SET
         status = CASE WHEN p.kind IN ('initial', 'renewal') THEN 'active' ELSE aac_orgs.status END,
         seats = CASE WHEN p.kind = 'seat_increase' THEN p.seats ELSE aac_orgs.seats END,
         price_per_seat_birr = CASE WHEN p.kind IN ('initial', 'renewal') THEN p.price_per_seat_birr ELSE aac_orgs.price_per_seat_birr END,
         billing_cycle = CASE WHEN p.kind IN ('initial', 'renewal') THEN p.cycle ELSE aac_orgs.billing_cycle END,
         subscription_started_at = COALESCE(aac_orgs.subscription_started_at, CASE WHEN p.kind = 'initial' THEN $3::bigint END),
         next_billing_at = CASE WHEN p.kind IN ('initial', 'renewal') THEN p.period_end ELSE aac_orgs.next_billing_at END,
         cancel_at_period_end = CASE WHEN p.kind IN ('initial', 'renewal') THEN false ELSE aac_orgs.cancel_at_period_end END
       FROM p WHERE aac_orgs.id = p.org_id RETURNING aac_orgs.*)
     SELECT o.*, (SELECT kind FROM p) AS pay_kind, (SELECT amount_birr FROM p) AS pay_amount FROM o;`,
    [paymentId, orgId, now, admin.id, note, DAY_MS],
  );
  const org = (res.rows || [])[0];
  if (!org) return core.json({ error: 'That payment is not waiting for review.' }, 409, h);
  const created = await ensureSeats(env, q, orgId, n(org.seats));
  await recordHistory(q, orgId, `${org.pay_kind}_confirmed`, org, n(org.pay_amount), `${created} seat code(s) generated`);
  await logOrg(q, orgId, admin, 'payment_confirmed', `payment ${paymentId}`, `${org.pay_kind}, ${org.pay_amount} ETB`);
  await core.audit(env, core.sql, admin.id, 'admin_org_payment_confirm', orgId, `payment ${paymentId} ${org.pay_kind}`);
  const pricing = await getSettings(env, q);
  return core.json({ ok: true, organization: orgSummary(org, pricing.yearly_months_charged) }, 200, h);
}

export async function ownerSettingsView(env, q) {
  const p = await getSettings(env, q);
  return { ...p, ...pricingPublic(p), methods: p.methods };
}

/** /api/admin/orgs*, /api/admin/clinic-settings. Caller is an active app admin. */
export async function handleAppAdminOrgRoutes(request, env, url, headers, sql, admin, core) {
  const path = url.pathname;
  const isOrgPath = path === '/api/admin/orgs' || path.startsWith('/api/admin/orgs/') || path === '/api/admin/clinic-settings';
  if (!isOrgPath) return null;
  const q = (text, params = []) => sql(env.DATABASE_URL, text, params);
  const method = request.method;

  if (path === '/api/admin/clinic-settings') {
    if (method === 'GET') {
      return core.json(await ownerSettingsView(env, q), 200, headers);
    }
    if (method === 'POST') {
      const body = await core.readJson(request);
      if (!body) return core.json({ error: 'invalid JSON' }, 400, headers);
      let updates;
      try {
        updates = parseOwnerSettings(body);
      } catch (err) {
        return core.json({ error: err.message }, 400, headers);
      }
      await saveSettings(q, updates);
      await core.audit(env, core.sql, admin.id, 'admin_billing_settings', Object.keys(updates).join(','));
      return core.json({ ...(await ownerSettingsView(env, q)) }, 200, headers);
    }
  }

  if (path === '/api/admin/orgs' && method === 'GET') {
    const status = cleanText(url.searchParams.get('status'), 30);
    const [res, pricing] = await Promise.all([
      q(`${ADMIN_ORG_SELECT} ORDER BY (p.status = 'submitted') DESC NULLS LAST, o.created_at DESC LIMIT 500;`),
      getSettings(env, q),
    ]);
    let orgs = (res.rows || []).map((r) => adminOrgRow(r, pricing.yearly_months_charged));
    if (status) orgs = orgs.filter((o) => o.status === status);
    return core.json(
      { organizations: orgs, awaiting_review: orgs.filter((o) => o.open_payment?.status === 'submitted').length },
      200,
      headers,
    );
  }

  let m = /^\/api\/admin\/orgs\/(ORG[A-Z0-9]+)$/.exec(path);
  if (m && method === 'GET') {
    const [res, pricing] = await Promise.all([
      q(`${ADMIN_ORG_SELECT} WHERE o.id = $1;`, [m[1]]),
      getSettings(env, q),
    ]);
    const row = (res.rows || [])[0];
    if (!row) return core.json({ error: 'organization not found' }, 404, headers);
    const [payments, log] = await Promise.all([
      q('SELECT * FROM aac_org_payments WHERE org_id = $1 ORDER BY id DESC LIMIT 50;', [m[1]]),
      q('SELECT * FROM aac_org_log WHERE org_id = $1 ORDER BY id DESC LIMIT 30;', [m[1]]),
    ]);
    return core.json(
      {
        organization: adminOrgRow(row, pricing.yearly_months_charged),
        payments: (payments.rows || []).map(paymentRow),
        log: (log.rows || []).map(logRow),
      },
      200,
      headers,
    );
  }
  m = /^\/api\/admin\/orgs\/(ORG[A-Z0-9]+)\/payments\/(\d+)$/.exec(path);
  if (m && method === 'POST') return decidePayment(request, env, q, headers, core, admin, m[1], Number(m[2]));
  m = /^\/api\/admin\/orgs\/(ORG[A-Z0-9]+)\/status$/.exec(path);
  if (m && method === 'POST') {
    const body = await core.readJson(request);
    const action = String(body?.action ?? '');
    const org = await loadOrg(q, m[1]);
    if (!org) return core.json({ error: 'organization not found' }, 404, headers);
    if (action === 'suspend') {
      const upd = await q(`UPDATE aac_orgs SET status = 'suspended' WHERE id = $1 RETURNING *;`, [m[1]]);
      await recordHistory(q, m[1], 'suspended_by_owner', (upd.rows || [])[0], 0, cleanText(body?.note, 200));
      await logOrg(q, m[1], admin, 'org_suspended', m[1], cleanText(body?.note, 200));
    } else if (action === 'reinstate') {
      if (org.status !== 'suspended') return core.json({ error: 'Organization is not suspended.' }, 409, headers);
      const next = org.subscription_started_at ? 'active' : 'pending_payment';
      const upd = await q('UPDATE aac_orgs SET status = $2 WHERE id = $1 RETURNING *;', [m[1], next]);
      await recordHistory(q, m[1], 'reinstated_by_owner', (upd.rows || [])[0]);
      await logOrg(q, m[1], admin, 'org_reinstated', m[1]);
    } else {
      return core.json({ error: 'unknown action' }, 400, headers);
    }
    await core.audit(env, core.sql, admin.id, `admin_org_${action}`, m[1]);
    return core.json({ ok: true }, 200, headers);
  }
  return core.json({ error: 'not found' }, 404, headers);
}
