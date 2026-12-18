import { api } from './harness.mjs';
import assert from 'node:assert/strict';
let fails = 0;
const ok = (name, cond, extra) => { if (cond) console.log('PASS', name); else { fails++; console.log('FAIL', name, extra ?? ''); } };

// owner/admin bootstrap
let r = await api('POST', '/api/auth/register', { phone: '0911000001', pin: 'adminpin1', display_name: 'Owner', admin_code: 'BOOT-1234' });
ok('owner admin bootstrap', r.status === 201 || r.status === 200, JSON.stringify(r));
const owner = r.body.token;
// price unset -> register blocked
const orgBody = (n, suffix, seats) => ({ organization: { name: n, email: `org${suffix}@x.org`, phone: '0911222333', address: 'Bole, Addis' }, admin: { full_name: 'Dr Admin' + suffix, username: 'admin' + suffix, email: `adm${suffix}@x.org`, password: 'Password123' }, seats });
r = await api('GET', '/api/org/plans');
ok('default standard price is 1200 monthly / 12000 yearly', r.body.seat_price_birr === 1200 && r.body.clinic_seat.yearly_birr === 12000, JSON.stringify(r.body).slice(0, 300));
r = await api('POST', '/api/admin/clinic-settings', { seat_price_birr: 1000, payment_instructions: 'CBE 1000123' }, owner);
ok('owner sets price', r.status === 200 && r.body.seat_price_birr === 1000, JSON.stringify(r));

// register org A
r = await api('POST', '/api/org/register', orgBody('ABC Clinic', 'a', 5));
ok('register org A', r.status === 201 && r.body.payment?.amount_birr === 5000, JSON.stringify(r.body).slice(0, 400));
const adminA = r.body.token; const payA = r.body.payment?.id;
// before payment: no codes, no active
r = await api('GET', '/api/org/admin/overview', null, adminA);
ok('overview pre-payment', r.status === 200, JSON.stringify(r));
console.log('  overview', JSON.stringify(r.body).slice(0, 500));
r = await api('GET', '/api/org/admin/seats', null, adminA);
ok('no codes before payment', r.status === 200 && (r.body.seats || []).length === 0, JSON.stringify(r.body).slice(0, 300));
// submit receipt (frontend alone must not activate)
r = await api('POST', `/api/org/admin/billing/payments/${payA}/reference`, { reference: 'FT24ABC123', method: 'telebirr' }, adminA);
ok('submit reference', r.status === 200, JSON.stringify(r));
r = await api('GET', '/api/org/admin/overview', null, adminA);
ok('still not active after receipt', r.body.organization?.status !== 'active', r.body.organization?.status);
// non-owner cannot confirm
r = await api('POST', `/api/admin/orgs/${(await api('GET','/api/org/me',null,adminA)).body.organization.id}/payments/${payA}`, { action: 'confirm' }, adminA);
ok('org admin cannot confirm own payment', r.status === 403 || r.status === 401, r.status);
const orgA = (await api('GET', '/api/org/me', null, adminA)).body.organization.id;
r = await api('POST', `/api/admin/orgs/${orgA}/payments/${payA}`, { action: 'confirm' }, owner);
ok('owner confirms payment', r.status === 200, JSON.stringify(r));
r = await api('GET', '/api/org/admin/seats', null, adminA);
const seats = r.body.seats || [];
ok('5 seats generated', seats.length === 5, seats.length);
console.log('  seat sample', JSON.stringify(seats[0]));
// codes were auto-generated on payment confirmation
const codes = seats.map((s) => ({ code: s.code }));
const codeStr = (c) => c.code;
ok('codes present & unique', new Set(codes.map(codeStr)).size === 5 && codes.every((c) => /^CLN-/.test(c.code)), JSON.stringify(codes));
const { db } = await import('./harness.mjs');
const dump = JSON.stringify((await db.query('select * from aac_org_seats')).rows);
ok('no plaintext codes in db', !codes.some((c) => dump.includes(c.code)));
// caregiver activation
const c1 = codeStr(codes[0]);
r = await api('POST', '/api/org/caregiver/activate', { full_name: 'Sara Tesfaye', username: 'sara', code: c1, password: 'CarePass123' });
ok('caregiver activates', r.status === 200 || r.status === 201, JSON.stringify(r).slice(0, 300));
const cg = r.body.token;
r = await api('POST', '/api/org/caregiver/activate', { full_name: 'Mallory', username: 'mallory', code: c1, password: 'CarePass123' });
ok('code cannot be reused', r.status >= 400 && r.status < 500, JSON.stringify(r));
r = await api('POST', '/api/org/login', { identifier: 'sara', password: 'CarePass123', as: 'caregiver' });
ok('caregiver logs in w/o code', r.status === 200, JSON.stringify(r));
r = await api('POST', '/api/org/login', { identifier: 'sara', password: 'CarePass123', as: 'admin' });
ok('caregiver cannot log in as admin', r.status >= 400, r.status);
r = await api('GET', '/api/org/admin/overview', null, cg);
ok('caregiver blocked from admin API', r.status === 403, r.status);
r = await api('GET', '/api/org/admin/overview', null, adminA);
console.log('  overview after', JSON.stringify(r.body).slice(0, 600));
r = await api('GET', '/api/org/admin/seats', null, adminA);
const used = r.body.seats.filter((s) => s.status === 'active' || s.member);
ok('admin sees caregiver & seat occupied', used.length === 1, JSON.stringify(used));
console.log('  member', JSON.stringify(used[0]));

// Org B isolation
r = await api('POST', '/api/org/register', orgBody('XYZ Clinic', 'b', 2));
const adminB = r.body.token; const orgB = r.body.organization.id; const payB = r.body.payment.id;
await api('POST', `/api/org/admin/billing/payments/${payB}/reference`, { reference: 'FT99', method: 'telebirr' }, adminB);
await api('POST', `/api/admin/orgs/${orgB}/payments/${payB}`, { action: 'confirm' }, owner);
const bSeats = (await api('GET', '/api/org/admin/seats', null, adminB)).body.seats;
ok('B has 2 seats', bSeats.length === 2);
const aSeatId = seats[1].id;
r = await api('POST', `/api/org/admin/seats/${aSeatId}/revoke`, {}, adminB);
ok('B cannot revoke A seat', r.status >= 400, r.status + JSON.stringify(r.body));
const aMember = used[0].member?.id ?? used[0].member_id;
r = await api('POST', `/api/org/admin/members/${aMember}`, { action: 'suspend' }, adminB);
ok('B cannot suspend A member', r.status >= 400, r.status + JSON.stringify(r.body));
r = await api('POST', `/api/org/admin/seats/${aSeatId}/issue`, {}, adminB);
ok('B cannot issue A seat', r.status >= 400, r.status);
// A's suspended member can't act
r = await api('POST', `/api/org/admin/members/${aMember}`, { action: 'suspend' }, adminA);
ok('A suspends caregiver', r.status === 200, JSON.stringify(r));
r = await api('POST', '/api/org/login', { identifier: 'sara', password: 'CarePass123', as: 'caregiver' });
ok('suspended caregiver blocked', r.status >= 400, r.status);
r = await api('POST', `/api/org/admin/members/${aMember}`, { action: 'activate' }, adminA);
ok('A reactivates', r.status === 200);
// reduce seats blocked when active > target? 1 active, reduce to 1 ok, to 0 invalid
r = await api('POST', '/api/org/admin/billing/seats', { seats: 1 }, adminA);
console.log('  reduce to 1', r.status, JSON.stringify(r.body).slice(0, 200));
r = await api('GET', '/api/org/admin/activity', null, adminA);
ok('activity log', r.status === 200 && (r.body.entries||r.body.log||[]).length > 0, JSON.stringify(r.body).slice(0, 200));
console.log(fails ? `\n${fails} FAILED` : '\nALL PASSED');
process.exit(0);
