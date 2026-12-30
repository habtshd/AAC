// Owner Admin Portal API: dashboard, user management, analytics, activity feed
// and application info. Mounted by auth.js under /api/admin/*, only AFTER the
// caller has been authenticated as an active admin (role is read from the
// database on every request, never from the token or the client).
//
// Everything returned here is computed from real rows:
//   aac_accounts              registered accounts (phone + PIN sign-in)
//   aac_pro_subscriptions     PRO / trial subscriptions, keyed by phone
//   aac_subscription_history  every change to a subscription row (DB trigger)
//   aac_activity_days         one row per account per day it was active
//   aac_audit_log             sign-ins, registrations and admin actions
//   aac_users                 anonymous devices (no account)
//
// Subscriptions are linked to accounts by the last 9 digits of the phone
// number, so "0911 234 567" and "+251 911 234 567" refer to the same person.

import { DEVICE_LIMIT, listAccountDevices, removeAccountDevice } from './devices.js';

const DAY_MS = 86400000;
const ONLINE_WINDOW_MS = 5 * 60 * 1000;
const ACTIVE_WINDOW_MS = 30 * DAY_MS;
const TRIAL_PLAN = 'pro_trial';
const PAID_PLANS = ['pro_monthly', 'pro_yearly'];
const PLAN_DAYS = { pro_monthly: 30, pro_yearly: 365 };

const PH = (col) => `right(regexp_replace(COALESCE(${col}, ''), '[^0-9]', '', 'g'), 9)`;
const phoneMatches = (pCol, aCol) =>
  `(${aCol} IS NOT NULL AND (${pCol} = left(${aCol}, 20) OR (${aCol} NOT LIKE 'device:%' AND length(${PH(aCol)}) = 9 AND ${PH(pCol)} = ${PH(aCol)})))`;

// Excludes admin accounts and unconfirmed bulk-converted ghost rows from
// headline growth, DAU/WAU/MAU, and retention KPIs so metrics reflect real users.
const realAccountFilter = (alias = '') => {
  const p = alias ? `${alias}.` : '';
  return `COALESCE(${p}account_state, CASE WHEN ${p}role = 'admin' THEN 'test' WHEN COALESCE(${p}auto_created, false) = true AND COALESCE(${p}must_confirm, false) = true THEN 'unconfirmed' ELSE 'confirmed' END) = 'confirmed'`;
};
const REAL_ACCOUNT_FILTER = realAccountFilter();

// One row per account with its current subscription tier (merges personal
// billing in aac_user_subs and legacy/admin grants in aac_pro_subscriptions).
const USERS_CTE = `
  SELECT a.id, a.display_name, a.phone, a.role, a.status, a.created_at,
         a.last_login_at, a.last_seen_at, a.locked_until,
         a.account_state,
         COALESCE(a.auto_created, false) AS auto_created,
         COALESCE(a.must_confirm, false) AS must_confirm,
         s.sub_plan, s.sub_status, s.amount_birr, s.transaction_id,
         s.sub_started_at,
         s.sub_expires_at,
         CASE WHEN s.sub_expires_at IS NULL
                   OR s.sub_expires_at <= (extract(epoch FROM now()) * 1000)::bigint
                   OR s.sub_status = 'cancelled' THEN 'free'
              WHEN s.sub_plan = '${TRIAL_PLAN}' THEN 'trial'
              ELSE 'pro' END AS tier
  FROM aac_accounts a
  LEFT JOIN LATERAL (
    SELECT * FROM (
      SELECT ('pro_' || CASE WHEN us.cycle = 'yearly' THEN 'yearly' ELSE 'monthly' END) AS sub_plan,
             CASE WHEN us.expires_at > (extract(epoch FROM now()) * 1000)::bigint THEN 'active' ELSE 'expired' END AS sub_status,
             COALESCE((SELECT up.amount_birr FROM aac_user_payments up
                       WHERE up.account_id = a.id AND up.status = 'confirmed'
                       ORDER BY up.decided_at DESC NULLS LAST, up.id DESC LIMIT 1), 0) AS amount_birr,
             COALESCE((SELECT up.reference FROM aac_user_payments up
                       WHERE up.account_id = a.id AND up.status = 'confirmed'
                       ORDER BY up.decided_at DESC NULLS LAST, up.id DESC LIMIT 1), 'BILLING') AS transaction_id,
             us.started_at AS sub_started_at,
             us.expires_at AS sub_expires_at
      FROM aac_user_subs us
      WHERE us.account_id = a.id
      UNION ALL
      SELECT p.plan AS sub_plan,
             p.status AS sub_status,
             p.amount_birr,
             p.transaction_id,
             (extract(epoch FROM p.purchased_at) * 1000)::bigint AS sub_started_at,
             (extract(epoch FROM p.expires_at) * 1000)::bigint AS sub_expires_at
      FROM aac_pro_subscriptions p
      WHERE ${phoneMatches('p.phone', 'a.phone')}
    ) candidates
    ORDER BY (candidates.sub_expires_at > (extract(epoch FROM now()) * 1000)::bigint
              AND candidates.sub_status <> 'cancelled') DESC,
             candidates.sub_expires_at DESC
    LIMIT 1
  ) s ON true`;

let _portalSchemaReady = false;

async function ensurePortalSchema(env, sql) {
  if (_portalSchemaReady) return;
  const run = (text) => sql(env.DATABASE_URL, text);
  // Same definition the app uses; created here so the portal works even
  // before the first purchase.
  await run(`CREATE TABLE IF NOT EXISTS aac_user_subs (
    account_id TEXT PRIMARY KEY,
    cycle TEXT NOT NULL DEFAULT 'monthly',
    started_at BIGINT NOT NULL,
    expires_at BIGINT NOT NULL,
    updated_at BIGINT NOT NULL
  );`);
  await run(`CREATE TABLE IF NOT EXISTS aac_user_payments (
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
  await run(`CREATE TABLE IF NOT EXISTS aac_pro_subscriptions (
    id SERIAL PRIMARY KEY,
    phone VARCHAR(20) NOT NULL UNIQUE,
    plan VARCHAR(32) NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'active',
    purchase_token TEXT NOT NULL,
    transaction_id TEXT NOT NULL,
    amount_birr INTEGER NOT NULL,
    purchased_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ NOT NULL,
    verified_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
  );`);
  await run(`CREATE TABLE IF NOT EXISTS aac_subscription_history (
    id BIGSERIAL PRIMARY KEY,
    at BIGINT NOT NULL,
    phone TEXT NOT NULL,
    plan TEXT NOT NULL,
    status TEXT NOT NULL,
    expires_at BIGINT,
    amount_birr INT NOT NULL DEFAULT 0,
    transaction_id TEXT NOT NULL DEFAULT '',
    event TEXT NOT NULL
  );`);
  // Records every change to a subscription row, including the ones the app
  // writes directly, so trial -> PRO conversions can be measured.
  await run(`CREATE OR REPLACE FUNCTION aac_log_subscription() RETURNS trigger AS $fn$
    BEGIN
      INSERT INTO aac_subscription_history
        (at, phone, plan, status, expires_at, amount_birr, transaction_id, event)
      VALUES (
        (extract(epoch FROM clock_timestamp()) * 1000)::bigint,
        NEW.phone, NEW.plan, NEW.status,
        (extract(epoch FROM NEW.expires_at) * 1000)::bigint,
        NEW.amount_birr, NEW.transaction_id,
        CASE WHEN TG_OP = 'INSERT' THEN 'started'
             WHEN NEW.plan IS DISTINCT FROM OLD.plan
               OR NEW.purchased_at IS DISTINCT FROM OLD.purchased_at THEN 'purchased'
             ELSE 'modified' END);
      RETURN NEW;
    END
    $fn$ LANGUAGE plpgsql;`);
  await run(`DO $do$
    BEGIN
      IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname = 'aac_sub_history') THEN
        CREATE TRIGGER aac_sub_history AFTER INSERT OR UPDATE ON aac_pro_subscriptions
          FOR EACH ROW EXECUTE FUNCTION aac_log_subscription();
      END IF;
    END
    $do$;`);
  // Baseline: subscriptions that existed before history tracking began.
  await run(`INSERT INTO aac_subscription_history
      (at, phone, plan, status, expires_at, amount_birr, transaction_id, event)
    SELECT (extract(epoch FROM s.purchased_at) * 1000)::bigint, s.phone, s.plan, s.status,
           (extract(epoch FROM s.expires_at) * 1000)::bigint, s.amount_birr, s.transaction_id, 'baseline'
    FROM aac_pro_subscriptions s
    WHERE NOT EXISTS (SELECT 1 FROM aac_subscription_history h WHERE h.phone = s.phone);`);
  // Anonymous-device table is owned by index.js; make sure the columns the
  // portal reads exist (ignored if the table has not been created yet).
  try {
    await run('ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS legacy_id TEXT;');
    await run("ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS account_type TEXT NOT NULL DEFAULT 'caregiver';");
    await run("ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS display_name TEXT NOT NULL DEFAULT '';");
  } catch (_) {
    // aac_users does not exist yet: there are no devices to list.
  }
  _portalSchemaReady = true;
}

function intParam(url, name, def, min, max) {
  const raw = url.searchParams.get(name);
  const n = raw == null || raw === '' ? def : Number(raw);
  if (!Number.isFinite(n)) return def;
  return Math.min(max, Math.max(min, Math.trunc(n)));
}

function dayStartMs(idx, tzMin) {
  return idx * DAY_MS - tzMin * 60000;
}

function boundaries(now, deps) {
  const tz = deps.reportTzMin;
  const today = deps.dayIndex(now);
  const weekStart = today - ((today + 3) % 7); // Monday
  const local = new Date(now + tz * 60000);
  const monthStart = Date.UTC(local.getUTCFullYear(), local.getUTCMonth(), 1) - tz * 60000;
  return {
    todayIdx: today,
    today: dayStartMs(today, tz),
    week: dayStartMs(weekStart, tz),
    month: monthStart,
  };
}

function userRow(r, deps, now, full = false) {
  const expires = r.sub_expires_at == null ? null : Number(r.sub_expires_at);
  const tier = r.tier;
  let payment = null;
  if (tier === 'trial') payment = 'free_trial';
  else if (tier === 'pro') {
    payment = String(r.transaction_id || '').startsWith('ADMIN:') ? 'admin_grant' : 'reference_recorded';
  }
  const lastSeen = r.last_seen_at == null ? null : Number(r.last_seen_at);
  const lastLogin = r.last_login_at == null ? null : Number(r.last_login_at);
  const lastActive = Math.max(lastSeen ?? 0, lastLogin ?? 0) || null;
  return {
    id: r.id,
    name: r.display_name,
    phone: full ? r.phone : deps.maskPhone(r.phone),
    role: r.role,
    status: r.status,
    locked: Number(r.locked_until || 0) > now,
    tier,
    created_at: Number(r.created_at),
    last_login_at: lastLogin,
    last_seen_at: lastSeen,
    last_active_at: lastActive,
    online: lastSeen != null && now - lastSeen <= ONLINE_WINDOW_MS,
    subscription: r.sub_plan
      ? {
          plan: r.sub_plan,
          status: tier === 'free' ? (r.sub_status === 'cancelled' ? 'cancelled' : 'expired') : 'active',
          started_at: r.sub_started_at == null ? null : Number(r.sub_started_at),
          expires_at: expires,
          days_left: tier === 'free' || expires == null ? 0 : Math.max(0, Math.ceil((expires - now) / DAY_MS)),
          amount_birr: Number(r.amount_birr || 0),
          payment,
        }
      : null,
  };
}

async function counts(q, now, deps) {
  const b = boundaries(now, deps);
  const res = await q(
    `WITH u AS (${USERS_CTE})
     SELECT count(*) FILTER (WHERE ${REAL_ACCOUNT_FILTER}) AS total,
       count(*) FILTER (WHERE ${REAL_ACCOUNT_FILTER} AND status = 'active') AS active_status,
       count(*) FILTER (WHERE ${REAL_ACCOUNT_FILTER} AND status = 'pending') AS pending,
       count(*) FILTER (WHERE ${REAL_ACCOUNT_FILTER} AND status = 'suspended') AS suspended,
       count(*) FILTER (WHERE ${REAL_ACCOUNT_FILTER} AND locked_until > $6::bigint) AS locked,
       count(*) FILTER (WHERE ${REAL_ACCOUNT_FILTER} AND created_at >= $1::bigint) AS new_today,
       count(*) FILTER (WHERE ${REAL_ACCOUNT_FILTER} AND created_at >= $2::bigint) AS new_week,
       count(*) FILTER (WHERE ${REAL_ACCOUNT_FILTER} AND created_at >= $3::bigint) AS new_month,
       count(*) FILTER (WHERE ${REAL_ACCOUNT_FILTER} AND COALESCE(last_seen_at, 0) >= $4::bigint) AS online,
       count(*) FILTER (WHERE ${REAL_ACCOUNT_FILTER} AND GREATEST(COALESCE(last_seen_at, 0), COALESCE(last_login_at, 0)) >= $5::bigint) AS active_30d,
       count(*) FILTER (WHERE ${REAL_ACCOUNT_FILTER} AND tier = 'pro') AS pro,
       count(*) FILTER (WHERE ${REAL_ACCOUNT_FILTER} AND tier = 'trial') AS trial,
       count(*) FILTER (WHERE ${REAL_ACCOUNT_FILTER} AND tier = 'free') AS free
     FROM u;`,
    [b.today, b.week, b.month, now - ONLINE_WINDOW_MS, now - ACTIVE_WINDOW_MS, now],
  );
  const r = (res.rows || [])[0] || {};
  const n = (k) => Number(r[k] ?? 0);
  return {
    total: n('total'),
    active_accounts: n('active_status'),
    active_30d: n('active_30d'),
    pending: n('pending'),
    suspended: n('suspended'),
    locked: n('locked'),
    new_today: n('new_today'),
    new_week: n('new_week'),
    new_month: n('new_month'),
    online: n('online'),
    pro: n('pro'),
    trial: n('trial'),
    free: n('free'),
  };
}

async function registrationSeries(q, fromDay, toDay, deps) {
  const tz = deps.reportTzMin;
  const res = await q(
    `SELECT (created_at + $1::bigint) / 86400000 AS d, count(*) AS n
     FROM aac_accounts
     WHERE created_at >= $2::bigint AND created_at < $3::bigint
       AND ${REAL_ACCOUNT_FILTER}
     GROUP BY d;`,
    [tz * 60000, dayStartMs(fromDay, tz), dayStartMs(toDay + 1, tz)],
  );
  const map = new Map((res.rows || []).map((r) => [Number(r.d), Number(r.n)]));
  const out = [];
  for (let d = fromDay; d <= toDay; d++) out.push({ day: d, count: map.get(d) || 0 });
  return out;
}

async function trackingStart(q, deps) {
  const res = await q('SELECT min(day) AS d FROM aac_activity_days;');
  const d = (res.rows || [])[0]?.d;
  return d == null ? null : { day: Number(d), ms: dayStartMs(Number(d), deps.reportTzMin) };
}

// ----------------------------------------------------------------- devices

// "No-Account Devices": every anonymous device (aac_users row). A device is
//   none       - nothing created for it yet
//   pending    - an account was created automatically, credentials not yet confirmed
//   confirmed  - its owner confirmed their own username and password
//   registered - someone registered a normal account from it (no conversion row)
const ACTIVE_DEVICE_DAYS = 30;

function devicesCte(withWebState) {
  const web = withWebState
    ? `(SELECT (extract(epoch FROM w.updated_at) * 1000)::bigint FROM aac_web_state w WHERE w.id = u.id)`
    : 'NULL::bigint';
  const registered = `EXISTS (SELECT 1 FROM aac_accounts a
                           WHERE a.device_user_id <> ''
                             AND (a.device_user_id = u.id OR a.device_user_id = u.legacy_id))`;
  return `
  SELECT u.id, u.created_at, u.legacy_id, u.account_type, u.display_name,
         c.status AS conv_status, c.converted_at, c.confirmed_at, c.verified_at,
         ca.username AS conv_username,
         GREATEST(u.last_seen_at, ${web}, u.created_at) AS last_activity,
         CASE WHEN c.owner_id IS NOT NULL AND c.status = 'confirmed' THEN 'confirmed'
              WHEN c.owner_id IS NOT NULL THEN 'pending'
              WHEN ${registered} THEN 'registered'
              ELSE 'none' END AS conversion,
         (c.owner_id IS NOT NULL OR ${registered}) AS has_account
  FROM aac_users u
  LEFT JOIN aac_device_conversions c ON c.owner_id = u.id
  LEFT JOIN aac_accounts ca ON ca.id = c.account_id`;
}

// Falls back on databases that predate the web-state table, so the portal
// keeps working during a rollout.
async function withDevicesCte(fn) {
  let lastErr;
  for (const cte of [devicesCte(true), devicesCte(false)]) {
    try {
      return await fn(cte);
    } catch (err) {
      lastErr = err;
    }
  }
  throw lastErr;
}

const EMPTY_DEVICE_TOTALS = {
  total: 0, without_account: 0, active: 0, unconverted: 0, registered: 0, pending: 0,
  confirmed: 0, converted: 0, conversion_rate: 0, confirmation_rate: 0, active_days: ACTIVE_DEVICE_DAYS,
};

async function deviceTotals(q) {
  try {
    const cutoff = Date.now() - ACTIVE_DEVICE_DAYS * 86400000;
    return await withDevicesCte(async (cte) => {
      const r = await q(
        `WITH d AS (${cte})
         SELECT count(*) AS total,
                count(*) FILTER (WHERE NOT has_account) AS without_account,
                count(*) FILTER (WHERE last_activity >= $1) AS active,
                count(*) FILTER (WHERE conversion = 'pending') AS pending,
                count(*) FILTER (WHERE conversion = 'confirmed') AS confirmed,
                count(*) FILTER (WHERE conversion = 'registered') AS registered,
                count(*) FILTER (WHERE conversion = 'none') AS unconverted
         FROM d;`,
        [cutoff],
      );
      const row = (r.rows || [])[0] || {};
      const total = Number(row.total ?? 0);
      const pending = Number(row.pending ?? 0);
      const confirmed = Number(row.confirmed ?? 0);
      const converted = pending + confirmed;
      return {
        total,
        without_account: Number(row.without_account ?? 0),
        active: Number(row.active ?? 0),
        unconverted: Number(row.unconverted ?? 0),
        registered: Number(row.registered ?? 0),
        pending,
        confirmed,
        converted,
        conversion_rate: total ? converted / total : 0,
        confirmation_rate: converted ? confirmed / converted : 0,
        active_days: ACTIVE_DEVICE_DAYS,
      };
    });
  } catch (_) {
    return { ...EMPTY_DEVICE_TOTALS };
  }
}

// What a device added: custom words, categories and favourites (read-only).
async function deviceContent(q, id) {
  const dev = (
    await withDevicesCte((cte) => q(`WITH d AS (${cte}) SELECT * FROM d WHERE id = $1 OR legacy_id = $1 LIMIT 1;`, [id]))
  ).rows[0];
  if (!dev) return null;
  const owners = [dev.id, dev.legacy_id || dev.id];
  const safe = async (text) => {
    try {
      return (await q(text, owners)).rows || [];
    } catch (_) {
      return [];
    }
  };
  const [items, categories, favorites] = await Promise.all([
    safe(`SELECT id, payload, updated_at FROM aac_custom_items WHERE owner_id IN ($1, $2) ORDER BY updated_at DESC LIMIT 500;`),
    safe(`SELECT id, payload, updated_at FROM aac_categories WHERE owner_id IN ($1, $2) ORDER BY updated_at DESC LIMIT 200;`),
    safe(`SELECT tile_key, sort_order, created_at FROM aac_favorites WHERE owner_id IN ($1, $2) ORDER BY sort_order LIMIT 200;`),
  ]);
  return {
    device: {
      id: dev.id,
      name: dev.display_name || '',
      account_type: dev.account_type || 'caregiver',
      created_at: Number(dev.created_at),
      conversion: dev.conversion,
      username: dev.conv_username || null,
    },
    items: items.map((r) => ({ id: Number(r.id), updated_at: r.updated_at, ...(r.payload || {}) })),
    categories: categories.map((r) => ({ id: Number(r.id), updated_at: r.updated_at, ...(r.payload || {}) })),
    favorites: favorites.map((r) => ({
      tile_key: r.tile_key,
      sort_order: Number(r.sort_order),
      created_at: Number(r.created_at),
    })),
  };
}

async function devicePage(q, cte, where, params, pageParams, withContent) {
  const lim = params.length + 1;
  const count = await q(`WITH d AS (${cte}) SELECT count(*) AS n FROM d ${where};`, params);
  const base = `WITH d AS (${cte}),
    p AS (SELECT * FROM d ${where} ORDER BY created_at DESC, id LIMIT $${lim}::int OFFSET $${lim + 1}::int)`;
  const cnt = (t) => `(SELECT count(*) FROM ${t} x WHERE x.owner_id = p.id OR x.owner_id = p.legacy_id)`;
  const images = `(SELECT count(*) FROM (
      SELECT object_key AS k FROM aac_media_assets
       WHERE (owner_id = p.id OR owner_id = p.legacy_id) AND object_key LIKE 'images/%'
      UNION
      SELECT regexp_replace(image_path, '^.*/api/media/', '') FROM aac_shared_library
       WHERE (owner_id = p.id OR owner_id = p.legacy_id) AND image_path IS NOT NULL AND image_path <> '') z)`;
  const rows = withContent
    ? (
        await q(
          `${base} SELECT p.*, ${images} AS images, ${cnt('aac_custom_items')} AS custom_words,
                  ${cnt('aac_categories')} AS categories, ${cnt('aac_favorites')} AS favorites
           FROM p ORDER BY created_at DESC, id;`,
          pageParams,
        )
      ).rows
    : (await q(`${base} SELECT * FROM p ORDER BY created_at DESC, id;`, pageParams)).rows;
  return { total: Number((count.rows || [])[0]?.n ?? 0), rows: rows || [] };
}

async function listDevices(q, url) {
  const search = (url.searchParams.get('q') || '').trim().slice(0, 60);
  const filter = (url.searchParams.get('status') || '').trim();
  const pageSize = intParam(url, 'page_size', 25, 5, 100);
  const page = intParam(url, 'page', 1, 1, 100000);
  const params = [];
  const clauses = [];
  if (['none', 'pending', 'confirmed', 'registered'].includes(filter)) {
    params.push(filter);
    clauses.push(`conversion = $${params.length}`);
  } else if (filter === 'converted') {
    clauses.push(`conversion IN ('pending', 'confirmed')`);
  }
  if (search) {
    params.push(`%${search.replace(/[%_\\]/g, (m) => `\\${m}`)}%`);
    const i = params.length;
    clauses.push(
      `(id ILIKE $${i} OR display_name ILIKE $${i} OR COALESCE(legacy_id, '') ILIKE $${i} OR COALESCE(conv_username, '') ILIKE $${i})`,
    );
  }
  const where = clauses.length ? `WHERE ${clauses.join(' AND ')}` : '';
  const totals = await deviceTotals(q);
  const pageParams = [...params, pageSize, (page - 1) * pageSize];
  let out;
  try {
    out = await withDevicesCte((cte) => devicePage(q, cte, where, params, pageParams, true));
  } catch (_) {
    // Content tables may not exist yet; still list the devices.
    out = await withDevicesCte((cte) => devicePage(q, cte, where, params, pageParams, false));
  }
  const n = (v) => (v == null ? null : Number(v));
  return {
    total: out.total,
    page,
    page_size: pageSize,
    totals,
    devices: out.rows.map((r) => ({
      id: r.id,
      created_at: Number(r.created_at),
      first_seen: Number(r.created_at),
      last_activity: n(r.last_activity),
      account_type: r.account_type || 'caregiver',
      name: r.display_name || '',
      migrated: Boolean(r.legacy_id),
      conversion: r.conversion,
      username: r.conv_username || null,
      converted_at: n(r.converted_at),
      confirmed_at: n(r.confirmed_at),
      verified: r.verified_at != null,
      images: n(r.images),
      custom_words: n(r.custom_words),
      categories: n(r.categories),
      favorites: n(r.favorites),
    })),
  };
}

// ---------------------------------------------------------------- overview

async function overview(q, deps) {
  const now = Date.now();
  const today = deps.dayIndex(now);
  const [c, series, devices, breakdown, realDau] = await Promise.all([
    counts(q, now, deps),
    registrationSeries(q, today - 29, today, deps),
    deviceTotals(q),
    q(
      `SELECT
         count(*) FILTER (WHERE COALESCE(account_state, 'confirmed') = 'confirmed')::int AS confirmed_accounts,
         count(*) FILTER (WHERE account_state = 'unconfirmed')::int AS unconfirmed_accounts,
         count(*) FILTER (WHERE account_state = 'test')::int AS test_accounts
       FROM aac_accounts;`,
    ).catch(() => ({ rows: [] })),
    q(
      `SELECT count(DISTINCT COALESCE(e.account_id, e.device_id))::int AS n
       FROM aac_events e
       LEFT JOIN aac_accounts a ON a.id = e.account_id
       WHERE e.event_name IN ('tile_tap', 'sentence_spoken', 'word_added', 'signup_completed')
         AND COALESCE(a.account_state, 'confirmed') <> 'test'
         AND (e.created_at + $1::bigint) / 86400000 = $2::bigint;`,
      [deps.reportTzMin * 60000, today],
    ).catch(() => ({ rows: [] })),
  ]);
  const b = (breakdown.rows || [])[0] || {};
  return {
    now,
    counts: c,
    registrations_30d: series,
    anonymous_devices: devices.without_account,
    device_conversion: devices,
    total_devices: devices.total,
    account_breakdown: {
      confirmed_accounts: Number(b.confirmed_accounts ?? 0),
      unconfirmed_accounts: Number(b.unconfirmed_accounts ?? 0),
      test_accounts: Number(b.test_accounts ?? 0),
      anonymous_devices: devices.without_account,
      daily_active_users_today: Number((realDau.rows || [])[0]?.n ?? 0),
    },
  };
}

// ------------------------------------------------------------------- users

async function listUsers(q, url, deps) {
  const now = Date.now();
  const tab = url.searchParams.get('tab') || 'all';
  const query = (url.searchParams.get('q') || '').trim().slice(0, 60);
  const status = url.searchParams.get('status') || '';
  const role = url.searchParams.get('role') || '';
  const from = intParam(url, 'from', 0, 0, Number.MAX_SAFE_INTEGER);
  const to = intParam(url, 'to', 0, 0, Number.MAX_SAFE_INTEGER);
  const sort = url.searchParams.get('sort') || 'created';
  const pageSize = intParam(url, 'page_size', 25, 5, 100);
  const page = intParam(url, 'page', 1, 1, 100000);

  const where = [];
  const params = [];
  const add = (v) => {
    params.push(v);
    return `$${params.length}`;
  };
  if (['pro', 'trial', 'free'].includes(tab)) where.push(`tier = ${add(tab)}`);
  if (['active', 'pending', 'suspended'].includes(status)) where.push(`status = ${add(status)}`);
  if (['caregiver', 'clinical', 'admin', 'org_admin', 'org_caregiver'].includes(role)) {
    where.push(`role = ${add(role)}`);
  }
  if (from > 0) where.push(`created_at >= ${add(from)}::bigint`);
  if (to > 0) where.push(`created_at < ${add(to)}::bigint`);
  if (query) {
    const like = add(`%${query.replace(/[%_\\]/g, (m) => `\\${m}`)}%`);
    where.push(`(display_name ILIKE ${like} OR id ILIKE ${like} OR phone ILIKE ${like})`);
  }
  const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';
  const orderSql =
    {
      created: 'created_at DESC',
      created_asc: 'created_at ASC',
      name: 'lower(display_name) ASC',
      active: 'GREATEST(COALESCE(last_seen_at, 0), COALESCE(last_login_at, 0)) DESC',
      expires: 'sub_expires_at ASC NULLS LAST',
    }[sort] || 'created_at DESC';

  const totalRes = await q(`WITH u AS (${USERS_CTE}) SELECT count(*) AS n FROM u ${whereSql};`, params);
  const limitP = add(pageSize);
  const offsetP = add((page - 1) * pageSize);
  const res = await q(
    `WITH u AS (${USERS_CTE}) SELECT * FROM u ${whereSql}
     ORDER BY ${orderSql}, id LIMIT ${limitP}::int OFFSET ${offsetP}::int;`,
    params,
  );
  return {
    total: Number((totalRes.rows || [])[0]?.n ?? 0),
    page,
    page_size: pageSize,
    users: (res.rows || []).map((r) => userRow(r, deps, now)),
  };
}

async function usageStats(q, deviceUserId) {
  if (!deviceUserId) return null;
  const owners = [deviceUserId];
  try {
    const mapped = await q('SELECT id FROM aac_users WHERE legacy_id = $1;', [deviceUserId]);
    const id = (mapped.rows || [])[0]?.id;
    if (id) owners.push(id);
  } catch (_) {
    // aac_users may not exist yet.
  }
  const o2 = owners[1] ?? owners[0];
  const count = async (table) => {
    try {
      const r = await q(`SELECT count(*) AS n FROM ${table} WHERE owner_id IN ($1, $2);`, [owners[0], o2]);
      return Number((r.rows || [])[0]?.n ?? 0);
    } catch (_) {
      return null;
    }
  };
  const [custom_words, categories, favorites, folders, shared] = await Promise.all([
    count('aac_custom_items'),
    count('aac_categories'),
    count('aac_favorites'),
    count('aac_folders'),
    count('aac_shared_library'),
  ]);
  return { custom_words, categories, favorites, folders, shared_items: shared };
}

async function userDetail(q, id, deps, admin) {
  const now = Date.now();
  const res = await q(`WITH u AS (${USERS_CTE}) SELECT * FROM u WHERE id = $1;`, [id]);
  const row = (res.rows || [])[0];
  if (!row) return null;
  const acct = await q('SELECT device_user_id FROM aac_accounts WHERE id = $1;', [id]);
  const deviceUserId = (acct.rows || [])[0]?.device_user_id || '';

  const [history, sessions, days, activity, usage, devices] = await Promise.all([
    q(
      `SELECT * FROM (
         SELECT h.at, h.plan, h.status, h.expires_at, h.amount_birr, h.transaction_id, h.event
         FROM aac_subscription_history h
         WHERE ${phoneMatches('h.phone', '$1::text')}
         UNION ALL
         SELECT COALESCE(up.decided_at, up.submitted_at, up.created_at) AS at,
                ('pro_' || CASE WHEN up.cycle = 'yearly' THEN 'yearly' ELSE 'monthly' END) AS plan,
                CASE WHEN up.period_end IS NOT NULL AND up.period_end <= (extract(epoch FROM now()) * 1000)::bigint
                     THEN 'expired' ELSE 'active' END AS status,
                up.period_end AS expires_at,
                up.amount_birr,
                up.reference AS transaction_id,
                'purchased' AS event
         FROM aac_user_payments up
         WHERE up.account_id = $2::text AND up.status = 'confirmed'
       ) hist
       ORDER BY hist.at DESC LIMIT 100;`,
      [row.phone, id],
    ),
    q(
      `SELECT count(*) FILTER (WHERE action = 'login_ok') AS logins,
              count(*) FILTER (WHERE action IN ('login_failed', 'login_locked')) AS failed
       FROM aac_audit_log WHERE actor_id = $1;`,
      [id],
    ),
    q('SELECT count(*) AS n, min(day) AS first_day, max(day) AS last_day FROM aac_activity_days WHERE account_id = $1;', [id]),
    q(
      `SELECT id, at, actor_id, action, target, detail FROM aac_audit_log
       WHERE actor_id = $1 OR target = $1 ORDER BY id DESC LIMIT 100;`,
      [id],
    ),
    usageStats(q, deviceUserId),
    listAccountDevices(q, id),
  ]);

  await deps.audit(deps.env, deps.sql, admin.id, 'admin_view_user', id, 'viewed full profile');

  const s = (sessions.rows || [])[0] || {};
  const d = (days.rows || [])[0] || {};
  return {
    user: userRow(row, deps, now, true),
    history: (history.rows || []).map((h) => ({
      at: Number(h.at),
      plan: h.plan,
      status: h.status,
      expires_at: h.expires_at == null ? null : Number(h.expires_at),
      amount_birr: Number(h.amount_birr),
      by_admin: String(h.transaction_id || '').startsWith('ADMIN:'),
      event: h.event,
    })),
    stats: {
      sessions: Number(s.logins ?? 0),
      failed_logins: Number(s.failed ?? 0),
      active_days: Number(d.n ?? 0),
      first_active_day: d.first_day == null ? null : dayStartMs(Number(d.first_day), deps.reportTzMin),
      last_active_day: d.last_day == null ? null : dayStartMs(Number(d.last_day), deps.reportTzMin),
      usage,
    },
    activity: (activity.rows || []).map(auditRow),
    devices,
    device_limit: DEVICE_LIMIT,
  };
}

function auditRow(r) {
  return {
    id: String(r.id ?? r.eid),
    at: Number(r.at),
    actor_id: r.actor_id || '',
    actor_name: r.actor_name || '',
    target: r.target || '',
    target_name: r.target_name || '',
    action: r.action,
    detail: r.detail || '',
  };
}

// ---------------------------------------------------- subscription actions

async function currentSubscription(q, phone) {
  if (!phone) return null;
  const res = await q(
    `SELECT *, (expires_at > now() AND status <> 'cancelled') AS is_active FROM aac_pro_subscriptions
     WHERE ${phoneMatches('phone', '$1::text')} ORDER BY expires_at DESC LIMIT 1;`,
    [phone],
  );
  return (res.rows || [])[0] || null;
}

async function currentUserSub(q, accountId) {
  const res = await q(
    `SELECT *, (expires_at > (extract(epoch FROM now()) * 1000)::bigint) AS is_active
     FROM aac_user_subs WHERE account_id = $1;`,
    [accountId],
  );
  return (res.rows || [])[0] || null;
}

async function subscriptionAction(q, request, id, deps, admin) {
  const body = await deps.readJson(request);
  if (!body) return deps.json({ error: 'invalid JSON' }, 400, deps.headers);
  const action = String(body.action ?? '');
  const acctRes = await q('SELECT id, phone, display_name FROM aac_accounts WHERE id = $1;', [id]);
  const acct = (acctRes.rows || [])[0];
  if (!acct) return deps.json({ error: 'account not found' }, 404, deps.headers);
  const [sub, userSub] = await Promise.all([
    currentSubscription(q, acct.phone),
    currentUserSub(q, acct.id),
  ]);
  const adminTag = `ADMIN:${admin.id}`;
  const days = Number(body.days);
  const validDays = Number.isInteger(days) && days >= 1 && days <= 3650;
  const now = Date.now();

  if (action === 'grant_pro') {
    const plan = String(body.plan ?? 'pro_monthly');
    if (!PAID_PLANS.includes(plan)) return deps.json({ error: 'plan must be pro_monthly or pro_yearly' }, 400, deps.headers);
    const d = body.days == null ? PLAN_DAYS[plan] : days;
    if (!Number.isInteger(d) || d < 1 || d > 3650) return deps.json({ error: 'days must be 1-3650' }, 400, deps.headers);
    const cycle = plan === 'pro_yearly' ? 'yearly' : 'monthly';
    if (acct.phone) {
      if (sub) {
        await q(
          `UPDATE aac_pro_subscriptions SET plan = $2, status = 'active', purchase_token = $3,
             transaction_id = $4, amount_birr = 0, purchased_at = NOW(),
             expires_at = CASE WHEN expires_at > NOW() AND plan <> '${TRIAL_PLAN}'
                               THEN expires_at + ($5::int * INTERVAL '1 day')
                               ELSE NOW() + ($5::int * INTERVAL '1 day') END,
             verified_at = NOW(), updated_at = NOW()
           WHERE phone = $1;`,
          [sub.phone, plan, `${adminTag}:${now}`, adminTag, d],
        );
      } else {
        await q(
          `INSERT INTO aac_pro_subscriptions
             (phone, plan, status, purchase_token, transaction_id, amount_birr, purchased_at, expires_at, verified_at, updated_at)
           VALUES ($1, $2, 'active', $3, $4, 0, NOW(), NOW() + ($5::int * INTERVAL '1 day'), NOW(), NOW());`,
          [String(acct.phone).slice(0, 20), plan, `${adminTag}:${now}`, adminTag, d],
        );
      }
    }
    if (userSub || !acct.phone) {
      const baseMs = Math.max(now, Number(userSub?.expires_at ?? 0));
      await q(
        `INSERT INTO aac_user_subs (account_id, cycle, started_at, expires_at, updated_at)
         VALUES ($1, $2, $3, $4, $3)
         ON CONFLICT (account_id) DO UPDATE
           SET cycle = EXCLUDED.cycle, expires_at = EXCLUDED.expires_at, updated_at = EXCLUDED.updated_at;`,
        [acct.id, cycle, now, baseMs + d * DAY_MS],
      );
    }
    await deps.audit(deps.env, deps.sql, admin.id, 'admin_grant_pro', id, `${plan} +${d} days`);
  } else if (action === 'extend') {
    if (!sub && !userSub) return deps.json({ error: 'This user has no subscription or trial to extend.' }, 400, deps.headers);
    if (!validDays || days > 365) return deps.json({ error: 'days must be 1-365' }, 400, deps.headers);
    if (userSub) {
      const baseMs = Math.max(now, Number(userSub.expires_at ?? 0));
      await q(
        `UPDATE aac_user_subs SET expires_at = $2, updated_at = $3 WHERE account_id = $1;`,
        [acct.id, baseMs + days * DAY_MS, now],
      );
    }
    if (sub) {
      await q(
        `UPDATE aac_pro_subscriptions SET status = 'active',
           expires_at = GREATEST(expires_at, NOW()) + ($2::int * INTERVAL '1 day'), updated_at = NOW()
         WHERE phone = $1;`,
        [sub.phone, days],
      );
    }
    const label = userSub ? `pro_${userSub.cycle}` : sub.plan;
    await deps.audit(deps.env, deps.sql, admin.id, 'admin_extend', id, `${label} +${days} days`);
  } else if (action === 'terminate') {
    const legacyActive = sub && (sub.is_active === true || sub.is_active === 't' || sub.is_active === 'true');
    const personalActive = userSub && Number(userSub.expires_at ?? 0) > now;
    if (!legacyActive && !personalActive) {
      return deps.json({ error: 'There is no active subscription or trial to end.' }, 400, deps.headers);
    }
    if (personalActive) {
      await q(
        `UPDATE aac_user_subs SET expires_at = $2, updated_at = $2 WHERE account_id = $1;`,
        [acct.id, now],
      );
    }
    if (legacyActive) {
      await q(
        `UPDATE aac_pro_subscriptions SET status = 'cancelled', expires_at = NOW(), updated_at = NOW() WHERE phone = $1;`,
        [sub.phone],
      );
    }
    const label = personalActive ? `pro_${userSub.cycle}` : sub.plan;
    await deps.audit(deps.env, deps.sql, admin.id, 'admin_terminate', id, `${label} ended early`);
  } else {
    return deps.json({ error: 'unknown action' }, 400, deps.headers);
  }

  const res = await q(`WITH u AS (${USERS_CTE}) SELECT * FROM u WHERE id = $1;`, [id]);
  return deps.json({ user: userRow((res.rows || [])[0], deps, Date.now(), true) }, 200, deps.headers);
}

async function deleteAccount(q, request, id, deps, admin) {
  const body = await deps.readJson(request);
  if (!body) return deps.json({ error: 'invalid JSON' }, 400, deps.headers);
  const res = await q('SELECT id, role, display_name FROM aac_accounts WHERE id = $1;', [id]);
  const target = (res.rows || [])[0];
  if (!target) return deps.json({ error: 'account not found' }, 404, deps.headers);
  if (String(body.confirm ?? '') !== target.id) {
    return deps.json({ error: 'Type the account ID exactly to confirm deletion.' }, 400, deps.headers);
  }
  if (target.id === admin.id) return deps.json({ error: 'You cannot delete your own account.' }, 400, deps.headers);
  if (String(target.role).startsWith('org_')) {
    return deps.json({ error: 'Clinic accounts cannot be deleted here. Suspend the organization or remove the caregiver from its portal.' }, 400, deps.headers);
  }
  // Atomic: never delete the last active admin.
  const del = await q(
    `DELETE FROM aac_accounts WHERE id = $1
       AND (role <> 'admin' OR EXISTS (
         SELECT 1 FROM aac_accounts o WHERE o.role = 'admin' AND o.status = 'active' AND o.id <> $1))
     RETURNING id;`,
    [target.id],
  );
  if (!(del.rows || []).length) return deps.json({ error: 'There must be at least one active admin.' }, 400, deps.headers);
  await q('DELETE FROM aac_activity_days WHERE account_id = $1;', [target.id]);
  await q('DELETE FROM aac_account_devices WHERE account_id = $1;', [target.id]);
  await q('DELETE FROM aac_user_subs WHERE account_id = $1;', [target.id]);
  await q('UPDATE aac_users SET account_id = NULL WHERE account_id = $1;', [target.id]);
  await deps.audit(deps.env, deps.sql, admin.id, 'admin_delete', target.id, `deleted ${target.role} "${target.display_name}"`);
  return deps.json({ ok: true }, 200, deps.headers);
}

// --------------------------------------------------------------- analytics

async function analytics(q, url, deps) {
  const now = Date.now();
  const tz = deps.reportTzMin;
  const todayIdx = deps.dayIndex(now);
  let toDay = url.searchParams.get('to') ? deps.dayIndex(intParam(url, 'to', now, 0, now + DAY_MS)) : todayIdx;
  let fromDay = url.searchParams.get('from') ? deps.dayIndex(intParam(url, 'from', 0, 0, now)) : toDay - 29;
  toDay = Math.min(toDay, todayIdx);
  if (fromDay > toDay) fromDay = toDay;
  if (toDay - fromDay > 365) fromDay = toDay - 365;
  const fromMs = dayStartMs(fromDay, tz);
  const toMs = dayStartMs(toDay + 1, tz);

  const track = await trackingStart(q, deps);
  const [c, regs, before, dau, logins, wau, mau, wauNow, retention, cohorts, conv, plans, hist] = await Promise.all([
    counts(q, now, deps),
    registrationSeries(q, fromDay, toDay, deps),
    q(`SELECT count(*) AS n FROM aac_accounts WHERE created_at < $1::bigint AND ${REAL_ACCOUNT_FILTER};`, [fromMs]),
    q(
      `SELECT d.day, count(*) AS n FROM aac_activity_days d
       JOIN aac_accounts a ON a.id = d.account_id
       WHERE d.day BETWEEN $1 AND $2 AND ${realAccountFilter('a')}
       GROUP BY d.day;`,
      [fromDay, toDay],
    ),
    q(
      `SELECT (l.at + $3::bigint) / 86400000 AS d, count(*) AS n, count(DISTINCT l.actor_id) AS u
       FROM aac_audit_log l
       JOIN aac_accounts a ON a.id = l.actor_id
       WHERE l.action = 'login_ok' AND l.at >= $1::bigint AND l.at < $2::bigint
         AND ${realAccountFilter('a')}
       GROUP BY d;`,
      [fromMs, toMs, tz * 60000],
    ),
    q(
      `SELECT (d.day + 3) / 7 AS wk, count(DISTINCT d.account_id) AS n FROM aac_activity_days d
       JOIN aac_accounts a ON a.id = d.account_id
       WHERE d.day BETWEEN $1 AND $2
         AND ${realAccountFilter('a')}
       GROUP BY wk ORDER BY wk;`,
      [fromDay, toDay],
    ),
    q(
      `SELECT to_char(date '1970-01-01' + d.day, 'YYYY-MM') AS m, count(DISTINCT d.account_id) AS n
       FROM aac_activity_days d
       JOIN aac_accounts a ON a.id = d.account_id
       WHERE d.day BETWEEN $1 AND $2
         AND ${realAccountFilter('a')}
       GROUP BY m ORDER BY m;`,
      [fromDay, toDay],
    ),
    q(
      `SELECT count(DISTINCT d.account_id) FILTER (WHERE d.day = $1) AS dau,
              count(DISTINCT d.account_id) FILTER (WHERE d.day >= $1 - 6) AS wau,
              count(DISTINCT d.account_id) FILTER (WHERE d.day >= $1 - 29) AS mau
       FROM aac_activity_days d
       JOIN aac_accounts a ON a.id = d.account_id
       WHERE d.day >= $1 - 29
         AND ${realAccountFilter('a')};`,
      [todayIdx],
    ),
    track
      ? q(
          `SELECT
             count(*) FILTER (WHERE d + 1 <= $4) AS e1,
             count(*) FILTER (WHERE d + 1 <= $4 AND EXISTS (SELECT 1 FROM aac_activity_days x WHERE x.account_id = c.id AND x.day >= d + 1)) AS r1,
             count(*) FILTER (WHERE d + 7 <= $4) AS e7,
             count(*) FILTER (WHERE d + 7 <= $4 AND EXISTS (SELECT 1 FROM aac_activity_days x WHERE x.account_id = c.id AND x.day >= d + 7)) AS r7,
             count(*) FILTER (WHERE d + 30 <= $4) AS e30,
             count(*) FILTER (WHERE d + 30 <= $4 AND EXISTS (SELECT 1 FROM aac_activity_days x WHERE x.account_id = c.id AND x.day >= d + 30)) AS r30
           FROM (SELECT id, (created_at + $3::bigint) / 86400000 AS d FROM aac_accounts
                 WHERE created_at >= $1::bigint AND created_at < $2::bigint AND created_at >= $5::bigint
                   AND ${REAL_ACCOUNT_FILTER}) c;`,
          [fromMs, toMs, tz * 60000, todayIdx, track.ms],
        )
      : Promise.resolve({ rows: [] }),
    track
      ? q(
          `SELECT (d + 3) / 7 AS wk, count(*) AS size,
                  count(*) FILTER (WHERE EXISTS (SELECT 1 FROM aac_activity_days x WHERE x.account_id = c.id AND x.day >= d + 7)) AS retained
           FROM (SELECT id, (created_at + $3::bigint) / 86400000 AS d FROM aac_accounts
                 WHERE created_at >= $1::bigint AND created_at < $2::bigint AND created_at >= $5::bigint
                   AND ${REAL_ACCOUNT_FILTER}) c
           WHERE d + 7 <= $4 GROUP BY wk ORDER BY wk;`,
          [fromMs, toMs, tz * 60000, todayIdx, track.ms],
        )
      : Promise.resolve({ rows: [] }),
    q(
      `WITH acct AS (SELECT id, phone FROM aac_accounts WHERE ${REAL_ACCOUNT_FILTER}),
            paid_phone AS (SELECT ${PH('phone')} AS p, min(at) AS first_at FROM aac_subscription_history
                           WHERE plan <> '${TRIAL_PLAN}' AND transaction_id NOT LIKE 'ADMIN:%'
                             AND event IN ('started', 'purchased', 'baseline')
                             AND length(${PH('phone')}) = 9
                           GROUP BY ${PH('phone')}),
            paid_acct AS (SELECT account_id, min(COALESCE(decided_at, submitted_at, created_at)) AS first_at
                          FROM aac_user_payments WHERE status = 'confirmed' GROUP BY account_id),
            trial AS (SELECT ${PH('phone')} AS p, min(at) AS first_at FROM aac_subscription_history
                      WHERE plan = '${TRIAL_PLAN}' AND event IN ('started', 'purchased', 'baseline')
                        AND length(${PH('phone')}) = 9
                      GROUP BY ${PH('phone')})
       SELECT count(*) AS total,
              count(*) FILTER (WHERE EXISTS (SELECT 1 FROM paid_acct pa WHERE pa.account_id = acct.id)
                 OR (acct.phone IS NOT NULL AND acct.phone NOT LIKE 'device:%' AND length(${PH('acct.phone')}) = 9
                     AND EXISTS (SELECT 1 FROM paid_phone pp WHERE pp.p = ${PH('acct.phone')}))) AS ever_paid,
              count(*) FILTER (WHERE acct.phone IS NOT NULL AND acct.phone NOT LIKE 'device:%' AND length(${PH('acct.phone')}) = 9
                 AND EXISTS (SELECT 1 FROM trial WHERE trial.p = ${PH('acct.phone')})) AS ever_trial,
              count(*) FILTER (WHERE acct.phone IS NOT NULL AND acct.phone NOT LIKE 'device:%' AND length(${PH('acct.phone')}) = 9
                 AND EXISTS (
                   SELECT 1 FROM trial
                   WHERE trial.p = ${PH('acct.phone')}
                     AND (EXISTS (SELECT 1 FROM paid_phone pp WHERE pp.p = trial.p AND pp.first_at >= trial.first_at)
                          OR EXISTS (SELECT 1 FROM paid_acct pa WHERE pa.account_id = acct.id AND pa.first_at >= trial.first_at)))) AS trial_to_paid
       FROM acct;`,
    ),
    q(
      `WITH u AS (${USERS_CTE})
       SELECT sub_plan, count(*) AS n FROM u WHERE tier = 'pro' AND ${REAL_ACCOUNT_FILTER} GROUP BY sub_plan;`,
    ),
    q('SELECT min(at) AS since FROM aac_subscription_history;'),
  ]);

  const dauMap = new Map((dau.rows || []).map((r) => [Number(r.day), Number(r.n)]));
  const loginMap = new Map((logins.rows || []).map((r) => [Number(r.d), { logins: Number(r.n), users: Number(r.u) }]));
  const regTotalBefore = Number((before.rows || [])[0]?.n ?? 0);
  let running = regTotalBefore;
  const daily = regs.map((r) => {
    running += r.count;
    return {
      day: r.day,
      registrations: r.count,
      total_accounts: running,
      active_users: dauMap.get(r.day) || 0,
      logins: loginMap.get(r.day)?.logins || 0,
    };
  });

  const ret = (retention.rows || [])[0] || {};
  const retPair = (e, r) => {
    const eligible = Number(ret[e] ?? 0);
    return { eligible, retained: Number(ret[r] ?? 0) };
  };
  const cv = (conv.rows || [])[0] || {};
  const act = (wauNow.rows || [])[0] || {};

  return {
    range: { from_day: fromDay, to_day: toDay },
    counts: c,
    daily,
    weekly_active: (wau.rows || []).map((r) => ({ week_start_day: Number(r.wk) * 7 - 3, users: Number(r.n) })),
    monthly_active: (mau.rows || []).map((r) => ({ month: r.m, users: Number(r.n) })),
    active_now: { dau: Number(act.dau ?? 0), wau: Number(act.wau ?? 0), mau: Number(act.mau ?? 0) },
    activity_tracking_since: track ? track.ms : null,
    retention: track
      ? { d1: retPair('e1', 'r1'), d7: retPair('e7', 'r7'), d30: retPair('e30', 'r30') }
      : null,
    retention_cohorts: (cohorts.rows || []).map((r) => ({
      week_start_day: Number(r.wk) * 7 - 3,
      size: Number(r.size),
      retained_d7: Number(r.retained),
    })),
    conversion: {
      total_accounts: Number(cv.total ?? 0),
      ever_paid: Number(cv.ever_paid ?? 0),
      ever_trial: Number(cv.ever_trial ?? 0),
      trial_to_paid: Number(cv.trial_to_paid ?? 0),
      history_since: (hist.rows || [])[0]?.since == null ? null : Number(hist.rows[0].since),
    },
    pro_plans: (plans.rows || []).map((r) => ({ plan: r.sub_plan, count: Number(r.n) })),
  };
}

// ---------------------------------------------------------------- activity

const CATEGORY_SQL = `CASE
  WHEN action LIKE 'register%' THEN 'registration'
  WHEN action LIKE 'login%' THEN 'login'
  WHEN action IN ('trial_started', 'subscription_purchased', 'trial_expired', 'subscription_expired',
                  'admin_grant_pro', 'admin_extend', 'admin_terminate') THEN 'subscription'
  WHEN action IN ('admin_denied', 'change_pin_failed') THEN 'security'
  WHEN action LIKE 'admin_%' THEN 'account'
  ELSE 'other' END`;

// Audit rows + subscription changes made by the app + natural expirations.
// Admin-made subscription changes already appear through the audit log, so the
// history rows tagged ADMIN: / 'modified' are left out to avoid duplicates.
const EVENTS_CTE = `
  SELECT l.id::text AS eid, l.at, l.actor_id, l.target, l.action, l.detail FROM aac_audit_log l
  UNION ALL
  SELECT 'h' || h.id::text, h.at, '',
         COALESCE((SELECT a.id FROM aac_accounts a WHERE ${PH('a.phone')} = ${PH('h.phone')} LIMIT 1), ''),
         CASE WHEN h.plan = '${TRIAL_PLAN}' THEN 'trial_started' ELSE 'subscription_purchased' END,
         h.plan
  FROM aac_subscription_history h
  WHERE h.event IN ('started', 'purchased') AND h.transaction_id NOT LIKE 'ADMIN:%'
  UNION ALL
  SELECT 'e' || s.id::text, (extract(epoch FROM s.expires_at) * 1000)::bigint, '',
         COALESCE((SELECT a.id FROM aac_accounts a WHERE ${PH('a.phone')} = ${PH('s.phone')} LIMIT 1), ''),
         CASE WHEN s.plan = '${TRIAL_PLAN}' THEN 'trial_expired' ELSE 'subscription_expired' END,
         s.plan
  FROM aac_pro_subscriptions s WHERE s.expires_at <= now() AND s.status <> 'cancelled'`;

async function activityFeed(q, url) {
  const category = url.searchParams.get('category') || 'all';
  const search = (url.searchParams.get('q') || '').trim().slice(0, 60);
  const pageSize = intParam(url, 'page_size', 30, 5, 100);
  const page = intParam(url, 'page', 1, 1, 100000);
  const where = [];
  const params = [];
  const add = (v) => {
    params.push(v);
    return `$${params.length}`;
  };
  if (category === 'admin') where.push(`action LIKE 'admin\\_%'`);
  else if (['registration', 'login', 'subscription', 'account', 'security'].includes(category)) {
    where.push(`cat = ${add(category)}`);
  }
  if (search) {
    const like = add(`%${search.replace(/[%_\\]/g, (m) => `\\${m}`)}%`);
    where.push(`(action ILIKE ${like} OR detail ILIKE ${like} OR actor_name ILIKE ${like} OR target_name ILIKE ${like} OR actor_id ILIKE ${like} OR target ILIKE ${like})`);
  }
  const whereSql = where.length ? `WHERE ${where.join(' AND ')}` : '';
  const base = `
    WITH ev AS (${EVENTS_CTE}),
    j AS (
      SELECT ev.*, ${CATEGORY_SQL} AS cat,
             COALESCE(aa.display_name, '') AS actor_name, COALESCE(ta.display_name, '') AS target_name
      FROM ev
      LEFT JOIN aac_accounts aa ON aa.id = ev.actor_id
      LEFT JOIN aac_accounts ta ON ta.id = ev.target
    )`;
  const total = await q(`${base} SELECT count(*) AS n FROM j ${whereSql};`, params);
  const limitP = add(pageSize);
  const offsetP = add((page - 1) * pageSize);
  const res = await q(
    `${base} SELECT * FROM j ${whereSql} ORDER BY at DESC, eid DESC LIMIT ${limitP}::int OFFSET ${offsetP}::int;`,
    params,
  );
  return {
    total: Number((total.rows || [])[0]?.n ?? 0),
    page,
    page_size: pageSize,
    entries: (res.rows || []).map((r) => ({ ...auditRow(r), category: r.cat })),
  };
}

// -------------------------------------------------------------------- live

async function live(q, url, deps) {
  const now = Date.now();
  const since = intParam(url, 'since', now, 0, now + DAY_MS);
  const auditAfter = intParam(url, 'audit_after', 0, 0, Number.MAX_SAFE_INTEGER);
  const [c, fresh, last, feedbackNew] = await Promise.all([
    counts(q, now, deps),
    q(
      `WITH u AS (${USERS_CTE}) SELECT * FROM u WHERE created_at > $1::bigint ORDER BY created_at ASC LIMIT 25;`,
      [since],
    ),
    q('SELECT COALESCE(max(id), 0) AS id FROM aac_audit_log;'),
    // Unread feedback for the sidebar badge; never lets a feedback problem break the live poll.
    q("SELECT count(*) AS n FROM aac_feedback WHERE status = 'new';").catch(() => ({ rows: [] })),
  ]);
  const latest = Number((last.rows || [])[0]?.id ?? 0);
  return {
    now,
    counts: c,
    feedback_new: Number((feedbackNew.rows || [])[0]?.n ?? 0),
    new_users: (fresh.rows || []).map((r) => userRow(r, deps, now)),
    audit_latest_id: latest,
    audit_changed: latest > auditAfter,
  };
}

// ---------------------------------------------------------------- app info

async function appInfo(q, env, deps) {
  const now = Date.now();
  const t0 = Date.now();
  await q('SELECT 1;');
  const dbMs = Date.now() - t0;
  const [c, first, devices, system, track, subs] = await Promise.all([
    counts(q, now, deps),
    q('SELECT min(created_at) AS first, max(created_at) AS last FROM aac_accounts;'),
    deviceTotals(q),
    q(
      `SELECT id, at, actor_id, action, target, detail FROM aac_audit_log
       WHERE action IN ('admin_denied', 'login_locked', 'login_blocked_suspended', 'register_bad_admin_code',
                        'register_admin_code_used_up', 'change_pin_failed', 'admin_delete', 'admin_set_role')
       ORDER BY id DESC LIMIT 12;`,
    ),
    trackingStart(q, deps),
    q('SELECT (SELECT count(*) FROM aac_pro_subscriptions) + (SELECT count(*) FROM aac_user_subs) AS n;'),
  ]);
  const f = (first.rows || [])[0] || {};
  return {
    app: {
      name: 'Ethiopian AAC',
      description:
        'Offline-first Amharic, Afan Oromo and Tigrinya augmentative and alternative communication (AAC) app for tablets and phones.',
    },
    counts: c,
    first_registration_at: f.first == null ? null : Number(f.first),
    latest_registration_at: f.last == null ? null : Number(f.last),
    anonymous_devices: devices.without_account,
    device_conversion: devices,
    subscription_records: Number((subs.rows || [])[0]?.n ?? 0),
    activity_tracking_since: track ? track.ms : null,
    health: [
      { name: 'Database (Neon Postgres)', ok: true, detail: `${dbMs} ms round trip` },
      { name: 'Account sign-in (AUTH_SECRET)', ok: String(env.AUTH_SECRET || '').length >= 16, detail: 'Token signing key' },
      {
        name: 'Media storage (Neon S3)',
        ok: Boolean(env.NEON_S3_ENDPOINT && env.NEON_S3_ACCESS_KEY_ID && env.NEON_S3_SECRET_ACCESS_KEY),
        detail: 'Used for uploaded images and audio',
      },
      {
        name: 'Admin bootstrap code',
        ok: !env.ADMIN_BOOTSTRAP_CODE,
        detail: env.ADMIN_BOOTSTRAP_CODE
          ? 'Still set. Remove it once your admin exists.'
          : 'Not set (recommended after setup)',
      },
    ],
    system_events: (system.rows || []).map(auditRow),
  };
}

// ------------------------------------------------------------------ router

export async function handleAdminRoutes(request, env, url, headers, sql, admin, helpers) {
  const path = url.pathname;
  const method = request.method;
  const q = (text, params = []) => sql(env.DATABASE_URL, text, params);
  const deps = { ...helpers, env, sql, headers };

  const userMatch = /^\/api\/admin\/users\/([A-Za-z0-9]+)(\/subscription|\/delete|\/devices\/\d{1,15}\/remove)?$/.exec(path);
  const simple = {
    '/api/admin/overview': overview,
    '/api/admin/users': listUsers,
    '/api/admin/analytics': analytics,
    '/api/admin/activity': activityFeed,
    '/api/admin/live': live,
    '/api/admin/app-info': appInfo,
    '/api/admin/devices': listDevices,
  };
  const deviceMatch = /^\/api\/admin\/devices\/([A-Za-z0-9_-]+)\/content$/.exec(path);
  if (!userMatch && !deviceMatch && !(path in simple)) return null;
  const respond = (body) => helpers.json(body, 200, headers);

  await ensurePortalSchema(env, sql);

  if (path === '/api/admin/overview' && method === 'GET') return respond(await overview(q, deps));
  if (path === '/api/admin/users' && method === 'GET') return respond(await listUsers(q, url, deps));
  if (path === '/api/admin/analytics' && method === 'GET') return respond(await analytics(q, url, deps));
  if (path === '/api/admin/activity' && method === 'GET') return respond(await activityFeed(q, url));
  if (path === '/api/admin/devices' && method === 'GET') return respond(await listDevices(q, url));
  if (deviceMatch && method === 'GET') {
    const d = await deviceContent(q, deviceMatch[1]);
    return d ? respond(d) : helpers.json({ error: 'device not found' }, 404, headers);
  }
  if (path === '/api/admin/live' && method === 'GET') return respond(await live(q, url, deps));
  if (path === '/api/admin/app-info' && method === 'GET') return respond(await appInfo(q, env, deps));

  if (userMatch) {
    const [, id, sub] = userMatch;
    if (!sub && method === 'GET') {
      const d = await userDetail(q, id, deps, admin);
      return d ? respond(d) : helpers.json({ error: 'account not found' }, 404, headers);
    }
    if (sub === '/subscription' && method === 'POST') return subscriptionAction(q, request, id, deps, admin);
    if (sub?.startsWith('/devices/') && method === 'POST') {
      const gone = await removeAccountDevice(q, id, Number(sub.split('/')[2]), 'admin');
      if (!gone) return helpers.json({ error: 'That device is no longer on this account.' }, 404, headers);
      await helpers.audit(env, sql, admin.id, 'admin_device_removed', id, gone.name);
      return respond({ ok: true });
    }
    if (sub === '/delete' && method === 'POST') return deleteAccount(q, request, id, deps, admin);
  }
  return null;
}
