const TEXT_ENCODER = new TextEncoder();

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

function extFromMime(mimeType, folder) {
  const lower = (mimeType || '').toLowerCase().split(';')[0].trim();
  const map = {
    'image/png': 'png',
    'image/jpeg': 'jpg',
    'image/jpg': 'jpg',
    'image/webp': 'webp',
    'image/gif': 'gif',
    'audio/mpeg': 'mp3',
    'audio/mp3': 'mp3',
    'audio/mp4': 'm4a',
    'audio/x-m4a': 'm4a',
    'audio/aac': 'aac',
    'audio/ogg': 'ogg',
    'audio/opus': 'opus',
    'audio/webm': 'webm',
    'audio/wav': 'wav',
    'audio/x-wav': 'wav',
  };
  return map[lower] || (folder === 'audio' ? 'mp3' : 'png');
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

async function handleGetWebState(env) {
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
    neonSql(env.DATABASE_URL, 'SELECT payload FROM aac_categories ORDER BY id ASC;'),
    neonSql(env.DATABASE_URL, 'SELECT payload FROM aac_custom_items ORDER BY id ASC;'),
    neonSql(
      env.DATABASE_URL,
      'SELECT intention, category_id, sort_order, is_visible FROM aac_intention_categories ORDER BY intention, sort_order;',
    ),
    neonSql(env.DATABASE_URL, 'SELECT tile_key, category_id FROM aac_item_categories;'),
    neonSql(env.DATABASE_URL, 'SELECT payload FROM aac_context_expressions;'),
    neonSql(
      env.DATABASE_URL,
      'SELECT tile_key, sort_order, created_at, default_intention FROM aac_favorites ORDER BY sort_order ASC;',
    ),
    neonSql(env.DATABASE_URL, 'SELECT payload FROM aac_folders ORDER BY id ASC;'),
    neonSql(
      env.DATABASE_URL,
      'SELECT folder_id, tile_key, sort_order, added_at FROM aac_folder_items ORDER BY folder_id, sort_order;',
    ),
    neonSql(env.DATABASE_URL, 'SELECT payload FROM aac_tile_prefs;'),
    neonSql(env.DATABASE_URL, 'SELECT key, value FROM aac_settings;'),
    neonSql(env.DATABASE_URL, 'SELECT tile_key, payload FROM aac_tile_overrides;'),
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

async function applySyncOp(env, op) {
  switch (op.type) {
    case 'upsert_custom_item': {
      const item = op.item;
      if (!item || item.id == null) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_custom_items (id, payload, updated_at)
         VALUES ($1, $2::jsonb, now())
         ON CONFLICT (id) DO UPDATE SET payload = EXCLUDED.payload, updated_at = now();`,
        [Number(item.id), JSON.stringify(item)],
      );
      return;
    }
    case 'delete_custom_item': {
      const id = Number(op.id);
      const tileKey = `custom:${id}`;
      await Promise.all([
        neonSql(env.DATABASE_URL, 'DELETE FROM aac_custom_items WHERE id = $1;', [id]),
        neonSql(env.DATABASE_URL, 'DELETE FROM aac_favorites WHERE tile_key = $1;', [tileKey]),
        neonSql(env.DATABASE_URL, 'DELETE FROM aac_tile_prefs WHERE tile_key = $1;', [tileKey]),
        neonSql(env.DATABASE_URL, 'DELETE FROM aac_item_categories WHERE tile_key = $1;', [tileKey]),
        neonSql(env.DATABASE_URL, 'DELETE FROM aac_folder_items WHERE tile_key = $1;', [tileKey]),
        neonSql(env.DATABASE_URL, 'DELETE FROM aac_context_expressions WHERE tile_key = $1;', [tileKey]),
      ]);
      return;
    }
    case 'upsert_category': {
      const cat = op.category;
      if (!cat || cat.id == null) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_categories (id, payload, updated_at)
         VALUES ($1, $2::jsonb, now())
         ON CONFLICT (id) DO UPDATE SET payload = EXCLUDED.payload, updated_at = now();`,
        [Number(cat.id), JSON.stringify(cat)],
      );
      return;
    }
    case 'upsert_intention_category': {
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_intention_categories (intention, category_id, sort_order, is_visible)
         VALUES ($1, $2, $3, $4)
         ON CONFLICT (intention, category_id) DO UPDATE
         SET sort_order = EXCLUDED.sort_order, is_visible = EXCLUDED.is_visible;`,
        [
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
        'DELETE FROM aac_intention_categories WHERE intention = $1 AND category_id = $2;',
        [String(op.intention), Number(op.category_id)],
      );
      return;
    }
    case 'set_item_categories': {
      const tileKey = String(op.tile_key);
      const ids = Array.isArray(op.category_ids) ? op.category_ids : [];
      await neonSql(
        env.DATABASE_URL,
        'DELETE FROM aac_item_categories WHERE tile_key = $1;',
        [tileKey],
      );
      for (const cid of ids) {
        await neonSql(
          env.DATABASE_URL,
          `INSERT INTO aac_item_categories (tile_key, category_id)
           VALUES ($1, $2) ON CONFLICT DO NOTHING;`,
          [tileKey, Number(cid)],
        );
      }
      return;
    }
    case 'upsert_context_expression': {
      const expr = op.expression;
      if (!expr || !expr.tile_key || !expr.intention) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_context_expressions (tile_key, intention, payload, updated_at)
         VALUES ($1, $2, $3::jsonb, now())
         ON CONFLICT (tile_key, intention) DO UPDATE
         SET payload = EXCLUDED.payload, updated_at = now();`,
        [String(expr.tile_key), String(expr.intention), JSON.stringify(expr)],
      );
      return;
    }
    case 'delete_context_expression': {
      await neonSql(
        env.DATABASE_URL,
        'DELETE FROM aac_context_expressions WHERE tile_key = $1 AND intention = $2;',
        [String(op.tile_key), String(op.intention)],
      );
      return;
    }
    case 'upsert_favorite': {
      const fav = op.favorite;
      if (!fav || !fav.tile_key) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_favorites (tile_key, sort_order, created_at, default_intention)
         VALUES ($1, $2, $3, $4)
         ON CONFLICT (tile_key) DO UPDATE
         SET sort_order = EXCLUDED.sort_order, default_intention = EXCLUDED.default_intention;`,
        [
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
        'DELETE FROM aac_favorites WHERE tile_key = $1;',
        [String(op.tile_key)],
      );
      return;
    }
    case 'set_favorite_order': {
      const keys = Array.isArray(op.ordered_keys) ? op.ordered_keys : [];
      for (let i = 0; i < keys.length; i++) {
        await neonSql(
          env.DATABASE_URL,
          'UPDATE aac_favorites SET sort_order = $2 WHERE tile_key = $1;',
          [String(keys[i]), i],
        );
      }
      return;
    }
    case 'upsert_folder': {
      const folder = op.folder;
      if (!folder || folder.id == null) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_folders (id, payload, updated_at)
         VALUES ($1, $2::jsonb, now())
         ON CONFLICT (id) DO UPDATE SET payload = EXCLUDED.payload, updated_at = now();`,
        [Number(folder.id), JSON.stringify(folder)],
      );
      return;
    }
    case 'delete_folder': {
      const id = Number(op.id);
      await Promise.all([
        neonSql(env.DATABASE_URL, 'DELETE FROM aac_folders WHERE id = $1;', [id]),
        neonSql(env.DATABASE_URL, 'DELETE FROM aac_folder_items WHERE folder_id = $1;', [id]),
      ]);
      return;
    }
    case 'add_folder_item': {
      const item = op.item;
      if (!item || item.folder_id == null || !item.tile_key) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_folder_items (folder_id, tile_key, sort_order, added_at)
         VALUES ($1, $2, $3, $4)
         ON CONFLICT (folder_id, tile_key) DO UPDATE SET sort_order = EXCLUDED.sort_order;`,
        [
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
        'DELETE FROM aac_folder_items WHERE folder_id = $1 AND tile_key = $2;',
        [Number(op.folder_id), String(op.tile_key)],
      );
      return;
    }
    case 'upsert_tile_pref': {
      const pref = op.pref;
      if (!pref || !pref.tile_key) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_tile_prefs (tile_key, payload, updated_at)
         VALUES ($1, $2::jsonb, now())
         ON CONFLICT (tile_key) DO UPDATE SET payload = EXCLUDED.payload, updated_at = now();`,
        [String(pref.tile_key), JSON.stringify(pref)],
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
        for (const [tileKey, payload] of entries) {
          await neonSql(
            env.DATABASE_URL,
            `INSERT INTO aac_tile_overrides (tile_key, payload, updated_at)
             VALUES ($1, $2::jsonb, now())
             ON CONFLICT (tile_key) DO UPDATE SET payload = EXCLUDED.payload, updated_at = now();`,
            [tileKey, JSON.stringify(payload)],
          );
        }
        return;
      }
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_settings (key, value, updated_at)
         VALUES ($1, $2, now())
         ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value, updated_at = now();`,
        [key, value],
      );
      return;
    }
    case 'delete_tile_override': {
      await neonSql(
        env.DATABASE_URL,
        'DELETE FROM aac_tile_overrides WHERE tile_key = $1;',
        [String(op.tile_key)],
      );
      return;
    }
  }
}

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const jsonHeaders = {
      'Content-Type': 'application/json',
      'Cache-Control': 'no-store',
    };

    if (url.pathname === '/api/media' && request.method === 'POST') {
      try {
        if (!env.NEON_S3_ENDPOINT || !env.NEON_S3_ACCESS_KEY_ID || !env.NEON_S3_SECRET_ACCESS_KEY) {
          return new Response(
            JSON.stringify({ error: 'Object storage credentials not configured' }),
            { status: 500, headers: jsonHeaders },
          );
        }
        const folder = url.searchParams.get('folder') === 'audio' ? 'audio' : 'images';
        const contentType =
          (request.headers.get('Content-Type') || '').split(';')[0].trim() ||
          (folder === 'audio' ? 'audio/mpeg' : 'image/png');
        const buf = await request.arrayBuffer();
        const bytes = new Uint8Array(buf);
        if (bytes.byteLength === 0 || bytes.byteLength > 10 * 1024 * 1024) {
          return new Response(
            JSON.stringify({ error: 'File must be between 1 byte and 10 MB' }),
            { status: 400, headers: jsonHeaders },
          );
        }
        const ext = extFromMime(contentType, folder);
        const objectKey = `${folder}/${crypto.randomUUID()}.${ext}`;
        await uploadToNeonStorage(env, objectKey, bytes, contentType);
        if (env.DATABASE_URL) {
          await neonSql(
            env.DATABASE_URL,
            `INSERT INTO aac_media_assets (object_key, mime_type, byte_size)
             VALUES ($1, $2, $3) ON CONFLICT (object_key) DO NOTHING;`,
            [objectKey, contentType, bytes.byteLength],
          );
        }
        return new Response(
          JSON.stringify({ url: `/api/media/${objectKey}`, object_key: objectKey }),
          { status: 200, headers: jsonHeaders },
        );
      } catch (err) {
        return new Response(
          JSON.stringify({ error: String(err) }),
          { status: 500, headers: jsonHeaders },
        );
      }
    }

    if (url.pathname.startsWith('/api/media/') && request.method === 'GET') {
      try {
        const objectKey = url.pathname.slice('/api/media/'.length);
        if (!objectKey || objectKey.includes('..')) {
          return new Response('Not Found', { status: 404 });
        }
        const endpoint = env.NEON_S3_ENDPOINT.replace(/\/+$/, '');
        const bucket = env.NEON_S3_BUCKET || 'aac-media';
        const upstream = await fetch(`${endpoint}/${bucket}/${objectKey}`);
        if (!upstream.ok) {
          return new Response('Not Found', { status: upstream.status });
        }
        const respHeaders = new Headers();
        respHeaders.set(
          'Content-Type',
          upstream.headers.get('Content-Type') || 'application/octet-stream',
        );
        respHeaders.set('Cache-Control', 'public, max-age=31536000, immutable');
        return new Response(upstream.body, { status: 200, headers: respHeaders });
      } catch (err) {
        return new Response(String(err), { status: 500 });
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
        const body = await request.json();
        const ops = Array.isArray(body?.ops) ? body.ops : [];
        for (const op of ops) {
          if (op && typeof op === 'object') {
            await applySyncOp(env, op);
          }
        }
        return new Response(
          JSON.stringify({ ok: true, applied: ops.length }),
          { status: 200, headers: jsonHeaders },
        );
      } catch (err) {
        return new Response(
          JSON.stringify({ error: String(err) }),
          { status: 400, headers: jsonHeaders },
        );
      }
    }

    if (url.pathname === '/api/web-state') {
      if (!env.DATABASE_URL) {
        return new Response(
          JSON.stringify({ error: 'DATABASE_URL not configured' }),
          { status: 500, headers: jsonHeaders },
        );
      }
      if (request.method === 'GET') {
        try {
          const state = await handleGetWebState(env);
          return new Response(JSON.stringify(state), {
            status: 200,
            headers: jsonHeaders,
          });
        } catch (err) {
          return new Response(
            JSON.stringify({ error: String(err) }),
            { status: 500, headers: jsonHeaders },
          );
        }
      }
      if (request.method === 'PUT') {
        try {
          const body = await request.text();
          JSON.parse(body);
          await neonSql(
            env.DATABASE_URL,
            `INSERT INTO aac_web_state (id, state, updated_at)
             VALUES ('default', $1::jsonb, now())
             ON CONFLICT (id) DO UPDATE
             SET state = EXCLUDED.state, updated_at = now();`,
            [body],
          );
          return new Response(JSON.stringify({ ok: true }), {
            status: 200,
            headers: jsonHeaders,
          });
        } catch (err) {
          return new Response(
            JSON.stringify({ error: String(err) }),
            { status: 400, headers: jsonHeaders },
          );
        }
      }
      return new Response('Method Not Allowed', { status: 405 });
    }

    const resp = await env.ASSETS.fetch(request);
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
