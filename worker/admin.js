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

const DAY_MS = 86400000;
const ONLINE_WINDOW_MS = 5 * 60 * 1000;
const ACTIVE_WINDOW_MS = 30 * DAY_MS;
const TRIAL_PLAN = 'pro_trial';
const PAID_PLANS = ['pro_monthly', 'pro_yearly'];
const PLAN_DAYS = { pro_monthly: 30, pro_yearly: 365 };

const PH = (col) => `right(regexp_replace(${col}, '[^0-9]', '', 'g'), 9)`;

// One row per account with its current subscription tier.
const USERS_CTE = `
  SELECT a.id, a.display_name, a.phone, a.role, a.status, a.created_at,
         a.last_login_at, a.last_seen_at, a.locked_until,
         s.plan AS sub_plan, s.status AS sub_status, s.amount_birr, s.transaction_id,
         (extract(epoch FROM s.purchased_at) * 1000)::bigint AS sub_started_at,
         (extract(epoch FROM s.expires_at) * 1000)::bigint AS sub_expires_at,
         CASE WHEN s.expires_at IS NULL OR s.expires_at <= now() THEN 'free'
              WHEN s.plan = '${TRIAL_PLAN}' THEN 'trial'
              ELSE 'pro' END AS tier
  FROM aac_accounts a
  LEFT JOIN LATERAL (
    SELECT * FROM aac_pro_subscriptions p
    WHERE ${PH('p.phone')} = ${PH('a.phone')}
    ORDER BY p.expires_at DESC LIMIT 1
  ) s ON true`;

let _portalSchemaReady = false;

async function ensurePortalSchema(env, sql) {
  if (_portalSchemaReady) return;
  const run = (text) => sql(env.DATABASE_URL, text);
  // Same definition the app uses; created here so the portal works even
  // before the first purchase.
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
     SELECT count(*) AS total,
       count(*) FILTER (WHERE status = 'active') AS active_status,
       count(*) FILTER (WHERE status = 'pending') AS pending,
       count(*) FILTER (WHERE status = 'suspended') AS suspended,
       count(*) FILTER (WHERE locked_until > $6::bigint) AS locked,
       count(*) FILTER (WHERE created_at >= $1::bigint) AS new_today,
       count(*) FILTER (WHERE created_at >= $2::bigint) AS new_week,
       count(*) FILTER (WHERE created_at >= $3::bigint) AS new_month,
       count(*) FILTER (WHERE COALESCE(last_seen_at, 0) >= $4::bigint) AS online,
       count(*) FILTER (WHERE GREATEST(COALESCE(last_seen_at, 0), COALESCE(last_login_at, 0)) >= $5::bigint) AS active_30d,
       count(*) FILTER (WHERE tier = 'pro') AS pro,
       count(*) FILTER (WHERE tier = 'trial') AS trial,
       count(*) FILTER (WHERE tier = 'free') AS free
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

// "No-Account Devices": every install that opened the app online (aac_users).
// status: converted  - an account was created from it automatically
//         linked     - a signed-in person linked it to their account
//         registered - someone registered an account on it by hand
//         not_converted - none of the above yet
const MEDIA_KEY = "'/api/media/(images/[A-Za-z0-9._-]+)'";
const REF_TABLES = [
  'aac_categories', 'aac_context_expressions', 'aac_custom_items', 'aac_favorites',
  'aac_folder_items', 'aac_folders', 'aac_intention_categories', 'aac_item_categories',
  'aac_settings', 'aac_shared_library', 'aac_tile_overrides', 'aac_tile_prefs',
];

const DEVICES_CTE = `
  SELECT u.id, u.created_at, u.legacy_id, u.account_type, u.display_name,
         u.key_hash IS NOT NULL AS identified,
         u.account_id, u.origin_account_id, u.converted_at,
         oa.username, oa.credentials_confirmed,
         GREATEST(
           COALESCE(u.last_seen_at, 0), u.created_at,
           COALESCE((SELECT (extract(epoch FROM w.updated_at) * 1000)::bigint FROM aac_web_state w
                     WHERE w.id IN (u.id, u.account_id, u.origin_account_id)
                     ORDER BY w.updated_at DESC LIMIT 1), 0)) AS last_activity,
         EXISTS (SELECT 1 FROM aac_accounts a
                 WHERE a.device_user_id <> ''
                   AND (a.device_user_id = u.id OR a.device_user_id = u.legacy_id)) AS has_account,
         CASE WHEN u.origin_account_id IS NOT NULL THEN 'converted'
              WHEN u.account_id IS NOT NULL THEN 'linked'
              WHEN EXISTS (SELECT 1 FROM aac_accounts a
                           WHERE a.device_user_id <> ''
                             AND (a.device_user_id = u.id OR a.device_user_id = u.legacy_id)) THEN 'registered'
              ELSE 'not_converted' END AS status
  FROM aac_users u
  LEFT JOIN aac_accounts oa ON oa.id = u.origin_account_id`;

/** Distinct uploaded images a device's own rows point to, plus files it owns. */
function imageCountSql(alias) {
  const owners = `${alias}.id, ${alias}.origin_account_id, ${alias}.account_id`;
  const parts = REF_TABLES.map(
    (t) => `SELECT (regexp_matches(to_jsonb(x)::text, ${MEDIA_KEY}, 'g'))[1] AS k FROM ${t} x WHERE x.owner_id IN (${owners})`,
  );
  parts.push(`SELECT (regexp_matches(to_jsonb(x)::text, ${MEDIA_KEY}, 'g'))[1] AS k FROM aac_web_state x WHERE x.id IN (${owners})`);
  parts.push(`SELECT m.object_key AS k FROM aac_media_assets m WHERE m.owner_id IN (${owners}) AND m.object_key LIKE 'images/%'`);
  return `(SELECT count(DISTINCT k) FROM (${parts.join(' UNION ALL ')}) q)`;
}

async function deviceTotals(q) {
  try {
    const r = await q(
      `WITH d AS (${DEVICES_CTE})
       SELECT count(*) AS total,
              count(*) FILTER (WHERE status = 'not_converted') AS without_account,
              count(*) FILTER (WHERE status = 'converted') AS converted,
              count(*) FILTER (WHERE status = 'linked') AS linked,
              count(*) FILTER (WHERE status = 'registered') AS registered,
              count(*) FILTER (WHERE last_activity >= $1::bigint) AS active,
              count(*) FILTER (WHERE identified) AS identified,
              count(*) FILTER (WHERE status = 'converted' AND credentials_confirmed IS NOT TRUE) AS awaiting_setup
       FROM d;`,
      [Date.now() - ACTIVE_WINDOW_MS],
    );
    const row = (r.rows || [])[0] || {};
    const n = (k) => Number(row[k] ?? 0);
    return {
      total: n('total'),
      without_account: n('without_account'),
      converted: n('converted'),
      linked: n('linked'),
      registered: n('registered'),
      active: n('active'),
      identified: n('identified'),
      awaiting_setup: n('awaiting_setup'),
    };
  } catch (_) {
    return { total: 0, without_account: 0, converted: 0, linked: 0, registered: 0, active: 0, identified: 0, awaiting_setup: 0 };
  }
}

// What a device added: custom words, categories and favourites (read-only).
async function deviceContent(q, id) {
  const dev = (
    await q(`WITH d AS (${DEVICES_CTE}) SELECT * FROM d WHERE id = $1 OR legacy_id = $1 LIMIT 1;`, [id])
  ).rows[0];
  if (!dev) return null;
  // Rows live under the device id until conversion and under the account after.
  const owners = [dev.id, dev.legacy_id || dev.id, dev.origin_account_id || dev.id, dev.account_id || dev.id];
  const safe = async (text) => {
    try {
      return (await q(text, owners)).rows || [];
    } catch (_) {
      return [];
    }
  };
  const [items, categories, favorites, ledger] = await Promise.all([
    safe(`SELECT id, payload, updated_at FROM aac_custom_items WHERE owner_id IN ($1, $2, $3, $4) ORDER BY updated_at DESC LIMIT 500;`),
    safe(`SELECT id, payload, updated_at FROM aac_categories WHERE owner_id IN ($1, $2, $3, $4) ORDER BY updated_at DESC LIMIT 200;`),
    safe(`SELECT tile_key, sort_order, created_at FROM aac_favorites WHERE owner_id IN ($1, $2, $3, $4) ORDER BY sort_order LIMIT 200;`),
    q('SELECT status, at, verified_at, verify_detail, media_claimed, table_counts FROM aac_device_migrations WHERE device_id = $1;', [dev.id])
      .then((r) => r.rows || [])
      .catch(() => []), // no ledger until the first conversion
  ]);
  const led = ledger[0];
  return {
    device: {
      id: dev.id,
      name: dev.display_name || '',
      account_type: dev.account_type || 'caregiver',
      created_at: Number(dev.created_at),
      status: dev.status,
      username: dev.username || null,
      account_id: dev.origin_account_id || null,
      converted_at: dev.converted_at == null ? null : Number(dev.converted_at),
      credentials_confirmed: dev.credentials_confirmed ?? null,
      migration: led
        ? {
            status: led.status,
            at: Number(led.at),
            verified_at: led.verified_at == null ? null : Number(led.verified_at),
            detail: led.verify_detail,
            images_claimed: Number(led.media_claimed || 0),
            moved: led.table_counts,
          }
        : null,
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

const DEVICE_FILTERS = ['converted', 'linked', 'registered', 'not_converted'];

async function listDevices(q, url) {
  const search = (url.searchParams.get('q') || '').trim().slice(0, 60);
  const filter = url.searchParams.get('status') || '';
  const pageSize = intParam(url, 'page_size', 25, 5, 100);
  const page = intParam(url, 'page', 1, 1, 100000);
  const params = [];
  const conds = [];
  if (search) {
    params.push(`%${search.replace(/[%_\\]/g, (m) => `\\${m}`)}%`);
    conds.push(`(id ILIKE $${params.length} OR display_name ILIKE $${params.length} OR COALESCE(legacy_id, '') ILIKE $${params.length} OR COALESCE(username, '') ILIKE $${params.length})`);
  }
  if (DEVICE_FILTERS.includes(filter)) {
    params.push(filter);
    conds.push(`status = $${params.length}`);
  }
  const where = conds.length ? `WHERE ${conds.join(' AND ')}` : '';
  const totals = await deviceTotals(q);
  const count = await q(`WITH d AS (${DEVICES_CTE}) SELECT count(*) AS n FROM d ${where};`, params);
  const lim = params.length + 1;
  const pageParams = [...params, pageSize, (page - 1) * pageSize];
  const base = `WITH d AS (${DEVICES_CTE}),
    p AS (SELECT * FROM d ${where} ORDER BY last_activity DESC, id LIMIT $${lim}::int OFFSET $${lim + 1}::int)`;
  const cnt = (t) => `(SELECT count(*) FROM ${t} x WHERE x.owner_id IN (p.id, p.origin_account_id, p.account_id))`;
  let rows;
  try {
    rows = (
      await q(
        `${base} SELECT p.*, ${cnt('aac_custom_items')} AS custom_words,
                ${cnt('aac_categories')} AS categories, ${cnt('aac_favorites')} AS favorites,
                ${imageCountSql('p')} AS images
         FROM p ORDER BY last_activity DESC, id;`,
        pageParams,
      )
    ).rows;
  } catch (_) {
    // Content tables may not exist yet; still list the devices.
    rows = (await q(`${base} SELECT * FROM p ORDER BY last_activity DESC, id;`, pageParams)).rows;
  }
  const n = (v) => (v == null ? null : Number(v));
  return {
    total: Number((count.rows || [])[0]?.n ?? 0),
    page,
    page_size: pageSize,
    totals,
    devices: (rows || []).map((r) => ({
      id: r.id,
      created_at: Number(r.created_at),
      first_seen_at: Number(r.created_at),
      last_activity: n(r.last_activity),
      account_type: r.account_type || 'caregiver',
      name: r.display_name || '',
      migrated: Boolean(r.legacy_id),
      status: r.status,
      identified: Boolean(r.identified),
      username: r.username || null,
      account_id: r.origin_account_id || null,
      converted_at: n(r.converted_at),
      credentials_confirmed: r.credentials_confirmed ?? null,
      custom_words: n(r.custom_words),
      categories: n(r.categories),
      favorites: n(r.favorites),
      images: n(r.images),
    })),
  };
}

// How many no-account devices became registered accounts, and how that is going.
async function deviceAnalytics(q, deps) {
  const now = Date.now();
  const today = deps.dayIndex(now);
  const tz = deps.reportTzMin;
  const from = today - 29;
  const totals = await deviceTotals(q);
  const series = async (col, where) => {
    const res = await q(
      `SELECT (${col} + $1::bigint) / 86400000 AS d, count(*) AS n FROM aac_users
       WHERE ${where} AND ${col} >= $2::bigint AND ${col} < $3::bigint GROUP BY d;`,
      [tz * 60000, dayStartMs(from, tz), dayStartMs(today + 1, tz)],
    );
    const map = new Map((res.rows || []).map((r) => [Number(r.d), Number(r.n)]));
    const out = [];
    for (let d = from; d <= today; d++) out.push({ day: d, count: map.get(d) || 0 });
    return out;
  };
  let ledger = { applied: 0, verified: 0, needs_review: 0, images_moved: 0 };
  try {
    const r = (
      await q(
        `SELECT count(*) FILTER (WHERE status = 'applied') AS applied,
                count(*) FILTER (WHERE status = 'verified') AS verified,
                count(*) FILTER (WHERE status = 'needs_review') AS needs_review,
                COALESCE(sum(media_claimed), 0) AS images_moved
         FROM aac_device_migrations;`,
      )
    ).rows[0];
    ledger = {
      applied: Number(r.applied),
      verified: Number(r.verified),
      needs_review: Number(r.needs_review),
      images_moved: Number(r.images_moved),
    };
  } catch (_) {
    // Ledger does not exist until the first conversion.
  }
  const [converted_series, new_series] = await Promise.all([
    series('converted_at', 'converted_at IS NOT NULL'),
    series('created_at', 'TRUE'),
  ]);
  return {
    now,
    totals,
    conversion_rate: totals.total > 0 ? totals.converted / totals.total : 0,
    converted_30d: converted_series,
    new_devices_30d: new_series,
    migrations: ledger,
  };
}

// ---------------------------------------------------------------- overview

async function overview(q, deps) {
  const now = Date.now();
  const today = deps.dayIndex(now);
  const [c, series, devices] = await Promise.all([
    counts(q, now, deps),
    registrationSeries(q, today - 29, today, deps),
    deviceTotals(q),
  ]);
  return {
    now,
    counts: c,
    registrations_30d: series,
    anonymous_devices: devices.without_account,
    total_devices: devices.total,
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
  if (['caregiver', 'clinical', 'admin'].includes(role)) where.push(`role = ${add(role)}`);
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

async function usageStats(q, deviceUserId, accountId) {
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
  // After an automatic conversion the rows are owned by the account itself.
  const o3 = accountId || owners[0];
  const count = async (table) => {
    try {
      const r = await q(`SELECT count(*) AS n FROM ${table} WHERE owner_id IN ($1, $2, $3);`, [owners[0], o2, o3]);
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

  const [history, sessions, days, activity, usage] = await Promise.all([
    q(
      `SELECT id, at, plan, status, expires_at, amount_birr, transaction_id, event
       FROM aac_subscription_history WHERE ${PH('phone')} = ${PH('$1')}
       ORDER BY id DESC LIMIT 100;`,
      [row.phone],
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
    usageStats(q, deviceUserId, id),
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
  const res = await q(
    `SELECT *, (expires_at > now()) AS is_active FROM aac_pro_subscriptions
     WHERE ${PH('phone')} = ${PH('$1')} ORDER BY expires_at DESC LIMIT 1;`,
    [phone],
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
  const sub = await currentSubscription(q, acct.phone);
  const adminTag = `ADMIN:${admin.id}`;
  const days = Number(body.days);
  const validDays = Number.isInteger(days) && days >= 1 && days <= 3650;

  if (action === 'grant_pro') {
    const plan = String(body.plan ?? 'pro_monthly');
    if (!PAID_PLANS.includes(plan)) return deps.json({ error: 'plan must be pro_monthly or pro_yearly' }, 400, deps.headers);
    const d = body.days == null ? PLAN_DAYS[plan] : days;
    if (!Number.isInteger(d) || d < 1 || d > 3650) return deps.json({ error: 'days must be 1-3650' }, 400, deps.headers);
    if (sub) {
      await q(
        `UPDATE aac_pro_subscriptions SET plan = $2, status = 'active', purchase_token = $3,
           transaction_id = $4, amount_birr = 0, purchased_at = NOW(),
           expires_at = CASE WHEN expires_at > NOW() AND plan <> '${TRIAL_PLAN}'
                             THEN expires_at + ($5::int * INTERVAL '1 day')
                             ELSE NOW() + ($5::int * INTERVAL '1 day') END,
           verified_at = NOW(), updated_at = NOW()
         WHERE phone = $1;`,
        [sub.phone, plan, `${adminTag}:${Date.now()}`, adminTag, d],
      );
    } else {
      await q(
        `INSERT INTO aac_pro_subscriptions
           (phone, plan, status, purchase_token, transaction_id, amount_birr, purchased_at, expires_at, verified_at, updated_at)
         VALUES ($1, $2, 'active', $3, $4, 0, NOW(), NOW() + ($5::int * INTERVAL '1 day'), NOW(), NOW());`,
        [String(acct.phone).slice(0, 20), plan, `${adminTag}:${Date.now()}`, adminTag, d],
      );
    }
    await deps.audit(deps.env, deps.sql, admin.id, 'admin_grant_pro', id, `${plan} +${d} days`);
  } else if (action === 'extend') {
    if (!sub) return deps.json({ error: 'This user has no subscription or trial to extend.' }, 400, deps.headers);
    if (!validDays || days > 365) return deps.json({ error: 'days must be 1-365' }, 400, deps.headers);
    await q(
      `UPDATE aac_pro_subscriptions SET status = 'active',
         expires_at = GREATEST(expires_at, NOW()) + ($2::int * INTERVAL '1 day'), updated_at = NOW()
       WHERE phone = $1;`,
      [sub.phone, days],
    );
    await deps.audit(deps.env, deps.sql, admin.id, 'admin_extend', id, `${sub.plan} +${days} days`);
  } else if (action === 'terminate') {
    const active = sub && (sub.is_active === true || sub.is_active === 't' || sub.is_active === 'true');
    if (!active) return deps.json({ error: 'There is no active subscription or trial to end.' }, 400, deps.headers);
    await q(
      `UPDATE aac_pro_subscriptions SET status = 'cancelled', expires_at = NOW(), updated_at = NOW() WHERE phone = $1;`,
      [sub.phone],
    );
    await deps.audit(deps.env, deps.sql, admin.id, 'admin_terminate', id, `${sub.plan} ended early`);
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
    q('SELECT count(*) AS n FROM aac_accounts WHERE created_at < $1::bigint;', [fromMs]),
    q('SELECT day, count(*) AS n FROM aac_activity_days WHERE day BETWEEN $1 AND $2 GROUP BY day;', [fromDay, toDay]),
    q(
      `SELECT (at + $3::bigint) / 86400000 AS d, count(*) AS n, count(DISTINCT actor_id) AS u
       FROM aac_audit_log WHERE action = 'login_ok' AND at >= $1::bigint AND at < $2::bigint GROUP BY d;`,
      [fromMs, toMs, tz * 60000],
    ),
    q(
      `SELECT (day + 3) / 7 AS wk, count(DISTINCT account_id) AS n FROM aac_activity_days
       WHERE day BETWEEN $1 AND $2 GROUP BY wk ORDER BY wk;`,
      [fromDay, toDay],
    ),
    q(
      `SELECT to_char(date '1970-01-01' + day, 'YYYY-MM') AS m, count(DISTINCT account_id) AS n
       FROM aac_activity_days WHERE day BETWEEN $1 AND $2 GROUP BY m ORDER BY m;`,
      [fromDay, toDay],
    ),
    q(
      `SELECT count(DISTINCT account_id) FILTER (WHERE day = $1) AS dau,
              count(DISTINCT account_id) FILTER (WHERE day >= $1 - 6) AS wau,
              count(DISTINCT account_id) FILTER (WHERE day >= $1 - 29) AS mau
       FROM aac_activity_days WHERE day >= $1 - 29;`,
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
                 WHERE created_at >= $1::bigint AND created_at < $2::bigint AND created_at >= $5::bigint) c;`,
          [fromMs, toMs, tz * 60000, todayIdx, track.ms],
        )
      : Promise.resolve({ rows: [] }),
    track
      ? q(
          `SELECT (d + 3) / 7 AS wk, count(*) AS size,
                  count(*) FILTER (WHERE EXISTS (SELECT 1 FROM aac_activity_days x WHERE x.account_id = c.id AND x.day >= d + 7)) AS retained
           FROM (SELECT id, (created_at + $3::bigint) / 86400000 AS d FROM aac_accounts
                 WHERE created_at >= $1::bigint AND created_at < $2::bigint AND created_at >= $5::bigint) c
           WHERE d + 7 <= $4 GROUP BY wk ORDER BY wk;`,
          [fromMs, toMs, tz * 60000, todayIdx, track.ms],
        )
      : Promise.resolve({ rows: [] }),
    q(
      `WITH acct AS (SELECT id, phone FROM aac_accounts),
            paid AS (SELECT ${PH('phone')} AS p, min(at) AS first_at FROM aac_subscription_history
                     WHERE plan <> '${TRIAL_PLAN}' AND transaction_id NOT LIKE 'ADMIN:%'
                       AND event IN ('started', 'purchased', 'baseline') GROUP BY ${PH('phone')}),
            trial AS (SELECT ${PH('phone')} AS p, min(at) AS first_at FROM aac_subscription_history
                      WHERE plan = '${TRIAL_PLAN}' AND event IN ('started', 'purchased', 'baseline') GROUP BY ${PH('phone')})
       SELECT count(*) AS total,
              count(*) FILTER (WHERE EXISTS (SELECT 1 FROM paid WHERE paid.p = ${PH('acct.phone')})) AS ever_paid,
              count(*) FILTER (WHERE EXISTS (SELECT 1 FROM trial WHERE trial.p = ${PH('acct.phone')})) AS ever_trial,
              count(*) FILTER (WHERE EXISTS (
                SELECT 1 FROM trial JOIN paid ON paid.p = trial.p
                WHERE trial.p = ${PH('acct.phone')} AND paid.first_at >= trial.first_at)) AS trial_to_paid
       FROM acct;`,
    ),
    q(
      `WITH u AS (${USERS_CTE})
       SELECT sub_plan, count(*) AS n FROM u WHERE tier = 'pro' GROUP BY sub_plan;`,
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
  const [c, fresh, last] = await Promise.all([
    counts(q, now, deps),
    q(
      `WITH u AS (${USERS_CTE}) SELECT * FROM u WHERE created_at > $1::bigint ORDER BY created_at ASC LIMIT 25;`,
      [since],
    ),
    q('SELECT COALESCE(max(id), 0) AS id FROM aac_audit_log;'),
  ]);
  const latest = Number((last.rows || [])[0]?.id ?? 0);
  return {
    now,
    counts: c,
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
    q('SELECT count(*) AS n FROM aac_pro_subscriptions;'),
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

  const userMatch = /^\/api\/admin\/users\/([A-Za-z0-9]+)(\/subscription|\/delete)?$/.exec(path);
  const simple = {
    '/api/admin/overview': overview,
    '/api/admin/users': listUsers,
    '/api/admin/analytics': analytics,
    '/api/admin/activity': activityFeed,
    '/api/admin/live': live,
    '/api/admin/app-info': appInfo,
    '/api/admin/devices': listDevices,
    '/api/admin/devices/analytics': deviceAnalytics,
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
  if (path === '/api/admin/devices/analytics' && method === 'GET') return respond(await deviceAnalytics(q, deps));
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
    if (sub === '/delete' && method === 'POST') return deleteAccount(q, request, id, deps, admin);
  }
  return null;
}
