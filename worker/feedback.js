// Feedback from app users to the app owner.
//
//   * Anyone who can identify themselves may send feedback: a signed-in account
//     (caregiver, clinic admin, clinic caregiver) or a device the server already
//     recognises (an installation bound to its device ID). Nobody anonymous.
//   * The sender, role and device are read from the server, never from the body.
//   * The owner reads it in the Admin portal -> Feedback, marks it read /
//     resolved, adds a private note, or deletes it.
//
// Routes:   POST /api/auth/feedback                (sender: account or device)
//           GET  /api/admin/feedback               (app Admin only)
//           POST /api/admin/feedback/:id           (app Admin only)

import { runSchema } from './schema.js';
import { proveInstallation } from './conversion.js';

let _ready = false;

export const CATEGORIES = ['suggestion', 'problem', 'question', 'praise'];
export const STATUSES = ['new', 'read', 'resolved'];
export const MIN_LENGTH = 5;
export const MAX_LENGTH = 2000;
export const HOURLY_LIMIT = 5;
const HOUR_MS = 3600000;
const PAGE = 25;

const n = (v) => Number(v ?? 0);
const clean = (v, max) => String(v ?? '').replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/g, ' ').trim().slice(0, max);

export async function ensureFeedbackSchema(env, sql) {
  if (_ready) return;
  const statements = [];
  const run = (text) => statements.push(text);
  run(`CREATE TABLE IF NOT EXISTS aac_feedback (
    id BIGSERIAL PRIMARY KEY,
    sender_key TEXT NOT NULL,
    account_id TEXT NOT NULL DEFAULT '',
    owner_id TEXT NOT NULL DEFAULT '',
    sender_name TEXT NOT NULL DEFAULT '',
    sender_role TEXT NOT NULL DEFAULT '',
    category TEXT NOT NULL,
    rating INT,
    message TEXT NOT NULL,
    app_version TEXT NOT NULL DEFAULT '',
    status TEXT NOT NULL DEFAULT 'new',
    admin_note TEXT NOT NULL DEFAULT '',
    created_at BIGINT NOT NULL,
    updated_at BIGINT NOT NULL,
    handled_by TEXT NOT NULL DEFAULT ''
  );`);
  run('CREATE INDEX IF NOT EXISTS aac_feedback_status_idx ON aac_feedback (status, id DESC);');
  run('CREATE INDEX IF NOT EXISTS aac_feedback_sender_idx ON aac_feedback (sender_key, created_at);');
  await runSchema(env, sql, statements);
  _ready = true;
}

/** Number of feedback messages nobody has opened yet (sidebar badge). */
export async function newFeedbackCount(env, sql) {
  try {
    await ensureFeedbackSchema(env, sql);
    const r = await sql(env.DATABASE_URL, "SELECT count(*) AS n FROM aac_feedback WHERE status = 'new';", []);
    return n((r.rows || [])[0]?.n);
  } catch (_) {
    return 0;
  }
}

function shape(r, maskPhone) {
  return {
    id: n(r.id),
    category: r.category,
    rating: r.rating == null ? null : n(r.rating),
    message: r.message,
    status: r.status,
    admin_note: r.admin_note,
    app_version: r.app_version,
    created_at: n(r.created_at),
    updated_at: n(r.updated_at),
    sender: {
      kind: r.account_id ? 'account' : 'device',
      id: r.account_id || r.owner_id,
      name: r.sender_name,
      role: r.sender_role,
      phone: r.account_id && maskPhone ? maskPhone(r.phone || '') : '',
    },
  };
}

/**
 * Sends one feedback message. `account` is the signed-in account or null. A
 * request without a session falls back to proving the device installation.
 */
export async function handleSendFeedback(request, env, headers, sql, account, core) {
  if (request.method !== 'POST') return core.json({ error: 'not found' }, 404, headers);
  const body = await core.readJson(request);
  if (!body) return core.json({ error: 'invalid JSON' }, 400, headers);

  const category = String(body.category ?? '').toLowerCase();
  if (!CATEGORIES.includes(category)) {
    return core.json({ error: 'Choose what kind of feedback this is.' }, 400, headers);
  }
  const message = clean(body.message, MAX_LENGTH + 1);
  if (message.length < MIN_LENGTH) {
    return core.json({ error: `Please write at least ${MIN_LENGTH} characters.` }, 400, headers);
  }
  if (message.length > MAX_LENGTH) {
    return core.json({ error: `Feedback can be at most ${MAX_LENGTH} characters.` }, 400, headers);
  }
  let rating = null;
  if (body.rating !== undefined && body.rating !== null) {
    rating = Number(body.rating);
    if (!Number.isInteger(rating) || rating < 1 || rating > 5) {
      return core.json({ error: 'Rating must be from 1 to 5 stars.' }, 400, headers);
    }
  }

  // Who is sending: decided here, never taken from the body.
  let sender;
  if (account) {
    sender = {
      key: `a:${account.id}`,
      accountId: account.id,
      ownerId: '',
      name: clean(account.display_name, 60),
      role: account.role,
    };
  } else {
    const proof = await proveInstallation(request, env, sql, { bindIfNew: false });
    if (!proof.ok) {
      return core.json({ error: 'Sign in to send feedback.' }, 401, headers);
    }
    sender = { key: `d:${proof.ownerId}`, accountId: '', ownerId: proof.ownerId, name: '', role: 'device' };
  }

  const now = Date.now();
  // One atomic statement: the limit check and the insert cannot race apart.
  const res = await sql(
    env.DATABASE_URL,
    `INSERT INTO aac_feedback
       (sender_key, account_id, owner_id, sender_name, sender_role, category, rating, message,
        app_version, created_at, updated_at)
     SELECT $1::text, $2::text, $3::text, $4::text, $5::text, $6::text, $7::int, $8::text,
            $9::text, $10::bigint, $10::bigint
     WHERE (SELECT count(*) FROM aac_feedback WHERE sender_key = $1::text AND created_at > $10::bigint - $11::bigint) < $12::int
     RETURNING id;`,
    [
      sender.key, sender.accountId, sender.ownerId, sender.name, sender.role, category, rating, message,
      clean(body.app_version, 32), now, HOUR_MS, HOURLY_LIMIT,
    ],
  );
  const row = (res.rows || [])[0];
  if (!row) {
    return core.json({ error: 'You have sent several messages in a short time. Please try again later.' }, 429, headers);
  }
  await core.audit(env, sql, sender.accountId || sender.ownerId, 'feedback_sent', `feedback ${row.id}`, category);
  return core.json({ ok: true, id: n(row.id) }, 201, headers);
}

/** Owner side. Caller is an active app Admin. Returns null when not ours. */
export async function handleAdminFeedbackRoutes(request, env, url, headers, sql, admin, core) {
  const path = url.pathname;
  if (path !== '/api/admin/feedback' && !path.startsWith('/api/admin/feedback/')) return null;
  const q = (text, params = []) => sql(env.DATABASE_URL, text, params);
  const method = request.method;

  if (path === '/api/admin/feedback' && method === 'GET') {
    const status = clean(url.searchParams.get('status'), 12).toLowerCase();
    const category = clean(url.searchParams.get('category'), 12).toLowerCase();
    const search = clean(url.searchParams.get('q'), 80);
    const page = Math.max(0, Number.parseInt(url.searchParams.get('page') ?? '0', 10) || 0);

    const where = [];
    const params = [];
    const add = (v) => (params.push(v), `$${params.length}`);
    if (STATUSES.includes(status)) where.push(`f.status = ${add(status)}`);
    if (CATEGORIES.includes(category)) where.push(`f.category = ${add(category)}`);
    if (search) {
      const like = `%${search.replace(/[\\%_]/g, (c) => `\\${c}`)}%`;
      const p = add(like);
      where.push(`(f.message ILIKE ${p} OR f.sender_name ILIKE ${p} OR f.admin_note ILIKE ${p})`);
    }
    const clause = where.length ? `WHERE ${where.join(' AND ')}` : '';
    const limit = add(PAGE);
    const offset = add(page * PAGE);
    const [rows, total, counts] = await Promise.all([
      q(
        `SELECT f.*, a.phone FROM aac_feedback f LEFT JOIN aac_accounts a ON a.id = f.account_id
          ${clause} ORDER BY (f.status = 'new') DESC, f.id DESC LIMIT ${limit} OFFSET ${offset};`,
        params,
      ),
      q(`SELECT count(*) AS n FROM aac_feedback f ${clause};`, params.slice(0, -2)),
      q(
        `SELECT count(*) AS total,
                count(*) FILTER (WHERE status = 'new') AS new,
                count(*) FILTER (WHERE status = 'read') AS read,
                count(*) FILTER (WHERE status = 'resolved') AS resolved,
                avg(rating) AS avg_rating,
                count(rating) AS rated
           FROM aac_feedback;`,
      ),
    ]);
    const c = (counts.rows || [])[0] || {};
    return core.json(
      {
        items: (rows.rows || []).map((r) => shape(r, core.maskPhone)),
        total: n((total.rows || [])[0]?.n),
        page,
        page_size: PAGE,
        counts: {
          all: n(c.total),
          new: n(c.new),
          read: n(c.read),
          resolved: n(c.resolved),
          rated: n(c.rated),
          average_rating: c.avg_rating == null ? null : Math.round(Number(c.avg_rating) * 10) / 10,
        },
      },
      200,
      headers,
    );
  }

  const m = /^\/api\/admin\/feedback\/(\d+)$/.exec(path);
  if (m && method === 'POST') {
    const id = Number(m[1]);
    const body = (await core.readJson(request)) || {};
    const action = String(body.action ?? '');
    const now = Date.now();
    if (action === 'delete') {
      const res = await q('DELETE FROM aac_feedback WHERE id = $1 RETURNING id;', [id]);
      if (!(res.rows || []).length) return core.json({ error: 'Feedback not found.' }, 404, headers);
      await core.audit(env, sql, admin.id, 'admin_feedback_delete', `feedback ${id}`, '');
      return core.json({ ok: true }, 200, headers);
    }
    if (action !== 'update') return core.json({ error: 'unknown action' }, 400, headers);
    const status = body.status === undefined ? null : String(body.status);
    if (status !== null && !STATUSES.includes(status)) return core.json({ error: 'unknown status' }, 400, headers);
    const note = body.note === undefined ? null : clean(body.note, 1000);
    if (status === null && note === null) return core.json({ error: 'Nothing to change.' }, 400, headers);
    const res = await q(
      `UPDATE aac_feedback SET status = COALESCE($2::text, status), admin_note = COALESCE($3::text, admin_note),
              updated_at = $4::bigint, handled_by = $5::text
        WHERE id = $1::bigint RETURNING id;`,
      [id, status, note, now, admin.id],
    );
    if (!(res.rows || []).length) return core.json({ error: 'Feedback not found.' }, 404, headers);
    await core.audit(env, sql, admin.id, 'admin_feedback_update', `feedback ${id}`, status ?? 'note');
    return core.json({ ok: true }, 200, headers);
  }
  return core.json({ error: 'not found' }, 404, headers);
}
