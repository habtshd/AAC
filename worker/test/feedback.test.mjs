import { api } from './harness.mjs';
let fails = 0;
const ok = (name, cond, extra) => { if (cond) console.log('PASS', name); else { fails++; console.log('FAIL', name, extra ?? ''); } };

let r = await api('POST', '/api/auth/register', { phone: '0911000001', pin: 'adminpin1', display_name: 'Owner', admin_code: 'BOOT-1234' });
const owner = r.body.token;
r = await api('POST', '/api/auth/register', { phone: '0922000002', pin: 'carepin22', display_name: 'Selam' });
const cg = r.body.token;
r = await api('POST', '/api/auth/register', { phone: '0933000003', pin: 'carepin33', display_name: 'Other' });
const cg2 = r.body.token;

// ---- sending
r = await api('POST', '/api/auth/feedback', { category: 'problem', message: 'Nobody signed in' });
ok('anonymous sender refused', r.status === 401, JSON.stringify(r));
r = await api('POST', '/api/auth/feedback', { category: 'nonsense', message: 'Hello there' }, cg);
ok('bad category refused', r.status === 400);
r = await api('POST', '/api/auth/feedback', { category: 'problem', message: 'hi' }, cg);
ok('too short refused', r.status === 400);
r = await api('POST', '/api/auth/feedback', { category: 'problem', message: 'x'.repeat(2001) }, cg);
ok('too long refused', r.status === 400);
r = await api('POST', '/api/auth/feedback', { category: 'praise', message: 'Lovely app', rating: 9 }, cg);
ok('bad rating refused', r.status === 400);

r = await api('POST', '/api/auth/feedback', { category: 'problem', message: 'The Amharic voice is too quiet', rating: 3, app_version: '1.2.3', account_id: 'AC-FAKE', sender_name: 'Fake' }, cg);
ok('send feedback', r.status === 201 && r.body.ok === true, JSON.stringify(r));
const f1 = r.body.id;
r = await api('POST', '/api/auth/feedback', { category: 'suggestion', message: 'Add more food pictures' }, cg2);
ok('second sender', r.status === 201);

// ---- rate limit: 5 per hour per sender (cg already sent 1)
for (let i = 0; i < 4; i++) await api('POST', '/api/auth/feedback', { category: 'question', message: `question number ${i}` }, cg);
r = await api('POST', '/api/auth/feedback', { category: 'question', message: 'one too many' }, cg);
ok('6th message in an hour is limited', r.status === 429, JSON.stringify(r));
r = await api('POST', '/api/auth/feedback', { category: 'question', message: 'other person unaffected' }, cg2);
ok('limit is per sender', r.status === 201);

// ---- only the owner reads
r = await api('GET', '/api/admin/feedback', null, cg);
ok('caregiver cannot read feedback', r.status === 403);
r = await api('GET', '/api/admin/feedback');
ok('signed-out cannot read feedback', r.status === 401);
r = await api('POST', `/api/admin/feedback/${f1}`, { action: 'delete' }, cg);
ok('caregiver cannot delete feedback', r.status === 403);

r = await api('GET', '/api/admin/feedback', null, owner);
ok('owner lists feedback', r.status === 200 && r.body.total === 7 && r.body.counts.new === 7, JSON.stringify(r.body.counts));
const mine = r.body.items.find((i) => i.id === f1);
ok('sender comes from the server, not the body', mine.sender.name === 'Selam' && mine.sender.id !== 'AC-FAKE' && mine.sender.kind === 'account', JSON.stringify(mine.sender));
ok('phone is masked', mine.sender.phone === '***002', mine.sender.phone);
ok('rating and version kept', mine.rating === 3 && mine.app_version === '1.2.3');
ok('average rating', r.body.counts.average_rating === 3 && r.body.counts.rated === 1);

r = await api('GET', '/api/admin/feedback?category=suggestion', null, owner);
ok('filter by category', r.body.total === 1 && r.body.items[0].category === 'suggestion');
r = await api('GET', '/api/admin/feedback?q=amharic', null, owner);
ok('search message', r.body.total === 1 && r.body.items[0].id === f1);
r = await api('GET', '/api/admin/feedback?q=%25', null, owner);
ok('search escapes wildcards', r.body.total === 0, JSON.stringify(r.body.total));

// ---- live badge
r = await api('GET', '/api/admin/live', null, owner);
ok('live poll carries unread feedback', r.status === 200 && r.body.feedback_new === 7, JSON.stringify(r.body.feedback_new));

// ---- triage
r = await api('POST', `/api/admin/feedback/${f1}`, { action: 'update', status: 'bogus' }, owner);
ok('bad status refused', r.status === 400);
r = await api('POST', `/api/admin/feedback/${f1}`, { action: 'update' }, owner);
ok('empty update refused', r.status === 400);
r = await api('POST', `/api/admin/feedback/${f1}`, { action: 'update', status: 'read', note: 'Checking the voice volume' }, owner);
ok('mark read with note', r.status === 200);
r = await api('GET', '/api/admin/feedback?status=read', null, owner);
ok('status filter', r.body.total === 1 && r.body.items[0].admin_note === 'Checking the voice volume');
r = await api('POST', `/api/admin/feedback/${f1}`, { action: 'update', status: 'resolved' }, owner);
r = await api('GET', '/api/admin/feedback?status=resolved', null, owner);
ok('resolved keeps the earlier note', r.body.total === 1 && r.body.items[0].admin_note === 'Checking the voice volume');
r = await api('POST', '/api/admin/feedback/999999', { action: 'update', status: 'read' }, owner);
ok('unknown id is 404', r.status === 404);

r = await api('POST', `/api/admin/feedback/${f1}`, { action: 'delete' }, owner);
ok('owner deletes', r.status === 200);
r = await api('GET', '/api/admin/feedback', null, owner);
ok('deleted is gone', r.body.total === 6 && !r.body.items.some((i) => i.id === f1));

console.log(fails ? `${fails} FAILED` : 'ALL PASSED');
process.exit(fails ? 1 : 0);
