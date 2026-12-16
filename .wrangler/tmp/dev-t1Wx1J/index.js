var __defProp = Object.defineProperty;
var __name = (target, value) => __defProp(target, "name", { value, configurable: true });

// worker/index.js
var TEXT_ENCODER = new TextEncoder();
function toHex(buffer) {
  return Array.from(new Uint8Array(buffer)).map((b) => b.toString(16).padStart(2, "0")).join("");
}
__name(toHex, "toHex");
async function sha256Hex(bytes) {
  const digest = await crypto.subtle.digest("SHA-256", bytes);
  return toHex(digest);
}
__name(sha256Hex, "sha256Hex");
async function hmacSha256(keyBytes, message) {
  const key = await crypto.subtle.importKey(
    "raw",
    keyBytes,
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"]
  );
  const sig = await crypto.subtle.sign("HMAC", key, TEXT_ENCODER.encode(message));
  return new Uint8Array(sig);
}
__name(hmacSha256, "hmacSha256");
async function getSigV4SigningKey(secretKey, dateStamp, region, service) {
  const kDate = await hmacSha256(TEXT_ENCODER.encode("AWS4" + secretKey), dateStamp);
  const kRegion = await hmacSha256(kDate, region);
  const kService = await hmacSha256(kRegion, service);
  return hmacSha256(kService, "aws4_request");
}
__name(getSigV4SigningKey, "getSigV4SigningKey");
function extFromMime(mimeType, folder) {
  const lower = (mimeType || "").toLowerCase().split(";")[0].trim();
  const map = {
    "image/png": "png",
    "image/jpeg": "jpg",
    "image/jpg": "jpg",
    "image/webp": "webp",
    "image/gif": "gif",
    "audio/mpeg": "mp3",
    "audio/mp3": "mp3",
    "audio/mp4": "m4a",
    "audio/x-m4a": "m4a",
    "audio/aac": "aac",
    "audio/ogg": "ogg",
    "audio/opus": "opus",
    "audio/webm": "webm",
    "audio/wav": "wav",
    "audio/x-wav": "wav"
  };
  return map[lower] || (folder === "audio" ? "mp3" : "png");
}
__name(extFromMime, "extFromMime");
async function uploadToNeonStorage(env, key, bytes, mimeType) {
  const endpoint = env.NEON_S3_ENDPOINT.replace(/\/+$/, "");
  const region = env.NEON_S3_REGION || "us-east-2";
  const bucket = env.NEON_S3_BUCKET || "aac-media";
  const accessKey = env.NEON_S3_ACCESS_KEY_ID;
  const secretKey = env.NEON_S3_SECRET_ACCESS_KEY;
  const targetUrl = new URL(`${endpoint}/${bucket}/${key}`);
  const now = /* @__PURE__ */ new Date();
  const amzDate = now.toISOString().replace(/[:-]|\.\d{3}/g, "");
  const dateStamp = amzDate.slice(0, 8);
  const payloadHash = await sha256Hex(bytes);
  const cacheControl = "public, max-age=31536000, immutable";
  const canonicalHeaders = `cache-control:${cacheControl}
content-type:${mimeType}
host:${targetUrl.host}
x-amz-content-sha256:${payloadHash}
x-amz-date:${amzDate}
`;
  const signedHeaders = "cache-control;content-type;host;x-amz-content-sha256;x-amz-date";
  const canonicalRequest = [
    "PUT",
    targetUrl.pathname,
    "",
    canonicalHeaders,
    signedHeaders,
    payloadHash
  ].join("\n");
  const requestHash = await sha256Hex(TEXT_ENCODER.encode(canonicalRequest));
  const credentialScope = `${dateStamp}/${region}/s3/aws4_request`;
  const stringToSign = [
    "AWS4-HMAC-SHA256",
    amzDate,
    credentialScope,
    requestHash
  ].join("\n");
  const signingKey = await getSigV4SigningKey(secretKey, dateStamp, region, "s3");
  const signature = toHex(await hmacSha256(signingKey, stringToSign));
  const authorization = `AWS4-HMAC-SHA256 Credential=${accessKey}/${credentialScope}, SignedHeaders=${signedHeaders}, Signature=${signature}`;
  const resp = await fetch(targetUrl.toString(), {
    method: "PUT",
    headers: {
      "Cache-Control": cacheControl,
      "Content-Type": mimeType,
      "x-amz-content-sha256": payloadHash,
      "x-amz-date": amzDate,
      Authorization: authorization
    },
    body: bytes
  });
  if (!resp.ok) {
    const errText = await resp.text();
    throw new Error(`Neon S3 PUT ${resp.status}: ${errText}`);
  }
}
__name(uploadToNeonStorage, "uploadToNeonStorage");
async function neonSql(connectionString, query, params = []) {
  const host = new URL(connectionString).hostname;
  const resp = await fetch(`https://${host}/sql`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      "Neon-Connection-String": connectionString
    },
    body: JSON.stringify({ query, params })
  });
  if (!resp.ok) {
    const errText = await resp.text();
    throw new Error(`Neon SQL ${resp.status}: ${errText}`);
  }
  return resp.json();
}
__name(neonSql, "neonSql");
function libraryRowToJson(row) {
  return {
    ...row,
    id: row.id == null ? 0 : Number(row.id),
    created_at: row.created_at == null ? 0 : Number(row.created_at)
  };
}
__name(libraryRowToJson, "libraryRowToJson");
function resolveUserId(request) {
  const fromHeader = (request.headers.get("X-AAC-User-Id") || "").trim();
  if (fromHeader) return fromHeader.slice(0, 128);
  const url = new URL(request.url);
  const fromQuery = (url.searchParams.get("userId") || "").trim();
  if (fromQuery) return fromQuery.slice(0, 128);
  return "anonymous";
}
__name(resolveUserId, "resolveUserId");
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
    overridesRes
  ] = await Promise.all([
    neonSql(env.DATABASE_URL, "SELECT payload FROM aac_categories WHERE owner_id = $1 ORDER BY id ASC;", [userId]),
    neonSql(env.DATABASE_URL, "SELECT payload FROM aac_custom_items WHERE owner_id = $1 ORDER BY id ASC;", [userId]),
    neonSql(
      env.DATABASE_URL,
      "SELECT intention, category_id, sort_order, is_visible FROM aac_intention_categories WHERE owner_id = $1 ORDER BY intention, sort_order;",
      [userId]
    ),
    neonSql(env.DATABASE_URL, "SELECT tile_key, category_id FROM aac_item_categories WHERE owner_id = $1;", [userId]),
    neonSql(env.DATABASE_URL, "SELECT payload FROM aac_context_expressions WHERE owner_id = $1;", [userId]),
    neonSql(
      env.DATABASE_URL,
      "SELECT tile_key, sort_order, created_at, default_intention FROM aac_favorites WHERE owner_id = $1 ORDER BY sort_order ASC;",
      [userId]
    ),
    neonSql(env.DATABASE_URL, "SELECT payload FROM aac_folders WHERE owner_id = $1 ORDER BY id ASC;", [userId]),
    neonSql(
      env.DATABASE_URL,
      "SELECT folder_id, tile_key, sort_order, added_at FROM aac_folder_items WHERE owner_id = $1 ORDER BY folder_id, sort_order;",
      [userId]
    ),
    neonSql(env.DATABASE_URL, "SELECT payload FROM aac_tile_prefs WHERE owner_id = $1;", [userId]),
    neonSql(env.DATABASE_URL, "SELECT key, value FROM aac_settings WHERE owner_id = $1;", [userId]),
    neonSql(env.DATABASE_URL, "SELECT tile_key, payload FROM aac_tile_overrides WHERE owner_id = $1;", [userId])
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
      is_visible: Number(r.is_visible)
    })),
    item_categories: (itemCatsRes.rows || []).map((r) => ({
      tile_key: r.tile_key,
      category_id: Number(r.category_id),
      sort_order: 0
    })),
    item_context_expressions: (ctxExprsRes.rows || []).map((r) => r.payload),
    favorites: (favsRes.rows || []).map((r) => ({
      tile_key: r.tile_key,
      sort_order: Number(r.sort_order),
      created_at: Number(r.created_at),
      ...r.default_intention ? { default_intention: r.default_intention } : {}
    })),
    folders: (foldersRes.rows || []).map((r) => r.payload),
    folder_items: (folderItemsRes.rows || []).map((r) => ({
      folder_id: Number(r.folder_id),
      tile_key: r.tile_key,
      sort_order: Number(r.sort_order),
      added_at: Number(r.added_at)
    })),
    communicator_tile_prefs: (prefsRes.rows || []).map((r) => r.payload),
    settings
  };
}
__name(handleGetWebState, "handleGetWebState");
async function applySyncOp(env, op, userId) {
  switch (op.type) {
    case "upsert_custom_item": {
      const item = op.item;
      if (!item || item.id == null) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_custom_items (owner_id, id, payload, updated_at)
         VALUES ($1, $2, $3::jsonb, now())
         ON CONFLICT (owner_id, id) DO UPDATE SET payload = EXCLUDED.payload, updated_at = now();`,
        [userId, Number(item.id), JSON.stringify(item)]
      );
      return;
    }
    case "delete_custom_item": {
      const id = Number(op.id);
      const tileKey = `custom:${id}`;
      await Promise.all([
        neonSql(env.DATABASE_URL, "DELETE FROM aac_custom_items WHERE owner_id = $1 AND id = $2;", [userId, id]),
        neonSql(env.DATABASE_URL, "DELETE FROM aac_favorites WHERE owner_id = $1 AND tile_key = $2;", [userId, tileKey]),
        neonSql(env.DATABASE_URL, "DELETE FROM aac_tile_prefs WHERE owner_id = $1 AND tile_key = $2;", [userId, tileKey]),
        neonSql(env.DATABASE_URL, "DELETE FROM aac_item_categories WHERE owner_id = $1 AND tile_key = $2;", [userId, tileKey]),
        neonSql(env.DATABASE_URL, "DELETE FROM aac_folder_items WHERE owner_id = $1 AND tile_key = $2;", [userId, tileKey]),
        neonSql(env.DATABASE_URL, "DELETE FROM aac_context_expressions WHERE owner_id = $1 AND tile_key = $2;", [userId, tileKey])
      ]);
      return;
    }
    case "upsert_category": {
      const cat = op.category;
      if (!cat || cat.id == null) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_categories (owner_id, id, payload, updated_at)
         VALUES ($1, $2, $3::jsonb, now())
         ON CONFLICT (owner_id, id) DO UPDATE SET payload = EXCLUDED.payload, updated_at = now();`,
        [userId, Number(cat.id), JSON.stringify(cat)]
      );
      return;
    }
    case "upsert_intention_category": {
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
          Number(op.is_visible ?? 1)
        ]
      );
      return;
    }
    case "delete_intention_category": {
      await neonSql(
        env.DATABASE_URL,
        "DELETE FROM aac_intention_categories WHERE owner_id = $1 AND intention = $2 AND category_id = $3;",
        [userId, String(op.intention), Number(op.category_id)]
      );
      return;
    }
    case "set_item_categories": {
      const tileKey = String(op.tile_key);
      const ids = Array.isArray(op.category_ids) ? op.category_ids : [];
      await neonSql(
        env.DATABASE_URL,
        "DELETE FROM aac_item_categories WHERE owner_id = $1 AND tile_key = $2;",
        [userId, tileKey]
      );
      for (const cid of ids) {
        await neonSql(
          env.DATABASE_URL,
          `INSERT INTO aac_item_categories (owner_id, tile_key, category_id)
           VALUES ($1, $2, $3) ON CONFLICT DO NOTHING;`,
          [userId, tileKey, Number(cid)]
        );
      }
      return;
    }
    case "upsert_context_expression": {
      const expr = op.expression;
      if (!expr || !expr.tile_key || !expr.intention) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_context_expressions (owner_id, tile_key, intention, payload, updated_at)
         VALUES ($1, $2, $3, $4::jsonb, now())
         ON CONFLICT (owner_id, tile_key, intention) DO UPDATE
         SET payload = EXCLUDED.payload, updated_at = now();`,
        [userId, String(expr.tile_key), String(expr.intention), JSON.stringify(expr)]
      );
      return;
    }
    case "delete_context_expression": {
      await neonSql(
        env.DATABASE_URL,
        "DELETE FROM aac_context_expressions WHERE owner_id = $1 AND tile_key = $2 AND intention = $3;",
        [userId, String(op.tile_key), String(op.intention)]
      );
      return;
    }
    case "upsert_favorite": {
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
          fav.default_intention ?? null
        ]
      );
      return;
    }
    case "delete_favorite": {
      await neonSql(
        env.DATABASE_URL,
        "DELETE FROM aac_favorites WHERE owner_id = $1 AND tile_key = $2;",
        [userId, String(op.tile_key)]
      );
      return;
    }
    case "set_favorite_order": {
      const keys = Array.isArray(op.ordered_keys) ? op.ordered_keys : [];
      for (let i = 0; i < keys.length; i++) {
        await neonSql(
          env.DATABASE_URL,
          "UPDATE aac_favorites SET sort_order = $3 WHERE owner_id = $1 AND tile_key = $2;",
          [userId, String(keys[i]), i]
        );
      }
      return;
    }
    case "upsert_folder": {
      const folder = op.folder;
      if (!folder || folder.id == null) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_folders (owner_id, id, payload, updated_at)
         VALUES ($1, $2, $3::jsonb, now())
         ON CONFLICT (owner_id, id) DO UPDATE SET payload = EXCLUDED.payload, updated_at = now();`,
        [userId, Number(folder.id), JSON.stringify(folder)]
      );
      return;
    }
    case "delete_folder": {
      const id = Number(op.id);
      await Promise.all([
        neonSql(env.DATABASE_URL, "DELETE FROM aac_folders WHERE owner_id = $1 AND id = $2;", [userId, id]),
        neonSql(env.DATABASE_URL, "DELETE FROM aac_folder_items WHERE owner_id = $1 AND folder_id = $2;", [userId, id])
      ]);
      return;
    }
    case "add_folder_item": {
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
          Number(item.added_at ?? 0)
        ]
      );
      return;
    }
    case "remove_folder_item": {
      await neonSql(
        env.DATABASE_URL,
        "DELETE FROM aac_folder_items WHERE owner_id = $1 AND folder_id = $2 AND tile_key = $3;",
        [userId, Number(op.folder_id), String(op.tile_key)]
      );
      return;
    }
    case "upsert_tile_pref": {
      const pref = op.pref;
      if (!pref || !pref.tile_key) return;
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_tile_prefs (owner_id, tile_key, payload, updated_at)
         VALUES ($1, $2, $3::jsonb, now())
         ON CONFLICT (owner_id, tile_key) DO UPDATE SET payload = EXCLUDED.payload, updated_at = now();`,
        [userId, String(pref.tile_key), JSON.stringify(pref)]
      );
      return;
    }
    case "upsert_setting": {
      const key = String(op.key || "");
      const value = String(op.value ?? "");
      if (!key) return;
      if (key === "communicator_tile_overrides") {
        const parsed = JSON.parse(value || "{}");
        const entries = Object.entries(parsed);
        for (const [tileKey, payload] of entries) {
          await neonSql(
            env.DATABASE_URL,
            `INSERT INTO aac_tile_overrides (owner_id, tile_key, payload, updated_at)
             VALUES ($1, $2, $3::jsonb, now())
             ON CONFLICT (owner_id, tile_key) DO UPDATE SET payload = EXCLUDED.payload, updated_at = now();`,
            [userId, tileKey, JSON.stringify(payload)]
          );
        }
        return;
      }
      await neonSql(
        env.DATABASE_URL,
        `INSERT INTO aac_settings (owner_id, key, value, updated_at)
         VALUES ($1, $2, $3, now())
         ON CONFLICT (owner_id, key) DO UPDATE SET value = EXCLUDED.value, updated_at = now();`,
        [userId, key, value]
      );
      return;
    }
    case "delete_tile_override": {
      await neonSql(
        env.DATABASE_URL,
        "DELETE FROM aac_tile_overrides WHERE owner_id = $1 AND tile_key = $2;",
        [userId, String(op.tile_key)]
      );
      return;
    }
  }
}
__name(applySyncOp, "applySyncOp");
var CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET, POST, PUT, DELETE, OPTIONS",
  "Access-Control-Allow-Headers": "Content-Type, X-AAC-User-Id",
  "Access-Control-Max-Age": "86400"
};
var worker_default = {
  async fetch(request, env) {
    if (request.method === "OPTIONS") {
      return new Response(null, { status: 204, headers: CORS_HEADERS });
    }
    const response = await this.handleRequest(request, env);
    const headers = new Headers(response.headers);
    for (const [k, v] of Object.entries(CORS_HEADERS)) headers.set(k, v);
    return new Response(response.body, { status: response.status, headers });
  },
  async handleRequest(request, env) {
    const url = new URL(request.url);
    const jsonHeaders = {
      "Content-Type": "application/json",
      "Cache-Control": "no-store"
    };
    if (url.pathname === "/api/media" && request.method === "POST") {
      try {
        if (!env.NEON_S3_ENDPOINT || !env.NEON_S3_ACCESS_KEY_ID || !env.NEON_S3_SECRET_ACCESS_KEY) {
          return new Response(
            JSON.stringify({ error: "Object storage credentials not configured" }),
            { status: 500, headers: jsonHeaders }
          );
        }
        const folder = url.searchParams.get("folder") === "audio" ? "audio" : "images";
        const contentType = (request.headers.get("Content-Type") || "").split(";")[0].trim() || (folder === "audio" ? "audio/mpeg" : "image/png");
        const buf = await request.arrayBuffer();
        const bytes = new Uint8Array(buf);
        if (bytes.byteLength === 0 || bytes.byteLength > 10 * 1024 * 1024) {
          return new Response(
            JSON.stringify({ error: "File must be between 1 byte and 10 MB" }),
            { status: 400, headers: jsonHeaders }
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
            [objectKey, contentType, bytes.byteLength]
          );
        }
        return new Response(
          JSON.stringify({ url: `/api/media/${objectKey}`, object_key: objectKey }),
          { status: 200, headers: jsonHeaders }
        );
      } catch (err) {
        return new Response(
          JSON.stringify({ error: String(err) }),
          { status: 500, headers: jsonHeaders }
        );
      }
    }
    if (url.pathname.startsWith("/api/media/") && request.method === "GET") {
      try {
        const objectKey = url.pathname.slice("/api/media/".length);
        if (!objectKey || objectKey.includes("..")) {
          return new Response("Not Found", { status: 404 });
        }
        const endpoint = env.NEON_S3_ENDPOINT.replace(/\/+$/, "");
        const bucket = env.NEON_S3_BUCKET || "aac-media";
        const upstream = await fetch(`${endpoint}/${bucket}/${objectKey}`);
        if (!upstream.ok) {
          return new Response("Not Found", { status: upstream.status });
        }
        const respHeaders = new Headers();
        respHeaders.set(
          "Content-Type",
          upstream.headers.get("Content-Type") || "application/octet-stream"
        );
        respHeaders.set("Cache-Control", "public, max-age=31536000, immutable");
        return new Response(upstream.body, { status: 200, headers: respHeaders });
      } catch (err) {
        return new Response(String(err), { status: 500 });
      }
    }
    if (url.pathname === "/api/user/new" && request.method === "POST") {
      if (!env.DATABASE_URL) {
        return new Response(
          JSON.stringify({ error: "DATABASE_URL not configured" }),
          { status: 500, headers: jsonHeaders }
        );
      }
      try {
        await neonSql(env.DATABASE_URL, "CREATE SEQUENCE IF NOT EXISTS aac_user_seq START 1;");
        await neonSql(
          env.DATABASE_URL,
          `CREATE TABLE IF NOT EXISTS aac_users (
             id TEXT PRIMARY KEY,
             seq BIGINT NOT NULL UNIQUE,
             created_at BIGINT NOT NULL
           );`
        );
        const res = await neonSql(env.DATABASE_URL, "SELECT nextval('aac_user_seq') AS n;");
        const n = Number((res.rows || [])[0]?.n ?? 0);
        const id = `UA${String(n).padStart(4, "0")}`;
        await neonSql(
          env.DATABASE_URL,
          "INSERT INTO aac_users (id, seq, created_at) VALUES ($1, $2, $3);",
          [id, n, Date.now()]
        );
        return new Response(JSON.stringify({ id }), { status: 201, headers: jsonHeaders });
      } catch (err) {
        return new Response(JSON.stringify({ error: String(err) }), {
          status: 500,
          headers: jsonHeaders
        });
      }
    }
    if (url.pathname === "/api/library") {
      if (!env.DATABASE_URL) {
        return new Response(
          JSON.stringify({ error: "DATABASE_URL not configured" }),
          { status: 500, headers: jsonHeaders }
        );
      }
      const userId = resolveUserId(request);
      if (request.method === "GET") {
        try {
          const res = await neonSql(
            env.DATABASE_URL,
            `SELECT id, owner_id, label_am, label_en, image_path, audio_am_path,
                    intention, category_slug, communicator_category, created_at
             FROM aac_shared_library
             ORDER BY created_at DESC
             LIMIT 200;`
          );
          const items = (res.rows || []).map(libraryRowToJson);
          return new Response(JSON.stringify({ items }), {
            status: 200,
            headers: jsonHeaders
          });
        } catch (err) {
          return new Response(
            JSON.stringify({ error: String(err) }),
            { status: 500, headers: jsonHeaders }
          );
        }
      }
      if (request.method === "POST") {
        try {
          const body = await request.json();
          const labelAm = String(body?.label_am || "").trim();
          if (!labelAm) {
            return new Response(
              JSON.stringify({ error: "label_am is required" }),
              { status: 400, headers: jsonHeaders }
            );
          }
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
              body?.image_path ? String(body.image_path) : null,
              body?.audio_am_path ? String(body.audio_am_path) : null,
              body?.intention ? String(body.intention) : null,
              body?.category_slug ? String(body.category_slug) : null,
              body?.communicator_category ? String(body.communicator_category) : null,
              Number(body?.created_at ?? Date.now())
            ]
          );
          const row = (res.rows || [])[0];
          return new Response(JSON.stringify({ item: row ? libraryRowToJson(row) : null }), {
            status: 201,
            headers: jsonHeaders
          });
        } catch (err) {
          return new Response(
            JSON.stringify({ error: String(err) }),
            { status: 400, headers: jsonHeaders }
          );
        }
      }
      return new Response("Method Not Allowed", { status: 405 });
    }
    if (url.pathname === "/api/sync/ops" && request.method === "POST") {
      if (!env.DATABASE_URL) {
        return new Response(
          JSON.stringify({ error: "DATABASE_URL not configured" }),
          { status: 500, headers: jsonHeaders }
        );
      }
      try {
        const userId = resolveUserId(request);
        const body = await request.json();
        const ops = Array.isArray(body?.ops) ? body.ops : [];
        for (const op of ops) {
          if (op && typeof op === "object") {
            await applySyncOp(env, op, userId);
          }
        }
        return new Response(
          JSON.stringify({ ok: true, applied: ops.length }),
          { status: 200, headers: jsonHeaders }
        );
      } catch (err) {
        return new Response(
          JSON.stringify({ error: String(err) }),
          { status: 400, headers: jsonHeaders }
        );
      }
    }
    if (url.pathname === "/api/web-state") {
      if (!env.DATABASE_URL) {
        return new Response(
          JSON.stringify({ error: "DATABASE_URL not configured" }),
          { status: 500, headers: jsonHeaders }
        );
      }
      const userId = resolveUserId(request);
      if (request.method === "GET") {
        try {
          const state = await handleGetWebState(env, userId);
          return new Response(JSON.stringify(state), {
            status: 200,
            headers: jsonHeaders
          });
        } catch (err) {
          return new Response(
            JSON.stringify({ error: String(err) }),
            { status: 500, headers: jsonHeaders }
          );
        }
      }
      if (request.method === "PUT") {
        try {
          const body = await request.text();
          JSON.parse(body);
          await neonSql(
            env.DATABASE_URL,
            `INSERT INTO aac_web_state (id, state, updated_at)
             VALUES ($2, $1::jsonb, now())
             ON CONFLICT (id) DO UPDATE
             SET state = EXCLUDED.state, updated_at = now();`,
            [body, userId]
          );
          return new Response(JSON.stringify({ ok: true }), {
            status: 200,
            headers: jsonHeaders
          });
        } catch (err) {
          return new Response(
            JSON.stringify({ error: String(err) }),
            { status: 400, headers: jsonHeaders }
          );
        }
      }
      return new Response("Method Not Allowed", { status: 405 });
    }
    const resp = await env.ASSETS.fetch(request);
    if (url.pathname === "/" || url.pathname === "/index.html" || url.pathname === "/main.dart.js" || url.pathname === "/flutter_bootstrap.js" || url.pathname === "/flutter_service_worker.js") {
      const nextHeaders = new Headers(resp.headers);
      nextHeaders.set("Cache-Control", "no-cache, must-revalidate");
      return new Response(resp.body, {
        status: resp.status,
        statusText: resp.statusText,
        headers: nextHeaders
      });
    }
    return resp;
  }
};

// ../../AppData/Local/npm-cache/_npx/32026684e21afda6/node_modules/wrangler/templates/middleware/middleware-ensure-req-body-drained.ts
var drainBody = /* @__PURE__ */ __name(async (request, env, _ctx, middlewareCtx) => {
  try {
    return await middlewareCtx.next(request, env);
  } finally {
    try {
      if (request.body !== null && !request.bodyUsed) {
        const reader = request.body.getReader();
        while (!(await reader.read()).done) {
        }
      }
    } catch (e) {
      console.error("Failed to drain the unused request body.", e);
    }
  }
}, "drainBody");
var middleware_ensure_req_body_drained_default = drainBody;

// ../../AppData/Local/npm-cache/_npx/32026684e21afda6/node_modules/wrangler/templates/middleware/middleware-miniflare3-json-error.ts
function reduceError(e) {
  return {
    name: e?.name,
    message: e?.message ?? String(e),
    stack: e?.stack,
    cause: e?.cause === void 0 ? void 0 : reduceError(e.cause)
  };
}
__name(reduceError, "reduceError");
var jsonError = /* @__PURE__ */ __name(async (request, env, _ctx, middlewareCtx) => {
  try {
    return await middlewareCtx.next(request, env);
  } catch (e) {
    const error = reduceError(e);
    const body = JSON.stringify(error);
    const headers = {
      "Content-Type": "application/json",
      "MF-Experimental-Error-Stack": "true"
    };
    const encoded = encodeURIComponent(body);
    if (encoded.length <= 8192) {
      headers["MF-Experimental-Error-Stack-Payload"] = encoded;
    }
    return new Response(body, { status: 500, headers });
  }
}, "jsonError");
var middleware_miniflare3_json_error_default = jsonError;

// .wrangler/tmp/bundle-QmDQAc/middleware-insertion-facade.js
var __INTERNAL_WRANGLER_MIDDLEWARE__ = [
  middleware_ensure_req_body_drained_default,
  middleware_miniflare3_json_error_default
];
var middleware_insertion_facade_default = worker_default;

// ../../AppData/Local/npm-cache/_npx/32026684e21afda6/node_modules/wrangler/templates/middleware/common.ts
var __facade_middleware__ = [];
function __facade_register__(...args) {
  __facade_middleware__.push(...args.flat());
}
__name(__facade_register__, "__facade_register__");
function __facade_invokeChain__(request, env, ctx, dispatch, middlewareChain) {
  const [head, ...tail] = middlewareChain;
  const middlewareCtx = {
    dispatch,
    next(newRequest, newEnv) {
      return __facade_invokeChain__(newRequest, newEnv, ctx, dispatch, tail);
    }
  };
  return head(request, env, ctx, middlewareCtx);
}
__name(__facade_invokeChain__, "__facade_invokeChain__");
function __facade_invoke__(request, env, ctx, dispatch, finalMiddleware) {
  return __facade_invokeChain__(request, env, ctx, dispatch, [
    ...__facade_middleware__,
    finalMiddleware
  ]);
}
__name(__facade_invoke__, "__facade_invoke__");

// .wrangler/tmp/bundle-QmDQAc/middleware-loader.entry.ts
var __Facade_ScheduledController__ = class ___Facade_ScheduledController__ {
  constructor(scheduledTime, cron, noRetry) {
    this.scheduledTime = scheduledTime;
    this.cron = cron;
    this.#noRetry = noRetry;
  }
  scheduledTime;
  cron;
  static {
    __name(this, "__Facade_ScheduledController__");
  }
  #noRetry;
  noRetry() {
    if (!(this instanceof ___Facade_ScheduledController__)) {
      throw new TypeError("Illegal invocation");
    }
    this.#noRetry();
  }
};
function wrapExportedHandler(worker) {
  if (__INTERNAL_WRANGLER_MIDDLEWARE__ === void 0 || __INTERNAL_WRANGLER_MIDDLEWARE__.length === 0) {
    return worker;
  }
  for (const middleware of __INTERNAL_WRANGLER_MIDDLEWARE__) {
    __facade_register__(middleware);
  }
  const fetchDispatcher = /* @__PURE__ */ __name(function(request, env, ctx) {
    if (worker.fetch === void 0) {
      throw new Error("Handler does not export a fetch() function.");
    }
    return worker.fetch(request, env, ctx);
  }, "fetchDispatcher");
  return {
    ...worker,
    fetch(request, env, ctx) {
      const dispatcher = /* @__PURE__ */ __name(function(type, init) {
        if (type === "scheduled" && worker.scheduled !== void 0) {
          const controller = new __Facade_ScheduledController__(
            Date.now(),
            init.cron ?? "",
            () => {
            }
          );
          return worker.scheduled(controller, env, ctx);
        }
      }, "dispatcher");
      return __facade_invoke__(request, env, ctx, dispatcher, fetchDispatcher);
    }
  };
}
__name(wrapExportedHandler, "wrapExportedHandler");
function wrapWorkerEntrypoint(klass) {
  if (__INTERNAL_WRANGLER_MIDDLEWARE__ === void 0 || __INTERNAL_WRANGLER_MIDDLEWARE__.length === 0) {
    return klass;
  }
  for (const middleware of __INTERNAL_WRANGLER_MIDDLEWARE__) {
    __facade_register__(middleware);
  }
  return class extends klass {
    #fetchDispatcher = /* @__PURE__ */ __name((request, env, ctx) => {
      this.env = env;
      this.ctx = ctx;
      if (super.fetch === void 0) {
        throw new Error("Entrypoint class does not define a fetch() function.");
      }
      return super.fetch(request);
    }, "#fetchDispatcher");
    #dispatcher = /* @__PURE__ */ __name((type, init) => {
      if (type === "scheduled" && super.scheduled !== void 0) {
        const controller = new __Facade_ScheduledController__(
          Date.now(),
          init.cron ?? "",
          () => {
          }
        );
        return super.scheduled(controller);
      }
    }, "#dispatcher");
    fetch(request) {
      return __facade_invoke__(
        request,
        this.env,
        this.ctx,
        this.#dispatcher,
        this.#fetchDispatcher
      );
    }
  };
}
__name(wrapWorkerEntrypoint, "wrapWorkerEntrypoint");
var WRAPPED_ENTRY;
if (typeof middleware_insertion_facade_default === "object") {
  WRAPPED_ENTRY = wrapExportedHandler(middleware_insertion_facade_default);
} else if (typeof middleware_insertion_facade_default === "function") {
  WRAPPED_ENTRY = wrapWorkerEntrypoint(middleware_insertion_facade_default);
}
var middleware_loader_entry_default = WRAPPED_ENTRY;
export {
  __INTERNAL_WRANGLER_MIDDLEWARE__,
  middleware_loader_entry_default as default
};
//# sourceMappingURL=index.js.map
