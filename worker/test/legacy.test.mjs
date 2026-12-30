// Checks the /api/legacy/* routes with a scripted fake database, so it needs
// no packages:  node legacy.test.mjs
import { createHash } from 'node:crypto';
import { handleLegacyRoutes } from '../legacy.js';

let failures = 0;
const check = (name, ok) => { console.log(`${ok ? 'PASS' : 'FAIL'} ${name}`); if (!ok) failures++; };

// Same format as the app's AuthSecurity.hashSecret.
const salt = '0123456789abcdef0123456789abcdef';
const pinHash = `${salt}:${createHash('sha256').update(`${salt}:4321`).digest('hex')}`;

const users = new Map();
const attempts = [];
const sql = async (_url, text, params = []) => {
  if (/^\s*(CREATE|ALTER)/.test(text)) return { rows: [] };
  if (text.includes('INSERT INTO aac_trial_users')) {
    const [phone, name] = params;
    const prev = users.get(phone);
    const u = { phone, name, pin_hash: prev?.pin_hash || params[5] || null };
    users.set(phone, u);
    return { rows: [{ phone, name, start_date: '2026-11-19', end_date: '2027-01-18', server_now: '2026-12-18', days_used: 29, days_remaining: 31, trial_status: 'active' }] };
  }
  if (text.startsWith('SELECT pin_hash')) { const u = users.get(params[0]); return { rows: u ? [{ pin_hash: u.pin_hash }] : [] }; }
  if (text.includes('FROM aac_legacy_attempts')) return { rows: [{ c: String(attempts.filter((a) => a.key === params[0]).length) }] };
  if (text.startsWith('INSERT INTO aac_legacy_attempts')) { attempts.push({ key: params[0] }); return { rows: [] }; }
  if (text.startsWith('DELETE')) return { rows: [] };
  if (text.startsWith('UPDATE aac_trial_users')) { const u = users.get(params[0]); return { rows: [{ phone: u.phone, name: u.name, trial_status: 'active' }] }; }
  if (text.includes('INSERT INTO aac_user_devices')) return { rows: [] };
  if (text.includes('INSERT INTO aac_pro_subscriptions')) return { rows: [{ phone: params[0], plan: params[1], purchase_token: params[2], amount: params[4], days: params[5] }] };
  if (text.includes('FROM aac_pro_subscriptions')) return { rows: [] };
  throw new Error('unexpected query: ' + text.slice(0, 60));
};

const env = { DATABASE_URL: 'postgres://fake' };
const call = async (path, body) => {
  const url = new URL('https://t.test' + path);
  const res = await handleLegacyRoutes(new Request(url, { method: 'POST', body: JSON.stringify(body) }), env, url, { 'Content-Type': 'application/json' }, sql);
  return { status: res.status, body: await res.json() };
};

check('other paths are not handled', (await handleLegacyRoutes(new Request('https://t.test/api/x'), env, new URL('https://t.test/api/x'), {}, sql)) === null);

let r = await call('/api/legacy/trial/sync', { phone: '0911', name: 'A', startDate: '2026-11-19', pinHash });
check('sync saves and returns the record', r.status === 200 && r.body.record.phone === '0911');
check('sync never returns a PIN hash', !JSON.stringify(r.body).includes(salt));

r = await call('/api/legacy/trial/auth', { phone: '0911', pin: '4321' });
check('right PIN signs in', r.status === 200 && r.body.found === true && !JSON.stringify(r.body).includes(salt));
r = await call('/api/legacy/trial/auth', { phone: '0911', pin: '0000' });
check('wrong PIN is refused', r.status === 401);
r = await call('/api/legacy/trial/auth', { phone: '0999', pin: '0000' });
check('unknown phone reports not found', r.status === 200 && r.body.found === false);
for (let i = 0; i < 10; i++) await call('/api/legacy/trial/auth', { phone: '0911', pin: '1111' });
r = await call('/api/legacy/trial/auth', { phone: '0911', pin: '4321' });
check('too many wrong PINs locks sign-in', r.status === 429);

r = await call('/api/legacy/pro/activate', { phone: '0911', plan: 'pro_monthly', paymentReference: 'ABCD1' });
check('a typed receipt no longer grants PRO', r.status === 400 && !r.body.record);
r = await call('/api/legacy/pro/activate', { phone: '0911', plan: 'pro_trial', paymentReference: 'FREE_TRIAL_30D' });
check('free trial activation still succeeds', r.status === 200 && r.body.record?.plan === 'pro_trial');
r = await call('/api/legacy/pro/activate', { phone: '0911', plan: 'constructor', paymentReference: 'ABCD1' });
check('unknown plan is refused', r.status === 400);
r = await call('/api/legacy/pro/activate', { phone: '0911', plan: 'pro_yearly', paymentReference: 'ab' });
check('short reference is refused', r.status === 400);
r = await call('/api/legacy/pro/restore', { phone: '0911' });
r = await call('/api/legacy/trial/sync', { phone: '0922', name: 'Owner', pinHash: 'a'.repeat(32) + ':' + 'b'.repeat(64) });
check('trial sync creates a new phone', r.status === 200);
r = await call('/api/legacy/trial/sync', { phone: '0922', name: 'Intruder' });
check('trial sync without the PIN hash is refused', r.status === 409);
r = await call('/api/legacy/trial/sync', { phone: '0922', name: 'Owner 2', pinHash: 'a'.repeat(32) + ':' + 'b'.repeat(64) });
check('trial sync with the PIN hash works', r.status === 200 && r.body.record.name === 'Owner 2');
r = await call('/api/legacy/pro/restore', { phone: '0911' });
check('restore with nothing saved returns null', r.status === 200 && r.body.record === null);

console.log(failures ? `${failures} FAILED` : 'ALL PASSED');
process.exit(failures ? 1 : 0);
