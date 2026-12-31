import { dayIndex, handleAuthRoutes } from './auth.js';
import { ensureConversionSchema, proveInstallation } from './conversion.js';
import { handleLegacyRoutes } from './legacy.js';
const TEXT_ENCODER = new TextEncoder();
// Same rule as in conversion.js.
const INSTALL_RE = /^[a-f0-9]{32,64}$/;

function toHex(buffer) {
  return Array.from(new Uint8Array(buffer))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

async function sha256Hex(bytes) {
  const digest = await crypto.subtle.digest('SHA-256', bytes);
  return toHex(digest);
}

async function hmacSha256(keyBytes, message) {
  const key = await crypto.subtle.importKey(
    'raw',
    keyBytes,
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sig = await crypto.subtle.sign('HMAC', key, TEXT_ENCODER.encode(message));
  return new Uint8Array(sig);
}

async function getSigV4SigningKey(secretKey, dateStamp, region, service) {
  const kDate = await hmacSha256(TEXT_ENCODER.encode('AWS4' + secretKey), dateStamp);
  const kRegion = await hmacSha256(kDate, region);
  const kService = await hmacSha256(kRegion, service);
  return hmacSha256(kService, 'aws4_request');
}

// The only file types that may be stored and served. Files come back from the
// app's own address, so anything a browser could run (HTML, SVG, script) is
// refused. Recorders may label sound-only files as video/webm or video/mp4.
const MEDIA_TYPES = {
  images: {
    'image/png': 'png',
    'image/jpeg': 'jpg',
    'image/jpg': 'jpg',
    'image/webp': 'webp',
    'image/gif': 'gif',
    'image/bmp': 'bmp',
  },
  audio: {
    'audio/mpeg': 'mp3',
    'audio/mp3': 'mp3',
    'audio/mp4': 'm4a',
    'audio/m4a': 'm4a',
    'audio/x-m4a': 'm4a',
    'audio/aac': 'aac',
    'audio/x-aac': 'aac',
    'audio/ogg': 'ogg',
    'audio/opus': 'opus',
    'audio/webm': 'webm',
    'audio/wav': 'wav',
    'audio/x-wav': 'wav',
    'audio/wave': 'wav',
    'audio/vnd.wave': 'wav',
    'audio/flac': 'flac',
    'audio/x-flac': 'flac',
    'audio/3gpp': '3gp',
    'video/webm': 'webm',
    'video/mp4': 'm4a',
  },
};
const MAX_MEDIA_BYTES = 10 * 1024 * 1024;
// Uploads allowed in 24 hours. A network limit too, because a new device ID
// costs nothing; it is higher so a clinic sharing one address is not blocked.
const UPLOADS_PER_DEVICE = 200;
const UPLOADS_PER_NETWORK = 600;

async function uploadLimitReached(request, env, userId) {
  const now = Date.now();
  const ip = await sha256Hex(TEXT_ENCODER.encode(`upload:${request.headers.get('CF-Connecting-IP') || 'unknown'}`));
  await neonSql(env.DATABASE_URL, 'CREATE TABLE IF NOT EXISTS aac_upload_log (key TEXT NOT NULL, at BIGINT NOT NULL);');
  await neonSql(env.DATABASE_URL, 'DELETE FROM aac_upload_log WHERE at < $1;', [now - 24 * 3600 * 1000]);
  for (const [key, limit] of [[`user:${userId}`, UPLOADS_PER_DEVICE], [`ip:${ip}`, UPLOADS_PER_NETWORK]]) {
    const res = await neonSql(env.DATABASE_URL, 'SELECT count(*) AS n FROM aac_upload_log WHERE key = $1;', [key]);
    if (Number((res.rows || [])[0]?.n ?? 0) >= limit) return true;
    await neonSql(env.DATABASE_URL, 'INSERT INTO aac_upload_log (key, at) VALUES ($1, $2);', [key, now]);
  }
  return false;
}

async function uploadToNeonStorage(env, key, bytes, mimeType) {
  const endpoint = env.NEON_S3_ENDPOINT.replace(/\/+$/, '');
  const region = env.NEON_S3_REGION || 'us-east-2';
  const bucket = env.NEON_S3_BUCKET || 'aac-media';
  const accessKey = env.NEON_S3_ACCESS_KEY_ID;
  const secretKey = env.NEON_S3_SECRET_ACCESS_KEY;

  const targetUrl = new URL(`${endpoint}/${bucket}/${key}`);
  const now = new Date();
  const amzDate = now.toISOString().replace(/[:-]|\.\d{3}/g, '');
  const dateStamp = amzDate.slice(0, 8);

  const payloadHash = await sha256Hex(bytes);
  const cacheControl = 'public, max-age=31536000, immutable';

  const canonicalHeaders =
    `cache-control:${cacheControl}\n` +
    `content-type:${mimeType}\n` +
    `host:${targetUrl.host}\n` +
    `x-amz-content-sha256:${payloadHash}\n` +
    `x-amz-date:${amzDate}\n`;

  const signedHeaders = 'cache-control;content-type;host;x-amz-content-sha256;x-amz-date';
  const canonicalRequest = [
    'PUT',
    targetUrl.pathname,
    '',
    canonicalHeaders,
    signedHeaders,
    payloadHash,
  ].join('\n');

  const requestHash = await sha256Hex(TEXT_ENCODER.encode(canonicalRequest));
  const credentialScope = `${dateStamp}/${region}/s3/aws4_request`;
  const stringToSign = [
    'AWS4-HMAC-SHA256',
    amzDate,
    credentialScope,
    requestHash,
  ].join('\n');

  const signingKey = await getSigV4SigningKey(secretKey, dateStamp, region, 's3');
  const signature = toHex(await hmacSha256(signingKey, stringToSign));
  const authorization =
    `AWS4-HMAC-SHA256 Credential=${accessKey}/${credentialScope}, ` +
    `SignedHeaders=${signedHeaders}, Signature=${signature}`;

  const resp = await fetch(targetUrl.toString(), {
    method: 'PUT',
    headers: {
      'Cache-Control': cacheControl,
      'Content-Type': mimeType,
      'x-amz-content-sha256': payloadHash,
      'x-amz-date': amzDate,
      Authorization: authorization,
    },
    body: bytes,
  });

  if (!resp.ok) {
    const errText = await resp.text();
    throw new Error(`Neon S3 PUT ${resp.status}: ${errText}`);
  }
}

async function neonSql(connectionString, query, params = []) {
  const host = new URL(connectionString).hostname;
  const resp = await fetch(`https://${host}/sql`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Neon-Connection-String': connectionString,
    },
    body: JSON.stringify({ query, params }),
  });
  if (!resp.ok) {
    const errText = await resp.text();
    throw new Error(`Neon SQL ${resp.status}: ${errText}`);
  }
  return resp.json();
}

// Several statements in one request, run as a single transaction.
neonSql.batch = async (connectionString, statements) => {
  const host = new URL(connectionString).hostname;
  const resp = await fetch(`https://${host}/sql`, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Neon-Connection-String': connectionString,
    },
    body: JSON.stringify({ queries: statements.map((query) => ({ query, params: [] })) }),
  });
  if (!resp.ok) throw new Error(`Neon SQL ${resp.status}: ${await resp.text()}`);
  return resp.json();
};

// Neon returns BIGINT columns as strings; the Flutter client expects numbers.
function libraryRowToJson(row) {
  return {
    ...row,
    id: row.id == null ? 0 : Number(row.id),
    created_at: row.created_at == null ? 0 : Number(row.created_at),
  };
}

function resolveUserId(request) {
  const fromHeader = (request.headers.get('X-AAC-User-Id') || '').trim();
  if (fromHeader) return fromHeader.slice(0, 128);
  const url = new URL(request.url);
  const fromQuery = (url.searchParams.get('userId') || '').trim();
  if (fromQuery) return fromQuery.slice(0, 128);
  return 'anonymous';
}

// Tables whose rows belong to a user through an owner_id column.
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

function isLegacyUserId(id) {
  return typeof id === 'string' && id.startsWith('u_');
}

function formatUserId(n) {
  return `UA${String(n).padStart(4, '0')}`;
}

async function ensureUsersSchema(env) {
  await neonSql(env.DATABASE_URL, 'CREATE SEQUENCE IF NOT EXISTS aac_user_seq START 1;');
  await neonSql(
    env.DATABASE_URL,
    `CREATE TABLE IF NOT EXISTS aac_users (
       id TEXT PRIMARY KEY,
       seq BIGINT NOT NULL UNIQUE,
       created_at BIGINT NOT NULL
     );`,
  );
  await neonSql(
    env.DATABASE_URL,
    'ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS legacy_id TEXT UNIQUE;',
  );
  await neonSql(
    env.DATABASE_URL,
    "ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS account_type TEXT NOT NULL DEFAULT 'caregiver';",
  );
  await neonSql(
    env.DATABASE_URL,
    "ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS display_name TEXT NOT NULL DEFAULT '';",
  );
  await neonSql(
    env.DATABASE_URL,
    'ALTER TABLE aac_users ADD COLUMN IF NOT EXISTS client_device_hash TEXT;',
  );
  await neonSql(
    env.DATABASE_URL,
    'CREATE UNIQUE INDEX IF NOT EXISTS aac_users_client_device_hash_uq ON aac_users (client_device_hash) WHERE client_device_hash IS NOT NULL;',
  );
  await neonSql(
    env.DATABASE_URL,
    `CREATE TABLE IF NOT EXISTS aac_events (
       id BIGSERIAL PRIMARY KEY,
       device_id TEXT NOT NULL DEFAULT '',
       account_id TEXT,
       event_name TEXT NOT NULL,
       created_at BIGINT NOT NULL,
       meta JSONB NOT NULL DEFAULT '{}'::jsonb
     );`,
  );
}

async function findMappedUserId(env, legacyId) {
  const res = await neonSql(
    env.DATABASE_URL,
    'SELECT id FROM aac_users WHERE legacy_id = $1;',
    [legacyId],
  );
  return (res.rows || [])[0]?.id || null;
}

/**
 * Returns the sequential ID (UA0004...) for an old random `u_...` ID.
 * The first time, it assigns the next number and moves all of that user's
 * rows to the new ID in a single atomic statement.
 */
async function migrateLegacyOwner(env, legacyId) {
  let existing;
  try {
    existing = await findMappedUserId(env, legacyId);
  } catch (_) {
    // legacy_id column or table missing: create them, then retry.
    await ensureUsersSchema(env);
    existing = await findMappedUserId(env, legacyId);
  }
  if (existing) return existing;

  const seqRes = await neonSql(env.DATABASE_URL, "SELECT nextval('aac_user_seq') AS n;");
  const n = Number((seqRes.rows || [])[0]?.n ?? 0);
  const newId = formatUserId(n);
  const moves = OWNER_TABLES.map(
    (t, i) => `m${i} AS (UPDATE ${t} SET owner_id = $2 WHERE owner_id = $1 AND EXISTS (SELECT 1 FROM ins))`,
  );
  const res = await neonSql(
    env.DATABASE_URL,
    `WITH ins AS (
       INSERT INTO aac_users (id, seq, created_at, legacy_id)
       VALUES ($2, $3, $4, $1)
       ON CONFLICT (legacy_id) DO NOTHING
       RETURNING id
     ),
     ${moves.join(',\n     ')},
     ws AS (UPDATE aac_web_state SET id = $2 WHERE id = $1 AND EXISTS (SELECT 1 FROM ins))
     SELECT id FROM ins;`,
    [legacyId, newId, n, Date.now()],
  );
  const created = (res.rows || [])[0]?.id;
  // If another request mapped this ID at the same moment, use its result.
  return created || (await findMappedUserId(env, legacyId)) || legacyId;
}

/** Like resolveUserId, but translates old `u_...` IDs to their UA number. */
async function resolveUserIdAsync(request, env) {
  const id = resolveUserId(request);
  if (!isLegacyUserId(id) || !env.DATABASE_URL) return id;
  try {
    return await migrateLegacyOwner(env, id);
  } catch (_) {
    return id;
  }
}


/**
 * The X-AAC-User-Id header alone is guessable (UA0001, UA0002...), so every
 * read or write of a device's data must also prove the caller holds that
 * device's installation (X-AAC-Install-Id). The first installation seen for a
 * device is bound to it; any other installation gets 403.
 */
async function requireInstallation(request, env, userId, headers) {
  if (!userId || userId === 'anonymous') {
    return new Response(JSON.stringify({ error: 'This device is not registered yet.' }), { status: 401, headers });
  }
  let proof;
  try {
    await ensureConversionSchema(env, neonSql);
    proof = await proveInstallation(request, env, neonSql, { bindIfNew: true });
  } catch (err) {
    return new Response(JSON.stringify({ error: 'Server unavailable. Try again later.' }), { status: 503, headers });
  }
  if (proof.ok && proof.ownerId === userId) return null;
  return new Response(
    JSON.stringify({ error: proof.error || 'This installation is not recognised for this device.' }),
    { status: proof.ok ? 403 : proof.status, headers },
  );
}

async function handleGetWebState(env, userId) {
  const [
    catsRes,
    customItemsRes,
    intentCatsRes,
    itemCatsRes,
    ctxExprsRes,
    favsRes,
    foldersRes,
    folderItemsRes,
    prefsRes,
    settingsRes,
    overridesRes,
  ] = await Promise.all([
    neonSql(env.DATABASE_URL, 'SELECT payload FROM aac_categories WHERE owner_id = $1 ORDER BY id ASC;', [userId]),
    neonSql(env.DATABASE_URL, 'SELECT payload FROM aac_custom_items WHERE owner_id = $1 ORDER BY id ASC;', [userId]),
    neonSql(
      env.DATABASE_URL,
      'SELECT intention, category_id, sort_order, is_visible FROM aac_intention_categories WHERE owner_id = $1 ORDER BY intention, sort_order;',
      [userId],
    ),
    neonSql(env.DATABASE_URL, 'SELECT tile_key, category_id FROM aac_item_categories WHERE owner_id = $1;', [userId]),
    neonSql(env.DATABASE_URL, 'SELECT payload FROM aac_context_expressions WHERE owner_id = $1;', [userId]),
    neonSql(
      env.DATABASE_URL,
      'SELECT tile_key, sort_order, created_at, default_intention FROM aac_favorites WHERE owner_id = $1 ORDER BY sort_order ASC;',
      [userId],
    ),
    neonSql(env.DATABASE_URL, 'SELECT payload FROM aac_folders WHERE owner_id = $1 ORDER BY id ASC;', [userId]),
    neonSql(
      env.DATABASE_URL,
      'SELECT folder_id, tile_key, sort_order, added_at FROM aac_folder_items WHERE owner_id = $1 ORDER BY folder_id, sort_order;',
      [userId],
    ),
    neonSql(env.DATABASE_URL, 'SELECT payload FROM aac_tile_prefs WHERE owner_id = $1;', [userId]),
    neonSql(env.DATABASE_URL, 'SELECT key, value FROM aac_settings WHERE owner_id = $1;', [userId]),
    neonSql(env.DATABASE_URL, 'SELECT tile_key, payload FROM aac_tile_overrides WHERE owner_id = $1;', [userId]),
  ]);

  const settings = {};
  for (const row of settingsRes.rows || []) {
    settings[row.key] = row.value;
  }

  if (Array.isArray(overridesRes.rows) && overridesRes.rows.length > 0) {
    const ovMap = {};
    for (const row of overridesRes.rows) {
      ovMap[row.tile_key] = row.payload;
    }
    settings.communicator_tile_overrides = JSON.stringify(ovMap);
  }

  return {
    version: 1,
    categories: (catsRes.rows || []).map((r) => r.payload),
    custom_items: (customItemsRes.rows || []).map((r) => r.payload),
    intention_categories: (intentCatsRes.rows || []).map((r) => ({
      intention: r.intention,
      category_id: Number(r.category_id),
      sort_order: Number(r.sort_order),
      is_visible: Number(r.is_visible),
    })),
    item_categories: (itemCatsRes.rows || []).map((r) => ({
      tile_key: r.tile_key,
      category_id: Number(r.category_id),
      sort_order: 0,
    })),
    item_context_expressions: (ctxExprsRes.rows || []).map((r) => r.payload),
    favorites: (favsRes.rows || []).map((r) => ({
      tile_key: r.tile_key,
      sort_order: Number(r.sort_order),
      created_at: Number(r.created_at),
      ...(r.default_intention ? { default_intention: r.default_intention } : {}),
    })),
    folders: (foldersRes.rows || []).map((r) => r.payload),
    folder_items: (folderItemsRes.rows || []).map((r) => ({
      folder_id: Number(r.folder_id),
      tile_key: r.tile_key,
      sort_order: Number(r.sort_order),
      added_at: Number(r.added_at),
    })),
    communicator_tile_prefs: (prefsRes.rows || []).map((r) => r.payload),
    settings,
  };
}

const OWNER_CONTENT_TABLES = [
  'aac_custom_items', 'aac_categories', 'aac_intention_categories', 'aac_item_categories',
  'aac_context_expressions', 'aac_favorites', 'aac_folders', 'aac_folder_items',
  'aac_tile_prefs', 'aac_tile_overrides',
];

// Same list as kInstallationSettingKeys in lib/data/repository.dart.
const INSTALLATION_SETTING_KEYS = [
  'seed_version',
  'edit_pin',
  'dedicated_mode_pin_hash',
  'dedicated_mode_enabled',
  'dedicated_mode_keep_awake',
  'reg_name',
  'reg_phone',
  'reg_agreed_at',
  'reg_synced',
  'trial_start_date',
  'trial_end_date',
  'trial_last_opened_date',
  'auth_pin_hash',
  'auth_signed_in',
  'auth_device_id',
  'sub_status',
  'sub_plan',
  'sub_token',
  'sub_tx_id',
  'sub_purchased_at',
  'sub_expires_at',
  'sub_last_verified_at',
  'sub_trial_used',
  'plan_free_ends_at',
  'account_ready',
  'update_last_check_at',
  'update_pending_apk_path',
  'update_installed_version_code',
  'update_installed_version_name',
];

/** A full address of one of our own files becomes its short form. */
function ownMediaPath(raw, url) {
  const path = raw ? String(raw) : null;
  const prefix = `${url.origin}/api/media/`;
  return path?.startsWith(prefix) ? path.slice(url.origin.length) : path;
}

/** Shared words are shown to everyone: only our own files, never outside links. */
function isShareableMedia(path, kind) {
  if (!path) return true;
  if (path.startsWith('data:')) return path.startsWith(`data:${kind}/`);
  if (path.startsWith('/api/media/')) return /^\/api\/media\/(images|audio)\/[A-Za-z0-9_-]+\.[A-Za-z0-9]+$/.test(path);
  return /^(assets\/)?(symbols|audio)\/[A-Za-z0-9_./-]+$/.test(path) && !path.includes('..');
}

/** Logs the real error and gives the caller a text without internal details. */
function serverError(where, err, headers, status = 500) {
  console.error(where, String(err));
  return new Response(JSON.stringify({ error: 'Something went wrong. Please try again.' }), { status, headers });
}

async function applySyncOp(env, op, userId) {
  switch (op.type) {
    case 'reset_all': {
      // One statement, so a reset is never half done. Settings that belong to
      // the installation (plan, sign-in, PINs) stay.
      const cleared = OWNER_CONTENT_TABLES.map(
        (table, i) => `d${i} AS (DELETE FROM ${table} WHERE owner_id = $1::text RETURNING 1)`,
      ).join(', ');
      await neonSql(
        env.DATABASE_URL,
        `WITH ${cleared}
         DELETE FROM aac_settings WHERE owner_id = $1::text AND NOT (key = ANY($2::text[]));`,
        [userId, INSTALLATION_SETTING_KEYS],
      );
      return;
    }
    case 'upsert_custom_item': {
      const item = op.item;
      if (!item || item.id == null) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_custom_items (owner_id, id, payload, updated_at)
         VALUES ($1, $2, $3::jsonb, now())
         ON CONFLICT (owner_id, id) DO UPDATE SET payload = EXCLUDED.payload, updated_at = now();`,
        [userId, Number(item.id), JSON.stringify(item)],
      );
      return;
    }
    case 'delete_custom_item': {
      const id = Number(op.id);
      const tileKey = `custom:${id}`;
      await neonSql(
        env.DATABASE_URL,
        `WITH d1 AS (DELETE FROM aac_favorites WHERE owner_id = $1::text AND tile_key = $3::text RETURNING 1),
              d2 AS (DELETE FROM aac_tile_prefs WHERE owner_id = $1::text AND tile_key = $3::text RETURNING 1),
              d3 AS (DELETE FROM aac_item_categories WHERE owner_id = $1::text AND tile_key = $3::text RETURNING 1),
              d4 AS (DELETE FROM aac_folder_items WHERE owner_id = $1::text AND tile_key = $3::text RETURNING 1),
              d5 AS (DELETE FROM aac_context_expressions WHERE owner_id = $1::text AND tile_key = $3::text RETURNING 1)
         DELETE FROM aac_custom_items WHERE owner_id = $1::text AND id = $2;`,
        [userId, id, tileKey],
      );
      return;
    }
    case 'upsert_category': {
      const cat = op.category;
      if (!cat || cat.id == null) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_categories (owner_id, id, payload, updated_at)
         VALUES ($1, $2, $3::jsonb, now())
         ON CONFLICT (owner_id, id) DO UPDATE SET payload = EXCLUDED.payload, updated_at = now();`,
        [userId, Number(cat.id), JSON.stringify(cat)],
      );
      return;
    }
    case 'upsert_intention_category': {
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_intention_categories (owner_id, intention, category_id, sort_order, is_visible)
         VALUES ($1, $2, $3, $4, $5)
         ON CONFLICT (owner_id, intention, category_id) DO UPDATE
         SET sort_order = EXCLUDED.sort_order, is_visible = EXCLUDED.is_visible;`,
        [
          userId,
          String(op.intention),
          Number(op.category_id),
          Number(op.sort_order ?? 0),
          Number(op.is_visible ?? 1),
        ],
      );
      return;
    }
    case 'delete_intention_category': {
      await neonSql(
        env.DATABASE_URL,
        'DELETE FROM aac_intention_categories WHERE owner_id = $1 AND intention = $2 AND category_id = $3;',
        [userId, String(op.intention), Number(op.category_id)],
      );
      return;
    }
    case 'set_item_categories': {
      const tileKey = String(op.tile_key);
      const ids = Array.isArray(op.category_ids) ? op.category_ids : [];
      await neonSql(
        env.DATABASE_URL,
        `WITH gone AS (
           DELETE FROM aac_item_categories
           WHERE owner_id = $1::text AND tile_key = $2::text AND NOT (category_id = ANY($3::bigint[]))
           RETURNING 1)
         INSERT INTO aac_item_categories (owner_id, tile_key, category_id)
         SELECT DISTINCT $1::text, $2::text, c FROM unnest($3::bigint[]) AS c
         ON CONFLICT DO NOTHING;`,
        [userId, tileKey, ids.map(Number)],
      );
      return;
    }
    case 'upsert_context_expression': {
      const expr = op.expression;
      if (!expr || !expr.tile_key || !expr.intention) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_context_expressions (owner_id, tile_key, intention, payload, updated_at)
         VALUES ($1, $2, $3, $4::jsonb, now())
         ON CONFLICT (owner_id, tile_key, intention) DO UPDATE
         SET payload = EXCLUDED.payload, updated_at = now();`,
        [userId, String(expr.tile_key), String(expr.intention), JSON.stringify(expr)],
      );
      return;
    }
    case 'delete_context_expression': {
      await neonSql(
        env.DATABASE_URL,
        'DELETE FROM aac_context_expressions WHERE owner_id = $1 AND tile_key = $2 AND intention = $3;',
        [userId, String(op.tile_key), String(op.intention)],
      );
      return;
    }
    case 'upsert_favorite': {
      const fav = op.favorite;
      if (!fav || !fav.tile_key) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_favorites (owner_id, tile_key, sort_order, created_at, default_intention)
         VALUES ($1, $2, $3, $4, $5)
         ON CONFLICT (owner_id, tile_key) DO UPDATE
         SET sort_order = EXCLUDED.sort_order, default_intention = EXCLUDED.default_intention;`,
        [
          userId,
          String(fav.tile_key),
          Number(fav.sort_order ?? 0),
          Number(fav.created_at ?? 0),
          fav.default_intention ?? null,
        ],
      );
      return;
    }
    case 'delete_favorite': {
      await neonSql(
        env.DATABASE_URL,
        'DELETE FROM aac_favorites WHERE owner_id = $1 AND tile_key = $2;',
        [userId, String(op.tile_key)],
      );
      return;
    }
    case 'set_favorite_order': {
      const keys = Array.isArray(op.ordered_keys) ? op.ordered_keys : [];
      await neonSql(
        env.DATABASE_URL,
        `UPDATE aac_favorites f SET sort_order = k.n - 1
         FROM unnest($2::text[]) WITH ORDINALITY AS k(tile_key, n)
         WHERE f.owner_id = $1 AND f.tile_key = k.tile_key;`,
        [userId, keys.map(String)],
      );
      return;
    }
    case 'upsert_folder': {
      const folder = op.folder;
      if (!folder || folder.id == null) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_folders (owner_id, id, payload, updated_at)
         VALUES ($1, $2, $3::jsonb, now())
         ON CONFLICT (owner_id, id) DO UPDATE SET payload = EXCLUDED.payload, updated_at = now();`,
        [userId, Number(folder.id), JSON.stringify(folder)],
      );
      return;
    }
    case 'delete_folder': {
      const id = Number(op.id);
      await neonSql(
        env.DATABASE_URL,
        `WITH items AS (DELETE FROM aac_folder_items WHERE owner_id = $1::text AND folder_id = $2 RETURNING 1)
         DELETE FROM aac_folders WHERE owner_id = $1::text AND id = $2;`,
        [userId, id],
      );
      return;
    }
    case 'add_folder_item': {
      const item = op.item;
      if (!item || item.folder_id == null || !item.tile_key) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_folder_items (owner_id, folder_id, tile_key, sort_order, added_at)
         VALUES ($1, $2, $3, $4, $5)
         ON CONFLICT (owner_id, folder_id, tile_key) DO UPDATE SET sort_order = EXCLUDED.sort_order;`,
        [
          userId,
          Number(item.folder_id),
          String(item.tile_key),
          Number(item.sort_order ?? 0),
          Number(item.added_at ?? 0),
        ],
      );
      return;
    }
    case 'remove_folder_item': {
      await neonSql(
        env.DATABASE_URL,
        'DELETE FROM aac_folder_items WHERE owner_id = $1 AND folder_id = $2 AND tile_key = $3;',
        [userId, Number(op.folder_id), String(op.tile_key)],
      );
      return;
    }
    case 'upsert_tile_pref': {
      const pref = op.pref;
      if (!pref || !pref.tile_key) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_tile_prefs (owner_id, tile_key, payload, updated_at)
         VALUES ($1, $2, $3::jsonb, now())
         ON CONFLICT (owner_id, tile_key) DO UPDATE SET payload = EXCLUDED.payload, updated_at = now();`,
        [userId, String(pref.tile_key), JSON.stringify(pref)],
      );
      return;
    }
    case 'upsert_setting': {
      const key = String(op.key || '');
      const value = String(op.value ?? '');
      if (!key) return;
      if (key === 'communicator_tile_overrides') {
        const parsed = JSON.parse(value || '{}');
        const entries = Object.entries(parsed);
        if (entries.length === 0) {
          await neonSql(
            env.DATABASE_URL,
            'DELETE FROM aac_tile_overrides WHERE owner_id = $1;',
            [userId],
          );
        } else {
          await neonSql(
            env.DATABASE_URL,
            'DELETE FROM aac_tile_overrides WHERE owner_id = $1 AND NOT (tile_key = ANY($2::text[]));',
            [userId, entries.map(([tileKey]) => tileKey)],
          );
          await neonSql(
            env.DATABASE_URL,
            `INSERT INTO aac_tile_overrides (owner_id, tile_key, payload, updated_at)
             SELECT $1::text, e.key, e.value, now() FROM jsonb_each($2::jsonb) AS e
             ON CONFLICT (owner_id, tile_key) DO UPDATE SET payload = EXCLUDED.payload, updated_at = now();`,
            [userId, JSON.stringify(parsed)],
          );
        }
        return;
      }
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_settings (owner_id, key, value, updated_at)
         VALUES ($1, $2, $3, now())
         ON CONFLICT (owner_id, key) DO UPDATE SET value = EXCLUDED.value, updated_at = now();`,
        [userId, key, value],
      );
      return;
    }
    case 'delete_tile_override': {
      await neonSql(
        env.DATABASE_URL,
        'DELETE FROM aac_tile_overrides WHERE owner_id = $1 AND tile_key = $2;',
        [userId, String(op.tile_key)],
      );
      return;
    }
  }
}

// Allow the web app to call the API from any origin (e.g. localhost vs 127.0.0.1).
const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST, PUT, DELETE, OPTIONS',
  'Access-Control-Allow-Headers': 'Content-Type, X-AAC-User-Id, X-AAC-Install-Id, Authorization',
  'Access-Control-Max-Age': '86400',
};

export default {
  async fetch(request, env, ctx) {
    if (request.method === 'OPTIONS') {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }
    const response = await this.handleRequest(request, env, ctx);
    const headers = new Headers(response.headers);
    for (const [k, v] of Object.entries(CORS_HEADERS)) headers.set(k, v);
    return new Response(response.body, { status: response.status, headers });
  },

  async handleRequest(request, env, ctx) {
    const url = new URL(request.url);
    const jsonHeaders = {
      'Content-Type': 'application/json',
      'Cache-Control': 'no-store',
    };

    if (url.pathname === '/api/media' && request.method === 'POST') {
      try {
        if (!env.NEON_S3_ENDPOINT || !env.NEON_S3_ACCESS_KEY_ID || !env.NEON_S3_SECRET_ACCESS_KEY || !env.DATABASE_URL) {
          return new Response(
            JSON.stringify({ error: 'Object storage credentials not configured' }),
            { status: 500, headers: jsonHeaders },
          );
        }
        // Only a registered device that proves its installation may upload.
        const uploader = await resolveUserIdAsync(request, env);
        const denied = await requireInstallation(request, env, uploader, jsonHeaders);
        if (denied) return denied;

        const folder = url.searchParams.get('folder') === 'audio' ? 'audio' : 'images';
        const contentType = (request.headers.get('Content-Type') || '').split(';')[0].trim().toLowerCase();
        const ext = Object.hasOwn(MEDIA_TYPES[folder], contentType) ? MEDIA_TYPES[folder][contentType] : null;
        if (!ext) {
          return new Response(
            JSON.stringify({ error: 'This file type is not allowed.' }),
            { status: 415, headers: jsonHeaders },
          );
        }
        const tooBig = () => new Response(
          JSON.stringify({ error: 'File must be between 1 byte and 10 MB' }),
          { status: 400, headers: jsonHeaders },
        );
        if (Number(request.headers.get('Content-Length') || 0) > MAX_MEDIA_BYTES) return tooBig();
        const bytes = new Uint8Array(await request.arrayBuffer());
        if (bytes.byteLength === 0 || bytes.byteLength > MAX_MEDIA_BYTES) return tooBig();
        if (await uploadLimitReached(request, env, uploader)) {
          return new Response(
            JSON.stringify({ error: 'Too many uploads today. Try again tomorrow.' }),
            { status: 429, headers: jsonHeaders },
          );
        }
        const objectKey = `${folder}/${crypto.randomUUID()}.${ext}`;
        await uploadToNeonStorage(env, objectKey, bytes, contentType);
        // The owner is recorded so the file follows its device (and account).
        await neonSql(
          env.DATABASE_URL,
          `INSERT INTO aac_media_assets (object_key, mime_type, byte_size, owner_id, account_id)
           VALUES ($1, $2, $3, $4::text, (SELECT account_id FROM aac_users WHERE id = $4::text))
           ON CONFLICT (object_key) DO NOTHING;`,
          [objectKey, contentType, bytes.byteLength, uploader],
        );
        return new Response(
          JSON.stringify({ url: `/api/media/${objectKey}`, object_key: objectKey }),
          { status: 200, headers: jsonHeaders },
        );
      } catch (err) {
        return serverError(url.pathname, err, jsonHeaders, 500);
      }
    }

    if (url.pathname.startsWith('/api/media/') && request.method === 'GET') {
      try {
        const objectKey = url.pathname.slice('/api/media/'.length);
        if (!/^(images|audio)\/[A-Za-z0-9_-]+\.[A-Za-z0-9]+$/.test(objectKey)) {
          return new Response('Not Found', { status: 404 });
        }
        const endpoint = env.NEON_S3_ENDPOINT.replace(/\/+$/, '');
        const bucket = env.NEON_S3_BUCKET || 'aac-media';
        const upstream = await fetch(`${endpoint}/${bucket}/${objectKey}`);
        if (!upstream.ok) {
          return new Response('Not Found', { status: upstream.status });
        }
        const respHeaders = new Headers();
        // Files stored before types were checked may claim to be a web page:
        // those are only offered as a download, never shown.
        const stored = (upstream.headers.get('Content-Type') || '').split(';')[0].trim().toLowerCase();
        const safe = Object.hasOwn(MEDIA_TYPES.images, stored) || Object.hasOwn(MEDIA_TYPES.audio, stored);
        respHeaders.set('Content-Type', safe ? stored : 'application/octet-stream');
        if (!safe) respHeaders.set('Content-Disposition', 'attachment');
        respHeaders.set('X-Content-Type-Options', 'nosniff');
        respHeaders.set('Content-Security-Policy', "default-src 'none'; sandbox");
        respHeaders.set('Cache-Control', 'public, max-age=31536000, immutable');
        respHeaders.set('Access-Control-Allow-Origin', '*');
        return new Response(upstream.body, { status: 200, headers: respHeaders });
      } catch (err) {
        console.error('media', String(err));
        return new Response('Media is not available.', { status: 500 });
      }
    }

    // Assigns the next sequential display ID (UA0001, UA0002, ...).
    if (url.pathname === '/api/user/new' && request.method === 'POST') {
      if (!env.DATABASE_URL) {
        return new Response(
          JSON.stringify({ error: 'DATABASE_URL not configured' }),
          { status: 500, headers: jsonHeaders },
        );
      }
      try {
        // A browser with an old random ID sends it as legacy_id and gets
        // back its UA number (its data moves to that number the first time).
        let legacyId = '';
        let clientDeviceId = String(request.headers.get('X-AAC-Install-Id') || '').trim().toLowerCase();
        try {
          const body = await request.json();
          legacyId = String(body?.legacy_id || '').trim().slice(0, 128);
          if (!clientDeviceId && body?.client_device_id) {
            clientDeviceId = String(body.client_device_id).trim().toLowerCase();
          }
        } catch (_) {
          // No body: a brand-new browser.
        }
        if (isLegacyUserId(legacyId)) {
          const id = await migrateLegacyOwner(env, legacyId);
          return new Response(JSON.stringify({ id }), { status: 200, headers: jsonHeaders });
        }

        await ensureUsersSchema(env);
        await ensureConversionSchema(env, neonSql);
        // Idempotent device registration: when the client provides an install /
        // client device ID, reuse the same `aac_users` row on retries, repeated
        // opens, or parallel requests instead of creating duplicate rows.
        const clientHash = /^[a-f0-9]{16,128}$/.test(clientDeviceId)
          ? await sha256Hex(TEXT_ENCODER.encode(`dev:${clientDeviceId}`))
          : null;
        if (clientHash) {
          const existing = (
            await neonSql(
              env.DATABASE_URL,
              'SELECT id FROM aac_users WHERE client_device_hash = $1 LIMIT 1;',
              [clientHash],
            )
          ).rows?.[0];
          if (existing?.id) {
            return new Response(JSON.stringify({ id: existing.id, reused: true }), { status: 200, headers: jsonHeaders });
          }
        }
        // Rate-limit anonymous device ID creation per IP (15/hour) to stop
        // rapid browser/bot bursts from flooding `aac_users` with empty rows.
        const now = Date.now();
        // The installation that asked for the ID owns it straight away, so it
        // does not have to claim it (claims are limited per network).
        const headerInstall = String(request.headers.get('X-AAC-Install-Id') || '').trim().toLowerCase();
        const bindInstallation = async (ownerId) => {
          if (!INSTALL_RE.test(headerInstall)) return;
          await neonSql(
            env.DATABASE_URL,
            `INSERT INTO aac_installations (install_hash, owner_id, first_seen_at, last_seen_at)
             VALUES ($1, $2, $3, $3) ON CONFLICT (install_hash) DO NOTHING;`,
            [await sha256Hex(TEXT_ENCODER.encode(headerInstall)), ownerId, now],
          );
        };
        const ipHash = await sha256Hex(TEXT_ENCODER.encode(`newuser:${request.headers.get('CF-Connecting-IP') || 'unknown'}`));
        const recent = await neonSql(
          env.DATABASE_URL,
          'SELECT count(*) AS n FROM aac_claim_attempts WHERE ip_hash = $1 AND at > $2;',
          [ipHash, now - 60 * 60 * 1000],
        );
        if (Number((recent.rows || [])[0]?.n ?? 0) >= 15) {
          return new Response(
            JSON.stringify({ error: 'Too many new device requests from this network. Try again later.' }),
            { status: 429, headers: jsonHeaders },
          );
        }
        await neonSql(env.DATABASE_URL, 'INSERT INTO aac_claim_attempts (ip_hash, at) VALUES ($1, $2);', [ipHash, now]);
        const res = await neonSql(env.DATABASE_URL, "SELECT nextval('aac_user_seq') AS n;");
        const n = Number((res.rows || [])[0]?.n ?? 0);
        const id = formatUserId(n);
        if (clientHash) {
          const ins = await neonSql(
            env.DATABASE_URL,
            `INSERT INTO aac_users (id, seq, created_at, client_device_hash)
             VALUES ($1, $2, $3, $4)
             ON CONFLICT (client_device_hash) WHERE client_device_hash IS NOT NULL DO NOTHING
             RETURNING id;`,
            [id, n, now, clientHash],
          );
          const createdId = (ins.rows || [])[0]?.id;
          if (!createdId) {
            // Lost a race with a parallel request from the same device: return its row.
            const raced = (
              await neonSql(env.DATABASE_URL, 'SELECT id FROM aac_users WHERE client_device_hash = $1 LIMIT 1;', [clientHash])
            ).rows?.[0];
            if (raced?.id) {
              return new Response(JSON.stringify({ id: raced.id, reused: true }), { status: 200, headers: jsonHeaders });
            }
          }
          await bindInstallation(createdId || id);
          return new Response(JSON.stringify({ id: createdId || id }), { status: 201, headers: jsonHeaders });
        }
        await neonSql(
          env.DATABASE_URL,
          'INSERT INTO aac_users (id, seq, created_at) VALUES ($1, $2, $3);',
          [id, n, now],
        );
        return new Response(JSON.stringify({ id }), { status: 201, headers: jsonHeaders });
      } catch (err) {
        return serverError(url.pathname, err, jsonHeaders, 500);
      }
    }

    if (url.pathname === '/api/library') {
      if (!env.DATABASE_URL) {
        return new Response(
          JSON.stringify({ error: 'DATABASE_URL not configured' }),
          { status: 500, headers: jsonHeaders },
        );
      }
      const userId = await resolveUserIdAsync(request, env);
      if (request.method === 'POST') {
        const denied = await requireInstallation(request, env, userId, jsonHeaders);
        if (denied) return denied;
      }
      if (request.method === 'GET') {
        try {
          const res = await neonSql(
            env.DATABASE_URL,
            `SELECT id, owner_id, label_am, label_en, image_path, audio_am_path,
                    intention, category_slug, communicator_category, created_at
             FROM aac_shared_library
             ORDER BY created_at DESC
             LIMIT 200;`,
          );
          const items = (res.rows || []).map(libraryRowToJson);
          return new Response(JSON.stringify({ items }), {
            status: 200,
            headers: jsonHeaders,
          });
        } catch (err) {
          return serverError(url.pathname, err, jsonHeaders, 500);
        }
      }
      if (request.method === 'POST') {
        try {
          const body = await request.json();
          const labelAm = String(body?.label_am || '').trim();
          if (!labelAm) {
            return new Response(
              JSON.stringify({ error: 'label_am is required' }),
              { status: 400, headers: jsonHeaders },
            );
          }
          const imagePath = ownMediaPath(body?.image_path, url);
          const audioPath = ownMediaPath(body?.audio_am_path, url);
          if (labelAm.length > 200 || String(body?.label_en || '').length > 200) {
            return new Response(JSON.stringify({ error: 'The text is too long.' }), { status: 400, headers: jsonHeaders });
          }
          if (!isShareableMedia(imagePath, 'image') || !isShareableMedia(audioPath, 'audio')) {
            return new Response(
              JSON.stringify({ error: 'This picture or sound cannot be shared.' }),
              { status: 400, headers: jsonHeaders },
            );
          }
          const madeAt = Number(body?.created_at);
          const res = await neonSql(
            env.DATABASE_URL,
            `INSERT INTO aac_shared_library
               (owner_id, label_am, label_en, image_path, audio_am_path,
                intention, category_slug, communicator_category, created_at)
             VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9)
             RETURNING id, owner_id, label_am, label_en, image_path, audio_am_path,
                       intention, category_slug, communicator_category, created_at;`,
            [
              userId,
              labelAm,
              body?.label_en ? String(body.label_en).trim() : null,
              imagePath,
              audioPath,
              body?.intention ? String(body.intention) : null,
              body?.category_slug ? String(body.category_slug) : null,
              body?.communicator_category ? String(body.communicator_category) : null,
              Number.isSafeInteger(madeAt) && madeAt > 0 && madeAt <= Date.now() ? madeAt : Date.now(),
            ],
          );
          const row = (res.rows || [])[0];
          return new Response(JSON.stringify({ item: row ? libraryRowToJson(row) : null }), {
            status: 201,
            headers: jsonHeaders,
          });
        } catch (err) {
          return serverError(url.pathname, err, jsonHeaders, 400);
        }
      }
      return new Response('Method Not Allowed', { status: 405 });
    }

    // Lightweight privacy-safe product event logging (no spoken text stored).
    if (url.pathname === '/api/events' && request.method === 'POST') {
      if (!env.DATABASE_URL) {
        return new Response(JSON.stringify({ error: 'DATABASE_URL not configured' }), { status: 500, headers: jsonHeaders });
      }
      const allowed = new Set(['app_open', 'tile_tap', 'sentence_spoken', 'word_added', 'signup_completed']);
      const userId = await resolveUserIdAsync(request, env);
      const denied = await requireInstallation(request, env, userId, jsonHeaders);
      if (denied) return denied;
      try {
        const body = await request.json();
        const name = String(body?.event_name || '').trim();
        if (!allowed.has(name)) {
          return new Response(JSON.stringify({ error: 'Unknown event_name' }), { status: 400, headers: jsonHeaders });
        }
        const now = Date.now();
        const meta = body?.meta && typeof body.meta === 'object' ? JSON.stringify(body.meta) : '{}';
        await ensureUsersSchema(env);
        await neonSql(
          env.DATABASE_URL,
          `INSERT INTO aac_events (device_id, account_id, event_name, created_at, meta)
           SELECT $1::text, u.account_id, $2::text, $3::bigint, $4::jsonb
           FROM aac_users u WHERE u.id = $1::text;`,
          [userId, name, now, meta],
        );
        if (name !== 'app_open') {
          await neonSql(env.DATABASE_URL, 'UPDATE aac_users SET last_seen_at = $2 WHERE id = $1;', [userId, now]);
        }
        return new Response(JSON.stringify({ ok: true }), { status: 201, headers: jsonHeaders });
      } catch (err) {
        return serverError(url.pathname, err, jsonHeaders, 400);
      }
    }

    if (url.pathname === '/api/sync/ops' && request.method === 'POST') {
      if (!env.DATABASE_URL) {
        return new Response(
          JSON.stringify({ error: 'DATABASE_URL not configured' }),
          { status: 500, headers: jsonHeaders },
        );
      }
      try {
        const userId = await resolveUserIdAsync(request, env);
        const denied = await requireInstallation(request, env, userId, jsonHeaders);
        if (denied) return denied;
        const body = await request.json();
        const ops = Array.isArray(body?.ops) ? body.ops : [];
        let hasMeaningfulOp = false;
        // In order, stopping at the first failure: the app then sends the rest
        // again without repeating what is already saved.
        for (let i = 0; i < ops.length; i++) {
          const op = ops[i];
          if (!op || typeof op !== 'object') continue;
          if (op.type && op.type !== 'upsert_setting') hasMeaningfulOp = true;
          try {
            await applySyncOp(env, op, userId);
          } catch (err) {
            console.error('sync op', op.type, String(err));
            return new Response(
              JSON.stringify({ error: 'Some changes could not be saved.', applied: i, failed_at: i }),
              { status: 500, headers: jsonHeaders },
            );
          }
        }
        // Record a real activity day when a signed-up non-admin account syncs
        // actual content edits (not startup `ops: []` pings or settings alone).
        if (hasMeaningfulOp) {
          try {
            const now = Date.now();
            await neonSql(
              env.DATABASE_URL,
              `WITH linked AS (
                 SELECT a.id FROM aac_users u
                 JOIN aac_accounts a ON a.id = u.account_id
                 WHERE u.id = $1::text AND a.role <> 'admin' AND a.must_confirm = false
               ),
               seen AS (UPDATE aac_accounts SET last_seen_at = $2::bigint WHERE id IN (SELECT id FROM linked))
               INSERT INTO aac_activity_days (account_id, day)
               SELECT id, $3::int FROM linked ON CONFLICT DO NOTHING;`,
              [userId, now, dayIndex(now)],
            );
          } catch (_) {
            // Never fail a sync over activity tracking.
          }
        }
        return new Response(
          JSON.stringify({ ok: true, applied: ops.length }),
          { status: 200, headers: jsonHeaders },
        );
      } catch (err) {
        return serverError(url.pathname, err, jsonHeaders, 400);
      }
    }

    if (url.pathname === '/api/admin/devices/prune-empty' && request.method === 'POST') {
      if (!env.DATABASE_URL) {
        return new Response(JSON.stringify({ error: 'DATABASE_URL not configured' }), { status: 500, headers: jsonHeaders });
      }
      // Require an active admin session.
      const authRes = await handleAuthRoutes(
        new Request(new URL('/api/auth/me', url), { headers: request.headers }),
        env,
        new URL('/api/auth/me', url),
        jsonHeaders,
        neonSql,
      );
      const authBody = authRes && authRes.ok ? await authRes.json().catch(() => null) : null;
      if (authBody?.account?.role !== 'admin') {
        return new Response(JSON.stringify({ error: 'Admin access required.' }), { status: 403, headers: jsonHeaders });
      }
      const cutoff = Date.now() - 30 * 86400000;
      const dryRun = url.searchParams.get('dry_run') === '1';
      const staleCte = `
        SELECT u.id FROM aac_users u
        WHERE u.account_id IS NULL
          AND COALESCE(u.last_seen_at, u.created_at) < $1::bigint
          AND NOT EXISTS (SELECT 1 FROM aac_custom_items x WHERE x.owner_id = u.id)
          AND NOT EXISTS (SELECT 1 FROM aac_folders x WHERE x.owner_id = u.id)
          AND NOT EXISTS (SELECT 1 FROM aac_categories x WHERE x.owner_id = u.id)
          AND NOT EXISTS (SELECT 1 FROM aac_favorites x WHERE x.owner_id = u.id)
          AND NOT EXISTS (SELECT 1 FROM aac_tile_prefs x WHERE x.owner_id = u.id)
          AND NOT EXISTS (SELECT 1 FROM aac_context_expressions x WHERE x.owner_id = u.id)
          AND NOT EXISTS (SELECT 1 FROM aac_media_assets x WHERE x.owner_id = u.id)
          AND NOT EXISTS (SELECT 1 FROM aac_shared_library x WHERE x.owner_id = u.id)
          AND NOT EXISTS (SELECT 1 FROM aac_feedback x WHERE x.owner_id = u.id)`;
      if (dryRun) {
        const res = await neonSql(env.DATABASE_URL, `SELECT id FROM (${staleCte}) s ORDER BY id;`, [cutoff]);
        return new Response(JSON.stringify({ dry_run: true, count: (res.rows || []).length, ids: (res.rows || []).map((r) => r.id) }), { status: 200, headers: jsonHeaders });
      }
      const del = await neonSql(
        env.DATABASE_URL,
        `WITH stale AS (${staleCte}),
         di AS (DELETE FROM aac_installations i WHERE i.owner_id IN (SELECT id FROM stale)
                  AND NOT EXISTS (SELECT 1 FROM aac_account_devices d WHERE d.install_hash = i.install_hash) RETURNING 1),
         ds AS (DELETE FROM aac_settings WHERE owner_id IN (SELECT id FROM stale) RETURNING 1)
         DELETE FROM aac_users u WHERE u.id IN (SELECT id FROM stale)
           AND NOT EXISTS (SELECT 1 FROM aac_installations i WHERE i.owner_id = u.id)
         RETURNING u.id;`,
        [cutoff],
      );
      return new Response(JSON.stringify({ pruned: (del.rows || []).length, ids: (del.rows || []).map((r) => r.id) }), { status: 200, headers: jsonHeaders });
    }

    const legacyResponse = await handleLegacyRoutes(request, env, url, jsonHeaders, neonSql);
    if (legacyResponse) return legacyResponse;

    const authResponse = await handleAuthRoutes(request, env, url, jsonHeaders, neonSql, ctx);
    if (authResponse) return authResponse;

    if (url.pathname === '/api/web-state') {
      if (!env.DATABASE_URL) {
        return new Response(
          JSON.stringify({ error: 'DATABASE_URL not configured' }),
          { status: 500, headers: jsonHeaders },
        );
      }
      const userId = await resolveUserIdAsync(request, env);
      {
        const denied = await requireInstallation(request, env, userId, jsonHeaders);
        if (denied) return denied;
      }
      if (request.method === 'GET') {
        try {
          const state = await handleGetWebState(env, userId);
          return new Response(JSON.stringify(state), {
            status: 200,
            headers: jsonHeaders,
          });
        } catch (err) {
          return serverError(url.pathname, err, jsonHeaders, 500);
        }
      }
      if (request.method === 'PUT') {
        try {
          const body = await request.text();
          JSON.parse(body);
          await neonSql(
            env.DATABASE_URL,
            `INSERT INTO aac_web_state (id, state, updated_at)
             VALUES ($2, $1::jsonb, now())
             ON CONFLICT (id) DO UPDATE
             SET state = EXCLUDED.state, updated_at = now();`,
            [body, userId],
          );
          return new Response(JSON.stringify({ ok: true }), {
            status: 200,
            headers: jsonHeaders,
          });
        } catch (err) {
          return serverError(url.pathname, err, jsonHeaders, 400);
        }
      }
      return new Response('Method Not Allowed', { status: 405 });
    }

    const resp = await env.ASSETS.fetch(request);
    // Cloudflare SPA fallback serves index.html (200 OK) for missing assets.
    // Return a real 404 for missing static files under /assets/ so Flutter web
    // never mistakes index.html for a bundled MP3 and skips the cloud voice pack.
    if (
      url.pathname.startsWith('/assets/') &&
      (resp.headers.get('Content-Type') || '').toLowerCase().includes('text/html')
    ) {
      return new Response('Not Found', {
        status: 404,
        headers: { 'Cache-Control': 'no-store' },
      });
    }
    if (
      url.pathname === '/' ||
      url.pathname === '/index.html' ||
      url.pathname === '/main.dart.js' ||
      url.pathname === '/flutter_bootstrap.js' ||
      url.pathname === '/flutter_service_worker.js'
    ) {
      const nextHeaders = new Headers(resp.headers);
      nextHeaders.set('Cache-Control', 'no-cache, must-revalidate');
      return new Response(resp.body, {
        status: resp.status,
        statusText: resp.statusText,
        headers: nextHeaders,
      });
    }
    return resp;
  },
};
