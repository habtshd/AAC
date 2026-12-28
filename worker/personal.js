// Independent caregiver subscriptions (monthly / yearly), verified by the
// app owner. Same model as the clinic billing:
//
//   * The app only ever submits a receipt reference. It never activates or
//     extends anything itself.
//   * Only an app Admin can confirm a payment. Confirmation marks the payment
//     and extends the subscription in ONE atomic statement.
//   * Price, yearly discount and payment methods come from server settings
//     (see billing.js). No payment gateway exists; nothing is charged.
//
// Routes:   /api/auth/billing/plans         (public)
//           /api/auth/billing/{me,checkout,payments/:id/reference,payments/:id/cancel}
//           /api/admin/billing/payments[/:id]   (app Admin only)

import { runSchema } from './schema.js';
import {
  cycleDays, findMethod, loadPricing, normalizeCycle, parseReceiptImage, pricingPublic, RECEIPT_TABLE_SQL,
  saveReceipt, unitAmount, verifyReceiptWithPython,
} from './billing.js';
import { caregiverAccess } from './clinic.js';
import { CLINIC_DEVICE_LIMIT, DEVICE_LIMIT, claimDevice } from './devices.js';

const DAY_MS = 86400000;
let _ready = false;

const n = (v) => Number(v ?? 0);
const nOrNull = (v) => (v === null || v === undefined ? null : Number(v));
const clean = (v, max) => String(v ?? '').replace(/[\u0000-\u001f]/g, ' ').trim().slice(0, max);

export async function ensurePersonalSchema(env, sql) {
  if (_ready) return;
  const statements = [];
  const run = (text) => statements.push(text);
  run(`CREATE TABLE IF NOT EXISTS aac_app_settings (
    key TEXT PRIMARY KEY, value TEXT NOT NULL DEFAULT '', updated_at BIGINT NOT NULL DEFAULT 0);`);
  run(`CREATE TABLE IF NOT EXISTS aac_user_subs (
    account_id TEXT PRIMARY KEY,
    cycle TEXT NOT NULL DEFAULT 'monthly',
    started_at BIGINT NOT NULL,
    expires_at BIGINT NOT NULL,
    updated_at BIGINT NOT NULL
  );`);
  run(`CREATE TABLE IF NOT EXISTS aac_user_payments (
    id BIGSERIAL PRIMARY KEY,
    account_id TEXT NOT NULL,
    cycle TEXT NOT NULL,
    period_days INT NOT NULL,
    price_birr INT NOT NULL,
    amount_birr INT NOT NULL,
    method TEXT NOT NULL DEFAULT '',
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
  run(`CREATE UNIQUE INDEX IF NOT EXISTS aac_user_payments_open_uq ON aac_user_payments (account_id)
    WHERE status IN ('awaiting_payment', 'submitted');`);
  run(`CREATE UNIQUE INDEX IF NOT EXISTS aac_user_payments_ref_uq ON aac_user_payments (lower(reference))
    WHERE reference <> '' AND status IN ('submitted', 'confirmed');`);
  run(RECEIPT_TABLE_SQL);
  await runSchema(env, sql, statements);
  _ready = true;
}

function paymentRow(r) {
  return {
    id: n(r.id),
    cycle: normalizeCycle(r.cycle),
    period_days: n(r.period_days),
    price_birr: n(r.price_birr),
    amount_birr: n(r.amount_birr),
    method: r.method || '',
    reference: r.reference,
    status: r.status,
    created_at: n(r.created_at),
    submitted_at: nOrNull(r.submitted_at),
    decided_at: nOrNull(r.decided_at),
    note: r.note,
    period_start: nOrNull(r.period_start),
    period_end: nOrNull(r.period_end),
  };
}

function subscriptionView(row, now = Date.now()) {
  if (!row) return { active: false, plan: 'free', cycle: null, started_at: null, expires_at: null, days_left: 0 };
  const exp = n(row.expires_at);
  const active = exp > now;
  return {
    active,
    plan: active ? 'pro' : 'free',
    cycle: normalizeCycle(row.cycle),
    started_at: n(row.started_at),
    expires_at: exp,
    days_left: active ? Math.ceil((exp - now) / DAY_MS) : 0,
  };
}

async function view(env, sql, q, account, extra = {}) {
  const [sub, pays, pricing, status] = await Promise.all([
    q('SELECT * FROM aac_user_subs WHERE account_id = $1;', [account.id]),
    q('SELECT * FROM aac_user_payments WHERE account_id = $1 ORDER BY id DESC LIMIT 50;', [account.id]),
    loadPricing(env, q),
    planStatus(env, sql, account),
  ]);
  const payments = (pays.rows || []).map(paymentRow);
  return {
    subscription: subscriptionView((sub.rows || [])[0]),
    open_payment: payments.find((p) => p.status === 'awaiting_payment' || p.status === 'submitted') || null,
    payments,
    pricing: pricingPublic(pricing),
    // Paid, but already in use on the allowed number of other devices.
    device_blocked: status.device_blocked === true,
    ...extra,
  };
}

function conflict(err) {
  const m = String(err?.message ?? err);
  if (/aac_user_payments_open_uq/.test(m)) return 'You already have an open payment. Finish or cancel it first.';
  if (/aac_user_payments_ref_uq/.test(m)) return 'That receipt reference was already submitted.';
  return null;
}

export const FREE_DAYS = 30;

/**
 * The one place that decides an account's plan. Days are counted on the
 * server clock from the day the account was created.
 */
export async function planStatus(env, sql, account, now = Date.now()) {
  const q = (text, params = []) => sql(env.DATABASE_URL, text, params);
  const freeEnds = n(account.created_at) + FREE_DAYS * DAY_MS;
  const out = (plan, extra = {}) => ({
    plan,
    server_now: now,
    free_ends_at: freeEnds,
    free_days_left: Math.max(0, Math.ceil((freeEnds - now) / DAY_MS)),
    paid_until: null,
    cycle: null,
    ...extra,
  });

  const pro = async (extra) => {
    if (await claimDevice(q, account, now)) return out('pro', extra);
    return out(freeEnds > now ? 'free' : 'free_ended', { device_blocked: true, device_limit: DEVICE_LIMIT });
  };

  if (account.role === 'admin') return out('admin');
  if (account.org_id) {
    const access = await caregiverAccess(env, sql, account);
    // A clinic admin is not a seat member, so look at the organization itself.
    const org = (await q('SELECT status, next_billing_at, admin_account_id FROM aac_orgs WHERE id = $1;', [account.org_id])).rows?.[0];
    const adminPaid = org?.admin_account_id === account.id && ['active', 'past_due'].includes(org.status);
    if (adminPaid) return out('clinic', { paid_until: nOrNull(org?.next_billing_at) });
    if (access.allowed) {
      if (await claimDevice(q, account, now, CLINIC_DEVICE_LIMIT)) {
        return out('clinic', { paid_until: nOrNull(org?.next_billing_at) });
      }
      return out(freeEnds > now ? 'free' : 'free_ended', {
        device_blocked: true,
        device_limit: CLINIC_DEVICE_LIMIT,
      });
    }
  }

  const sub = (await q('SELECT cycle, expires_at FROM aac_user_subs WHERE account_id = $1;', [account.id])).rows?.[0];
  if (sub && n(sub.expires_at) > now) {
    return pro({ paid_until: n(sub.expires_at), cycle: normalizeCycle(sub.cycle) });
  }
  // PRO granted by the owner in the admin portal is stored by phone.
  if (account.phone) {
    let grant;
    try {
      grant = (await q(
        `SELECT plan, expires_at FROM aac_pro_subscriptions
         WHERE phone = $1 AND status = 'active' AND plan <> 'pro_trial';`,
        // The grant column holds 20 characters; device accounts are longer.
        [String(account.phone).slice(0, 20)],
      )).rows?.[0];
    } catch (_) {
      // The table only exists once the older routes have run.
    }
    const until = grant ? new Date(grant.expires_at).getTime() : 0;
    if (until > now) {
      return pro({ paid_until: until, cycle: grant.plan === 'pro_yearly' ? 'yearly' : 'monthly' });
    }
  }
  return out(freeEnds > now ? 'free' : 'free_ended');
}

/** Signed-in caregiver billing. Returns null when the path is not ours. */
export async function handleBillingRoutes(request, env, url, headers, sql, account, core) {
  const path = url.pathname;
  if (!path.startsWith('/api/auth/billing/')) return null;
  const q = (text, params = []) => sql(env.DATABASE_URL, text, params);
  const method = request.method;

  if (path === '/api/auth/billing/plans' && method === 'GET') {
    return core.json(pricingPublic(await loadPricing(env, q)), 200, headers);
  }
  if (!account) return core.json({ error: 'Sign in required.' }, 401, headers);
  if (account.org_id) {
    return core.json({ error: 'Clinic accounts are billed through the clinic. Use the Clinical portal.' }, 403, headers);
  }

  if (path === '/api/auth/billing/me' && method === 'GET') {
    return core.json(await view(env, sql, q, account), 200, headers);
  }

  if (path === '/api/auth/billing/checkout' && method === 'POST') {
    const body = (await core.readJson(request)) || {};
    const cycle = normalizeCycle(body.cycle, '');
    if (!cycle) return core.json({ error: 'Choose a monthly or yearly plan.' }, 400, headers);
    const pricing = await loadPricing(env, q);
    const amount = unitAmount(pricing.personal_price_birr, cycle, pricing.yearly_months_charged);
    try {
      await q(
        `INSERT INTO aac_user_payments (account_id, cycle, period_days, price_birr, amount_birr, created_at)
         VALUES ($1, $2, $3, $4, $5, $6);`,
        [account.id, cycle, cycleDays(cycle), pricing.personal_price_birr, amount, Date.now()],
      );
    } catch (err) {
      const msg = conflict(err);
      if (msg) return core.json({ error: msg }, 409, headers);
      throw err;
    }
    return core.json(await view(env, sql, q, account), 201, headers);
  }

  let m = /^\/api\/auth\/billing\/payments\/(\d+)\/reference$/.exec(path);
  if (m && method === 'POST') {
    const body = (await core.readJson(request)) || {};
    const pricing = await loadPricing(env, q);
    const pm = findMethod(pricing, body.method);
    if (!pm) return core.json({ error: 'Choose how you paid (one of the listed payment methods).' }, 400, headers);
    let image;
    try {
      image = parseReceiptImage(body.receipt_image);
    } catch (err) {
      return core.json({ error: err.message }, 400, headers);
    }
    const reference = clean(body.reference, 64);
    if (!reference && !image) {
      return core.json({ error: 'Enter the receipt or transaction reference, or attach a receipt picture.' }, 400, headers);
    }
    if (reference && (reference.length < 4 || !/^[A-Za-z0-9 _./-]+$/.test(reference))) {
      return core.json({ error: 'Enter the receipt or transaction reference (at least 4 letters or numbers).' }, 400, headers);
    }
    const pyCheck = image
      ? await verifyReceiptWithPython(env, {
          image,
          expectedReference: reference || null,
          expectedAmountBirr: null,
        })
      : null;
    const effectiveRef = reference || pyCheck?.extracted_reference || `IMG-${Number(m[1])}`;
    let res;
    try {
      res = await q(
        `UPDATE aac_user_payments SET reference = $3, method = $4, status = 'submitted', submitted_at = $5
         WHERE id = $1 AND account_id = $2 AND status = 'awaiting_payment' RETURNING id;`,
        [Number(m[1]), account.id, effectiveRef, pm.id, Date.now()],
      );
    } catch (err) {
      const msg = conflict(err);
      if (msg) return core.json({ error: msg }, 409, headers);
      throw err;
    }
    if (!(res.rows || []).length) return core.json({ error: 'This payment cannot accept a reference.' }, 409, headers);
    if (image) await saveReceipt(q, 'user', Number(m[1]), image);
    await core.audit(env, sql, account.id, 'billing_reference', `payment ${m[1]}`, `${pm.id} ${effectiveRef}`);
    return core.json(await view(env, sql, q, account), 200, headers);
  }

  m = /^\/api\/auth\/billing\/payments\/(\d+)\/cancel$/.exec(path);
  if (m && method === 'POST') {
    const res = await q(
      `DELETE FROM aac_user_payments WHERE id = $1 AND account_id = $2 AND status = 'awaiting_payment' RETURNING id;`,
      [Number(m[1]), account.id],
    );
    if (!(res.rows || []).length) return core.json({ error: 'Only unpaid payments can be cancelled.' }, 409, headers);
    return core.json(await view(env, sql, q, account), 200, headers);
  }
  return core.json({ error: 'not found' }, 404, headers);
}

/** Owner side: review submitted receipts. Caller is an active app Admin. */
export async function handleAdminBillingRoutes(request, env, url, headers, sql, admin, core) {
  const path = url.pathname;
  if (!path.startsWith('/api/admin/billing/')) return null;
  const q = (text, params = []) => sql(env.DATABASE_URL, text, params);
  const method = request.method;

  if (path === '/api/admin/billing/payments' && method === 'GET') {
    const status = clean(url.searchParams.get('status'), 20);
    const params = [];
    let where = '';
    if (status) {
      params.push(status);
      where = 'WHERE p.status = $1';
    }
    const res = await q(
      `SELECT p.*, a.phone, a.display_name FROM aac_user_payments p
         LEFT JOIN aac_accounts a ON a.id = p.account_id ${where}
        ORDER BY (p.status = 'submitted') DESC, p.id DESC LIMIT 200;`,
      params,
    );
    const rows = (res.rows || []).map((r) => ({
      ...paymentRow(r),
      account_id: r.account_id,
      name: r.display_name || '',
      phone: core.maskPhone ? core.maskPhone(r.phone) : '',
    }));
    return core.json({ payments: rows, awaiting_review: rows.filter((r) => r.status === 'submitted').length }, 200, headers);
  }

  const receipt = /^\/api\/admin\/billing\/receipts\/(user|org)\/(\d+)$/.exec(path);
  if (receipt && method === 'GET') {
    const res = await q('SELECT image FROM aac_payment_receipts WHERE kind = $1 AND payment_id = $2;', [
      receipt[1], Number(receipt[2]),
    ]);
    const image = res.rows?.[0]?.image;
    if (!image) return core.json({ error: 'No picture was attached to this payment.' }, 404, headers);
    return core.json({ image }, 200, headers);
  }

  const m = /^\/api\/admin\/billing\/payments\/(\d+)$/.exec(path);
  if (m && method === 'POST') {
    const body = (await core.readJson(request)) || {};
    const action = String(body.action ?? '');
    const note = clean(body.note, 200);
    const id = Number(m[1]);
    const now = Date.now();
    if (action === 'reject') {
      const res = await q(
        `UPDATE aac_user_payments SET status = 'rejected', decided_at = $2, decided_by = $3, note = $4
         WHERE id = $1 AND status = 'submitted' RETURNING id;`,
        [id, now, admin.id, note],
      );
      if (!(res.rows || []).length) return core.json({ error: 'That payment is not waiting for review.' }, 409, headers);
      await core.audit(env, sql, admin.id, 'admin_billing_reject', `payment ${id}`, note);
      return core.json({ ok: true }, 200, headers);
    }
    if (action !== 'confirm') return core.json({ error: 'unknown action' }, 400, headers);
    // Atomic: confirm the payment and extend the subscription together.
    // A renewal stacks on any unexpired time, so paying early loses nothing.
    const res = await q(
      `WITH p AS (
         UPDATE aac_user_payments SET status = 'confirmed', decided_at = $2::bigint, decided_by = $3::text, note = $4::text,
                period_start = $2::bigint,
                period_end = GREATEST($2::bigint, COALESCE((SELECT expires_at FROM aac_user_subs s WHERE s.account_id = aac_user_payments.account_id), 0))
                             + period_days::bigint * $5::bigint
         WHERE id = $1::bigint AND status = 'submitted' RETURNING *),
       s AS (
         INSERT INTO aac_user_subs (account_id, cycle, started_at, expires_at, updated_at)
         SELECT account_id, cycle, $2::bigint, period_end, $2::bigint FROM p
         ON CONFLICT (account_id) DO UPDATE SET cycle = EXCLUDED.cycle, expires_at = EXCLUDED.expires_at,
           started_at = CASE WHEN aac_user_subs.expires_at > $2::bigint THEN aac_user_subs.started_at ELSE $2::bigint END,
           updated_at = $2::bigint
         RETURNING *)
       SELECT s.account_id, s.expires_at FROM s;`,
      [id, now, admin.id, note, DAY_MS],
    );
    const row = (res.rows || [])[0];
    if (!row) return core.json({ error: 'That payment is not waiting for review.' }, 409, headers);
    await core.audit(env, sql, admin.id, 'admin_billing_confirm', `payment ${id}`, row.account_id);
    return core.json({ ok: true, expires_at: n(row.expires_at) }, 200, headers);
  }
  return core.json({ error: 'not found' }, 404, headers);
}
