// Server side of the app's original phone + PIN trial sync and PRO
// subscription records. Older app builds ran these queries straight against
// the database with a connection string compiled into the app, which put the
// database password in every copy of the app. The app now calls these routes
// and only the Worker holds DATABASE_URL.
//
// Routes:   POST /api/legacy/trial/sync      register or refresh a trial user
//           POST /api/legacy/trial/auth      sign in with phone + PIN
//           POST /api/legacy/pro/activate    record a PRO payment reference
//           POST /api/legacy/pro/restore     read the PRO status for a phone
//
// PIN hashes never leave the server: a sync only sets the hash for a phone
// that has none yet, and sign-in checks the PIN here.

const TRIAL_DAYS = 60;
// Mirrors SubscriptionPlan in lib/services/subscription_service.dart.
const PLANS = {
  pro_trial: { amount: 0, days: 30 },
  pro_monthly: { amount: 499, days: 30 },
  pro_yearly: { amount: 5329, days: 365 },
};
const MAX_WRONG_PINS = 10;
const WINDOW_MS = 15 * 60000;

let _ready = false;

const clean = (v, max) => String(v ?? '').replace(/[\u0000-\u001f]/g, ' ').trim().slice(0, max);
const cleanPhone = (v) => {
  const s = clean(v, 20);
  const digits = s.replace(/[^0-9]/g, '');
  if (/^0[79][0-9]{8}$/.test(digits)) return `+251${digits.slice(1)}`;
  if (/^251[79][0-9]{8}$/.test(digits)) return `+${digits}`;
  if (/^[79][0-9]{8}$/.test(digits)) return `+251${digits}`;
  return s;
};
const ethiopianCore9 = (v) => {
  const digits = String(v ?? '').replace(/[^0-9]/g, '');
  if (/^251[79][0-9]{8}$/.test(digits)) return digits.slice(3);
  if (/^0[79][0-9]{8}$/.test(digits)) return digits.slice(1);
  if (/^[79][0-9]{8}$/.test(digits)) return digits;
  return '';
};

async function ensureLegacySchema(env, sql) {
  if (_ready) return;
  const run = (text) => sql(env.DATABASE_URL, text, []);
  await run(`CREATE TABLE IF NOT EXISTS aac_trial_users (
    id SERIAL PRIMARY KEY,
    phone VARCHAR(20) NOT NULL UNIQUE,
    name TEXT NOT NULL,
    pin_hash TEXT,
    last_device_id TEXT,
    last_device_name TEXT,
    last_platform TEXT,
    last_login_at TIMESTAMPTZ,
    agreed_at TIMESTAMPTZ NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    last_opened_date DATE NOT NULL DEFAULT CURRENT_DATE,
    days_used INTEGER NOT NULL DEFAULT 0,
    days_remaining INTEGER NOT NULL DEFAULT 60,
    trial_status VARCHAR(20) NOT NULL DEFAULT 'active',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
  );`);
  await run(`ALTER TABLE aac_trial_users
    ADD COLUMN IF NOT EXISTS pin_hash TEXT,
    ADD COLUMN IF NOT EXISTS last_device_id TEXT,
    ADD COLUMN IF NOT EXISTS last_device_name TEXT,
    ADD COLUMN IF NOT EXISTS last_platform TEXT,
    ADD COLUMN IF NOT EXISTS last_login_at TIMESTAMPTZ;`);
  await run(`CREATE TABLE IF NOT EXISTS aac_user_devices (
    id SERIAL PRIMARY KEY,
    phone VARCHAR(20) NOT NULL,
    device_id TEXT NOT NULL,
    device_name TEXT NOT NULL,
    platform VARCHAR(32) NOT NULL,
    first_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    last_seen_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (phone, device_id)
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
  await run(`CREATE TABLE IF NOT EXISTS aac_legacy_attempts (
    id BIGSERIAL PRIMARY KEY, key TEXT NOT NULL, at BIGINT NOT NULL);`);
  await run('CREATE INDEX IF NOT EXISTS aac_legacy_attempts_idx ON aac_legacy_attempts (key, at);');
  _ready = true;
}

// Columns returned to the app. pin_hash is deliberately absent.
const TRIAL_COLUMNS = `
  phone, name, last_device_id, last_device_name, last_platform,
  agreed_at::text AS agreed_at, start_date::text AS start_date, end_date::text AS end_date,
  CURRENT_DATE::text AS server_now, days_used, days_remaining, trial_status`;

const UPSERT_TRIAL_SQL = `
INSERT INTO aac_trial_users (
  phone, name, agreed_at, start_date, end_date, last_opened_date, days_used, days_remaining, trial_status,
  pin_hash, last_device_id, last_device_name, last_platform, last_login_at, updated_at
) VALUES (
  $1, $2, $3::timestamptz,
  LEAST($4::date, CURRENT_DATE),
  (LEAST($4::date, CURRENT_DATE) + ($5::int * INTERVAL '1 day'))::date,
  CURRENT_DATE,
  GREATEST(0, CURRENT_DATE - LEAST($4::date, CURRENT_DATE)),
  GREATEST(0, (LEAST($4::date, CURRENT_DATE) + ($5::int * INTERVAL '1 day'))::date - CURRENT_DATE),
  CASE WHEN CURRENT_DATE < (LEAST($4::date, CURRENT_DATE) + ($5::int * INTERVAL '1 day'))::date THEN 'active' ELSE 'expired' END,
  $6, $7, $8, $9,
  CASE WHEN $7::text IS NOT NULL THEN NOW() ELSE NULL END,
  NOW()
)
ON CONFLICT (phone) DO UPDATE SET
  name = EXCLUDED.name,
  pin_hash = CASE WHEN COALESCE(aac_trial_users.pin_hash, '') = '' THEN $6 ELSE aac_trial_users.pin_hash END,
  last_device_id = COALESCE($7, aac_trial_users.last_device_id),
  last_device_name = COALESCE($8, aac_trial_users.last_device_name),
  last_platform = COALESCE($9, aac_trial_users.last_platform),
  last_login_at = CASE WHEN $7::text IS NOT NULL THEN NOW() ELSE aac_trial_users.last_login_at END,
  end_date = (aac_trial_users.start_date + ($5::int * INTERVAL '1 day'))::date,
  last_opened_date = GREATEST(aac_trial_users.last_opened_date, CURRENT_DATE),
  days_used = GREATEST(0, CURRENT_DATE - aac_trial_users.start_date),
  days_remaining = GREATEST(0, (aac_trial_users.start_date + ($5::int * INTERVAL '1 day'))::date - CURRENT_DATE),
  trial_status = CASE WHEN CURRENT_DATE < (aac_trial_users.start_date + ($5::int * INTERVAL '1 day'))::date THEN 'active' ELSE 'expired' END,
  updated_at = NOW()
RETURNING ${TRIAL_COLUMNS};`;

const UPSERT_DEVICE_SQL = `
INSERT INTO aac_user_devices (phone, device_id, device_name, platform, first_seen_at, last_seen_at)
VALUES ($1, $2, $3, $4, NOW(), NOW())
ON CONFLICT (phone, device_id) DO UPDATE SET
  device_name = EXCLUDED.device_name, platform = EXCLUDED.platform, last_seen_at = NOW();`;

const PRO_COLUMNS = `
  phone, plan, CASE WHEN expires_at > NOW() THEN 'active' ELSE 'expired' END AS status,
  purchase_token, transaction_id, purchased_at::text AS purchased_at,
  expires_at::text AS expires_at, NOW()::text AS server_now`;

const UPSERT_PRO_SQL = `
INSERT INTO aac_pro_subscriptions (
  phone, plan, status, purchase_token, transaction_id, amount_birr, purchased_at, expires_at, verified_at, updated_at
) VALUES ($1, $2, 'active', $3, $4, $5, NOW(), NOW() + ($6::int * INTERVAL '1 day'), NOW(), NOW())
ON CONFLICT (phone) DO UPDATE SET
  plan = EXCLUDED.plan,
  status = 'active',
  purchase_token = EXCLUDED.purchase_token,
  transaction_id = EXCLUDED.transaction_id,
  amount_birr = EXCLUDED.amount_birr,
  purchased_at = NOW(),
  expires_at = CASE
    WHEN aac_pro_subscriptions.expires_at > NOW()
      THEN aac_pro_subscriptions.expires_at + ($6::int * INTERVAL '1 day')
    ELSE NOW() + ($6::int * INTERVAL '1 day')
  END,
  verified_at = NOW(),
  updated_at = NOW()
RETURNING ${PRO_COLUMNS};`;

async function sha256Hex(text) {
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return Array.from(new Uint8Array(digest)).map((b) => b.toString(16).padStart(2, '0')).join('');
}

// Same format as the app's AuthSecurity: "<saltHex>:<sha256(saltHex:secret)>".
async function verifyPin(pin, stored) {
  const parts = String(stored || '').split(':');
  if (parts.length !== 2 || !parts[0] || !parts[1]) return false;
  const actual = await sha256Hex(`${parts[0]}:${String(pin).trim()}`);
  const expected = parts[1].toLowerCase();
  if (actual.length !== expected.length) return false;
  let diff = 0;
  for (let i = 0; i < actual.length; i++) diff |= actual.charCodeAt(i) ^ expected.charCodeAt(i);
  return diff === 0;
}

const isPinHash = (v) => /^[0-9a-f]{32}:[0-9a-f]{64}$/i.test(String(v || ''));
const isDate = (v) => /^\d{4}-\d{2}-\d{2}$/.test(String(v || ''));

export async function handleLegacyRoutes(request, env, url, headers, sql) {
  if (!url.pathname.startsWith('/api/legacy/')) return null;
  try {
    return await legacyRoute(request, env, url, headers, sql);
  } catch {
    return new Response(JSON.stringify({ error: 'Server unavailable. Try again later.' }), { status: 503, headers });
  }
}

async function legacyRoute(request, env, url, headers, sql) {
  const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers });
  if (request.method !== 'POST') return json({ error: 'Not found' }, 404);
  if (!env.DATABASE_URL) return json({ error: 'DATABASE_URL not configured' }, 500);

  let body;
  try {
    body = await request.json();
  } catch {
    return json({ error: 'Invalid request.' }, 400);
  }
  const q = (text, params = []) => sql(env.DATABASE_URL, text, params);
  await ensureLegacySchema(env, sql);
  const route = url.pathname.slice('/api/legacy/'.length);
  const phone = cleanPhone(body.phone);
  if (!phone) return json({ error: 'Phone number is required.' }, 400);
  const core9 = ethiopianCore9(phone);
  // Resolve an already-stored phone string (which may be `09...` on legacy rows)
  // so `+2519...` and `09...` always hit the same record without duplicating.
  const resolveStoredPhone = async (table) => {
    if (!core9) return phone;
    const hit = (
      await q(
        `SELECT phone FROM ${table}
         WHERE phone = $1::text OR right(regexp_replace(phone, '[^0-9]', '', 'g'), 9) = $2::text
         ORDER BY (phone = $1::text) DESC LIMIT 1;`,
        [phone, core9],
      )
    ).rows?.[0];
    return hit?.phone || phone;
  };
  const device = body.device && typeof body.device === 'object' ? body.device : null;
  const deviceId = device ? clean(device.deviceId, 200) || null : null;
  const deviceName = device ? clean(device.deviceName, 200) || null : null;
  const platform = device ? clean(device.platform, 32) || null : null;

  const touchDevice = async () => {
    if (!deviceId) return;
    try {
      await q(UPSERT_DEVICE_SQL, [phone, deviceId, deviceName || 'Unknown device', platform || 'unknown']);
    } catch {
      // Device history is best effort, as it was in the app.
    }
  };

  if (route === 'trial/sync') {
    const name = clean(body.name, 200);
    if (!name) return json({ error: 'Name is required.' }, 400);
    const agreedAt = Number.isNaN(Date.parse(body.agreedAt)) ? new Date().toISOString() : new Date(body.agreedAt).toISOString();
    const startDate = isDate(body.startDate) ? body.startDate : new Date().toISOString().slice(0, 10);
    const pinHash = isPinHash(body.pinHash) ? String(body.pinHash).toLowerCase() : null;
    const targetPhone = await resolveStoredPhone('aac_trial_users');
    // Anyone may create a record for a new phone, but once a PIN is set only
    // the device holding that PIN hash (it is never sent back) may change it.
    const existing = (await q('SELECT pin_hash FROM aac_trial_users WHERE phone = $1 LIMIT 1;', [targetPhone])).rows?.[0];
    const storedHash = String(existing?.pin_hash || '').trim().toLowerCase();
    if (storedHash && pinHash !== storedHash) {
      return json({ error: 'This phone is already registered. Sign in with its PIN.' }, 409);
    }
    const res = await q(UPSERT_TRIAL_SQL, [targetPhone, name, agreedAt, startDate, TRIAL_DAYS, pinHash, deviceId, deviceName, platform]);
    await touchDevice();
    const row = (res.rows || [])[0];
    if (!row) return json({ error: 'Could not save.' }, 500);
    return json({ record: row });
  }

  if (route === 'trial/auth') {
    const pin = String(body.pin ?? '');
    const targetPhone = await resolveStoredPhone('aac_trial_users');
    const key = `pin:${targetPhone}`;
    const since = Date.now() - WINDOW_MS;
    const tries = await q('SELECT count(*) AS c FROM aac_legacy_attempts WHERE key = $1 AND at > $2;', [key, since]);
    if (Number((tries.rows || [])[0]?.c ?? 0) >= MAX_WRONG_PINS) {
      return json({ error: 'Too many wrong attempts. Try again in a few minutes.' }, 429);
    }
    const res = await q('SELECT pin_hash FROM aac_trial_users WHERE phone = $1 LIMIT 1;', [targetPhone]);
    const row = (res.rows || [])[0];
    if (!row) return json({ found: false });
    const stored = String(row.pin_hash || '').trim();
    if (!stored) return json({ error: 'pin_not_set' }, 409);
    if (!pin || !(await verifyPin(pin, stored))) {
      await q('INSERT INTO aac_legacy_attempts (key, at) VALUES ($1, $2);', [key, Date.now()]);
      await q('DELETE FROM aac_legacy_attempts WHERE at < $1;', [Date.now() - 24 * 3600 * 1000]);
      return json({ error: 'invalid_credentials' }, 401);
    }
    const upd = await q(
      `UPDATE aac_trial_users SET
         last_device_id = COALESCE($2, last_device_id),
         last_device_name = COALESCE($3, last_device_name),
         last_platform = COALESCE($4, last_platform),
         last_login_at = CASE WHEN $2::text IS NOT NULL THEN NOW() ELSE last_login_at END,
         last_opened_date = GREATEST(last_opened_date, CURRENT_DATE),
         days_used = GREATEST(0, CURRENT_DATE - start_date),
         days_remaining = GREATEST(0, end_date - CURRENT_DATE),
         trial_status = CASE WHEN CURRENT_DATE < end_date THEN 'active' ELSE 'expired' END,
         updated_at = NOW()
       WHERE phone = $1 RETURNING ${TRIAL_COLUMNS};`,
      [targetPhone, deviceId, deviceName, platform],
    );
    await touchDevice();
    return json({ found: true, record: (upd.rows || [])[0] });
  }

  if (route === 'pro/activate') {
    const plan = String(body.plan ?? '');
    const ref = clean(body.paymentReference, 64);
    if (!Object.hasOwn(PLANS, plan)) return json({ error: 'Unknown plan.' }, 400);
    if (ref.length < 4) return json({ error: 'Enter a valid reference.' }, 400);
    if (plan === 'pro_trial') {
      const targetPhone = await resolveStoredPhone('aac_pro_subscriptions');
      const existing = (
        await q(`SELECT ${PRO_COLUMNS} FROM aac_pro_subscriptions WHERE phone = $1 LIMIT 1;`, [targetPhone])
      ).rows?.[0];
      if (existing) {
        return json({ record: { ...existing, purchase_token: '', transaction_id: '' } });
      }
      const token = await sha256Hex(`${targetPhone}:pro_trial:${ref}`);
      const res = await q(UPSERT_PRO_SQL, [
        String(targetPhone).slice(0, 20),
        'pro_trial',
        token,
        'FREE_TRIAL_30D',
        PLANS.pro_trial.amount,
        PLANS.pro_trial.days,
      ]);
      const row = (res.rows || [])[0];
      if (!row) return json({ error: 'Could not start trial.' }, 500);
      await touchDevice();
      return json({ record: { ...row, purchase_token: '', transaction_id: '' } });
    }
    // A typed receipt reference proves nothing, so paid plans go through the
    // admin-verified billing flow instead.
    return json({ error: 'Payments are now confirmed by an administrator. Open Account > Billing to pay for PRO.' }, 400);
  }

  if (route === 'pro/restore') {
    const targetPhone = await resolveStoredPhone('aac_pro_subscriptions');
    const res = await q(`SELECT ${PRO_COLUMNS} FROM aac_pro_subscriptions WHERE phone = $1 LIMIT 1;`, [targetPhone]);
    const row = (res.rows || [])[0];
    if (!row) return json({ record: null });
    // Receipt token and transaction ID stay on the server.
    return json({ record: { ...row, purchase_token: '', transaction_id: '' } });
  }

  return json({ error: 'Not found' }, 404);
}
