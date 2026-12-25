const C = require('../www/core.js'), a = require('assert'), N = '2026-12-23';
const debt = o => ({ id: 'a', dir: 'out', kind: 'debt', person: 'محمد', amount: 100000, plan: { type: 'inst', first: '2026-12-01', every: 'm' }, sched: [], pays: [], ...o });
a.equal(C.fmt(123456789), '1,234,567.89'); a.equal(C.fmt(100000), '1,000'); a.equal(C.toFils('١٬٢٥٠٫٥'), 125050); a.equal(C.toFils('1,250.75'), 125075);
a.equal(C.addMonths('2026-12-31', 2), '2027-02-28'); a.equal(C.addMonths('2027-12-31', 2), '2028-02-29');
for (const [t, n] of [[100000, 3], [100001, 7], [50, 4], [999999, 12]]) { const s = C.makeSched(t, n, '2027-01-31', 'm'); a.equal(C.sum(s, r => r.amount), t); a.equal(s.length, n); a(s.every(r => r.amount > 0)); }
a.deepEqual(C.makeSched(100000, 3, '2027-01-31', 'm').map(r => r.due), ['2027-01-31', '2027-02-28', '2027-03-31']);
let d = debt({ sched: C.makeSched(100000, 4, '2026-11-01', 'm'), pays: [{ amount: 30000 }] }), c = C.calc(d, N);
a.deepEqual(c.rows.map(r => r.status), ['done', 'late', 'ok', 'ok']); a.equal(c.late, 20000); a.equal(c.left, 70000); a.equal(c.next.i, 1);
d.pays.push({ amount: 70000 }); a.equal(C.calc(d, N).status, 'done');
// زيادة مبلغ على نفس الشخص
const mk = o => debt({ date: '2026-11-01', adds: [{ id: 'x1', date: '2026-11-01', amount: 100000, note: '' }], sched: C.makeSched(100000, 2, '2026-12-01', 'm'), pays: [{ id: 'p', date: '2026-12-01', amount: 60000, note: '' }], ...o }), add = () => ({ id: 'x2', date: N, amount: 50000, note: 'ثاني' });
let u = C.topUp(mk(), add(), 'new', 1, '2027-02-10', 'm', N); a.equal(u.amount, 150000); a.equal(C.sum(u.sched, r => r.amount), 150000); a.equal(C.calc(u, N).left, 90000); a.deepEqual(u.sched.map(r => r.due), ['2026-12-01', '2027-01-01', '2027-02-10']);
a.deepEqual(C.history(u).map(e => [e.t, e.n, e.balance]), [['add', 1, 100000], ['pay', 0, 40000], ['add', 2, 90000]]);
C.dropAdd(u, 'x2'); a.equal(u.amount, 100000); a.deepEqual(u.sched, mk().sched); a.equal(C.dropAdd(u, 'x1').adds.length, 1);
u = C.topUp(mk(), add(), 'all', 3, '2027-01-05', 'm', N); let q0 = C.calc(u, N); a.equal(q0.total, 150000); a.equal(q0.left, 90000); a.deepEqual(q0.rows.filter(r => r.left).map(r => [r.due, r.left]), [['2027-01-05', 30000], ['2027-02-05', 30000], ['2027-03-05', 30000]]);
u = C.topUp(mk({ plan: { type: 'open', first: N, every: 'm' }, sched: [] }), add(), 'open', 1, N, 'm', N); a.equal(C.calc(u, N).left, 90000); a.equal(u.plan.type, 'open');
u = C.topUp(mk({ plan: { type: 'open', first: N, every: 'm' }, sched: [] }), add(), 'all', 2, '2027-01-05', 'm', N); a.equal(u.plan.type, 'inst'); a.equal(C.calc(u, N).left, 90000); a.equal(C.calc(u, N).total, 150000);
u = C.topUp(mk({ pays: [{ id: 'p', date: N, amount: 100000 }] }), add(), 'new', 1, '2027-02-10', 'm', N); a.equal(C.calc(u, N).left, 50000); a.equal(C.calc(u, N).next.due, '2027-02-10');
const oldRec = C.clean({ debts: [{ id: 'z', amount: 700, date: '2026-01-02', plan: { type: 'open' } }], circles: [] }).debts[0]; a.equal(oldRec.adds.length, 1); a.equal(oldRec.adds[0].amount, 700); a.equal(oldRec.adds[0].date, '2026-01-02');
// تم السداد
u = C.finish(mk(), 'f', '2026-12-20', N, ''); a.equal(C.calc(u, N).status, 'done'); a.equal(C.doneDate(u), '2026-12-20'); a.equal(u.pays[1].amount, 40000); a.equal(C.finish(u, 'g', N, N, '').pays.length, 2);
a.equal(C.clean({ debts: [u], circles: [] }).debts[0].pays[1].fin, true); C.reopen(u); a.equal(C.calc(u, N).left, 40000); a.equal(C.doneDate(mk({ pays: [] })), '');
C.finish(u, 'f', N, N, ''); C.topUp(u, add(), 'new', 1, '2027-02-10', 'm', N); a.equal(C.calc(u, N).left, 50000);
// عن غيري
const [vo, vi] = C.viaPair('v1', 500000, 'أخوي', 'خالد', '2026-12-01', '', C.makeSched(500000, 2, '2027-01-01', 'm'), 'm'); a.equal(vo.dir, 'out'); a.equal(vi.plan.type, 'inst'); vo.sched[0].amount++; a.equal(vi.sched[0].amount, 250000); vo.sched[0].amount--;
const vs = { debts: [vo, vi, debt({ sched: C.makeSched(100000, 1, '2027-01-01', 'm') })], circles: [] }; let vt = C.totals(vs, N); a.deepEqual([vt.in, vt.out, vt.viaIn, vt.viaOut], [0, 100000, 500000, 500000]); a.equal(C.events(vs, N, '2027-01-01').filter(e => e.via).length, 2);
C.viaTopUp(vo, vi, { id: 'z', date: N, amount: 100000, note: '' }, 'new', 1, '2027-05-01', 'm', N); a.equal(vo.amount, 600000); a.equal(vi.sched.length, 3); C.dropAdd(vo, 'z'); C.dropAdd(vi, 'z'); a.equal(vi.amount, 500000);
C.setAmount(vi, 300000, N); a.deepEqual(vi.sched.map(r => r.amount), [150000, 150000]); C.setAmount(vi, 500000, N);
const vm = C.viaPair('v2', 1000, 'أ', 'ب', N, '', null, 'm'); a.equal(vm[0].plan.type, 'open'); C.viaTopUp(vm[0], vm[1], { id: 'q', date: N, amount: 500, note: '' }, 'new', 1, N, 'm', N); a.equal(C.calc(vm[0], N).left, 1500);
let vc = C.clean(JSON.parse(JSON.stringify(vs))); a.equal(vc.debts.filter(d => d.via === 'v1').length, 2); vc = C.clean({ debts: [vo], circles: [] }); a.equal(vc.debts[0].via, undefined);
let vq = C.parseQuick('أخذت من أخوي 5000 وعطيتها خالد الشهر الجاي', N); a.deepEqual([vq.via, vq.amount, vq.from, vq.to, vq.due], [true, 500000, 'أخوي', 'خالد', '2027-01-23']); vq = C.parseQuick('تسلفت من سالم وعطيت محمد 300', N); a.deepEqual([vq.via, vq.amount, vq.from, vq.to], [true, 30000, 'سالم', 'محمد']);
// متكرر
d = C.normRepeat(debt({ amount: 5000, plan: { type: 'repeat', first: '2026-11-05', every: 'm' } }), N);
a.deepEqual(d.sched.map(r => r.due), ['2026-11-05', '2026-12-05', '2027-01-05']);
d.pays = [{ amount: 15000 }]; C.normRepeat(d, N); a.equal(d.sched.length, 4); d.pays = [{ amount: 10000 }]; C.normRepeat(d, N); a.equal(d.sched.length, 3); a.equal(C.calc(d, N).late, 0);
C.stopRepeat(d, N); C.normRepeat(d, N); a.equal(d.sched.length, 2); a.equal(C.calc(d, N).status, 'done');
// جمعية: 10 أعضاء × 1000، دوري الثالث
const turns = Array.from({ length: 10 }, (_, i) => ({ id: 't' + i, name: 'م' + i, me: i === 2 }));
let j = { id: 'j', name: 'العائلة', share: 100000, start: '2026-10-01', every: 'm', role: 'member', exempt: false, turns, pays: { '0:t2': N, '1:t2': N, '2:t2': N }, got: {} };
let q = C.circleCalc(j, N); a.equal(q.payout, 1000000); a.equal(q.position, 300000); a.equal(q.focus.i, 2); a.equal(q.end, '2027-07-01');
j.got[2] = N; q = C.circleCalc(j, N); a.equal(q.position, -700000); a.equal(q.left, 700000); a.equal(q.focus.i, 3);
j.exempt = true; a.equal(C.circleCalc(j, N).payout, 900000); a.equal(C.circleCalc(j, N).myTotal, 900000); j.exempt = false;
const st = { debts: [debt({ sched: C.makeSched(100000, 2, '2026-12-01', 'm') }), debt({ id: 'b', dir: 'in', person: 'محمّد', plan: { type: 'once' }, sched: [{ due: '2027-01-10', amount: 40000 }], amount: 40000 })], circles: [j] };
a.deepEqual(C.totals(st, N), { in: 40000, out: 100000, inLate: 0, outLate: 50000, circle: -700000, viaIn: 0, viaOut: 0 });
a.equal(C.people(st, N).length, 1); a.equal(C.people(st, N)[0].net, -60000);
const f = C.cashflow(st, N, 3); a.deepEqual(f.map(x => [x.in, x.out]), [[0, 50000], [40000, 150000], [0, 100000]]);
const p = C.payoff([{ id: 1, left: 50000 }, { id: 2, left: 20000 }], 30000); a.equal(p.months, 3); a.deepEqual(p.order.map(x => [x.id, x.month]), [[2, 1], [1, 3]]);
// الكتابة السريعة
const Q = (t, e) => { const r = C.parseQuick(t, N); for (const k in e) a.deepEqual(r[k], e[k], t + ' → ' + k + ': ' + JSON.stringify(r)); };
Q('سلفت محمد 500 على 3 دفعات من يوم 25', { dir: 'in', amount: 50000, person: 'محمد', n: 3, due: '2026-12-25' });
Q('تسلفت من خالد الف درهم ارجعها الشهر الجاي', { dir: 'out', amount: 100000, person: 'خالد', due: '2027-01-23' });
Q('أطلب سالم ١٬٢٠٠ بعد أسبوع', { dir: 'in', amount: 120000, person: 'سالم', due: '2026-12-30' });
Q('عليّ لأحمد 3000 على دفعتين', { dir: 'out', amount: 300000, n: 2, person: 'أحمد' });
Q('أحمد عليه 250 يوم 5', { dir: 'in', amount: 25000, person: 'أحمد', due: '2027-01-05' });
Q('إيجار المكتب 2500 كل شهر', { amount: 250000, repeat: true, person: 'إيجار المكتب' });
Q('Sara owes me 300 next month', { dir: 'in', amount: 30000, person: 'Sara', due: '2027-01-23' });
Q('I owe Omar 900 in 3 payments', { dir: 'out', amount: 90000, person: 'Omar', n: 3 });
Q('محمد يطلبني 5 آلاف 15/2', { dir: 'out', amount: 500000, person: 'محمد', due: '2027-02-15' });
// استيراد ملوّث
const cl = C.clean({ debts: [null, { amount: 'x' }, { amount: 500, id: '"><img>', person: 5 }], circles: [{ share: 1, turns: [{ id: 'z' }], pays: { '0:zz': N, '0:z': 'bad' } }] });
a.equal(cl.debts.length, 1); a(/^[\w-]+$/.test(cl.debts[0].id)); a.deepEqual(cl.circles[0].pays, {}); a.equal(C.clean({}), null);
a(C.csv([['=1+1', -5]]).includes("'=1+1"));
console.log('كل الاختبارات نجحت');
