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

export default {
  async fetch(request, env) {
    const url = new URL(request.url);

    if (url.pathname === '/api/web-state') {
      const headers = {
        'Content-Type': 'application/json',
        'Cache-Control': 'no-store',
      };

      if (!env.DATABASE_URL) {
        return new Response(
          JSON.stringify({ error: 'DATABASE_URL not configured' }),
          { status: 500, headers },
        );
      }

      if (request.method === 'GET') {
        try {
          const data = await neonSql(
            env.DATABASE_URL,
            "SELECT state FROM aac_web_state WHERE id = 'default' LIMIT 1;",
          );
          const row = Array.isArray(data.rows) ? data.rows[0] : null;
          const state = row?.state ?? {};
          return new Response(JSON.stringify(state), { status: 200, headers });
        } catch (err) {
          return new Response(
            JSON.stringify({ error: String(err) }),
            { status: 500, headers },
          );
        }
      }

      if (request.method === 'PUT') {
        try {
          const body = await request.text();
          JSON.parse(body); // validate JSON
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
            headers,
          });
        } catch (err) {
          return new Response(
            JSON.stringify({ error: String(err) }),
            { status: 400, headers },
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
