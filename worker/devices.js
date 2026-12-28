// How many devices one PRO account may use.
//
// A device is one installation, proven by the random ID the app generates and
// keeps (header X-AAC-Install-Id). The first DEVICE_LIMIT installations that
// use PRO get it; another one keeps talking on the free plan until a place is
// free. Clinic seats and admins are not limited here.
//
// Routes:   /api/auth/devices                 list (signed in)
//           /api/auth/devices/:id/remove      free a place (signed in)
//           /api/auth/device-check            was this installation removed? (no sign-in)

export const DEVICE_LIMIT = 2;
export const CLINIC_DEVICE_LIMIT = 1;
export const REMOVALS_PER_MONTH = 2;

const DAY_MS = 86400000;
// A place nobody used for this long can be taken over by a new device.
const STALE_MS = 30 * DAY_MS;
const TOUCH_MS = 60 * 60 * 1000;
const INSTALL_RE = /^[a-f0-9]{32,64}$/;

const n = (v) => Number(v ?? 0);

export const DEVICE_SCHEMA = [
  `CREATE TABLE IF NOT EXISTS aac_account_devices (
     id BIGSERIAL PRIMARY KEY,
     account_id TEXT NOT NULL,
     install_hash TEXT NOT NULL,
     slot INT NOT NULL,
     name TEXT NOT NULL DEFAULT '',
     first_seen_at BIGINT NOT NULL,
     last_seen_at BIGINT NOT NULL,
     removed_at BIGINT,
     removed_by TEXT NOT NULL DEFAULT '',
     UNIQUE (account_id, install_hash)
   );`,
  // Two devices arriving together can never share a place.
  `CREATE UNIQUE INDEX IF NOT EXISTS aac_account_devices_slot_uq
     ON aac_account_devices (account_id, slot) WHERE removed_at IS NULL;`,
  'CREATE INDEX IF NOT EXISTS aac_account_devices_install ON aac_account_devices (install_hash);',
];

/** Fingerprint of the calling installation, or '' when it sends none. */
export async function installHashOf(request) {
  const id = String(request.headers.get('X-AAC-Install-Id') || '').trim().toLowerCase();
  if (!INSTALL_RE.test(id)) return '';
  const digest = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(id));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

/** A short readable name, e.g. "Chrome on Windows". */
export function deviceName(request) {
  const ua = String(request.headers.get('User-Agent') || '');
  if (/^Dart\//i.test(ua)) return 'Installed app';
  const browser = /Edg/.test(ua) ? 'Edge'
    : /OPR\//.test(ua) ? 'Opera'
    : /SamsungBrowser/.test(ua) ? 'Samsung Internet'
    : /Firefox|FxiOS/.test(ua) ? 'Firefox'
    : /Chrome|CriOS/.test(ua) ? 'Chrome'
    : /Safari/.test(ua) ? 'Safari' : 'Browser';
  const os = /Android/.test(ua) ? 'Android'
    : /iPhone|iPad/.test(ua) ? 'iPhone/iPad'
    : /Windows/.test(ua) ? 'Windows'
    : /Mac OS X/.test(ua) ? 'Mac'
    : /Linux/.test(ua) ? 'Linux' : '';
  return os ? `${browser} on ${os}` : browser;
}

/**
 * Gives this installation one of the account's places, or keeps the one it
 * has. Returns false only when every place is taken by another device.
 */
export async function claimDevice(q, account, now = Date.now(), limit = DEVICE_LIMIT) {
  const hash = account.install_hash;
  // Old app versions send no installation ID; they cannot be told apart.
  if (!hash) return true;
  for (let attempt = 0; attempt < 4; attempt++) {
    const mine = (await q(
      `SELECT id, last_seen_at FROM aac_account_devices
       WHERE account_id = $1 AND install_hash = $2 AND removed_at IS NULL;`,
      [account.id, hash],
    )).rows?.[0];
    if (mine) {
      if (now - n(mine.last_seen_at) > TOUCH_MS) {
        await q('UPDATE aac_account_devices SET last_seen_at = $2 WHERE id = $1;', [n(mine.id), now]);
      }
      return true;
    }
    try {
      const got = await q(
        `INSERT INTO aac_account_devices (account_id, install_hash, slot, name, first_seen_at, last_seen_at)
         SELECT $1::text, $2::text, s.slot, $3::text, $4::bigint, $4::bigint
           FROM generate_series(1, $5::int) AS s(slot)
          WHERE NOT EXISTS (SELECT 1 FROM aac_account_devices d
                             WHERE d.account_id = $1::text AND d.slot = s.slot AND d.removed_at IS NULL)
          ORDER BY s.slot LIMIT 1
         ON CONFLICT (account_id, install_hash) DO UPDATE
           SET slot = EXCLUDED.slot, name = EXCLUDED.name, first_seen_at = EXCLUDED.first_seen_at,
               last_seen_at = EXCLUDED.last_seen_at, removed_at = NULL, removed_by = ''
           WHERE aac_account_devices.removed_at IS NOT NULL
         RETURNING id;`,
        [account.id, hash, account.device_name || '', now, limit],
      );
      if ((got.rows || []).length) return true;
    } catch (err) {
      // Another device took the place at the same moment: look again.
      if (/aac_account_devices/.test(String(err?.message ?? err))) continue;
      throw err;
    }
    const freed = await q(
      `UPDATE aac_account_devices SET removed_at = $2, removed_by = 'unused'
        WHERE id = (SELECT id FROM aac_account_devices
                     WHERE account_id = $1 AND removed_at IS NULL AND last_seen_at < $3
                     ORDER BY last_seen_at LIMIT 1) AND removed_at IS NULL
       RETURNING id;`,
      [account.id, now, now - STALE_MS],
    );
    if (!(freed.rows || []).length) {
      // Full, unless a parallel request of this same device just got a place.
      const again = await q(
        'SELECT 1 FROM aac_account_devices WHERE account_id = $1 AND install_hash = $2 AND removed_at IS NULL;',
        [account.id, hash],
      );
      return (again.rows || []).length > 0;
    }
  }
  return false;
}

export async function listAccountDevices(q, accountId, currentHash = '') {
  const res = await q(
    `SELECT * FROM aac_account_devices WHERE account_id = $1 AND removed_at IS NULL ORDER BY slot;`,
    [accountId],
  );
  return (res.rows || []).map((r) => ({
    id: n(r.id),
    name: r.name || 'Device',
    first_seen_at: n(r.first_seen_at),
    last_seen_at: n(r.last_seen_at),
    current: currentHash !== '' && r.install_hash === currentHash,
  }));
}

/** Frees a place. The device is signed out and loses PRO when next online. */
export async function removeAccountDevice(q, accountId, deviceId, by) {
  const res = await q(
    `UPDATE aac_account_devices SET removed_at = $3, removed_by = $4
      WHERE id = $2 AND account_id = $1 AND removed_at IS NULL RETURNING name;`,
    [accountId, deviceId, Date.now(), by],
  );
  return (res.rows || [])[0] || null;
}

async function removalsLeft(q, accountId, now) {
  const res = await q(
    `SELECT count(*) AS n FROM aac_audit_log WHERE actor_id = $1 AND action = 'device_removed' AND at > $2;`,
    [accountId, now - 30 * DAY_MS],
  );
  return Math.max(0, REMOVALS_PER_MONTH - n(res.rows?.[0]?.n));
}

/**
 * Asked at start-up by an app that is no longer signed in but still has a
 * saved PRO plan. The installation ID is a secret, so it is proof enough.
 */
export async function handleDeviceCheck(request, q, core, headers) {
  const hash = await installHashOf(request);
  if (!hash) return core.json({ removed: false }, 200, headers);
  const now = Date.now();
  const r = (await q(
    `SELECT count(*) FILTER (WHERE removed_at IS NULL) AS active, count(*) AS total
       FROM aac_account_devices WHERE install_hash = $1;`,
    [hash],
  )).rows?.[0];
  if (n(r?.active) > 0) {
    await q(
      `UPDATE aac_account_devices SET last_seen_at = $2
        WHERE install_hash = $1 AND removed_at IS NULL AND last_seen_at < $3;`,
      [hash, now, now - TOUCH_MS],
    );
  }
  const removed = n(r?.total) > 0 && n(r?.active) === 0;
  return core.json(removed ? { removed, plan: 'free_ended', server_now: now } : { removed }, 200, headers);
}

/** Signed-in owner of the account. Returns null when the path is not ours. */
export async function handleAccountDeviceRoutes(request, env, url, headers, sql, account, core) {
  const path = url.pathname;
  const q = (text, params = []) => sql(env.DATABASE_URL, text, params);
  const view = async () => core.json({
    limit: account.org_id && account.role !== 'org_admin' ? CLINIC_DEVICE_LIMIT : DEVICE_LIMIT,
    removals_left: await removalsLeft(q, account.id, Date.now()),
    devices: await listAccountDevices(q, account.id, account.install_hash),
  }, 200, headers);

  if (path === '/api/auth/devices' && request.method === 'GET') return view();

  const m = /^\/api\/auth\/devices\/(\d{1,15})\/remove$/.exec(path);
  if (!m || request.method !== 'POST') return null;
  const target = (await listAccountDevices(q, account.id, account.install_hash)).find((d) => d.id === Number(m[1]));
  if (!target) return core.json({ error: 'That device is no longer on this account.' }, 404, headers);
  if (target.current) {
    return core.json({ error: 'This is the device you are using. Remove it from another device.' }, 400, headers);
  }
  // Without this, one account could be passed around by removing and re-adding.
  if ((await removalsLeft(q, account.id, Date.now())) < 1) {
    return core.json({
      error: `You can remove ${REMOVALS_PER_MONTH} devices in 30 days. Contact us if you need to change another one.`,
    }, 429, headers);
  }
  const gone = await removeAccountDevice(q, account.id, target.id, 'owner');
  if (gone) await core.audit(env, sql, account.id, 'device_removed', account.id, gone.name);
  return view();
}
