// No-Account Devices -> registered Individual Caregiver accounts.
//
// Every install holds a random installation key (never hardware fingerprints)
// that it sends as `X-AAC-Device-Key`. The worker stores only its SHA-256 hash
// next to the device's existing `UA####` row in `aac_users`.
//
// On the first claim from a device that has no account, the worker creates a
// caregiver account (Caregiver 001 / caregiver_001 / a unique six-digit
// temporary code) and moves everything the device owned to that account in ONE
// SQL statement, so it either all happens or none of it does:
//   * the device row is flipped to "converted" only if it was not converted yet
//     (this is what prevents duplicate conversions, even for parallel requests),
//   * the account is inserted only if that flip happened,
//   * every owner_id row, the web state and the uploaded images are re-pointed
//     to the new account (UPDATE, never DELETE or copy),
//   * a ledger row records how many rows moved from each table.
// The device row itself is kept forever; the ledger is then verified.
//
// Secrets: the temporary code is stored as a PBKDF2 hash (like every PIN) plus
// an HMAC fingerprint (unique index, guarantees no two live codes are equal) and
// an AES-GCM sealed copy that is deleted the moment the user sets permanent
// credentials. The code is only ever shown to the holder of the device key.

export const OWNER_TABLES = [
  'aac_categories',
  'aac_context_expressions',
  'aac_custom_items',
  'aac_favorites',
  'aac_folder_items',
  'aac_folders',
  'aac_intention_categories',
  'aac_item_categories',
  'aac_settings',
  'aac_shared_library',
  'aac_tile_overrides',
  'aac_tile_prefs',
];

export const TEMP_CODE_TTL_MS = 30 * 24 * 60 * 60 * 1000;
const SEEN_MS = 2 * 60 * 1000;
const USERNAME_RE = /^[A-Za-z0-9._-]{3,30}$/;
const KEY_RE = /^[A-Za-z0-9_-]{32,128}$/;
const MIN_PASSWORD = 6;
const MAX_PASSWORD = 64;
const MEDIA_REF = "'/api/media/((?:images|audio)/[A-Za-z0-9._-]+)'";

const enc = new TextEncoder();
const dec = new TextDecoder();

// ---------------------------------------------------------------- crypto

function toHex(bytes) {
  return [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function b64u(bytes) {
  let s = '';
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function unb64u(str) {
  const pad = str.length % 4 === 0 ? '' : '='.repeat(4 - (str.length % 4));
  const bin = atob(str.replace(/-/g, '+').replace(/_/g, '/') + pad);
  return Uint8Array.from(bin, (c) => c.charCodeAt(0));
}

async function sha256Hex(text) {
  return toHex(await crypto.subtle.digest('SHA-256', enc.encode(text)));
}

async function hmacHex(env, message) {
  const key = await crypto.subtle.importKey(
    'raw',
    enc.encode(env.AUTH_SECRET),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  return toHex(await crypto.subtle.sign('HMAC', key, enc.encode(message)));
}

async function aesKey(env, usages) {
  const raw = await crypto.subtle.digest('SHA-256', enc.encode(`aac-temp-code-v1:${env.AUTH_SECRET}`));
  return crypto.subtle.importKey('raw', raw, 'AES-GCM', false, usages);
}

async function seal(env, text, aad) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const ct = await crypto.subtle.encrypt(
    { name: 'AES-GCM', iv, additionalData: enc.encode(aad) },
    await aesKey(env, ['encrypt']),
    enc.encode(text),
  );
  return `v1.${b64u(iv)}.${b64u(new Uint8Array(ct))}`;
}

async function unseal(env, sealed, aad) {
  try {
    const [v, iv, ct] = String(sealed || '').split('.');
    if (v !== 'v1' || !iv || !ct) return null;
    const pt = await crypto.subtle.decrypt(
      { name: 'AES-GCM', iv: unb64u(iv), additionalData: enc.encode(aad) },
      await aesKey(env, ['decrypt']),
      unb64u(ct),
    );
    return dec.decode(pt);
  } catch (_) {
    return null;
  }
}

/** Unbiased random six-digit code, never an obvious pattern. */
export function generateTempCode() {
  const limit = 4294967296 - (4294967296 % 1000000);
  for (;;) {
    const n = crypto.getRandomValues(new Uint32Array(1))[0];
    if (n >= limit) continue;
    const code = String(n % 1000000).padStart(6, '0');
    if (/^(\d)\1{5}$/.test(code) || code === '123456' || code === '654321') continue;
    return code;
  }
}

export function tempCodeExpired(row, now = Date.now()) {
  if (row.credentials_confirmed !== false) return false;
  const issued = Number(row.temp_code_issued_at || 0);
  return issued > 0 && now > issued + TEMP_CODE_TTL_MS;
}

function isUniqueViolation(err) {
  const t = String(err?.message ?? err).toLowerCase();
  return t.includes('duplicate key') || t.includes('unique constraint') || t.includes('_uq');
}

function pad3(n) {
  return String(n).padStart(3, '0');
}

// ---------------------------------------------------------------- schema

let _deviceCols = false;
let _accountCols = false;

/** aac_users (the device table) and image ownership. Safe to call from any route. */
export async function ensureDeviceColumns(env, sql) {
  if (_deviceCols) return;
  const run = (text) => sql(env.DATABASE_URL, text);
  await run('CREATE SEQUENCE IF NOT EXISTS aac_user_seq START 1;');
  await run(
    `CREATE TABLE IF NOT EXISTS aac_users (
       id TEXT PRIMARY KEY,
       seq BIGINT NOT NULL UNIQUE,
       created_at BIGINT NOT NULL
     );`,
  );
  await run('ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS legacy_id TEXT UNIQUE;');
  await run("ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS account_type TEXT NOT NULL DEFAULT 'caregiver';");
  await run("ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS display_name TEXT NOT NULL DEFAULT '';");
  await run('ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS key_hash TEXT;');
  await run('ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS bound_at BIGINT;');
  await run('ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS last_seen_at BIGINT;');
  await run('ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS account_id TEXT;');
  await run('ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS origin_account_id TEXT;');
  await run('ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS converted_at BIGINT;');
  await run("ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS conversion_status TEXT NOT NULL DEFAULT 'pending';");
  await run('CREATE UNIQUE INDEX IF NOT EXISTS aac_users_key_hash_uq ON aac_users (key_hash) WHERE key_hash IS NOT NULL;');
  await run(
    `CREATE TABLE IF NOT EXISTS aac_media_assets (
       object_key TEXT PRIMARY KEY,
       mime_type TEXT,
       byte_size BIGINT,
       created_at TIMESTAMPTZ DEFAULT now()
     );`,
  );
  await run('ALTER TABLE aac_media_assets ADD COLUMN IF NOT EXISTS owner_id TEXT;');
  await run('CREATE INDEX IF NOT EXISTS aac_media_assets_owner_idx ON aac_media_assets (owner_id);');
  _deviceCols = true;
}

/** Account columns, ledger and device links. Needs aac_accounts to exist. */
export async function ensureAccountColumns(env, sql) {
  if (_accountCols) return;
  await ensureDeviceColumns(env, sql);
  const run = (text) => sql(env.DATABASE_URL, text);
  await run('ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS converted_from_device TEXT;');
  await run('ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS credentials_confirmed BOOLEAN NOT NULL DEFAULT TRUE;');
  await run('ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS temp_code_fp TEXT;');
  await run('ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS temp_code_enc TEXT;');
  await run('ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS temp_code_issued_at BIGINT;');
  await run("ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS account_origin TEXT NOT NULL DEFAULT 'registered';");
  await run('CREATE UNIQUE INDEX IF NOT EXISTS aac_accounts_temp_fp_uq ON aac_accounts (temp_code_fp) WHERE temp_code_fp IS NOT NULL;');
  await run('CREATE UNIQUE INDEX IF NOT EXISTS aac_accounts_conv_dev_uq ON aac_accounts (converted_from_device) WHERE converted_from_device IS NOT NULL;');
  await run('CREATE SEQUENCE IF NOT EXISTS aac_caregiver_seq START 1;');
  await run(
    `CREATE TABLE IF NOT EXISTS aac_device_migrations (
       id BIGSERIAL PRIMARY KEY,
       device_id TEXT NOT NULL UNIQUE,
       account_id TEXT NOT NULL UNIQUE,
       at BIGINT NOT NULL,
       table_counts JSONB NOT NULL,
       media_claimed INT NOT NULL DEFAULT 0,
       status TEXT NOT NULL DEFAULT 'applied',
       verified_at BIGINT,
       verify_detail TEXT NOT NULL DEFAULT ''
     );`,
  );
  await run(
    `CREATE TABLE IF NOT EXISTS aac_device_links (
       device_id TEXT NOT NULL,
       account_id TEXT NOT NULL,
       linked_at BIGINT NOT NULL,
       method TEXT NOT NULL,
       PRIMARY KEY (device_id, account_id)
     );`,
  );
  _accountCols = true;
}

// ------------------------------------------------------------ data owner

function readDeviceKey(request) {
  const key = (request.headers.get('X-AAC-Device-Key') || '').trim();
  return KEY_RE.test(key) ? key : null;
}

/**
 * Decides whose data a request may read or write.
 *
 *  - Device never claimed (old client / anonymous id): unchanged, owner = id.
 *  - Device claimed: the request must prove it, with the device key or with a
 *    sign-in token of the account that owns the device's data.
 *  - Device owned by an account: the owner is that account, so every device
 *    linked to the account sees the same words and images.
 *
 * Returns { ownerId } or { denied: true, error }.
 */
export async function deviceOwner(request, env, sql, deviceId, verifyBearer) {
  await ensureDeviceColumns(env, sql);
  const res = await sql(
    env.DATABASE_URL,
    'SELECT id, key_hash, account_id, last_seen_at FROM aac_users WHERE id = $1;',
    [deviceId],
  );
  const row = (res.rows || [])[0];
  if (!row) return { ownerId: deviceId };

  const now = Date.now();
  const seen = Number(row.last_seen_at || 0);
  if (now - seen > SEEN_MS) {
    await sql(env.DATABASE_URL, 'UPDATE aac_users SET last_seen_at = $2 WHERE id = $1;', [row.id, now]);
  }
  if (!row.key_hash && !row.account_id) return { ownerId: deviceId };

  let allowed = false;
  const key = readDeviceKey(request);
  if (key && row.key_hash && (await sha256Hex(key)) === row.key_hash) allowed = true;
  if (!allowed && row.account_id && verifyBearer) {
    allowed = (await verifyBearer(request)) === row.account_id;
  }
  if (!allowed) {
    return { denied: true, error: 'This device is not authorized for that data. Sign in to your account.' };
  }
  return { ownerId: row.account_id || deviceId };
}

// ------------------------------------------------------------- conversion

function refsSql(ownerParam) {
  const parts = OWNER_TABLES.map(
    (t) => `SELECT (regexp_matches(to_jsonb(x)::text, ${MEDIA_REF}, 'g'))[1] AS k FROM ${t} x WHERE x.owner_id = ${ownerParam}`,
  );
  parts.push(
    `SELECT (regexp_matches(to_jsonb(x)::text, ${MEDIA_REF}, 'g'))[1] AS k FROM aac_web_state x WHERE x.id = ${ownerParam}`,
  );
  return parts.join('\n       UNION ');
}

/** Gives unowned uploaded files that a device's own rows point to to that owner. */
async function claimMediaRefs(env, sql, ownerId) {
  const res = await sql(
    env.DATABASE_URL,
    `WITH refs AS (${refsSql('$1::text')})
     UPDATE aac_media_assets SET owner_id = $1::text
     WHERE owner_id IS NULL AND object_key IN (SELECT k FROM refs)
     RETURNING 1;`,
    [ownerId],
  );
  return (res.rows || []).length;
}

function convertSql() {
  const moves = OWNER_TABLES.map(
    (t, i) => `m${i} AS (UPDATE ${t} SET owner_id = $2::text WHERE owner_id = $1::text AND EXISTS (SELECT 1 FROM acct) RETURNING 1)`,
  );
  const counts = OWNER_TABLES.map((t, i) => `'${t}', (SELECT count(*) FROM m${i})`);
  counts.push("'aac_web_state', (SELECT count(*) FROM ws)");
  return `WITH dev AS (
       UPDATE aac_users
       SET account_id = $2::text, origin_account_id = $2::text, converted_at = $8::bigint, conversion_status = 'converted'
       WHERE id = $1::text AND account_id IS NULL AND origin_account_id IS NULL
       RETURNING id
     ),
     acct AS (
       INSERT INTO aac_accounts
         (id, phone, pin_hash, role, status, display_name, device_user_id, created_at, username,
          credentials_confirmed, temp_code_fp, temp_code_enc, temp_code_issued_at, converted_from_device, account_origin)
       SELECT $2::text, NULL, $3::text, 'caregiver', 'active', $4::text, $1::text, $8::bigint, $5::text,
              false, $6::text, $7::text, $8::bigint, $1::text, 'device_conversion'
       WHERE EXISTS (SELECT 1 FROM dev)
       RETURNING id
     ),
     refs AS (${refsSql('$1::text')}),
     ${moves.join(',\n     ')},
     ws AS (UPDATE aac_web_state SET id = $2::text WHERE id = $1::text AND EXISTS (SELECT 1 FROM acct) RETURNING 1),
     media AS (
       UPDATE aac_media_assets SET owner_id = $2::text
       WHERE EXISTS (SELECT 1 FROM acct)
         AND (owner_id = $1::text OR (owner_id IS NULL AND object_key IN (SELECT k FROM refs)))
       RETURNING 1
     ),
     ledger AS (
       INSERT INTO aac_device_migrations (device_id, account_id, at, table_counts, media_claimed)
       SELECT $1::text, $2::text, $8::bigint, jsonb_build_object(${counts.join(', ')}), (SELECT count(*) FROM media)::int
       WHERE EXISTS (SELECT 1 FROM acct)
       RETURNING id
     )
     SELECT (SELECT count(*) FROM dev) AS converted,
            (SELECT count(*) FROM ledger) AS ledgered,
            (SELECT count(*) FROM media) AS media;`;
}

/**
 * Re-counts the moved data and records the result in the ledger. Nothing is
 * deleted by the migration, so "verified" only confirms that no row is left
 * under the old device id and that the account holds at least what moved.
 */
export async function verifyConversion(env, sql, deviceId, accountId) {
  const led = (await sql(env.DATABASE_URL, 'SELECT table_counts, media_claimed FROM aac_device_migrations WHERE device_id = $1;', [deviceId])).rows?.[0];
  if (!led) return { ok: false, detail: 'no ledger row' };
  const expected = typeof led.table_counts === 'string' ? JSON.parse(led.table_counts) : led.table_counts;
  const cols = [];
  OWNER_TABLES.forEach((t, i) => {
    cols.push(`(SELECT count(*) FROM ${t} WHERE owner_id = $1) AS o${i}`);
    cols.push(`(SELECT count(*) FROM ${t} WHERE owner_id = $2) AS n${i}`);
  });
  cols.push('(SELECT count(*) FROM aac_web_state WHERE id = $1) AS ow');
  cols.push('(SELECT count(*) FROM aac_web_state WHERE id = $2) AS nw');
  cols.push('(SELECT count(*) FROM aac_media_assets WHERE owner_id = $1) AS om');
  cols.push('(SELECT count(*) FROM aac_media_assets WHERE owner_id = $2) AS nm');
  const r = (await sql(env.DATABASE_URL, `SELECT ${cols.join(', ')};`, [deviceId, accountId])).rows[0];
  const problems = [];
  OWNER_TABLES.forEach((t, i) => {
    if (Number(r[`o${i}`]) > 0) problems.push(`${t}: ${r[`o${i}`]} row(s) left on the device id`);
    if (Number(r[`n${i}`]) < Number(expected[t] || 0)) problems.push(`${t}: account has fewer rows than moved`);
  });
  if (Number(r.ow) > 0) problems.push('web state left on the device id');
  if (Number(r.om) > 0) problems.push(`${r.om} media file(s) left on the device id`);
  if (Number(r.nm) < Number(led.media_claimed || 0)) problems.push('account owns fewer media files than moved');
  const ok = problems.length === 0;
  await sql(
    env.DATABASE_URL,
    'UPDATE aac_device_migrations SET status = $2, verified_at = $3, verify_detail = $4 WHERE device_id = $1;',
    [deviceId, ok ? 'verified' : 'needs_review', Date.now(), problems.join('; ').slice(0, 500)],
  );
  return { ok, detail: problems.join('; ') };
}

async function getDevice(env, sql, where, value) {
  const res = await sql(env.DATABASE_URL, `SELECT * FROM aac_users WHERE ${where};`, [value]);
  return (res.rows || [])[0] || null;
}

async function convertDevice(env, core, dev) {
  const { sql, hashPin, audit } = core;
  for (let attempt = 0; attempt < 6; attempt++) {
    const n = Number((await sql(env.DATABASE_URL, "SELECT nextval('aac_caregiver_seq') AS n;")).rows[0].n);
    const accountId = `AC${crypto.randomUUID().replace(/-/g, '').slice(0, 12).toUpperCase()}`;
    const code = generateTempCode();
    const now = Date.now();
    let res;
    try {
      res = await sql(env.DATABASE_URL, convertSql(), [
        dev.id,
        accountId,
        await hashPin(code),
        `Caregiver ${pad3(n)}`,
        `caregiver_${pad3(n)}`,
        await hmacHex(env, `tmp:${code}`),
        await seal(env, code, accountId),
        now,
      ]);
    } catch (err) {
      if (isUniqueViolation(err)) continue; // username or code collided: try the next number
      throw err;
    }
    const row = (res.rows || [])[0] || {};
    if (Number(row.converted) === 0) {
      // Another request converted this device first. Nothing was changed here.
      return { dev: await getDevice(env, sql, 'id = $1', dev.id), convertedNow: false };
    }
    const check = await verifyConversion(env, sql, dev.id, accountId);
    await audit(env, sql, accountId, 'device_converted', dev.id, `account ${accountId}, media ${row.media}, verified=${check.ok}`);
    if (!check.ok) await audit(env, sql, accountId, 'device_conversion_flagged', dev.id, check.detail);
    return { dev: await getDevice(env, sql, 'id = $1', dev.id), convertedNow: true };
  }
  throw new Error('could not allocate a unique caregiver username');
}

/** Replaces an account's temporary code (device recovery / admin reset). */
async function issueTempCode(env, core, accountId) {
  const { sql, hashPin } = core;
  for (let attempt = 0; attempt < 6; attempt++) {
    const code = generateTempCode();
    try {
      await sql(
        env.DATABASE_URL,
        `UPDATE aac_accounts
         SET pin_hash = $2, temp_code_fp = $3, temp_code_enc = $4, temp_code_issued_at = $5,
             credentials_confirmed = false, failed_attempts = 0, locked_until = 0
         WHERE id = $1;`,
        [accountId, await hashPin(code), await hmacHex(env, `tmp:${code}`), await seal(env, code, accountId), Date.now()],
      );
      return code;
    } catch (err) {
      if (!isUniqueViolation(err)) throw err;
    }
  }
  throw new Error('could not allocate a unique temporary code');
}

// ------------------------------------------------------------ responses

function deviceStatus(dev, registered) {
  if (dev.origin_account_id) return 'converted';
  if (dev.account_id) return 'linked';
  return registered ? 'has_account' : 'pending';
}

async function hasRegisteredAccount(env, sql, dev) {
  const res = await sql(
    env.DATABASE_URL,
    "SELECT 1 FROM aac_accounts WHERE device_user_id <> '' AND device_user_id IN ($1, $2) LIMIT 1;",
    [dev.id, dev.legacy_id || dev.id],
  );
  return (res.rows || []).length > 0;
}

async function state(env, core, dev, convertedNow) {
  const { sql, publicAccount } = core;
  let account = null;
  if (dev.account_id) {
    account = (await sql(env.DATABASE_URL, 'SELECT * FROM aac_accounts WHERE id = $1;', [dev.account_id])).rows?.[0] || null;
  }
  const registered = dev.account_id ? false : await hasRegisteredAccount(env, sql, dev);
  let welcome = null;
  // The temporary code is revealed only to the holder of the device key, and
  // only for the account that was created from this very device.
  if (account && dev.origin_account_id === account.id && account.credentials_confirmed === false) {
    let code = tempCodeExpired(account) ? null : await unseal(env, account.temp_code_enc, account.id);
    let issued = Number(account.temp_code_issued_at || 0);
    if (!code) {
      code = await issueTempCode(env, core, account.id);
      issued = Date.now();
    }
    welcome = {
      display_name: account.display_name,
      username: account.username,
      temp_code: code,
      expires_at: issued + TEMP_CODE_TTL_MS,
    };
  }
  return {
    device: {
      id: dev.id,
      status: deviceStatus(dev, registered),
      first_seen_at: Number(dev.created_at),
      last_seen_at: dev.last_seen_at == null ? null : Number(dev.last_seen_at),
      converted_at: dev.converted_at == null ? null : Number(dev.converted_at),
    },
    converted_now: convertedNow,
    account: account ? publicAccount(account) : null,
    welcome,
  };
}

// ----------------------------------------------------------------- routes

async function claim(request, env, h, core) {
  const { json, sql, audit } = core;
  const key = readDeviceKey(request);
  if (!key) return json({ error: 'A valid device key is required.', code: 'device_key_required' }, 400, h);
  const keyHash = await sha256Hex(key);
  const now = Date.now();

  let dev = await getDevice(env, sql, 'key_hash = $1', keyHash);
  if (!dev) {
    const claimed = String(request.headers.get('X-AAC-User-Id') || '').trim().slice(0, 64);
    if (/^UA\d+$/.test(claimed)) {
      const existing = await getDevice(env, sql, 'id = $1', claimed);
      if (existing) {
        if (existing.key_hash) {
          // Someone else already holds this identity. Never hand it over.
          await audit(env, sql, '', 'device_claim_conflict', claimed);
          return json(
            { error: 'This device identity belongs to another installation.', code: 'device_conflict' },
            409,
            h,
          );
        }
        const bound = await sql(
          env.DATABASE_URL,
          'UPDATE aac_users SET key_hash = $2, bound_at = $3, last_seen_at = $3 WHERE id = $1 AND key_hash IS NULL RETURNING *;',
          [claimed, keyHash, now],
        );
        dev = (bound.rows || [])[0] || null;
        if (!dev) return json({ error: 'This device identity was just claimed elsewhere.', code: 'device_conflict' }, 409, h);
        await claimMediaRefs(env, sql, dev.id);
        await audit(env, sql, '', 'device_bound', dev.id);
      }
    }
    if (!dev) {
      const seq = Number((await sql(env.DATABASE_URL, "SELECT nextval('aac_user_seq') AS n;")).rows[0].n);
      const id = `UA${String(seq).padStart(4, '0')}`;
      try {
        const ins = await sql(
          env.DATABASE_URL,
          'INSERT INTO aac_users (id, seq, created_at, key_hash, bound_at, last_seen_at) VALUES ($1, $2, $3, $4, $3, $3) RETURNING *;',
          [id, seq, now, keyHash],
        );
        dev = ins.rows[0];
        await audit(env, sql, '', 'device_registered', id);
      } catch (err) {
        if (!isUniqueViolation(err)) throw err;
        dev = await getDevice(env, sql, 'key_hash = $1', keyHash); // a parallel claim won
        if (!dev) throw err;
      }
    }
  } else if (now - Number(dev.last_seen_at || 0) > SEEN_MS) {
    await sql(env.DATABASE_URL, 'UPDATE aac_users SET last_seen_at = $2 WHERE id = $1;', [dev.id, now]);
  }

  if (dev.account_id || dev.origin_account_id) return json(await state(env, core, dev, false), 200, h);
  if (await hasRegisteredAccount(env, sql, dev)) return json(await state(env, core, dev, false), 200, h);

  // A person who is already signed in here gets this device linked to their
  // account instead of a second automatic account.
  const signedIn = await core.authenticate(request, env, sql);
  if (signedIn) {
    if (signedIn.credentials_confirmed === false) return json(await state(env, core, dev, false), 200, h);
    dev = await linkDevice(env, core, dev, signedIn, 'auto');
    return json(await state(env, core, dev, false), 200, h);
  }

  const result = await convertDevice(env, core, dev);
  return json(await state(env, core, result.dev, result.convertedNow), 200, h);
}

async function linkDevice(env, core, dev, account, method) {
  const { sql, audit } = core;
  const upd = await sql(
    env.DATABASE_URL,
    `UPDATE aac_users
     SET account_id = $2,
         conversion_status = CASE WHEN origin_account_id IS NULL THEN 'linked' ELSE conversion_status END
     WHERE id = $1 RETURNING *;`,
    [dev.id, account.id],
  );
  await sql(
    env.DATABASE_URL,
    `INSERT INTO aac_device_links (device_id, account_id, linked_at, method) VALUES ($1, $2, $3, $4)
     ON CONFLICT (device_id, account_id) DO UPDATE SET linked_at = EXCLUDED.linked_at, method = EXCLUDED.method;`,
    [dev.id, account.id, Date.now(), method],
  );
  await audit(env, sql, account.id, 'device_linked', dev.id, method);
  return upd.rows[0];
}

async function ownerHasData(env, sql, ownerId) {
  const parts = OWNER_TABLES.map((t) => `(SELECT count(*) FROM ${t} WHERE owner_id = $1)`);
  parts.push('(SELECT count(*) FROM aac_web_state WHERE id = $1)', '(SELECT count(*) FROM aac_media_assets WHERE owner_id = $1)');
  const r = await sql(env.DATABASE_URL, `SELECT ${parts.join(' + ')} AS n;`, [ownerId]);
  return Number(r.rows[0].n) > 0;
}

/** Signed-in person links THIS device to their account (device replacement / second device). */
async function link(request, env, h, core) {
  const { json, sql } = core;
  const account = await core.authenticate(request, env, sql);
  if (!account) return json({ error: 'Sign in required.' }, 401, h);
  if (account.credentials_confirmed === false) return json(unconfirmed(), 403, h);
  const key = readDeviceKey(request);
  if (!key) return json({ error: 'A valid device key is required.', code: 'device_key_required' }, 400, h);
  const dev = await getDevice(env, sql, 'key_hash = $1', await sha256Hex(key));
  if (!dev) return json({ error: 'This device is not registered yet. Reopen the app and try again.' }, 404, h);

  if (dev.account_id !== account.id) {
    const current = dev.account_id
      ? (await sql(env.DATABASE_URL, 'SELECT * FROM aac_accounts WHERE id = $1;', [dev.account_id])).rows?.[0]
      : null;
    // Never strand a temporary code nobody has seen: an unfinished account that
    // already holds data stays on its device until its owner finishes setup.
    if (current && current.credentials_confirmed === false && (await ownerHasData(env, sql, current.id))) {
      return json(
        { error: 'Finish setting up the account on this device first, then link another one.', code: 'finish_setup_first' },
        409,
        h,
      );
    }
    await linkDevice(env, core, dev, account, 'sign_in');
  }
  const fresh = await getDevice(env, sql, 'id = $1', dev.id);
  return json(await state(env, core, fresh, false), 200, h);
}

function unconfirmed() {
  return {
    error: 'Set your own username and password first.',
    code: 'credentials_unconfirmed',
  };
}

export { unconfirmed };

/** First-access: replaces the temporary code with the user's own credentials. */
async function confirm(request, env, h, core) {
  const { json, sql, audit, verifyPin, hashPin, signToken, publicAccount, readJson } = core;
  const body = await readJson(request);
  if (!body) return json({ error: 'invalid JSON' }, 400, h);

  let account = await core.authenticate(request, env, sql);
  if (!account) {
    const key = readDeviceKey(request);
    const dev = key ? await getDevice(env, sql, 'key_hash = $1', await sha256Hex(key)) : null;
    if (dev?.origin_account_id) {
      account = (await sql(env.DATABASE_URL, 'SELECT * FROM aac_accounts WHERE id = $1;', [dev.origin_account_id])).rows?.[0];
    }
  }
  if (!account) return json({ error: 'Sign in required.' }, 401, h);
  if (account.credentials_confirmed !== false) {
    return json({ error: 'This account already has its own credentials.' }, 409, h);
  }

  const now = Date.now();
  if (Number(account.locked_until) > now) {
    return json({ error: `Too many wrong attempts. Try again in ${Math.ceil((Number(account.locked_until) - now) / 60000)} minute(s).` }, 429, h);
  }
  if (tempCodeExpired(account, now)) {
    return json({ error: 'This temporary code has expired. Reopen the app on the original device or ask an administrator.' }, 401, h);
  }
  const tempCode = String(body.temp_code ?? '');
  if (!tempCode || tempCode.length > MAX_PASSWORD || !(await verifyPin(tempCode, account.pin_hash))) {
    const failed = Number(account.failed_attempts) + 1;
    const lock = failed >= core.MAX_FAILED ? now + core.LOCK_MS : 0;
    await sql(env.DATABASE_URL, 'UPDATE aac_accounts SET failed_attempts = $2, locked_until = $3 WHERE id = $1;', [
      account.id,
      lock ? 0 : failed,
      lock,
    ]);
    await audit(env, sql, account.id, lock ? 'login_locked' : 'confirm_failed', account.id);
    return json({ error: 'The temporary code is not correct.' }, 401, h);
  }

  const displayName = String(body.display_name ?? '').replace(/\s+/g, ' ').trim().slice(0, 60);
  const username = String(body.username ?? '').trim();
  const password = String(body.new_password ?? '');
  if (!displayName) return json({ error: 'Enter your name.' }, 400, h);
  if (!USERNAME_RE.test(username)) {
    return json({ error: 'Username must be 3-30 letters, numbers, dots, dashes or underscores.' }, 400, h);
  }
  if (password.length < MIN_PASSWORD || password.length > MAX_PASSWORD) {
    return json({ error: `Password must be at least ${MIN_PASSWORD} characters.` }, 400, h);
  }
  if (password === tempCode || password.toLowerCase() === username.toLowerCase() || /^(.)\1+$/.test(password)) {
    return json({ error: 'Choose a password that is different from the temporary code and not a repeated character.' }, 400, h);
  }

  let row;
  try {
    const upd = await sql(
      env.DATABASE_URL,
      `UPDATE aac_accounts
       SET username = $2, display_name = $3, pin_hash = $4, credentials_confirmed = true,
           temp_code_fp = NULL, temp_code_enc = NULL, failed_attempts = 0, locked_until = 0
       WHERE id = $1 AND credentials_confirmed = false RETURNING *;`,
      [account.id, username, displayName, await hashPin(password)],
    );
    row = (upd.rows || [])[0];
  } catch (err) {
    if (isUniqueViolation(err)) return json({ error: 'That username is already taken.' }, 409, h);
    throw err;
  }
  if (!row) return json({ error: 'This account already has its own credentials.' }, 409, h);
  await audit(env, sql, row.id, 'credentials_confirmed', row.id);
  return json({ token: await signToken(env, row.id), account: publicAccount(row) }, 200, h);
}

/** Files the caller's data owner holds (proves images stay reachable after migration). */
async function listMedia(request, env, h, core) {
  const { json, sql } = core;
  const key = readDeviceKey(request);
  const dev = key ? await getDevice(env, sql, 'key_hash = $1', await sha256Hex(key)) : null;
  if (!dev) return json({ error: 'Device not recognised.' }, 401, h);
  const owner = dev.account_id || dev.id;
  const res = await sql(
    env.DATABASE_URL,
    'SELECT object_key, mime_type, byte_size FROM aac_media_assets WHERE owner_id = $1 ORDER BY object_key LIMIT 1000;',
    [owner],
  );
  return json(
    {
      owner_id: owner,
      files: (res.rows || []).map((r) => ({
        object_key: r.object_key,
        url: `/api/media/${r.object_key}`,
        mime_type: r.mime_type,
        byte_size: Number(r.byte_size || 0),
      })),
    },
    200,
    h,
  );
}

/** Handles /api/device/*. `core` carries the helpers owned by auth.js. */
export async function handleDeviceRoutes(request, env, url, h, core) {
  const path = url.pathname;
  if (path === '/api/device/claim' && request.method === 'POST') return claim(request, env, h, core);
  if (path === '/api/device/confirm' && request.method === 'POST') return confirm(request, env, h, core);
  if (path === '/api/device/link' && request.method === 'POST') return link(request, env, h, core);
  if (path === '/api/device/media' && request.method === 'GET') return listMedia(request, env, h, core);
  return null;
}

/** Admin: issue a fresh temporary code for a caregiver who lost access. */
export async function adminResetTempCode(env, h, core, admin, accountId) {
  const { json, sql, audit } = core;
  const res = await sql(env.DATABASE_URL, 'SELECT id, role, status FROM aac_accounts WHERE id = $1;', [accountId]);
  const target = (res.rows || [])[0];
  if (!target) return json({ error: 'account not found' }, 404, h);
  if (target.role !== 'caregiver') return json({ error: 'Only individual caregiver accounts can be reset here.' }, 400, h);
  const code = await issueTempCode(env, core, target.id);
  await audit(env, sql, admin.id, 'admin_reset_temp_code', target.id);
  return json({ temp_code: code, expires_at: Date.now() + TEMP_CODE_TTL_MS }, 200, h);
}
