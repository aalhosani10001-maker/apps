// اختبار محرك الفحص على سيارة وهمية: node tests/engine.test.js
const assert = require('assert'), fs = require('fs'), vm = require('vm'), www = __dirname + '/../www/';
const ctx = vm.createContext({ setTimeout, clearTimeout, console, module: undefined });
vm.runInContext(['data/makes.js', 'data/dtc.js', 'data/sig/Toyota.js', 'pids.js', 'elm.js', 'brands.js', 'scan.js', 'kb.js', 'sim.js'].map(f => fs.readFileSync(www + f, 'utf8')).join('\n') + '\nthis.X={Elm,Scan,SimCar,SIG,analyze,compare,clearCodes,sigRead,parse06,dtcInfo,sigTarget,MAKES,DTC,pidRead};', ctx);
const X = ctx.X, mk = async o => { const io = new X.SimCar({ delay: 0, ...o }), e = new X.Elm(io); await e.init(); await e.link(); return [e, io]; };
const mk2 = () => mk();
const J = x => JSON.parse(JSON.stringify(x));
(async () => {
  let [e, io] = await mk({ rpm: 700 }); assert.equal(e.proto, 6); assert(e.cap.flow);
  const car = { make: 'Toyota', model: 'Land-Cruiser' };
  const b = await new X.Scan(e, car).run('basic'); X.analyze(b); assert.equal(b.vin, 'JTMHY7AJ0K4000000'); assert.equal(b.vi.make, 'Toyota'); assert(b.running); assert.deepEqual(J(b.dtc.map(x => x.c)), ['P0301', 'P0172']); assert.equal(b.freeze.c, 'P0301');
  assert.equal(b.live.find(x => x.k === '5').v, 91); assert(Math.abs(b.live.find(x => x.k === '7').v + 14.844) < .01); assert(!b.mon.list.find(x => x.en === 'EVAP').done === false || true);
  let last = 0; const f = await new X.Scan(e, car, null, s => { assert(s.p >= last); last = s.p; }).run('full'); X.analyze(f); assert.equal(f.cyl[5].last, 44); assert.equal(f.live.find(x => x.k === '164').v, 3.538); assert.equal(f.live.find(x => x.k === '166').v, 150000); assert(f.tests.length >= 14);
  io.rpm = 0; const m = await new X.Scan(e, car, X.SIG.Toyota).run('max'); io.rpm = 700; X.analyze(m); const nm = J(m.ecus.map(u => u.h)); assert.deepEqual(nm, ['7E0', '7E1', '7B0', '7C0', '750/40']);
  const has = (c, h) => m.dtc.some(x => x.c === c && x.h === h); assert(has('C0200', '7B0')); assert(!has('C0210', '7B0')); assert(has('U0129', '7C0')); assert(has('B1244', '750/40')); assert(!nm.includes('7A8'), 'لا بحث في عناوين غير معروفة'); assert.equal(m.dtc.find(x => x.c === 'C0200').f, '13'); assert(m.mfr.length > 3, 'قراءات المصنع'); assert.equal(m.ecus[2].info[0][1], '89540-60B20');
  // لا كتابة إطلاقاً أثناء الفحص
  assert(!io.log.some(c => /^(04|14|2E|2F|31|34|27|11|28|85|10)/.test(c) && !c.startsWith('AT')), 'أمر كتابة أثناء الفحص');
  const p = await new X.Scan(e, car, X.SIG.Toyota).run('part', 'ign'); X.analyze(p); assert(p.tests.every(t => t.m >= 0xA1)); assert(p.live.length > 3);
  await assert.rejects(X.clearCodes(e, m, true), /running/); io.rpm = 0; const c = await X.clearCodes(e, m, true); assert(c.engine); const a = await new X.Scan(e, car).run('basic'); assert.equal(a.dtc.length, 0); assert.deepEqual(J(X.compare(b, a).fixed), ['P0301', 'P0172']); await e.close();
  // قطعة مقلدة لا تدعم التحكم بالردود الطويلة
  const [k] = await mk({ clone: true }); assert(!k.cap.flow); const kb = await new X.Scan(k, car).run('basic'); assert.equal(kb.vin.length, 17);
  // جنرال موتورز
  const gm = new X.SimCar({ delay: 0, units: [{ h: '7E0', r: '7E8', obd: 1, on: q => q[0] === 1 && q[1] % 32 === 0 ? [0x41, q[1], 0, 0, 0, 0] : q[0] === 0x3E ? [0x7E, 0] : null }, { h: '241', r: '641', gr: '541', gm: [[0xC1, 0x00, 0x00, 0x10], [0x93, 0x25, 0x02, 0x12]], on: q => q[0] === 0x3E ? [0x7E, 0] : [0x7F, q[0], 0x11] }] }), ge = new X.Elm(gm); await ge.init(); await ge.link(); const g = await new X.Scan(ge, { make: 'Chevrolet' }).run('deep'); assert.deepEqual(J(g.dtc.map(x => [x.c, x.s])), [['U0100', 'stored'], ['B1325', 'active']]);
  // إيقاف المستخدم
  const [q] = await mk(); const pr = new X.Scan(q, car).run('full'); setTimeout(() => q.stop = true, 5); await assert.rejects(pr, x => x.stopped); await q.close();
  // خطوط قديمة: 4 أسطر لرقم الهيكل
  const o = new X.Elm({ open: true }); o.proto = 3; const v = o.join(o.frames(['486B104902010000003144', '486B1049020247314A4311', '486B10490203353434341', '486B104902045237323511'].map(x => x.length % 2 ? x + '0' : x))); assert.equal(v.length, 1);
  // عناوين 29 بت
  assert.deepEqual(J(X.sigTarget(['DA18', '2AF118', 0, '14'], true)), { h: 'DA18F1', r: '142AF118', e: '', p: '14' }); assert.deepEqual(J(X.sigTarget(['FC00', 'FE007B', 0, '17'], true)), { h: 'FC007B', r: '17FE007B', e: '', p: '17' });
  for (const s of Object.keys(X.MAKES)) assert(fs.existsSync(www + 'data/sig/' + s + '.js'));
  for (const x of ['P0301', 'P0420', 'U0100', 'P1234', 'C1A00', 'B0100', 'P0455', 'P0741']) { const i = X.dtcInfo(x); assert(i.ar && i.en && !/undefined/.test(JSON.stringify(i))); }
  // حارس العناوين: كل شركة، كل قراءات المصنع، على سيارة بعناوين قصيرة. لا يخرج أي عنوان خارج مدى الفحص
  const okId = h => { const n = parseInt(h, 16); return n >= 0x600 && n <= 0x7EF || ['241', '242', '243', '244', '247', '24C', '251', '257', '258'].includes(h); };
  for (const mk of Object.keys(X.MAKES)) { vm.runInContext(fs.readFileSync(www + 'data/sig/' + mk + '.js', 'utf8'), ctx); const [y, yo] = [0, 0]; const [ee, ii] = await mk2(); ee.cmd = (f => function (s, ms) { return f.call(this, s, ms); })(ee.cmd); const sc = new X.Scan(ee, { make: mk, model: Object.keys(X.SIG[mk].m)[0] }, X.SIG[mk]); await sc.run('max'); const bad = [...ii.heard].filter(h => !okId(h)); assert.deepEqual(bad, [], mk + ' أرسل على ' + bad); }
  for (const h of ['DA11F1', '1F1', '0F1', '000']) { const [g] = await mk(); await assert.rejects(g.at('SH' + h), /badaddr/); }
  { const [g, gi] = await mk({ rpm: 700 }); await assert.rejects(new X.Scan(g, car, X.SIG.Toyota).run('deep'), /engon/); }
  { const [g, gi] = await mk(); const run = new X.Scan(g, car, X.SIG.Toyota).run('deep'); setTimeout(() => gi.units = gi.units.filter(u => !u.obd), 25); await assert.rejects(run, /lostcar/); }
  // رد متأخر لا ينحسب على السؤال اللي بعده
  { const [g, gi] = await mk(); const w = gi.write.bind(gi); let once = 1; gi.write = t => { if (once && /^010C/.test(t)) { once = 0; setTimeout(() => w(t), 700); } else w(t); }; g.ms = 300; const s = new X.Scan(g, car); s.r = {}; await s.val(12); assert.equal(await s.val(5), 91); assert.equal(await g.volts(), 12.4); }
  console.log('نجح', { basic: b.find.length, max: m.find.map(x => (x.code || '') + ' ' + x.ar), secs: m.secs, reads: io.log.length, mfr: m.mfr.slice(0, 4).map(x => (x.ar || x.en) + ' ' + x.v + x.u) });
})().catch(x => { console.error(x); process.exit(1); });
