import { runSchema } from './schema.js';
// Automatic conversion of "No-Account Devices" into registered Individual
// Caregiver accounts, without moving or copying any data.
//
// Vocabulary
//   owner id      The device's data key (UA0001...). Every content row already
//                 hangs off it (owner_id columns). It never changes.
//   installation  One app install, proven by a random 128-bit install ID that
//                 the app generates and keeps (header X-AAC-Install-Id). Only a
//                 SHA-256 hash is stored. No hardware fingerprinting is used.
//   conversion    One row per owner id: the account that was created for it,
//                 and whether its owner has confirmed their own credentials.
//
// Why data is not rewritten: ownership moves to the account through
// aac_users.account_id / aac_media_assets.account_id / aac_accounts.device_user_id.
// Original rows and image storage keys are untouched, so nothing can be lost
// or duplicated, and the original device record is kept for good.
//
// Security
//   * Temporary 6-digit codes are stored only as a PBKDF2 hash (the account's
//     pin_hash) plus a keyed HMAC used for uniqueness. They are shown only to
//     the installation that proves it owns the device, and are never accepted
//     for sign-in. They only unlock the one-time credential set-up.
//   * Until set-up is confirmed the account cannot hold a session token, so it
//     cannot reach any sensitive account operation.
//   * Wrong temporary codes count against the same 5-strikes lock as PINs.
//   * Conversion is a single SQL statement (atomic); duplicates are prevented
//     by the primary key on aac_device_conversions.owner_id.

const enc = new TextEncoder();

const INSTALL_RE = /^[a-f0-9]{32,64}$/;
const USERNAME_RE = /^[a-z0-9_]{3,30}$/;
const MIN_PASSWORD = 6;
const MAX_PASSWORD = 64;
const LINK_TTL_MS = 10 * 60 * 1000;
const SEEN_THROTTLE_MS = 5 * 60 * 1000;
// A device that has never been seen can be claimed by the first installation
// that asks (old devices have no other secret). Limit how many such claims one
// internet address may try, so nobody can sweep UA0001, UA0002, ... in bulk.
const CLAIM_LIMIT = 5;
const CLAIM_WINDOW_MS = 60 * 60 * 1000;
const LINK_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';

const OWNER_TABLES = [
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

function toHex(bytes) {
  return [...new Uint8Array(bytes)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

async function sha256Hex(text) {
  return toHex(await crypto.subtle.digest('SHA-256', enc.encode(text)));
}

async function hmacHex(env, text) {
  const key = await crypto.subtle.importKey(
    'raw',
    enc.encode(String(env.AUTH_SECRET || '')),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  return toHex(await crypto.subtle.sign('HMAC', key, enc.encode(text)));
}

/** Uniform random 6-digit string (rejection sampling, no modulo bias). */
export function randomCode6() {
  const buf = new Uint32Array(1);
  const limit = Math.floor(0x100000000 / 1000000) * 1000000;
  let n;
  do {
    crypto.getRandomValues(buf);
    n = buf[0];
  } while (n >= limit);
  return String(n % 1000000).padStart(6, '0');
}

function randomLinkCode() {
  const bytes = crypto.getRandomValues(new Uint8Array(8));
  return [...bytes].map((b) => LINK_ALPHABET[b % LINK_ALPHABET.length]).join('');
}

function pad3(n) {
  return String(n).padStart(3, '0');
}

// ----------------------------------------------------------------- schema

let _ready = false;

export async function ensureConversionSchema(env, sql) {
  if (_ready) return;
  const statements = [];
  const run = (text) => statements.push(text);
  run('CREATE SEQUENCE IF NOT EXISTS aac_user_seq START 1;');
  run('CREATE TABLE IF NOT EXISTS aac_claim_attempts (ip_hash TEXT NOT NULL, at BIGINT NOT NULL);');
  run('CREATE INDEX IF NOT EXISTS aac_claim_attempts_idx ON aac_claim_attempts (ip_hash, at);');
  run(
    `CREATE TABLE IF NOT EXISTS aac_users (
       id TEXT PRIMARY KEY, seq BIGINT NOT NULL UNIQUE, created_at BIGINT NOT NULL
     );`,
  );
  run('ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS legacy_id TEXT;');
  run('ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS account_id TEXT;');
  run('ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS last_seen_at BIGINT;');
  run(
    `CREATE TABLE IF NOT EXISTS aac_media_assets (
       object_key TEXT PRIMARY KEY, mime_type TEXT, byte_size BIGINT,
       created_at TIMESTAMPTZ NOT NULL DEFAULT now()
     );`,
  );
  run('ALTER TABLE aac_media_assets ADD COLUMN IF NOT EXISTS owner_id TEXT;');
  run('ALTER TABLE aac_media_assets ADD COLUMN IF NOT EXISTS account_id TEXT;');
  run('CREATE SEQUENCE IF NOT EXISTS aac_caregiver_seq START 1;');
  run("ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS must_confirm BOOLEAN NOT NULL DEFAULT false;");
  run("ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS auto_created BOOLEAN NOT NULL DEFAULT false;");
  run("ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS account_kind TEXT NOT NULL DEFAULT '';");
  run('ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS username TEXT;');
  run(
    'CREATE UNIQUE INDEX IF NOT EXISTS aac_accounts_username_uq ON aac_accounts (lower(username)) WHERE username IS NOT NULL;',
  );
  run(
    `CREATE TABLE IF NOT EXISTS aac_installations (
       install_hash TEXT PRIMARY KEY,
       owner_id TEXT NOT NULL,
       first_seen_at BIGINT NOT NULL,
       last_seen_at BIGINT NOT NULL,
       revoked_at BIGINT
     );`,
  );
  run('CREATE INDEX IF NOT EXISTS aac_installations_owner ON aac_installations (owner_id);');
  run(
    `CREATE TABLE IF NOT EXISTS aac_device_conversions (
       owner_id TEXT PRIMARY KEY,
       account_id TEXT NOT NULL UNIQUE,
       status TEXT NOT NULL DEFAULT 'converted',
       code_fp TEXT,
       code_issued_at BIGINT,
       reveal_count INT NOT NULL DEFAULT 0,
       converted_at BIGINT NOT NULL,
       confirmed_at BIGINT,
       verified_at BIGINT,
       snapshot JSONB NOT NULL DEFAULT '{}'::jsonb
     );`,
  );
  run(
    'CREATE UNIQUE INDEX IF NOT EXISTS aac_device_conv_code_uq ON aac_device_conversions (code_fp) WHERE code_fp IS NOT NULL;',
  );
  run(
    `CREATE TABLE IF NOT EXISTS aac_link_codes (
       code_fp TEXT PRIMARY KEY,
       account_id TEXT NOT NULL,
       expires_at BIGINT NOT NULL,
       used_at BIGINT
     );`,
  );
  await runSchema(env, sql, statements);
  _ready = true;
}

/** Test hook: forget that the schema was created. */
export function _resetConversionSchemaFlag() {
  _ready = false;
}

// -------------------------------------------------------- installation proof

async function resolveOwner(env, sql, rawId) {
  const id = String(rawId || '').trim().slice(0, 128);
  if (!id) return null;
  const res = await sql(
    env.DATABASE_URL,
    'SELECT id FROM aac_users WHERE id = $1 OR legacy_id = $1 LIMIT 1;',
    [id],
  );
  return (res.rows || [])[0]?.id || null;
}

/**
 * Proves the caller holds an installation of the device named by
 * X-AAC-User-Id. Returns { ok: true, ownerId, installHash } or { ok: false, status, error }.
 * The first installation seen for a device that has none yet is bound to it
 * (trust on first use), which is how existing devices are recognised.
 */
export async function proveInstallation(request, env, sql, { bindIfNew = true } = {}) {
  const installId = String(request.headers.get('X-AAC-Install-Id') || '').trim().toLowerCase();
  if (!INSTALL_RE.test(installId)) {
    return { ok: false, status: 400, error: 'This device has no installation ID yet.' };
  }
  const ownerId = await resolveOwner(env, sql, request.headers.get('X-AAC-User-Id'));
  if (!ownerId) return { ok: false, status: 404, error: 'This device is not registered yet.' };
  const installHash = await sha256Hex(installId);
  const now = Date.now();

  const known = (
    await sql(env.DATABASE_URL, 'SELECT * FROM aac_installations WHERE install_hash = $1;', [installHash])
  ).rows?.[0];
  if (known) {
    if (known.owner_id !== ownerId || known.revoked_at != null) {
      return { ok: false, status: 403, error: 'This installation is not recognised for this device. Use account recovery.' };
    }
    if (now - Number(known.last_seen_at) > SEEN_THROTTLE_MS) {
      await sql(
        env.DATABASE_URL,
        `WITH i AS (UPDATE aac_installations SET last_seen_at = $2 WHERE install_hash = $1 RETURNING 1)
         UPDATE aac_users SET last_seen_at = last_seen_at WHERE id = $3 AND false;`,
        [installHash, now, ownerId],
      );
    }
    return { ok: true, ownerId, installHash };
  }
  if (!bindIfNew) {
    return { ok: false, status: 403, error: 'This installation is not recognised for this device.' };
  }
  // Claiming a device: limited per internet address.
  const ipHash = await sha256Hex(`claim:${request.headers.get('CF-Connecting-IP') || 'unknown'}`);
  const recent = await sql(
    env.DATABASE_URL,
    'SELECT count(*) AS n FROM aac_claim_attempts WHERE ip_hash = $1 AND at > $2;',
    [ipHash, now - CLAIM_WINDOW_MS],
  );
  if (Number((recent.rows || [])[0]?.n ?? 0) >= CLAIM_LIMIT) {
    return { ok: false, status: 429, error: 'Too many new devices from this network. Try again in an hour.' };
  }
  await sql(env.DATABASE_URL, 'INSERT INTO aac_claim_attempts (ip_hash, at) VALUES ($1, $2);', [ipHash, now]);
  await sql(env.DATABASE_URL, 'DELETE FROM aac_claim_attempts WHERE at < $1;', [now - 24 * CLAIM_WINDOW_MS]);
  // First installation ever seen for this device: bind it (atomic).
  const bound = await sql(
    env.DATABASE_URL,
    `WITH ins AS (
       INSERT INTO aac_installations (install_hash, owner_id, first_seen_at, last_seen_at)
       SELECT $1::text, $2::text, $3::bigint, $3::bigint
       WHERE NOT EXISTS (SELECT 1 FROM aac_installations WHERE owner_id = $2 AND revoked_at IS NULL)
       ON CONFLICT (install_hash) DO NOTHING
       RETURNING 1),
     seen AS (UPDATE aac_users SET last_seen_at = $3 WHERE id = $2 AND EXISTS (SELECT 1 FROM ins))
     SELECT count(*) AS n FROM ins;`,
    [installHash, ownerId, now],
  );
  if (Number((bound.rows || [])[0]?.n ?? 0) === 1) return { ok: true, ownerId, installHash };
  // A parallel request from this very installation may have bound it a moment ago.
  const raced = (
    await sql(env.DATABASE_URL, 'SELECT owner_id, revoked_at FROM aac_installations WHERE install_hash = $1;', [installHash])
  ).rows?.[0];
  if (raced && raced.owner_id === ownerId && raced.revoked_at == null) return { ok: true, ownerId, installHash };
  return { ok: false, status: 403, error: 'This installation is not recognised for this device. Use account recovery.' };
}

/**
 * For the data routes: once a device has been converted, its data may only be
 * read or changed by one of its recognised installations. Devices that have not
 * been converted yet keep working exactly as before.
 * Returns null when allowed, otherwise a ready-to-send Response.
 */
export async function guardConvertedOwner(request, env, sql, ownerId, headers) {
  if (!env.DATABASE_URL || !ownerId) return null;
  let converted;
  try {
    converted = (
      await sql(env.DATABASE_URL, 'SELECT 1 FROM aac_device_conversions WHERE owner_id = $1;', [ownerId])
    ).rows?.length;
  } catch (_) {
    return null; // conversion tables not created yet: nothing is converted
  }
  if (!converted) return null;
  const proof = await proveInstallation(request, env, sql, { bindIfNew: false });
  if (proof.ok && proof.ownerId === ownerId) return null;
  return new Response(JSON.stringify({ error: 'Sign in or recover your account to use this data.' }), {
    status: 403,
    headers,
  });
}

// --------------------------------------------------------------- data counts

async function countOwned(env, sql, ownerIds) {
  const out = {};
  await Promise.all(
    OWNER_TABLES.map(async (t) => {
      try {
        const r = await sql(env.DATABASE_URL, `SELECT count(*) AS n FROM ${t} WHERE owner_id = ANY($1::text[]);`, [
          ownerIds,
        ]);
        out[t] = Number((r.rows || [])[0]?.n ?? 0);
      } catch (_) {
        out[t] = null; // table does not exist (yet)
      }
    }),
  );
  out.images = await countImages(env, sql, ownerIds);
  return out;
}

/** Distinct image storage keys that belong to the given owners. */
export const IMAGE_COUNT_SQL = `
  SELECT count(*) AS n FROM (
    SELECT object_key AS k FROM aac_media_assets WHERE owner_id = ANY($1::text[]) AND object_key LIKE 'images/%'
    UNION
    SELECT regexp_replace(image_path, '^.*/api/media/', '') AS k FROM aac_shared_library
      WHERE owner_id = ANY($1::text[]) AND image_path IS NOT NULL AND image_path <> ''
  ) x;`;

async function countImages(env, sql, ownerIds) {
  try {
    return Number(((await sql(env.DATABASE_URL, IMAGE_COUNT_SQL, [ownerIds])).rows || [])[0]?.n ?? 0);
  } catch (_) {
    return 0;
  }
}

/**
 * Re-reads everything the account now owns (through the account link) and
 * compares it with the snapshot taken when the account was created. Nothing may
 * have disappeared. Marks the conversion verified when it holds.
 */
export async function verifyConversion(env, sql, ownerId) {
  const conv = (
    await sql(env.DATABASE_URL, 'SELECT * FROM aac_device_conversions WHERE owner_id = $1;', [ownerId])
  ).rows?.[0];
  if (!conv) return { verified: false, reason: 'not converted' };
  const owned = (
    await sql(env.DATABASE_URL, 'SELECT id FROM aac_users WHERE account_id = $1;', [conv.account_id])
  ).rows.map((r) => r.id);
  if (!owned.includes(ownerId)) return { verified: false, reason: 'ownership link missing' };
  const now = await countOwned(env, sql, owned);
  const snap = conv.snapshot || {};
  const missing = [];
  for (const [k, before] of Object.entries(snap)) {
    if (before == null) continue;
    if ((now[k] ?? 0) < Number(before)) missing.push({ table: k, before: Number(before), now: now[k] ?? 0 });
  }
  if (missing.length) return { verified: false, reason: 'rows missing', missing, counts: now };
  await sql(env.DATABASE_URL, 'UPDATE aac_device_conversions SET verified_at = $2 WHERE owner_id = $1;', [
    ownerId,
    Date.now(),
  ]);
  return { verified: true, counts: now, snapshot: snap };
}

// ------------------------------------------------------------- conversion

function isUnique(err, constraint) {
  return /23505|duplicate key|unique/i.test(String(err)) && (!constraint || String(err).includes(constraint));
}

/** Creates the account for a device. Safe to call twice: the second call is a no-op. */
export async function convertDevice(env, sql, core, ownerId) {
  const existing = (
    await sql(env.DATABASE_URL, 'SELECT * FROM aac_device_conversions WHERE owner_id = $1;', [ownerId])
  ).rows?.[0];
  if (existing) return { created: false, conversion: existing };

  const dev = (await sql(env.DATABASE_URL, 'SELECT id, legacy_id, account_id FROM aac_users WHERE id = $1;', [ownerId])).rows?.[0];
  const owners = [ownerId, dev?.legacy_id].filter(Boolean);
  // If this device is already linked to a registered account (e.g., manual
  // phone/PIN or clinic registration), back-link `aac_users.account_id` and
  // never create a duplicate auto-account for it.
  const existingAcct = (
    await sql(
      env.DATABASE_URL,
      `SELECT id, display_name, username FROM aac_accounts
       WHERE id = $1::text OR (device_user_id <> '' AND device_user_id = ANY($2::text[]))
       ORDER BY (auto_created = false) DESC, created_at ASC
       LIMIT 1;`,
      [dev?.account_id || '', owners],
    )
  ).rows?.[0];
  if (existingAcct) {
    if (!dev?.account_id) {
      await sql(env.DATABASE_URL, 'UPDATE aac_users SET account_id = $2 WHERE id = $1 AND account_id IS NULL;', [
        ownerId,
        existingAcct.id,
      ]);
    }
    return { created: false, alreadyRegistered: true, account: existingAcct };
  }
  const snapshot = await countOwned(env, sql, owners);
  const now = Date.now();

  for (let attempt = 0; attempt < 8; attempt++) {
    const n = Number(((await sql(env.DATABASE_URL, "SELECT nextval('aac_caregiver_seq') AS n;")).rows || [])[0]?.n ?? 0);
    const code = randomCode6();
    const accountId = `AC${crypto.randomUUID().replace(/-/g, '').slice(0, 12).toUpperCase()}`;
    const username = `caregiver_${pad3(n)}`;
    const codeFp = await hmacHex(env, `devcode:${code}`);
    const pinHash = await core.hashPin(code);
    try {
      const res = await sql(
        env.DATABASE_URL,
        `WITH conv AS (
           INSERT INTO aac_device_conversions
             (owner_id, account_id, status, code_fp, code_issued_at, reveal_count, converted_at, snapshot)
           VALUES ($1, $2, 'converted', $3, $4, 0, $4, $5::jsonb)
           ON CONFLICT (owner_id) DO NOTHING
           RETURNING account_id),
         acct AS (
           INSERT INTO aac_accounts
             (id, phone, pin_hash, role, status, display_name, device_user_id, created_at,
              username, must_confirm, auto_created, account_kind)
           SELECT $2, $6, $7, 'caregiver', 'active', $8, $1, $4, $9, true, true, 'individual_caregiver'
           FROM conv
           RETURNING id),
         own AS (UPDATE aac_users SET account_id = $2 WHERE id = $1 AND EXISTS (SELECT 1 FROM conv) RETURNING id),
         med AS (UPDATE aac_media_assets SET account_id = $2
                 WHERE owner_id = ANY($10::text[]) AND EXISTS (SELECT 1 FROM conv) RETURNING 1),
         bf AS (UPDATE aac_media_assets m SET owner_id = l.owner_id, account_id = $2
                FROM aac_shared_library l
                WHERE m.owner_id IS NULL
                  AND m.object_key = regexp_replace(l.image_path, '^.*/api/media/', '')
                  AND l.owner_id = ANY($10::text[]) AND EXISTS (SELECT 1 FROM conv) RETURNING 1)
         SELECT (SELECT count(*) FROM conv) AS created;`,
        [
          ownerId,
          accountId,
          codeFp,
          now,
          JSON.stringify(snapshot),
          `device:${accountId.toLowerCase()}`,
          pinHash,
          `Caregiver ${pad3(n)}`,
          username,
          owners,
        ],
      );
      const created = Number((res.rows || [])[0]?.created ?? 0) === 1;
      if (!created) {
        // Lost a race with a parallel request: the other one created it.
        const row = (
          await sql(env.DATABASE_URL, 'SELECT * FROM aac_device_conversions WHERE owner_id = $1;', [ownerId])
        ).rows?.[0];
        return { created: false, conversion: row };
      }
      await core.audit(env, sql, accountId, 'device_converted', ownerId, `username=${username}`);
      const row = (
        await sql(env.DATABASE_URL, 'SELECT * FROM aac_device_conversions WHERE owner_id = $1;', [ownerId])
      ).rows?.[0];
      // Verify before anything is considered final. The original rows stay.
      await verifyConversion(env, sql, ownerId);
      return { created: true, conversion: row, code };
    } catch (err) {
      if (isUnique(err, 'aac_device_conv_code_uq') || isUnique(err, 'aac_accounts_username_uq') || isUnique(err, 'aac_accounts_phone')) {
        continue; // extremely unlikely code/username clash: draw again
      }
      throw err;
    }
  }
  throw new Error('Could not create a unique account for this device.');
}

async function loadAccount(env, sql, id) {
  return (await sql(env.DATABASE_URL, 'SELECT * FROM aac_accounts WHERE id = $1;', [id])).rows?.[0] || null;
}

/**
 * SQL condition: the device named by `owner` (a column or $n) holds something a
 * person made. Settings are written automatically, so they do not count.
 */
export function savedDataSql(owner) {
  const tables = [...OWNER_TABLES.filter((t) => t !== 'aac_settings'), 'aac_media_assets'];
  return `(${tables.map((t) => `EXISTS (SELECT 1 FROM ${t} d WHERE d.owner_id = ${owner})`).join(' OR ')})`;
}

/** If a table is missing or errors, fail closed so empty devices are never auto-converted. */
async function hasSavedData(env, sql, ownerId) {
  try {
    return (await sql(env.DATABASE_URL, `SELECT ${savedDataSql('$1')} AS has;`, [ownerId])).rows?.[0]?.has === true;
  } catch (_) {
    return false;
  }
}

// ----------------------------------------------------------------- routes

async function status(request, env, sql, core, h) {
  const proof = await proveInstallation(request, env, sql);
  if (!proof.ok) return core.json({ error: proof.error }, proof.status, h);
  const { ownerId } = proof;

  // Nothing saved yet (new browser, wiped profile, new localhost port): stay
  // anonymous. Otherwise every such visit creates another empty account.
  const confirmed = (
    await sql(env.DATABASE_URL, "SELECT 1 FROM aac_device_conversions WHERE owner_id = $1 AND status = 'confirmed';", [ownerId])
  ).rows?.length;
  if (!confirmed && !(await hasSavedData(env, sql, ownerId))) {
    return core.json({ state: 'none', owner_id: ownerId }, 200, h);
  }

  // Already linked to a manually registered account: do not auto-create a duplicate.
  const devRow = (await sql(env.DATABASE_URL, 'SELECT legacy_id, account_id FROM aac_users WHERE id = $1;', [ownerId])).rows?.[0];
  const ownerCandidates = [ownerId, devRow?.legacy_id].filter(Boolean);
  const registeredAcct = (
    await sql(
      env.DATABASE_URL,
      `SELECT id, display_name, username FROM aac_accounts
       WHERE (id = $1::text OR (device_user_id <> '' AND device_user_id = ANY($2::text[])))
         AND auto_created = false
       ORDER BY created_at ASC LIMIT 1;`,
      [devRow?.account_id || '', ownerCandidates],
    )
  ).rows?.[0];
  if (registeredAcct) {
    if (!devRow?.account_id) {
      await sql(env.DATABASE_URL, 'UPDATE aac_users SET account_id = $2 WHERE id = $1 AND account_id IS NULL;', [
        ownerId,
        registeredAcct.id,
      ]);
    }
    return core.json(
      {
        state: 'confirmed',
        owner_id: ownerId,
        account: { display_name: registeredAcct.display_name, username: registeredAcct.username },
      },
      200,
      h,
    );
  }

  // Never auto-create a new account on app open. Only look up an existing
  // conversion row so previously auto-created unconfirmed accounts can still
  // optionally be claimed by their owner without blocking communication.
  const conv = (
    await sql(env.DATABASE_URL, 'SELECT * FROM aac_device_conversions WHERE owner_id = $1;', [ownerId])
  ).rows?.[0];
  if (!conv) {
    return core.json({ state: 'none', owner_id: ownerId }, 200, h);
  }
  const made = { created: false, conversion: conv };
  let account = await loadAccount(env, sql, conv.account_id);
  if (!account) return core.json({ error: 'Account missing.' }, 500, h);

  if (conv.status === 'confirmed' || !account.must_confirm) {
    return core.json(
      {
        state: 'confirmed',
        owner_id: ownerId,
        account: { display_name: account.display_name, username: account.username },
      },
      200,
      h,
    );
  }
  // Pending: show the credentials. The code is only ever stored hashed, so a
  // later visit (before it is confirmed) gets a fresh one and the old one dies.
  let code = made.created ? made.code : null;
  if (!code) {
    for (let attempt = 0; attempt < 5 && !code; attempt++) {
      const c = randomCode6();
      try {
        const res = await sql(
          env.DATABASE_URL,
          `WITH c AS (
             UPDATE aac_device_conversions
                SET code_fp = $2, code_issued_at = $3, reveal_count = reveal_count + 1
              WHERE owner_id = $1 AND status = 'converted' RETURNING account_id)
           UPDATE aac_accounts a SET pin_hash = $4, failed_attempts = 0, locked_until = 0
             FROM c WHERE a.id = c.account_id RETURNING a.id;`,
          [ownerId, await hmacHex(env, `devcode:${c}`), Date.now(), await core.hashPin(c)],
        );
        if ((res.rows || []).length) code = c;
        else break;
      } catch (err) {
        if (!isUnique(err, 'aac_device_conv_code_uq')) throw err;
      }
    }
  }
  return core.json(
    {
      state: 'pending',
      owner_id: ownerId,
      account: { display_name: account.display_name, username: account.username },
      temp_code: code,
    },
    200,
    h,
  );
}

function validateCredentials(body, tempCode, core) {
  const displayName = String(body.display_name ?? '').trim().slice(0, 60);
  const username = String(body.username ?? '').trim().toLowerCase();
  const phone = core.normalizePhone ? core.normalizePhone(body.phone) : null;
  const password = String(body.password ?? '');
  if (!displayName) return { error: 'Enter your name.' };
  if (!phone) return { error: 'Enter a valid phone number (e.g. 0912345678).' };
  if (!USERNAME_RE.test(username)) {
    return { error: 'Username must be 3-30 letters, numbers or underscores.' };
  }
  if (password.length < MIN_PASSWORD || password.length > MAX_PASSWORD) {
    return { error: `Password must be at least ${MIN_PASSWORD} characters.` };
  }
  if (tempCode && password === tempCode) {
    return { error: 'Choose a new password. It must differ from the temporary code.' };
  }
  return { displayName, username, phone, password };
}

async function confirm(request, env, sql, core, h) {
  const proof = await proveInstallation(request, env, sql, { bindIfNew: false });
  if (!proof.ok) return core.json({ error: proof.error }, proof.status, h);
  const body = await core.readJson(request);
  if (!body) return core.json({ error: 'invalid JSON' }, 400, h);
  const { ownerId } = proof;
  const tempCode = String(body.temp_code ?? '').trim();

  const conv = (
    await sql(env.DATABASE_URL, 'SELECT * FROM aac_device_conversions WHERE owner_id = $1;', [ownerId])
  ).rows?.[0];
  if (!conv) return core.json({ error: 'No account was created for this device yet.' }, 404, h);
  if (conv.status === 'confirmed') {
    return core.json({ error: 'Your account is already set up. Sign in instead.' }, 409, h);
  }
  const account = await loadAccount(env, sql, conv.account_id);
  const now = Date.now();
  if (Number(account.locked_until) > now) {
    const minutes = Math.ceil((Number(account.locked_until) - now) / 60000);
    return core.json({ error: `Too many wrong attempts. Try again in ${minutes} minute(s).` }, 429, h);
  }
  const v = validateCredentials(body, tempCode, core);
  if (v.error) return core.json({ error: v.error }, 400, h);

  const digits = v.phone.replace(/[^0-9]/g, '');
  const core9 = /^(?:251|0)?([79][0-9]{8})$/.exec(digits)?.[1] || null;
  const existingPhone = await sql(
    env.DATABASE_URL,
    `SELECT id FROM aac_accounts
     WHERE id <> $1
       AND (phone = $2
            OR ($3::text IS NOT NULL
                AND phone NOT LIKE 'device:%'
                AND right(regexp_replace(phone, '[^0-9]', '', 'g'), 9) = $3::text))
     LIMIT 1;`,
    [account.id, v.phone, core9],
  );
  if ((existingPhone.rows || []).length > 0) {
    return core.json({ error: 'This phone number is already registered. Sign in instead.' }, 409, h);
  }

  const codeOk = /^\d{6}$/.test(tempCode) && (await hmacHex(env, `devcode:${tempCode}`)) === conv.code_fp;
  if (!codeOk) {
    const failed = Number(account.failed_attempts) + 1;
    const lock = failed >= core.MAX_FAILED ? now + core.LOCK_MS : 0;
    await sql(env.DATABASE_URL, 'UPDATE aac_accounts SET failed_attempts = $2, locked_until = $3 WHERE id = $1;', [
      account.id,
      lock ? 0 : failed,
      lock,
    ]);
    await core.audit(env, sql, account.id, lock ? 'device_confirm_locked' : 'device_confirm_failed', ownerId);
    return core.json({ error: 'The temporary code is not correct.' }, 401, h);
  }

  let row;
  try {
    // One statement: the status flip and the credential change succeed or fail together.
    const res = await sql(
      env.DATABASE_URL,
      `WITH c AS (
         UPDATE aac_device_conversions
            SET status = 'confirmed', confirmed_at = $2, code_fp = NULL
          WHERE owner_id = $1 AND status = 'converted' AND code_fp = $3
          RETURNING account_id)
       UPDATE aac_accounts a
          SET display_name = $4, username = $5, pin_hash = $6, phone = $7, must_confirm = false,
              account_state = 'confirmed',
              failed_attempts = 0, locked_until = 0, last_login_at = $2
         FROM c WHERE a.id = c.account_id RETURNING a.*;`,
      [ownerId, now, conv.code_fp, v.displayName, v.username, await core.hashPin(v.password), v.phone],
    );
    row = (res.rows || [])[0];
  } catch (err) {
    if (isUnique(err)) {
      const msg = String(err?.message || '').toLowerCase();
      if (msg.includes('phone')) {
        return core.json({ error: 'This phone number is already registered. Sign in instead.' }, 409, h);
      }
      return core.json({ error: 'That username is already taken. Choose another.' }, 409, h);
    }
    throw err;
  }
  if (!row) return core.json({ error: 'The temporary code is no longer valid. Reopen the app for a new one.' }, 409, h);
  await core.audit(env, sql, row.id, 'device_confirmed', ownerId, `username=${row.username}`);
  const token = await core.signToken(env, row.id);
  return core.json({ token, owner_id: ownerId, account: core.publicAccount(row) }, 200, h);
}

/** Shared credential check with the same lock-out rules as phone sign-in. */
async function checkCredentials(env, sql, core, body, h) {
  const username = String(body.username ?? '').trim().toLowerCase();
  const password = String(body.password ?? '');
  const generic = () => ({ res: core.json({ error: 'Username or password is not correct.' }, 401, h) });
  if (!USERNAME_RE.test(username) || !password || password.length > MAX_PASSWORD) return generic();
  const row = (
    await sql(env.DATABASE_URL, 'SELECT * FROM aac_accounts WHERE lower(username) = $1;', [username])
  ).rows?.[0];
  if (!row || row.must_confirm) {
    // Unconfirmed accounts cannot sign in: their temporary code is not a login.
    await core.dummyVerify(password);
    return generic();
  }
  const now = Date.now();
  if (Number(row.locked_until) > now) {
    const minutes = Math.ceil((Number(row.locked_until) - now) / 60000);
    return { res: core.json({ error: `Too many wrong attempts. Try again in ${minutes} minute(s).` }, 429, h) };
  }
  if (row.status === 'suspended') {
    return { res: core.json({ error: 'This account is suspended. Contact an administrator.' }, 403, h) };
  }
  if (!(await core.verifyPin(password, row.pin_hash))) {
    const failed = Number(row.failed_attempts) + 1;
    const lock = failed >= core.MAX_FAILED ? now + core.LOCK_MS : 0;
    await sql(env.DATABASE_URL, 'UPDATE aac_accounts SET failed_attempts = $2, locked_until = $3 WHERE id = $1;', [
      row.id,
      lock ? 0 : failed,
      lock,
    ]);
    await core.audit(env, sql, row.id, lock ? 'login_locked' : 'login_failed', row.id);
    return generic();
  }
  const upd = await sql(
    env.DATABASE_URL,
    'UPDATE aac_accounts SET failed_attempts = 0, locked_until = 0, last_login_at = $2 WHERE id = $1 RETURNING *;',
    [row.id, now],
  );
  return { row: upd.rows[0] || row };
}

async function primaryOwner(env, sql, accountId) {
  const r = await sql(
    env.DATABASE_URL,
    `SELECT owner_id FROM aac_device_conversions WHERE account_id = $1
     UNION ALL SELECT id FROM aac_users WHERE account_id = $1
     UNION ALL SELECT device_user_id FROM aac_accounts WHERE id = $1 AND device_user_id <> ''
     LIMIT 1;`,
    [accountId],
  );
  const raw = (r.rows || [])[0]?.owner_id ?? (r.rows || [])[0]?.id ?? (r.rows || [])[0]?.device_user_id ?? null;
  return raw ? resolveOwner(env, sql, raw) : null;
}

async function bindInstall(env, sql, installHash, ownerId, revokeOthers) {
  const now = Date.now();
  await sql(
    env.DATABASE_URL,
    `INSERT INTO aac_installations (install_hash, owner_id, first_seen_at, last_seen_at)
     VALUES ($1, $2, $3, $3)
     ON CONFLICT (install_hash) DO UPDATE SET owner_id = $2, last_seen_at = $3, revoked_at = NULL;`,
    [installHash, ownerId, now],
  );
  if (revokeOthers) {
    await sql(
      env.DATABASE_URL,
      'UPDATE aac_installations SET revoked_at = $3 WHERE owner_id = $1 AND install_hash <> $2 AND revoked_at IS NULL;',
      [ownerId, installHash, now],
    );
  }
}

function installHashOf(request) {
  const installId = String(request.headers.get('X-AAC-Install-Id') || '').trim().toLowerCase();
  return INSTALL_RE.test(installId) ? sha256Hex(installId) : null;
}

async function login(request, env, sql, core, h) {
  const body = await core.readJson(request);
  if (!body) return core.json({ error: 'invalid JSON' }, 400, h);
  const r = await checkCredentials(env, sql, core, body, h);
  if (r.res) return r.res;
  await core.audit(env, sql, r.row.id, 'login_ok', r.row.id);
  return core.json({ token: await core.signToken(env, r.row.id), account: core.publicAccount(r.row) }, 200, h);
}

/** Device replacement / switching person: credentials move this installation onto the account's data. */
async function recover(request, env, sql, core, h) {
  const body = await core.readJson(request);
  if (!body) return core.json({ error: 'invalid JSON' }, 400, h);
  const installHash = await installHashOf(request);
  if (!installHash) return core.json({ error: 'This device has no installation ID yet.' }, 400, h);
  const r = await checkCredentials(env, sql, core, body, h);
  if (r.res) return r.res;
  const ownerId = await primaryOwner(env, sql, r.row.id);
  if (!ownerId) return core.json({ error: 'This account has no saved device data to recover.' }, 404, h);
  await bindInstall(env, sql, installHash, ownerId, body.revoke_others === true);
  await core.audit(env, sql, r.row.id, 'device_recovered', ownerId, body.revoke_others === true ? 'others_revoked' : '');
  return core.json(
    { token: await core.signToken(env, r.row.id), owner_id: ownerId, account: core.publicAccount(r.row) },
    200,
    h,
  );
}

async function linkCode(request, env, sql, core, h) {
  const account = await core.authenticate(request, env, sql);
  if (!account) return core.json({ error: 'Sign in required.' }, 401, h);
  const code = randomLinkCode();
  await sql(env.DATABASE_URL, 'DELETE FROM aac_link_codes WHERE account_id = $1 OR expires_at < $2;', [
    account.id,
    Date.now(),
  ]);
  await sql(env.DATABASE_URL, 'INSERT INTO aac_link_codes (code_fp, account_id, expires_at) VALUES ($1, $2, $3);', [
    await hmacHex(env, `link:${code}`),
    account.id,
    Date.now() + LINK_TTL_MS,
  ]);
  await core.audit(env, sql, account.id, 'device_link_code_issued', account.id);
  return core.json({ code, expires_in_seconds: LINK_TTL_MS / 1000 }, 200, h);
}

/** A second device of the same person: a one-time code from a signed-in device. */
async function link(request, env, sql, core, h) {
  const body = await core.readJson(request);
  if (!body) return core.json({ error: 'invalid JSON' }, 400, h);
  const installHash = await installHashOf(request);
  if (!installHash) return core.json({ error: 'This device has no installation ID yet.' }, 400, h);
  const code = String(body.code ?? '').trim().toUpperCase();
  if (!/^[A-Z0-9]{8}$/.test(code)) return core.json({ error: 'That link code is not valid.' }, 400, h);
  const used = await sql(
    env.DATABASE_URL,
    'UPDATE aac_link_codes SET used_at = $2 WHERE code_fp = $1 AND used_at IS NULL AND expires_at > $2 RETURNING account_id;',
    [await hmacHex(env, `link:${code}`), Date.now()],
  );
  const accountId = (used.rows || [])[0]?.account_id;
  if (!accountId) return core.json({ error: 'That link code is not valid or has expired.' }, 400, h);
  const account = await loadAccount(env, sql, accountId);
  const ownerId = await primaryOwner(env, sql, accountId);
  if (!account || account.status === 'suspended' || !ownerId) {
    return core.json({ error: 'This account cannot be linked.' }, 403, h);
  }
  await bindInstall(env, sql, installHash, ownerId, false);
  await core.audit(env, sql, accountId, 'device_linked', ownerId);
  return core.json(
    { token: await core.signToken(env, accountId), owner_id: ownerId, account: core.publicAccount(account) },
    200,
    h,
  );
}

/**
 * Gives the signed-in account its own data on this browser. Data that belongs
 * to nobody yet is taken over; data that belongs to someone else is left alone
 * and the browser is moved to the account's own data (new and empty if needed).
 */
async function useAccount(request, env, sql, core, h) {
  const account = await core.authenticate(request, env, sql);
  if (!account) return core.json({ error: 'Sign in required.' }, 401, h);
  const installHash = await installHashOf(request);
  if (!installHash) return core.json({ error: 'This device has no installation ID yet.' }, 400, h);
  const q = (text, params) => sql(env.DATABASE_URL, text, params);
  const answer = (ownerId) => core.json({ owner_id: ownerId }, 200, h);

  const proof = await proveInstallation(request, env, sql);
  if (proof.ok) {
    // Free, already this account's, or only linked to an automatic account that
    // nobody ever confirmed.
    const mine = await q(
      `UPDATE aac_users SET account_id = $1::text
       WHERE id = $2::text AND (account_id IS NULL OR account_id = $1::text OR EXISTS (
         SELECT 1 FROM aac_accounts a
         WHERE a.id = aac_users.account_id AND a.auto_created = true AND a.must_confirm = true))
       RETURNING id;`,
      [account.id, proof.ownerId],
    );
    if (mine.rows?.length) return answer(proof.ownerId);
  }

  const body = (await core.readJson(request)) || {};
  const prefer = String(body.prefer ?? '').trim().slice(0, 64);
  let ownerId = (
    await q(
      `SELECT u.id FROM aac_users u WHERE u.account_id = $1
       ORDER BY (u.id = $2) DESC,
                EXISTS (SELECT 1 FROM aac_custom_items c WHERE c.owner_id = u.id) DESC,
                u.last_seen_at DESC NULLS LAST, u.seq LIMIT 1;`,
      [account.id, prefer],
    )
  ).rows?.[0]?.id;
  if (!ownerId) {
    const n = Number((await q("SELECT nextval('aac_user_seq') AS n;", [])).rows[0].n);
    ownerId = `UA${String(n).padStart(4, '0')}`;
    await q('INSERT INTO aac_users (id, seq, created_at, account_id) VALUES ($1, $2, $3, $4);', [
      ownerId,
      n,
      Date.now(),
      account.id,
    ]);
  }
  await bindInstall(env, sql, installHash, ownerId, false);
  await core.audit(env, sql, account.id, 'device_switched', ownerId);
  return answer(ownerId);
}

async function verify(request, env, sql, core, h) {
  const proof = await proveInstallation(request, env, sql, { bindIfNew: false });
  if (!proof.ok) return core.json({ error: proof.error }, proof.status, h);
  return core.json(await verifyConversion(env, sql, proof.ownerId), 200, h);
}

export async function handleDeviceRoutes(request, env, url, headers, sql, core) {
  const path = url.pathname;
  const m = request.method;
  await ensureConversionSchema(env, sql);
  if (path === '/api/device/status' && m === 'POST') return status(request, env, sql, core, headers);
  if (path === '/api/device/confirm' && m === 'POST') return confirm(request, env, sql, core, headers);
  if (path === '/api/device/login' && m === 'POST') return login(request, env, sql, core, headers);
  if (path === '/api/device/recover' && m === 'POST') return recover(request, env, sql, core, headers);
  if (path === '/api/device/use-account' && m === 'POST') return useAccount(request, env, sql, core, headers);
  if (path === '/api/device/link-code' && m === 'POST') return linkCode(request, env, sql, core, headers);
  if (path === '/api/device/link' && m === 'POST') return link(request, env, sql, core, headers);
  if (path === '/api/device/verify' && m === 'GET') return verify(request, env, sql, core, headers);
  return core.json({ error: 'not found' }, 404, headers);
}
