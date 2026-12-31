// Secure accounts for the AAC web app: phone + PIN sign-in, signed tokens,
// roles (caregiver / clinical / admin) and an admin portal API.
//
// Secrets (Cloudflare Worker secrets, never committed):
//   AUTH_SECRET            long random string used to sign login tokens
//   ADMIN_BOOTSTRAP_CODE   one-time code that makes the first sign-up an admin
//
// Security notes:
//   * PINs are stored only as salted PBKDF2-SHA256 hashes.
//   * Tokens are HMAC-SHA256 signed and expire; every request re-reads the
//     account row, so suspending or demoting someone takes effect at once.
//   * Role and status can only be changed by an active admin (audited).
//   * 5 wrong PINs lock the account for 15 minutes.

import { runSchema } from './schema.js';
import { handleAdminRoutes } from './admin.js';
import { handleAdminBillingRoutes, handleBillingRoutes, ensurePersonalSchema, planStatus } from './personal.js';
import { ACCESS_MESSAGES, caregiverAccess, ensureOrgSchema, handleAppAdminOrgRoutes, handleOrgRoutes } from './clinic.js';
import { handleTts } from './tts.js';
import { handleVoicePackRoutes } from './voice_packs.js';
import { convertDevice, ensureConversionSchema, handleDeviceRoutes, savedDataSql } from './conversion.js';
import {
  DEVICE_SCHEMA, deviceName, handleAccountDeviceRoutes, handleDeviceCheck, installHashOf,
} from './devices.js';
import { ensureFeedbackSchema, handleAdminFeedbackRoutes, handleSendFeedback } from './feedback.js';

const ROLES = ['caregiver', 'clinical', 'admin'];
const PBKDF2_ITERATIONS = 100000; // Cloudflare Workers' maximum.
const TOKEN_TTL_MS = 7 * 24 * 60 * 60 * 1000;
const MAX_FAILED = 5;
const LOCK_MS = 15 * 60 * 1000;
const MIN_PIN_LENGTH = 6;
const MAX_PIN_LENGTH = 64;

const enc = new TextEncoder();

function json(body, status, headers) {
  return new Response(JSON.stringify(body), { status, headers });
}

function toHex(bytes) {
  return [...bytes].map((b) => b.toString(16).padStart(2, '0')).join('');
}

function fromHex(hex) {
  const out = new Uint8Array(hex.length / 2);
  for (let i = 0; i < out.length; i++) out[i] = parseInt(hex.substr(i * 2, 2), 16);
  return out;
}

function b64urlEncode(bytes) {
  let s = '';
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function b64urlDecode(str) {
  const pad = str.length % 4 === 0 ? '' : '='.repeat(4 - (str.length % 4));
  const bin = atob(str.replace(/-/g, '+').replace(/_/g, '/') + pad);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

async function pbkdf2(pin, saltBytes, iterations) {
  const key = await crypto.subtle.importKey('raw', enc.encode(pin), 'PBKDF2', false, ['deriveBits']);
  const bits = await crypto.subtle.deriveBits(
    { name: 'PBKDF2', hash: 'SHA-256', salt: saltBytes, iterations },
    key,
    256,
  );
  return new Uint8Array(bits);
}

async function hashPin(pin) {
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const hash = await pbkdf2(pin, salt, PBKDF2_ITERATIONS);
  return `pbkdf2$${PBKDF2_ITERATIONS}$${toHex(salt)}$${toHex(hash)}`;
}

function timingSafeEqual(a, b) {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a[i] ^ b[i];
  return diff === 0;
}

async function verifyPin(pin, stored) {
  const parts = String(stored || '').split('$');
  if (parts.length !== 4 || parts[0] !== 'pbkdf2') return false;
  const iterations = Number(parts[1]);
  if (!Number.isFinite(iterations) || iterations < 1 || iterations > PBKDF2_ITERATIONS) return false;
  const got = await pbkdf2(pin, fromHex(parts[2]), iterations);
  return timingSafeEqual(got, fromHex(parts[3]));
}

// Burn the same CPU time for unknown phones so response time doesn't reveal
// which phone numbers are registered.
let _dummyHash = null;
async function dummyVerify(pin) {
  _dummyHash ??= await hashPin('not-a-real-pin');
  await verifyPin(pin, _dummyHash);
}

async function hmacKey(env, usages) {
  return crypto.subtle.importKey(
    'raw',
    enc.encode(env.AUTH_SECRET),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    usages,
  );
}

async function signToken(env, accountId) {
  const now = Date.now();
  const payload = b64urlEncode(enc.encode(JSON.stringify({ sub: accountId, iat: now, exp: now + TOKEN_TTL_MS })));
  const sig = await crypto.subtle.sign('HMAC', await hmacKey(env, ['sign']), enc.encode(payload));
  return `${payload}.${b64urlEncode(new Uint8Array(sig))}`;
}

/** Returns { sub, iat, exp } from a valid, unexpired token, else null. */
async function verifyToken(env, token) {
  try {
    const [payload, sig] = String(token || '').split('.');
    if (!payload || !sig) return null;
    const ok = await crypto.subtle.verify(
      'HMAC',
      await hmacKey(env, ['verify']),
      b64urlDecode(sig),
      enc.encode(payload),
    );
    if (!ok) return null;
    const data = JSON.parse(new TextDecoder().decode(b64urlDecode(payload)));
    if (typeof data.sub !== 'string' || typeof data.exp !== 'number' || data.exp < Date.now()) return null;
    return data;
  } catch (_) {
    return null;
  }
}

/**
 * Normalises a phone number. Ethiopian mobile/landline numbers in any common
 * format (`09...`, `07...`, `9...`, `7...`, `2519...`, `+2519...`) are
 * canonicalised to E.164 (`+251XXXXXXXXX`) so the same person cannot create
 * duplicate accounts with `09...` vs `+2519...`.
 */
function normalizePhone(raw) {
  const s = String(raw ?? '').trim();
  const digits = s.replace(/[^0-9]/g, '');
  if (digits.length < 7 || digits.length > 15) return null;
  if (/^0[79][0-9]{8}$/.test(digits)) return `+251${digits.slice(1)}`;
  if (/^251[79][0-9]{8}$/.test(digits)) return `+${digits}`;
  if (/^[79][0-9]{8}$/.test(digits)) return `+251${digits}`;
  return s.startsWith('+') ? `+${digits}` : digits;
}

/** 9-digit local core for Ethiopian numbers (e.g. `911234567`), else `''`. */
function ethiopianCore9(phone) {
  const digits = String(phone ?? '').replace(/[^0-9]/g, '');
  if (/^251[79][0-9]{8}$/.test(digits)) return digits.slice(3);
  if (/^0[79][0-9]{8}$/.test(digits)) return digits.slice(1);
  if (/^[79][0-9]{8}$/.test(digits)) return digits;
  return '';
}

function maskPhone(phone) {
  return phone ? `***${phone.slice(-3)}` : '';
}

function publicAccount(row) {
  return {
    id: row.id,
    // Accounts created automatically from a device have no phone number.
    phone: String(row.phone || '').startsWith('device:') ? '' : row.phone,
    role: row.role,
    status: row.status,
    display_name: row.display_name,
    created_at: Number(row.created_at),
    last_login_at: row.last_login_at == null ? null : Number(row.last_login_at),
    username: row.username ?? null,
    email: row.email ?? null,
    org_id: row.org_id ?? null,
    auto_created: row.auto_created === true,
    must_confirm: row.must_confirm === true,
    account_kind: row.account_kind || '',
  };
}

let _schemaReady = false;

async function ensureAuthSchema(env, sql) {
  if (_schemaReady) return;
  const statements = [];
  const run = (text) => statements.push(text);
  run(`CREATE TABLE IF NOT EXISTS aac_accounts (
       id TEXT PRIMARY KEY,
       phone TEXT NOT NULL UNIQUE,
       pin_hash TEXT NOT NULL,
       role TEXT NOT NULL DEFAULT 'caregiver',
       status TEXT NOT NULL DEFAULT 'active',
       display_name TEXT NOT NULL DEFAULT '',
       device_user_id TEXT NOT NULL DEFAULT '',
       created_at BIGINT NOT NULL,
       last_login_at BIGINT,
       failed_attempts INT NOT NULL DEFAULT 0,
       locked_until BIGINT NOT NULL DEFAULT 0
     );`,
  );
  run(`CREATE TABLE IF NOT EXISTS aac_audit_log (
       id BIGSERIAL PRIMARY KEY,
       at BIGINT NOT NULL,
       actor_id TEXT NOT NULL DEFAULT '',
       action TEXT NOT NULL,
       target TEXT NOT NULL DEFAULT '',
       detail TEXT NOT NULL DEFAULT ''
     );`,
  );
  // Presence + daily activity (powers "online now", DAU/WAU/MAU and retention).
  run('ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS last_seen_at BIGINT;');
  run(`CREATE TABLE IF NOT EXISTS aac_activity_days (
       account_id TEXT NOT NULL,
       day INT NOT NULL,
       PRIMARY KEY (account_id, day)
     );`,
  );
  // Tokens issued before this moment are refused (set when the PIN changes).
  run('ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS token_valid_after BIGINT NOT NULL DEFAULT 0;');
  // Explicit lifecycle state for real-user statistics (never deletes data).
  run("ALTER TABLE aac_accounts ADD COLUMN IF NOT EXISTS account_state TEXT NOT NULL DEFAULT 'confirmed';");
  run(`CREATE TABLE IF NOT EXISTS aac_events (
       id BIGSERIAL PRIMARY KEY,
       device_id TEXT NOT NULL DEFAULT '',
       account_id TEXT,
       event_name TEXT NOT NULL,
       created_at BIGINT NOT NULL,
       meta JSONB NOT NULL DEFAULT '{}'::jsonb
     );`);
  run('CREATE INDEX IF NOT EXISTS aac_events_created_idx ON aac_events (created_at);');
  run('CREATE INDEX IF NOT EXISTS aac_events_name_idx ON aac_events (event_name, created_at);');
  DEVICE_SCHEMA.forEach(run);
  await runSchema(env, sql, statements);
  _schemaReady = true;
}

// Reporting days are Ethiopia time (UTC+3, no daylight saving) so "today" in
// the portal matches the owner's calendar.
export const REPORT_TZ_MIN = 180;
export function dayIndex(ms) {
  return Math.floor((ms + REPORT_TZ_MIN * 60000) / 86400000);
}

const SEEN_THROTTLE_MS = 2 * 60 * 1000;

/**
 * Records that an account is active now. Throttled so it is cheap.
 * When [recordDay] is false (background startup checks / admin polling), only
 * `last_seen_at` is refreshed so `aac_activity_days` reflects meaningful use.
 */
async function touchActivity(env, sql, accountId, lastSeen, now, { recordDay = true, role = '' } = {}) {
  if (lastSeen != null && now - Number(lastSeen) < SEEN_THROTTLE_MS) return;
  try {
    await sql(env.DATABASE_URL, 'UPDATE aac_accounts SET last_seen_at = $2 WHERE id = $1;', [accountId, now]);
    if (recordDay && role !== 'admin') {
      await sql(
        env.DATABASE_URL,
        'INSERT INTO aac_activity_days (account_id, day) VALUES ($1, $2) ON CONFLICT DO NOTHING;',
        [accountId, dayIndex(now)],
      );
    }
  } catch (_) {
    // Activity tracking must never break a request.
  }
}

async function audit(env, sql, actorId, action, target = '', detail = '') {
  try {
    await sql(
      env.DATABASE_URL,
      'INSERT INTO aac_audit_log (at, actor_id, action, target, detail) VALUES ($1, $2, $3, $4, $5);',
      [Date.now(), actorId || '', action, target, String(detail).slice(0, 300)],
    );
  } catch (_) {
    // Never let logging break a request.
  }
}

async function readJson(request) {
  try {
    const body = await request.json();
    return body && typeof body === 'object' ? body : null;
  } catch (_) {
    return null;
  }
}

const blockedReason = new WeakMap();

/** Why a signed-in clinical caregiver was refused, if that is the reason. */
function unauthorized(request, headers) {
  const why = blockedReason.get(request);
  return why
    ? json({ error: why, code: 'clinic_access_blocked' }, 403, headers)
    : json({ error: 'Sign in required.' }, 401, headers);
}

/** Resolves the signed-in, still-valid account for a request, or null. */
async function authenticate(request, env, sql) {
  const header = request.headers.get('Authorization') || '';
  const m = /^Bearer\s+(.+)$/i.exec(header);
  if (!m) return null;
  const token = await verifyToken(env, m[1].trim());
  if (!token) return null;
  const installHash = await installHashOf(request);
  const res = await sql(
    env.DATABASE_URL,
    `SELECT a.*, (SELECT d.removed_at FROM aac_account_devices d
                   WHERE d.account_id = a.id AND d.install_hash = $2) AS device_removed_at
       FROM aac_accounts a WHERE a.id = $1;`,
    [token.sub, installHash],
  );
  const row = (res.rows || [])[0];
  if (!row || row.status === 'suspended') return null;
  const issued = Number(token.iat) || 0;
  // Signed in before the PIN was changed, or before this device was removed.
  if (issued < Number(row.token_valid_after ?? 0)) return null;
  if (row.device_removed_at != null && issued <= Number(row.device_removed_at)) return null;
  row.install_hash = installHash;
  row.device_name = deviceName(request);
  // An automatically created account has no session until its owner has set
  // their own credentials, so it can never reach a sensitive operation.
  if (row.must_confirm === true) return null;
  // A clinical caregiver is only valid while their membership is active and
  // their organization's subscription still grants access.
  if (row.role === 'org_caregiver') {
    const access = await caregiverAccess(env, sql, row);
    if (!access.allowed) {
      // Remember why, so the caller can answer 403 with a reason instead of a
      // bare "sign in" (the person IS signed in; their clinic access is paused).
      blockedReason.set(request, ACCESS_MESSAGES[access.reason] || 'Your clinic access is paused.');
      return null;
    }
  }
  const path = new URL(request.url).pathname;
  // Admin portal polling and automatic startup token/plan checks refresh
  // presence (`last_seen_at`) without inflating real daily active users.
  const isBackgroundRead =
    path.startsWith('/api/admin/') ||
    (request.method === 'GET' && (path === '/api/auth/me' || path === '/api/auth/plan' || path === '/api/org/me'));
  if (!path.startsWith('/api/admin/')) {
    await touchActivity(env, sql, row.id, row.last_seen_at, Date.now(), {
      recordDay: !isBackgroundRead,
      role: row.role,
    });
  }
  return row;
}

async function register(request, env, sql, h) {
  const body = await readJson(request);
  if (!body) return json({ error: 'invalid JSON' }, 400, h);
  const phone = normalizePhone(body.phone);
  const pin = String(body.pin ?? '');
  const displayName = String(body.display_name ?? '').trim().slice(0, 60);
  const wantsClinical = body.role === 'clinical';
  if (!phone) return json({ error: 'Enter a valid phone number (7-15 digits).' }, 400, h);
  if (pin.length < MIN_PIN_LENGTH || pin.length > MAX_PIN_LENGTH) {
    return json({ error: `PIN must be at least ${MIN_PIN_LENGTH} characters.` }, 400, h);
  }
  if (!displayName) return json({ error: 'Enter your name.' }, 400, h);

  // Role is decided here, never trusted from the client beyond caregiver/clinical.
  let role = wantsClinical ? 'clinical' : 'caregiver';
  let status = wantsClinical ? 'pending' : 'active';
  const adminCode = String(body.admin_code ?? '').trim();
  let wantsAdmin = false;
  if (adminCode) {
    const expected = String(env.ADMIN_BOOTSTRAP_CODE || '');
    const same =
      expected.length > 0 &&
      timingSafeEqual(
        new Uint8Array(await crypto.subtle.digest('SHA-256', enc.encode(adminCode))),
        new Uint8Array(await crypto.subtle.digest('SHA-256', enc.encode(expected))),
      );
    if (!same) {
      await audit(env, sql, '', 'register_bad_admin_code', maskPhone(phone));
      return json({ error: 'Setup code is not valid.' }, 403, h);
    }
    wantsAdmin = true;
    role = 'admin';
    status = 'active';
  }

  const id = `AC${crypto.randomUUID().replace(/-/g, '').slice(0, 12).toUpperCase()}`;
  const pinHash = await hashPin(pin);
  const deviceUserId = String(request.headers.get('X-AAC-User-Id') || '').slice(0, 64);
  const core9 = ethiopianCore9(phone);
  const now = Date.now();
  // The admin code only works while no admin exists; the NOT EXISTS check
  // makes that atomic so two parallel sign-ups cannot both become admin.
  // Also reject any Ethiopian phone already registered under another format
  // (e.g. `09...` vs `+2519...`).
  const res = await sql(
    env.DATABASE_URL,
    `INSERT INTO aac_accounts (id, phone, pin_hash, role, status, display_name, device_user_id, created_at, last_login_at, account_state)
     SELECT $1::text, $2::text, $3::text, $4::text, $5::text, $6::text, $7::text, $8::bigint, $8::bigint, $11::text
     WHERE ($9::boolean = false OR NOT EXISTS (SELECT 1 FROM aac_accounts WHERE role = 'admin'))
       AND NOT EXISTS (
         SELECT 1 FROM aac_accounts existing
         WHERE existing.phone = $2::text
            OR ($10::text <> '' AND existing.phone IS NOT NULL AND existing.phone NOT LIKE 'device:%'
                AND right(regexp_replace(existing.phone, '[^0-9]', '', 'g'), 9) = $10::text)
       )
     ON CONFLICT (phone) DO NOTHING
     RETURNING *;`,
    [id, phone, pinHash, role, status, displayName, deviceUserId, now, wantsAdmin, core9, wantsAdmin ? 'test' : 'confirmed'],
  );
  const row = (res.rows || [])[0];
  if (!row) {
    if (wantsAdmin) {
      const taken = await sql(
        env.DATABASE_URL,
        `SELECT 1 FROM aac_accounts WHERE phone = $1
            OR ($2::text <> '' AND phone IS NOT NULL AND phone NOT LIKE 'device:%'
                AND right(regexp_replace(phone, '[^0-9]', '', 'g'), 9) = $2::text) LIMIT 1;`,
        [phone, core9],
      );
      if (!(taken.rows || []).length) {
        await audit(env, sql, '', 'register_admin_code_used_up', maskPhone(phone));
        return json({ error: 'An admin already exists. Ask them to promote you.' }, 403, h);
      }
    }
    return json({ error: 'This phone number is already registered. Sign in instead.' }, 409, h);
  }
  // Link the registering device to this new account and retire any unconfirmed
  // auto-created duplicate on that same device so media & ownership stay clean.
  if (deviceUserId) {
    try {
      const ownerRes = await sql(
        env.DATABASE_URL,
        'SELECT id FROM aac_users WHERE id = $1 OR legacy_id = $1 LIMIT 1;',
        [deviceUserId],
      );
      const ownerId = (ownerRes.rows || [])[0]?.id;
      if (ownerId) {
        await sql(
          env.DATABASE_URL,
          `WITH old_auto AS (
             SELECT a.id FROM aac_accounts a
             WHERE a.id <> $1::text AND a.auto_created = true AND a.must_confirm = true
               AND a.device_user_id = $2::text
           ),
           u AS (
             UPDATE aac_users SET account_id = $1::text
             WHERE id = $2::text AND (account_id IS NULL OR account_id IN (SELECT id FROM old_auto))
           ),
           m AS (
             UPDATE aac_media_assets SET account_id = $1::text
             WHERE owner_id = $2::text AND (account_id IS NULL OR account_id IN (SELECT id FROM old_auto))
           ),
           dc AS (
             DELETE FROM aac_device_conversions
             WHERE owner_id = $2::text AND account_id IN (SELECT id FROM old_auto)
           ),
           ad AS (
             DELETE FROM aac_activity_days WHERE account_id IN (SELECT id FROM old_auto)
           )
           DELETE FROM aac_accounts WHERE id IN (SELECT id FROM old_auto);`,
          [row.id, ownerId],
        );
      }
    } catch (_) {
      // Best-effort device back-link; registration itself already succeeded.
    }
  }
  await audit(env, sql, row.id, wantsAdmin ? 'register_first_admin' : 'register', row.id, `role=${row.role} status=${row.status}`);
  try {
    await sql(
      env.DATABASE_URL,
      `INSERT INTO aac_events (device_id, account_id, event_name, created_at)
       VALUES ($1::text, $2::text, 'signup_completed', $3::bigint);`,
      [deviceUserId || '', row.id, now],
    );
  } catch (_) {}
  await touchActivity(env, sql, row.id, null, now, { recordDay: true, role: row.role });
  const token = await signToken(env, row.id);
  return json({ token, account: publicAccount(row) }, 201, h);
}

async function login(request, env, sql, h) {
  const body = await readJson(request);
  if (!body) return json({ error: 'invalid JSON' }, 400, h);
  const phone = normalizePhone(body.phone);
  const pin = String(body.pin ?? '');
  const generic = () => json({ error: 'Phone number or PIN is not correct.' }, 401, h);
  if (!phone || pin.length === 0 || pin.length > MAX_PIN_LENGTH) return generic();

  const core9 = ethiopianCore9(phone);
  const res = await sql(
    env.DATABASE_URL,
    `SELECT * FROM aac_accounts
     WHERE phone = $1::text
        OR ($2::text <> '' AND phone IS NOT NULL AND phone NOT LIKE 'device:%'
            AND right(regexp_replace(phone, '[^0-9]', '', 'g'), 9) = $2::text)
     ORDER BY (phone = $1::text) DESC, created_at ASC
     LIMIT 1;`,
    [phone, core9],
  );
  const row = (res.rows || [])[0];
  if (!row) {
    await dummyVerify(pin);
    await audit(env, sql, '', 'login_unknown_phone', maskPhone(phone));
    return generic();
  }
  const now = Date.now();
  if (Number(row.locked_until) > now) {
    const minutes = Math.ceil((Number(row.locked_until) - now) / 60000);
    return json({ error: `Too many wrong attempts. Try again in ${minutes} minute(s).` }, 429, h);
  }
  if (row.status === 'suspended') {
    await audit(env, sql, row.id, 'login_blocked_suspended', row.id);
    return json({ error: 'This account is suspended. Contact an administrator.' }, 403, h);
  }
  const ok = await verifyPin(pin, row.pin_hash);
  if (!ok) {
    const failed = Number(row.failed_attempts) + 1;
    const lock = failed >= MAX_FAILED ? now + LOCK_MS : 0;
    await sql(
      env.DATABASE_URL,
      'UPDATE aac_accounts SET failed_attempts = $2, locked_until = $3 WHERE id = $1;',
      [row.id, lock ? 0 : failed, lock],
    );
    await audit(env, sql, row.id, lock ? 'login_locked' : 'login_failed', row.id);
    return generic();
  }
  const upd = await sql(
    env.DATABASE_URL,
    'UPDATE aac_accounts SET failed_attempts = 0, locked_until = 0, last_login_at = $2 WHERE id = $1 RETURNING *;',
    [row.id, now],
  );
  // Link the device used to sign in to this existing account (without creating
  // a second account).
  const loginDeviceId = String(request.headers.get('X-AAC-User-Id') || '').trim().slice(0, 64);
  if (loginDeviceId) {
    try {
      await sql(
        env.DATABASE_URL,
        `UPDATE aac_users SET account_id = $1::text
         WHERE (id = $2::text OR legacy_id = $2::text) AND account_id IS NULL;`,
        [row.id, loginDeviceId],
      );
    } catch (_) {}
  }
  await audit(env, sql, row.id, 'login_ok', row.id);
  await touchActivity(env, sql, row.id, null, now, { recordDay: true, role: row.role });
  const token = await signToken(env, row.id);
  return json({ token, account: publicAccount((upd.rows || [])[0] || row) }, 200, h);
}

async function changePin(request, env, sql, h, account) {
  const body = await readJson(request);
  if (!body) return json({ error: 'invalid JSON' }, 400, h);
  const oldPin = String(body.old_pin ?? '');
  const newPin = String(body.new_pin ?? '');
  if (newPin.length < MIN_PIN_LENGTH || newPin.length > MAX_PIN_LENGTH) {
    return json({ error: `New PIN must be at least ${MIN_PIN_LENGTH} characters.` }, 400, h);
  }
  // The same limit as signing in, so an open session cannot be used to guess
  // the PIN.
  const now = Date.now();
  if (Number(account.locked_until) > now) {
    const minutes = Math.ceil((Number(account.locked_until) - now) / 60000);
    return json({ error: `Too many wrong attempts. Try again in ${minutes} minute(s).` }, 429, h);
  }
  if (!(await verifyPin(oldPin, account.pin_hash))) {
    await sql(
      env.DATABASE_URL,
      `UPDATE aac_accounts SET
         locked_until = CASE WHEN failed_attempts + 1 >= $2::int THEN $3::bigint ELSE locked_until END,
         failed_attempts = CASE WHEN failed_attempts + 1 >= $2::int THEN 0 ELSE failed_attempts + 1 END
       WHERE id = $1;`,
      [account.id, MAX_FAILED, now + LOCK_MS],
    );
    await audit(env, sql, account.id, 'change_pin_failed', account.id);
    return json({ error: 'Current PIN is not correct.' }, 401, h);
  }
  // Signs every other device out; this one continues with a new token.
  await sql(env.DATABASE_URL, 'UPDATE aac_accounts SET pin_hash = $2, token_valid_after = $3, failed_attempts = 0, locked_until = 0 WHERE id = $1;', [
    account.id,
    await hashPin(newPin),
    Date.now(),
  ]);
  await audit(env, sql, account.id, 'change_pin', account.id);
  return json({ ok: true, token: await signToken(env, account.id) }, 200, h);
}

async function updateProfile(request, env, sql, h, account) {
  const body = await readJson(request);
  if (!body) return json({ error: 'invalid JSON' }, 400, h);
  const displayName = String(body.display_name ?? '').trim().slice(0, 60);
  if (!displayName) return json({ error: 'Enter your name.' }, 400, h);
  const res = await sql(
    env.DATABASE_URL,
    'UPDATE aac_accounts SET display_name = $2 WHERE id = $1 RETURNING *;',
    [account.id, displayName],
  );
  await audit(env, sql, account.id, 'update_profile', account.id);
  return json({ account: publicAccount((res.rows || [])[0]) }, 200, h);
}

async function adminAction(request, env, sql, h, admin, targetId) {
  const body = await readJson(request);
  if (!body) return json({ error: 'invalid JSON' }, 400, h);
  const action = String(body.action ?? '');
  const res = await sql(env.DATABASE_URL, 'SELECT * FROM aac_accounts WHERE id = $1;', [targetId]);
  const target = (res.rows || [])[0];
  if (!target) return json({ error: 'account not found' }, 404, h);
  if (String(target.role).startsWith('org_')) {
    return json({ error: 'Clinic accounts are managed from the Clinics section.' }, 400, h);
  }

  let role = target.role;
  let status = target.status;
  if (action === 'approve' || action === 'reactivate') status = 'active';
  else if (action === 'suspend') status = 'suspended';
  else if (action === 'set_role') {
    role = String(body.role ?? '');
    if (!ROLES.includes(role)) return json({ error: 'role must be caregiver, clinical or admin' }, 400, h);
    // A newly promoted clinician still needs approval; others become active.
    if (role === 'clinical' && target.role !== 'clinical') status = 'pending';
    else if (target.status === 'pending' && role !== 'clinical') status = 'active';
  } else {
    return json({ error: 'unknown action' }, 400, h);
  }

  const losesAdmin = target.role === 'admin' && (role !== 'admin' || status !== 'active');
  if (losesAdmin) {
    if (target.id === admin.id) {
      return json({ error: 'You cannot remove your own admin access.' }, 400, h);
    }
    const others = await sql(
      env.DATABASE_URL,
      "SELECT COUNT(*) AS n FROM aac_accounts WHERE role = 'admin' AND status = 'active' AND id <> $1;",
      [target.id],
    );
    if (Number((others.rows || [])[0]?.n ?? 0) < 1) {
      return json({ error: 'There must be at least one active admin.' }, 400, h);
    }
  }

  const upd = await sql(
    env.DATABASE_URL,
    'UPDATE aac_accounts SET role = $2, status = $3 WHERE id = $1 RETURNING *;',
    [target.id, role, status],
  );
  await audit(env, sql, admin.id, `admin_${action}`, target.id, `role ${target.role}->${role}, status ${target.status}->${status}`);
  return json({ account: publicAccount((upd.rows || [])[0]) }, 200, h);
}

const billingCore = () => ({ json, audit, readJson });

/**
 * Handles /api/auth/* and /api/admin/*. Returns a Response, or null when the
 * path is not one of ours.
 */
export async function handleAuthRoutes(request, env, url, headers, sql, ctx = null) {
  const path = url.pathname;
  if (
    !path.startsWith('/api/auth/') &&
    !path.startsWith('/api/admin/') &&
    !path.startsWith('/api/org/') &&
    !path.startsWith('/api/device/') &&
    !path.startsWith('/api/voice-packs')
  ) {
    return null;
  }

  if (!env.DATABASE_URL) return json({ error: 'DATABASE_URL not configured' }, 500, headers);
  if (!env.AUTH_SECRET || String(env.AUTH_SECRET).length < 16) {
    return json({ error: 'Accounts are not set up on the server yet (AUTH_SECRET missing).' }, 503, headers);
  }

  try {
    await ensureAuthSchema(env, sql);
    await ensureOrgSchema(env, sql);
    await ensurePersonalSchema(env, sql);
    await ensureFeedbackSchema(env, sql);

    if (path === '/api/device/tts') return await handleTts(request, env, headers, sql, json, readJson, authenticate);
    if (path === '/api/voice-packs' || path.startsWith('/api/voice-packs/')) {
      return await handleVoicePackRoutes(request, env, url, headers, sql, {
        authenticate,
        caregiverAccess,
        json,
        ctx,
      });
    }
    if (path.startsWith('/api/device/')) {
      return await handleDeviceRoutes(request, env, url, headers, sql, {
        json,
        audit,
        readJson,
        authenticate,
        normalizePhone,
        hashPin,
        verifyPin,
        dummyVerify,
        signToken,
        publicAccount,
        MAX_FAILED,
        LOCK_MS,
      });
    }
    await ensureConversionSchema(env, sql);

    if (path.startsWith('/api/org/')) {
      const core = {
        json,
        audit,
        readJson,
        sql,
        authenticate,
        unauthorized,
        normalizePhone,
        hashPin,
        verifyPin,
        dummyVerify,
        signToken,
        publicAccount,
        touchActivity,
        MAX_FAILED,
        LOCK_MS,
      };
      const orgRes = await handleOrgRoutes(request, env, url, headers, sql, core);
      if (orgRes) return orgRes;
      return json({ error: 'not found' }, 404, headers);
    }

    if (path === '/api/auth/register' && request.method === 'POST') return await register(request, env, sql, headers);
    if (path === '/api/auth/login' && request.method === 'POST') return await login(request, env, sql, headers);

    if (path === '/api/auth/device-check' && request.method === 'POST') {
      return await handleDeviceCheck(request, (text, params = []) => sql(env.DATABASE_URL, text, params), { json }, headers);
    }

    const account = await authenticate(request, env, sql);
    if (path === '/api/auth/billing/plans' && request.method === 'GET') {
      return await handleBillingRoutes(request, env, url, headers, sql, account, billingCore());
    }
    // Feedback is open to a signed-in account or a recognised device.
    if (path === '/api/auth/feedback') {
      return await handleSendFeedback(request, env, headers, sql, account, { json, audit, readJson });
    }
    if (!account) return unauthorized(request, headers);

    if (path.startsWith('/api/auth/billing/')) {
      return await handleBillingRoutes(request, env, url, headers, sql, account, billingCore());
    }
    if (path === '/api/auth/plan' && request.method === 'GET') {
      return json(await planStatus(env, sql, account), 200, headers);
    }
    if (path === '/api/auth/devices' || path.startsWith('/api/auth/devices/')) {
      const res = await handleAccountDeviceRoutes(request, env, url, headers, sql, account, { json, audit });
      return res || json({ error: 'not found' }, 404, headers);
    }
    if (path === '/api/auth/me' && request.method === 'GET') {
      return json({ account: publicAccount(account) }, 200, headers);
    }
    if (path === '/api/auth/profile' && request.method === 'POST') {
      return await updateProfile(request, env, sql, headers, account);
    }
    if (path === '/api/auth/change-pin' && request.method === 'POST') {
      return await changePin(request, env, sql, headers, account);
    }

    if (path.startsWith('/api/admin/')) {
      if (account.role !== 'admin' || account.status !== 'active') {
        await audit(env, sql, account.id, 'admin_denied', path);
        return json({ error: 'Admin access required.' }, 403, headers);
      }
      if (path === '/api/admin/devices/convert-all' && request.method === 'POST') {
        // Registers every remaining No-Account Device that has saved something, a
        // batch per call. Empty browsers are skipped. Idempotent.
        const BATCH = 1;
        const pendingWhere = `FROM aac_users u
          WHERE NOT EXISTS (SELECT 1 FROM aac_device_conversions c WHERE c.owner_id = u.id)
            AND NOT EXISTS (SELECT 1 FROM aac_accounts a WHERE a.device_user_id <> ''
                            AND (a.device_user_id = u.id OR a.device_user_id = u.legacy_id))
            AND ${savedDataSql('u.id')}`;
        try {
          const todo = (await sql(env.DATABASE_URL, `SELECT u.id ${pendingWhere} ORDER BY u.created_at LIMIT ${BATCH};`)).rows || [];
          let converted = 0;
          let failed = 0;
          for (const row of todo) {
            try {
              const r = await convertDevice(env, sql, { audit, hashPin }, row.id);
              if (r.created) converted++;
            } catch (err) {
              console.error('convert-all', row.id, String(err));
              failed++;
            }
          }
          const left = Number(
            ((await sql(env.DATABASE_URL, `SELECT count(*) AS n ${pendingWhere};`)).rows || [])[0]?.n ?? 0,
          );
          await audit(env, sql, account.id, 'devices_convert_all', '', `converted=${converted} failed=${failed} left=${left}`);
          return json({ converted, failed, remaining: left }, 200, headers);
        } catch (err) {
          console.error('convert-all', String(err));
          return json({ error: 'Conversion failed. Please try again.' }, 500, headers);
        }
      }
      // Dashboard, user management, analytics, activity (see admin.js).
      const portalRes = await handleAdminRoutes(request, env, url, headers, sql, account, {
        json,
        audit,
        readJson,
        maskPhone,
        dayIndex,
        reportTzMin: REPORT_TZ_MIN,
      });
      if (portalRes) return portalRes;

      // Caregiver subscription payments: receipt review.
      const billRes = await handleAdminBillingRoutes(request, env, url, headers, sql, account, { ...billingCore(), maskPhone });
      if (billRes) return billRes;

      // Feedback inbox.
      const feedbackRes = await handleAdminFeedbackRoutes(request, env, url, headers, sql, account, {
        json,
        audit,
        readJson,
        maskPhone,
      });
      if (feedbackRes) return feedbackRes;

      // Clinical organizations: payment verification and seat price.
      const orgAdminRes = await handleAppAdminOrgRoutes(request, env, url, headers, sql, account, {
        json,
        audit,
        readJson,
        sql,
      });
      if (orgAdminRes) return orgAdminRes;

      if (path === '/api/admin/accounts' && request.method === 'GET') {
        const res = await sql(
          env.DATABASE_URL,
          `SELECT * FROM aac_accounts
           ORDER BY (status = 'pending') DESC, created_at DESC
           LIMIT 500;`,
        );
        return json({ accounts: (res.rows || []).map(publicAccount) }, 200, headers);
      }
      const m = /^\/api\/admin\/accounts\/([A-Za-z0-9]+)$/.exec(path);
      if (m && request.method === 'POST') return await adminAction(request, env, sql, headers, account, m[1]);

      if (path === '/api/admin/audit' && request.method === 'GET') {
        const res = await sql(
          env.DATABASE_URL,
          'SELECT id, at, actor_id, action, target, detail FROM aac_audit_log ORDER BY id DESC LIMIT 200;',
        );
        const entries = (res.rows || []).map((r) => ({
          id: Number(r.id),
          at: Number(r.at),
          actor_id: r.actor_id,
          action: r.action,
          target: r.target,
          detail: r.detail,
        }));
        return json({ entries }, 200, headers);
      }
      if (path === '/api/admin/stats' && request.method === 'GET') {
        const [accounts, devices, since] = await Promise.all([
          sql(
            env.DATABASE_URL,
            'SELECT role, status, COUNT(*) AS n FROM aac_accounts GROUP BY role, status;',
          ),
          sql(env.DATABASE_URL, 'SELECT COUNT(*) AS n FROM aac_users;'),
          sql(
            env.DATABASE_URL,
            'SELECT COUNT(*) AS n FROM aac_accounts WHERE last_login_at > $1;',
            [Date.now() - 7 * 24 * 60 * 60 * 1000],
          ),
        ]);
        return json(
          {
            devices: Number((devices.rows || [])[0]?.n ?? 0),
            active_last_7_days: Number((since.rows || [])[0]?.n ?? 0),
            accounts: (accounts.rows || []).map((r) => ({ role: r.role, status: r.status, count: Number(r.n) })),
          },
          200,
          headers,
        );
      }
    }
    return json({ error: 'not found' }, 404, headers);
  } catch (err) {
    // Don't leak SQL or stack details to clients.
    console.error('auth route error', String(err));
    return json({ error: 'Server error. Please try again.' }, 500, headers);
  }
}
