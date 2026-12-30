import { api, db } from './harness.mjs';
let fails = 0;
const ok = (name, cond, extra) => { if (cond) console.log('PASS', name); else { fails++; console.log('FAIL', name, extra ?? ''); } };

let r = await api('POST', '/api/auth/register', { phone: '0911000001', pin: 'adminpin1', display_name: 'Owner', admin_code: 'BOOT-1234' });
const owner = r.body.token;
r = await api('POST', '/api/auth/register', { phone: '0922000002', pin: 'carepin22', display_name: 'Selam' });
const cg = r.body.token;
r = await api('POST', '/api/auth/register', { phone: '0933000003', pin: 'carepin33', display_name: 'Other' });
const cg2 = r.body.token;

// ---- standard prices
r = await api('GET', '/api/auth/billing/plans');
ok('plans are public', r.status === 200, JSON.stringify(r));
ok('personal monthly 1200', r.body.personal.monthly_birr === 1200);
ok('personal yearly 12000 (10 months)', r.body.personal.yearly_birr === 12000 && r.body.personal.yearly_months_free === 2);
ok('saving vs 12 monthly = 2400', r.body.personal.yearly_saving_birr === 2400 && r.body.personal.yearly_saving_percent === 16.7);
ok('methods listed, no invented account numbers', r.body.methods.length >= 5 && r.body.methods.every((m) => m.instructions === ''));

// ---- needs sign-in
r = await api('GET', '/api/auth/billing/me');
ok('me needs sign in', r.status === 401);
r = await api('POST', '/api/auth/billing/checkout', { cycle: 'yearly' });
ok('checkout needs sign in', r.status === 401);

// ---- monthly flow
r = await api('POST', '/api/auth/billing/checkout', { cycle: 'weekly' }, cg);
ok('bad cycle rejected', r.status === 400);
r = await api('POST', '/api/auth/billing/checkout', { cycle: 'monthly', amount_birr: 1 }, cg);
ok('checkout monthly, client amount ignored', r.status === 201 && r.body.open_payment.amount_birr === 1200, JSON.stringify(r.body).slice(0, 200));
const p1 = r.body.open_payment.id;
r = await api('POST', '/api/auth/billing/checkout', { cycle: 'yearly' }, cg);
ok('second open payment refused', r.status === 409);
r = await api('POST', `/api/auth/billing/payments/${p1}/reference`, { reference: 'TB123456' }, cg);
ok('method required', r.status === 400);
r = await api('POST', `/api/auth/billing/payments/${p1}/reference`, { reference: 'TB123456', method: 'bitcoin' }, cg);
ok('unknown method refused', r.status === 400);
r = await api('POST', `/api/auth/billing/payments/${p1}/reference`, { reference: 'x', method: 'telebirr' }, cg);
ok('short reference refused', r.status === 400);
r = await api('POST', `/api/auth/billing/payments/${p1}/reference`, { reference: 'TB123456', method: 'telebirr' }, cg2);
ok('other user cannot touch my payment', r.status === 409);
r = await api('POST', `/api/auth/billing/payments/${p1}/reference`, { reference: 'TB123456', method: 'telebirr' }, cg);
ok('submit receipt', r.status === 200 && r.body.open_payment.status === 'submitted');
ok('submitting does not activate', r.body.subscription.active === false);

// ---- only owner confirms
r = await api('POST', `/api/admin/billing/payments/${p1}`, { action: 'confirm' }, cg);
ok('caregiver cannot confirm own payment', r.status === 403);
r = await api('GET', '/api/admin/billing/payments?status=submitted', null, owner);
ok('owner sees queue', r.status === 200 && r.body.awaiting_review === 1 && r.body.payments[0].name === 'Selam', JSON.stringify(r.body).slice(0, 300));
const t0 = Date.now();
r = await api('POST', `/api/admin/billing/payments/${p1}`, { action: 'confirm' }, owner);
ok('owner confirms', r.status === 200);
r = await api('POST', `/api/admin/billing/payments/${p1}`, { action: 'confirm' }, owner);
ok('double confirm refused', r.status === 409);
r = await api('GET', '/api/auth/billing/me', null, cg);
const e1 = r.body.subscription.expires_at;
ok('active 30 days', r.body.subscription.active && Math.abs(e1 - (t0 + 30 * 86400000)) < 60000 && r.body.subscription.cycle === 'monthly', JSON.stringify(r.body.subscription));

// ---- yearly stacks on remaining time
r = await api('POST', '/api/auth/billing/checkout', { cycle: 'yearly' }, cg);
ok('yearly amount 12000', r.status === 201 && r.body.open_payment.amount_birr === 12000);
const p2 = r.body.open_payment.id;
await api('POST', `/api/auth/billing/payments/${p2}/reference`, { reference: 'CBE-998877', method: 'cbe_transfer' }, cg);
r = await api('POST', `/api/auth/billing/payments/${p2}/reference`, { reference: 'CBE-998877', method: 'cbe_transfer' }, cg);
ok('resubmit refused', r.status === 409);
await api('POST', `/api/admin/billing/payments/${p2}`, { action: 'confirm' }, owner);
r = await api('GET', '/api/auth/billing/me', null, cg);
ok('yearly stacks +365d on unexpired', Math.abs(r.body.subscription.expires_at - (e1 + 365 * 86400000)) < 1000 && r.body.subscription.cycle === 'yearly', JSON.stringify(r.body.subscription));

// ---- duplicate receipt reference across users
r = await api('POST', '/api/auth/billing/checkout', { cycle: 'monthly' }, cg2);
const p3 = r.body.open_payment.id;
r = await api('POST', `/api/auth/billing/payments/${p3}/reference`, { reference: 'cbe-998877', method: 'cbe_transfer' }, cg2);
ok('same receipt cannot be reused', r.status === 409, JSON.stringify(r.body));

// ---- reject path and cancel
r = await api('POST', `/api/auth/billing/payments/${p3}/cancel`, null, cg2);
ok('cancel unpaid', r.status === 200 && r.body.open_payment === null);
r = await api('POST', '/api/auth/billing/checkout', { cycle: 'monthly' }, cg2);
const p4 = r.body.open_payment.id;
await api('POST', `/api/auth/billing/payments/${p4}/reference`, { reference: 'FAKE0001', method: 'cash' }, cg2);
r = await api('POST', `/api/admin/billing/payments/${p4}`, { action: 'reject', note: 'No such receipt' }, owner);
ok('owner rejects', r.status === 200);
r = await api('GET', '/api/auth/billing/me', null, cg2);
ok('rejected -> still free, note visible', !r.body.subscription.active && r.body.payments[0].status === 'rejected' && r.body.payments[0].note === 'No such receipt');

// ---- expiry
await db.query(`UPDATE aac_user_subs SET expires_at = $1 WHERE account_id = (SELECT id FROM aac_accounts WHERE phone = '+251922000002')`, [Date.now() - 1000]);
r = await api('GET', '/api/auth/billing/me', null, cg);
ok('expired -> free', r.body.subscription.active === false && r.body.subscription.plan === 'free');

// ---- owner settings
r = await api('POST', '/api/admin/clinic-settings', { personal_price_birr: 1000, yearly_months_charged: 11, payment_methods: [{ id: 'telebirr', label: 'Telebirr', instructions: 'Send to the owner number' }, { id: 'bad id!', label: '' }] }, owner);
ok('owner updates price, months and methods', r.status === 200 && r.body.personal.yearly_birr === 11000 && r.body.methods.length === 1, JSON.stringify(r.body).slice(0, 300));
r = await api('POST', '/api/admin/clinic-settings', { yearly_months_charged: 13 }, owner);
ok('invalid yearly months refused', r.status === 400);
r = await api('POST', '/api/admin/clinic-settings', { personal_price_birr: 1 }, cg);
ok('caregiver cannot edit pricing', r.status === 403);
r = await api('POST', '/api/auth/billing/checkout', { cycle: 'yearly' }, cg);
ok('new price applies', r.body.open_payment?.amount_birr === 11000, JSON.stringify(r.body).slice(0, 200));

// ---- clinic accounts excluded
r = await api('POST', '/api/org/register', { organization: { name: 'Pay Clinic', email: 'pc@x.org', phone: '0911222333', address: 'Bole, Addis' }, admin: { full_name: 'Dr Pay', username: 'drpay', email: 'drpay@x.org', password: 'Password123' }, seats: 3, billing_cycle: 'yearly' });
ok('clinic registers yearly: 3 seats x 13200 (1200 x 11 months)', r.status === 201 && r.body.payment.amount_birr === 39600 && r.body.organization.cycle_amount_birr === 39600 && r.body.payment.cycle === 'yearly' && r.body.payment.period_days === 365, JSON.stringify(r.body));
const adm = r.body.token; const cp = r.body.payment.id; const orgId = r.body.organization.id;
r = await api('GET', '/api/auth/billing/me', null, adm);
ok('clinic account cannot use personal billing', r.status === 403);

// ---- clinic yearly confirm + proration
r = await api('POST', `/api/org/admin/billing/payments/${cp}/reference`, { reference: 'CLINICY01', method: 'telebirr' }, adm);
ok('clinic receipt with method', r.status === 200, JSON.stringify(r));
const c0 = Date.now();
r = await api('POST', `/api/admin/orgs/${orgId}/payments/${cp}`, { action: 'confirm' }, owner);
ok('owner confirms clinic yearly', r.status === 200 && r.body.organization.billing_cycle === 'yearly');
ok('clinic period is 365 days', Math.abs(r.body.organization.next_billing_at - (c0 + 365 * 86400000)) < 60000, JSON.stringify(r.body.organization));
r = await api('POST', '/api/org/admin/billing/seats', { seats: 5 }, adm);
ok('seat add prorated (≈ full year: 2 x 13200)', r.status === 201 && r.body.open_payment.amount_birr === 26400, JSON.stringify(r.body.open_payment));
const sp = r.body.open_payment.id;
await api('POST', `/api/org/admin/billing/payments/${sp}/cancel`, null, adm);
await db.query('UPDATE aac_orgs SET next_billing_at = $2 WHERE id = $1', [orgId, Date.now() + 73 * 86400000 - 1000]);
r = await api('POST', '/api/org/admin/billing/seats', { seats: 5 }, adm);
ok('seat add with 73 days left = 2 x 13200 x 73/365 = 5280', r.status === 201 && r.body.open_payment.amount_birr === 5280, JSON.stringify(r.body.open_payment));
r = await api('POST', '/api/org/register', { organization: { name: 'M Clinic', email: 'mc@x.org', phone: '0911222333', address: 'Bole, Addis' }, admin: { full_name: 'Dr M', username: 'drm', email: 'drm@x.org', password: 'Password123' }, seats: 2 });
ok('clinic default cycle monthly = seats x price', r.status === 201 && r.body.payment.amount_birr === 2400, JSON.stringify(r.body.payment));

// ---- receipt picture
{
  const who = (await api('POST', '/api/auth/register', { phone: '0944000004', pin: 'carepin44', display_name: 'Pic' })).body.token;
  r = await api('POST', '/api/auth/billing/checkout', { cycle: 'monthly' }, who);
  const open = r.body.open_payment?.id ?? r.body.payments?.[0]?.id;
  const url = `/api/auth/billing/payments/${open}/reference`;
  const pic = 'data:image/jpeg;base64,/9j/4AAQSkZJRg==';
  r = await api('POST', url, { reference: 'PIC-0001', method: 'telebirr', receipt_image: 'data:text/html;base64,PGI+' }, who);
  ok('a receipt that is not a picture is refused', r.status === 400, r.status);
  r = await api('POST', url, { reference: 'PIC-0001', method: 'telebirr', receipt_image: pic }, who);
  ok('reference with picture accepted', r.status === 200, JSON.stringify(r.body).slice(0, 200));
  r = await api('GET', `/api/admin/billing/receipts/user/${open}`, null, owner);
  ok('owner reads the picture', r.status === 200 && r.body.image === pic, r.status);
  r = await api('GET', `/api/admin/billing/receipts/user/${open}`, null, who);
  ok('nobody else can read it', r.status === 401 || r.status === 403, r.status);
  const who2 = (await api('POST', '/api/auth/register', { phone: '0944000099', pin: 'carepin99', display_name: 'PicOnly' })).body.token;
  r = await api('POST', '/api/auth/billing/checkout', { cycle: 'monthly' }, who2);
  const open2 = r.body.open_payment?.id ?? r.body.payments?.[0]?.id;
  r = await api('POST', `/api/auth/billing/payments/${open2}/reference`, { reference: '', method: 'telebirr', receipt_image: pic }, who2);
  ok('picture without text reference accepted', r.status === 200, JSON.stringify(r.body).slice(0, 200));

  // Admin portal sees confirmed personal billing subscribers (aac_user_subs) as PRO and can extend/terminate them.
  r = await api('POST', `/api/admin/billing/payments/${open}`, { action: 'confirm' }, owner);
  ok('owner confirms Pic payment', r.status === 200);
  const picMe = await api('GET', '/api/auth/me', null, who);
  const picId = picMe.body.account.id;
  const admOv = await api('GET', '/api/admin/overview', null, owner);
  ok('admin overview counts aac_user_subs subscriber as PRO', admOv.status === 200 && admOv.body.counts.pro >= 1, JSON.stringify(admOv.body?.counts));
  const admPro = await api('GET', '/api/admin/users?tab=pro', null, owner);
  ok('admin users PRO tab lists aac_user_subs subscriber', admPro.body.users?.some((u) => u.id === picId && u.tier === 'pro'), JSON.stringify(admPro.body));
  const ext = await api('POST', `/api/admin/users/${picId}/subscription`, { action: 'extend', days: 10 }, owner);
  ok('admin extends aac_user_subs subscription', ext.status === 200 && ext.body.user?.subscription?.days_left >= 39, JSON.stringify(ext.body));
  const term = await api('POST', `/api/admin/users/${picId}/subscription`, { action: 'terminate' }, owner);
  ok('admin terminates aac_user_subs subscription', term.status === 200 && term.body.user?.tier === 'free', JSON.stringify(term.body));
}

console.log(fails ? `\n${fails} FAILED` : '\nALL PASSED');
process.exit(fails ? 1 : 0);
