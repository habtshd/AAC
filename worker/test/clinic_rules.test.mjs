import { api, db } from './harness.mjs';
let fails = 0;
const ok = (n, c, x) => { if (c) console.log('PASS', n); else { fails++; console.log('FAIL', n, x ?? ''); } };
let r = await api('POST', '/api/auth/register', { phone: '0911000001', pin: 'adminpin1', display_name: 'Owner', admin_code: 'BOOT-1234' });
const owner = r.body.token;
await api('POST', '/api/admin/clinic-settings', { seat_price_birr: 1200 }, owner);
const mk = async (s, seats) => {
  const r = await api('POST', '/api/org/register', { organization: { name: 'Clinic ' + s, email: `o${s}@x.org`, phone: '0911222333', address: 'Addis' }, admin: { full_name: 'Admin ' + s, username: 'adm' + s, email: `a${s}@x.org`, password: 'Password123' }, seats });
  const t = r.body.token, org = r.body.organization.id, pay = r.body.payment.id;
  await api('POST', `/api/org/admin/billing/payments/${pay}/reference`, { reference: 'REF' + s, method: 'telebirr' }, t);
  await api('POST', `/api/admin/orgs/${org}/payments/${pay}`, { action: 'confirm' }, owner);
  return { t, org };
};
const A = await mk('a', 3);
let seats = (await api('GET', '/api/org/admin/seats', null, A.t)).body.seats;
// concurrent activation with the same code: exactly one wins
const code = seats[0].code;
const results = await Promise.all([1,2,3,4,5].map((i) => api('POST', '/api/org/caregiver/activate', { full_name: 'Racer ' + i, username: 'racer' + i, code, password: 'RacePass123' })));
const wins = results.filter((x) => x.status === 200 || x.status === 201).length;
ok('same code, 5 parallel activations -> exactly 1 account', wins === 1, results.map((x) => x.status).join(','));
const accts = (await db.query("select count(*)::int c from aac_accounts where role='org_caregiver'")).rows[0].c;
ok('exactly one caregiver account row', accts === 1, accts);
// all three codes used in parallel by different people -> 3 accounts, no more than capacity
seats = (await api('GET', '/api/org/admin/seats', null, A.t)).body.seats;
const rest = seats.filter((s) => s.status === 'pending');
const more = await Promise.all(rest.map((s, i) => api('POST', '/api/org/caregiver/activate', { full_name: 'Nurse ' + i, username: 'nurse' + i, code: s.code, password: 'NursePass123' })));
ok('remaining codes activate', more.every((x) => x.status < 300), more.map((x) => x.status).join(','));
const total = (await db.query("select count(*)::int c from aac_org_members where status='active'")).rows[0].c;
ok('active members == seats (3)', total === 3, total);
// duplicate username rejected
let B = await mk('b', 2);
const bs = (await api('GET', '/api/org/admin/seats', null, B.t)).body.seats;
r = await api('POST', '/api/org/caregiver/activate', { full_name: 'Dup', username: 'nurse0', code: bs[0].code, password: 'NursePass123' });
ok('duplicate username refused, code still unused', r.status === 409, r.status + JSON.stringify(r.body));
r = await api('GET', '/api/org/admin/seats', null, B.t);
ok('code survives failed activation', r.body.seats[0].status === 'pending' && r.body.seats[0].code === bs[0].code);
// reduce below occupied blocked
r = await api('POST', '/api/org/admin/billing/seats', { seats: 2 }, A.t);
ok('cannot reduce below occupied seats', r.status === 409, r.status + JSON.stringify(r.body));
// increase -> payment required; unverified payment doesn't add seats
r = await api('POST', '/api/org/admin/billing/seats', { seats: 5 }, A.t);
ok('seat increase needs payment', r.status === 201 && r.body.outcome === 'payment_required' && r.body.open_payment.amount_birr === 2400, JSON.stringify(r.body).slice(0, 300));
let list = (await api('GET', '/api/org/admin/seats', null, A.t)).body.seats;
ok('still 3 seats before payment confirmed', list.length === 3);
const pid = r.body.open_payment.id;
await api('POST', `/api/org/admin/billing/payments/${pid}/reference`, { reference: 'UPG1', method: 'telebirr' }, A.t);
// reject then re-pay
r = await api('POST', `/api/admin/orgs/${A.org}/payments/${pid}`, { action: 'reject', note: 'amount mismatch' }, owner);
ok('owner can reject payment', r.status === 200, JSON.stringify(r));
list = (await api('GET', '/api/org/admin/seats', null, A.t)).body.seats;
ok('rejected payment adds no seats', list.length === 3);
r = await api('POST', '/api/org/admin/billing/seats', { seats: 5 }, A.t);
const pid2 = r.body.open_payment.id;
await api('POST', `/api/org/admin/billing/payments/${pid2}/reference`, { reference: 'UPG2', method: 'telebirr' }, A.t);
await api('POST', `/api/admin/orgs/${A.org}/payments/${pid2}`, { action: 'confirm' }, owner);
list = (await api('GET', '/api/org/admin/seats', null, A.t)).body.seats;
ok('confirmed upgrade -> 5 seats, 2 new codes', list.length === 5 && list.filter((s) => s.status === 'pending').length === 2, list.map((s) => s.status).join());
// confirming twice is refused (idempotent)
r = await api('POST', `/api/admin/orgs/${A.org}/payments/${pid2}`, { action: 'confirm' }, owner);
ok('double confirm refused', r.status === 409, r.status);
// recovery flow
const mem = list.find((s) => s.member?.username === 'nurse0').member;
r = await api('POST', `/api/org/admin/members/${mem.id}`, { action: 'reset_access' }, A.t);
ok('reset code issued', r.status === 200 && /^RST-/.test(r.body.code), JSON.stringify(r.body));
const rst = r.body.code;
r = await api('POST', '/api/org/caregiver/recover', { username: 'nurse0', code: rst, password: 'BrandNew123' });
ok('recover with reset code', r.status === 200, JSON.stringify(r));
r = await api('POST', '/api/org/caregiver/recover', { username: 'nurse0', code: rst, password: 'Another1234' });
ok('reset code single use', r.status >= 400, r.status);
r = await api('POST', '/api/org/login', { identifier: 'nurse0', password: 'BrandNew123', as: 'caregiver' });
ok('login with new password', r.status === 200, JSON.stringify(r));
const cgTok = r.body.token;
// expiry: push next_billing_at beyond grace
await db.query('update aac_orgs set next_billing_at = $2 where id = $1', [A.org, Date.now() - 10 * 86400000]);
r = await api('POST', '/api/org/login', { identifier: 'nurse0', password: 'BrandNew123', as: 'caregiver' });
ok('expired org: caregiver blocked', r.status >= 400, r.status + JSON.stringify(r.body));
r = await api('GET', '/api/org/me', null, cgTok);
ok('expired org: existing caregiver token is refused with the reason', r.status === 403 && r.body.code === 'clinic_access_blocked' && /subscription/i.test(r.body.error), r.status + JSON.stringify(r.body).slice(0, 200));
r = await api('GET', '/api/auth/me', null, cgTok);
ok('expired org: /api/auth/me also explains', r.status === 403 && r.body.code === 'clinic_access_blocked', r.status);
r = await api('GET', '/api/org/admin/overview', null, A.t);
ok('admin still sees portal when expired (can renew)', r.status === 200 && r.body.organization.status === 'expired', r.status + (r.body?.organization?.status));
const kept = (await db.query("select count(*)::int c from aac_org_members where org_id=$1", [A.org])).rows[0].c;
ok('no caregiver data deleted on expiry', kept === 3, kept);
r = await api('POST', '/api/org/admin/billing/checkout', {}, A.t);
ok('renewal checkout opens', r.status === 201 && r.body.open_payment?.kind === 'renewal', JSON.stringify(r.body).slice(0, 200));
const rp = r.body.open_payment.id;
await api('POST', `/api/org/admin/billing/payments/${rp}/reference`, { reference: 'RENEW1', method: 'telebirr' }, A.t);
await api('POST', `/api/admin/orgs/${A.org}/payments/${rp}`, { action: 'confirm' }, owner);
r = await api('POST', '/api/org/login', { identifier: 'nurse0', password: 'BrandNew123', as: 'caregiver' });
ok('after renewal caregiver can sign in again', r.status === 200, r.status);
const cgToken = r.body.token;
const d1 = await api('GET', '/api/auth/plan', null, cgToken, { 'X-AAC-Install-Id': '1'.repeat(32) });
ok('caregiver 1st device gets clinic plan', d1.status === 200 && d1.body.plan === 'clinic', JSON.stringify(d1.body));
const d2 = await api('GET', '/api/auth/plan', null, cgToken, { 'X-AAC-Install-Id': '2'.repeat(32) });
ok('caregiver 2nd device is blocked (1 device per code)', d2.status === 200 && d2.body.plan !== 'clinic' && d2.body.device_blocked === true && d2.body.device_limit === 1, JSON.stringify(d2.body));
// cross-tenant endpoints for non-owner
r = await api('GET', '/api/admin/orgs', null, A.t);
ok('org admin cannot use owner admin API', r.status === 403 || r.status === 401, r.status);
r = await api('GET', `/api/admin/orgs/${B.org}`, null, A.t);
ok('org admin cannot read other org via owner API', r.status === 403 || r.status === 401, r.status);
// forged org id in body is ignored
r = await api('GET', `/api/org/admin/seats?org_id=${B.org}`, null, A.t);
ok('org_id query param ignored', r.body.organization.id === A.org);
// brute force throttle on activation
let blocked = false;
for (let i = 0; i < 25; i++) { const x = await api('POST', '/api/org/caregiver/activate', { full_name: 'Guess', username: 'guess' + i, code: 'CLN-AAAA-BBBB-CC' + (i % 10) + 'D', password: 'GuessPass123' }); if (x.status === 429) { blocked = true; break; } }
ok('code guessing is rate limited', blocked);

// Password change revokes old tokens and returns a fresh working token.
await new Promise((res) => setTimeout(res, 5));
const pwChange = await api('POST', '/api/org/change-password', { old_password: 'BrandNew123', new_password: 'ChangedPw456' }, cgToken);
ok('org change-password returns fresh token', pwChange.status === 200 && !!pwChange.body.token, JSON.stringify(pwChange.body));
const oldCheck = await api('GET', '/api/org/me', null, cgToken);
ok('old org token is revoked after password change', oldCheck.status === 401, oldCheck.status);
const newCheck = await api('GET', '/api/org/me', null, pwChange.body.token);
ok('new org token works after password change', newCheck.status === 200, newCheck.status);

console.log(fails ? `\n${fails} FAILED` : '\nALL PASSED'); process.exit(fails ? 1 : 0);
