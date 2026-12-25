import { PGlite } from '@electric-sql/pglite';
import worker from '../index.js';
const db = new PGlite();
globalThis.fetch = async (url, init) => {
  const body = JSON.parse(init.body);
  if (body.queries) {
    // One batched request, run as a single transaction like Neon does.
    await db.transaction(async (tx) => {
      for (const q of body.queries) await tx.query(q.query, q.params || []);
    });
    return new Response(JSON.stringify({ results: [] }), { status: 200 });
  }
  try {
    const r = await db.query(body.query, body.params || []);
    // Neon returns bigint as strings
    const rows = r.rows.map((row) => Object.fromEntries(Object.entries(row).map(([k, v]) => [k, typeof v === 'bigint' ? String(v) : v])));
    return new Response(JSON.stringify({ rows, rowCount: r.affectedRows ?? rows.length }), { status: 200 });
  } catch (e) { return new Response(String(e.message), { status: 400 }); }
};
export const env = { DATABASE_URL: 'postgres://u:p@fake.neon.tech/db', AUTH_SECRET: 'test-secret-test-secret-test-secret', ADMIN_BOOTSTRAP_CODE: 'BOOT-1234', ASSETS: { fetch: async () => new Response('x') } };
export async function api(method, path, body, token, extra = {}) {
  const h = { 'content-type': 'application/json' };
  Object.assign(h, extra);
  if (token) h.authorization = `Bearer ${token}`;
  const res = await worker.fetch(new Request('https://t.test' + path, { method, headers: h, body: body ? JSON.stringify(body) : undefined }), env, {});
  let j; const t = await res.text(); try { j = JSON.parse(t); } catch { j = t; }
  return { status: res.status, body: j };
}
export { db };
