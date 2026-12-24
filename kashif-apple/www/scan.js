'use strict';
/* مراحل الفحص: أساسي، دقيق، عميق، أعمق، وفحص قسم مختار. قراءة فقط، والكتابة الوحيدة هي مسح الأعطال بطلب صريح. */
const LV = { basic: 1, full: 2, deep: 3, max: 4, part: 2 };
const NRC = { 0x10: 'رفض عام', 0x11: 'الخدمة غير مدعومة', 0x12: 'النوع غير مدعوم', 0x13: 'صيغة غير مقبولة', 0x21: 'مشغول', 0x22: 'الشروط غير متوفرة', 0x31: 'غير متاح', 0x33: 'يحتاج رمز أمان من الشركة', 0x34: 'يحتاج توثيق من الشركة', 0x7E: 'غير متاح في هذا الوضع', 0x7F: 'غير متاح في هذا الوضع' };
const dtcName = (a, b) => 'PCBU'[a >> 6] + (a >> 4 & 3) + (a & 15).toString(16).toUpperCase() + b.toString(16).toUpperCase().padStart(2, '0');
const ascii = a => a.filter(c => c > 31 && c < 127).map(c => String.fromCharCode(c)).join('').trim();
const pairs = d => { const o = []; for (let i = 0; i + 1 < d.length; i += 2) if (d[i] || d[i + 1]) o.push(dtcName(d[i], d[i + 1])); return o; };
/* حالة العطل حسب بتات المعيار الحديث */
const stU = s => s & 8 ? (s & 1 ? 'active' : 'stored') : s & 1 ? 'active' : s & 4 ? 'pending' : '';

class Scan {
  constructor(elm, car, sigs, on) { this.e = elm; this.car = car || {}; this.sigs = sigs; this.on = on || (() => {}); this.t0 = Date.now(); }
  step(p, text) { this.p = Math.max(this.p || 0, Math.min(1, p)); this.on({ p: this.p, text }); }
  add(o) { this.r.dtc.some(x => x.c === o.c && x.ecu === o.ecu && x.s === o.s) || this.r.dtc.push(o); }
  async run(level, part) {
    const e = this.e, L = LV[level], sec = part && SECTIONS[part]; e.raw.length = 0;
    const r = this.r = { id: this.t0.toString(36), at: new Date(this.t0).toISOString(), level, part: part || '', car: { ...this.car }, adapter: e.cap.id, stn: e.cap.stn || '', proto: e.pn || '', volts: await e.volts(), vin: '', ecus: [], dtc: [], live: [], tests: [], mfr: [], notes: [] };
    if (L >= 3 && !e.can) { r.notes.push('السيارة تستخدم لغة قديمة، والفحص العميق يحتاج لغة أحدث. تم الفحص الدقيق فقط.'); }
    const deep = L >= 3 && e.can;
    this.step(.02, 'هوية السيارة'); await this.identity();
    const sp = await this.val(13), rp = await this.val(12); r.running = rp > 300; r.speed = sp;
    if (deep && sp > 0) throw new Error('moving');
    if (deep && r.volts && r.volts < 11.9) throw new Error('lowbatt');
    this.step(.06, 'أعطال المحرك والجير'); await this.codes(deep ? .1 : .2);
    if (level === 'basic') { await this.live([4, 5, 6, 7, 8, 9, 11, 12, 13, 15, 16, 17, 33, 47, 48, 49, 66, 70], .2, .95); }
    else if (sec) { await this.live(sec.pids, .15, .35); if (e.can) await this.mode06(.35, .5, sec.mid); }
    else { await this.live(null, deep ? .1 : .2, deep ? .2 : .6); if (e.can) await this.mode06(deep ? .2 : .6, deep ? .28 : .9); else await this.oldTests(); await this.performance(); }
    if (deep) { const mid = level === 'max' ? .7 : .72; await this.modules(level === 'max', .28, mid); await this.maker(null, mid, .98, level === 'max'); }
    else if (sec && e.can) { if (sec.ecu) await this.modules(false, .5, .75, sec.ecu); await this.maker(sec.sig, .75, .98); }
    r.volts2 = await e.volts(); r.secs = Math.round((Date.now() - this.t0) / 1000); r.raw = e.raw.join('\n').slice(-90000);
    this.step(1, 'اكتمل'); return r;
  }
  async val(p) { const a = await this.e.obd('01' + hex(p)), x = this.best(a); const v = x && pidRead(p, x.d)[0]; return v ? v.v : null; }
  best(a) { return a.find(x => /7E8$|F110$|^10$/.test(x.id)) || a[0]; }
  async supported(sv, max = 0xE0, tail = '') { // خرائط الأرقام المدعومة، لكل كمبيوتر
    const out = {}; for (let b = 0; b <= max; b += 0x20) {
      const a = await this.e.obd(sv + hex(b) + tail); let more = false;
      for (const x of a) { const d = tail ? x.d.slice(1) : x.d; for (let i = 0; i < 32; i++) if (d[i >> 3] >> (7 - i % 8) & 1) { const n = b + i + 1; if (n % 32) (out[x.id] = out[x.id] || new Set()).add(n); else more = true; } }
      if (!more) break;
    } return out;
  }
  async identity() {
    const e = this.e, r = this.r, old = !e.can && e.proto !== 0;
    const a = await e.obd('0902'); let v = '';
    for (const x of a) { const s = ascii(old ? x.d.slice(1) : x.d.slice(1)); if (s.length >= 17 && !v) v = s.slice(-17); }
    r.vin = v; r.vi = v ? vinInfo(v) : null;
    const cal = await e.obd('0904'); r.cal = cal.map(x => ({ id: x.id, v: (ascii(x.d.slice(1).map(c => c || 32)).match(/\S+/g) || []).join(' ') })).filter(x => x.v);
    if (e.can) { const nm = await e.obd('090A'); nm.forEach(x => { const c = r.cal.find(y => y.id === x.id), n = ascii(x.d.slice(1).map(c => c || 32)).replace(/\s+/g, ' '); if (c) c.n = n; }); }
  }
  async codes(to) {
    const e = this.e, r = this.r, p0 = this.p;
    const m = await e.obd('0101'); const b = this.best(m); if (b) r.mon = monitors(b.d); r.engines = m.map(x => x.id);
    r.mil = m.some(x => x.d[0] & 128);
    for (const [sv, s] of [['03', 'stored'], ['07', 'pending'], ['0A', 'permanent']]) {
      this.step(p0 + (to - p0) * ({ '03': .3, '07': .6, '0A': .8 })[sv], 'أعطال المحرك والجير');
      const rs = await e.obd(sv); if (sv === '03') r.std = rs.map(x => x.id);
      for (const x of rs) pairs(e.can ? x.d.slice(1) : x.d).forEach(c => this.add({ c, s, ecu: this.obdName(x.id) }));
    }
    if (r.dtc.some(x => x.s === 'stored')) { // لقطة لحظة العطل
      const f = await e.obd('020200'), y = this.best(f); if (y && y.d.length > 2 && (y.d[1] || y.d[2])) {
        r.freeze = { c: dtcName(y.d[1], y.d[2]), v: [] };
        for (const p of [4, 5, 6, 7, 11, 12, 13, 15, 16, 17]) { const z = this.best(await e.obd('02' + hex(p) + '00')); if (z) r.freeze.v.push(...pidRead(p, z.d.slice(1))); }
      }
    }
  }
  obdName(id) { const n = parseInt(id.slice(-2), 16); if (/^7E[89A-F]$/.test(id)) { const b = BASE[parseInt(id, 16) - 0x7E8], y = ecuName(b.h, this.car.make, this.selfName(b.h)); return y ? y[0] : b.n; } return n === 0x18 || n === 0x1E || n === 0x1D ? 'الجير' : 'المحرك'; }
  selfName(h) { const c = (this.r.cal || []).find(x => x.id === off(8)(h)); return c && c.n; }
  async live(list, from, to) {
    const e = this.e, r = this.r, sup = await this.supported('01'); r.sup = Object.fromEntries(Object.entries(sup).map(([k, v]) => [k, v.size]));
    const all = [...new Set(Object.values(sup).flatMap(s => [...s]))].filter(p => PIDS[p] && (!list || list.includes(p))).sort((a, b) => a - b);
    for (let i = 0; i < all.length; i++) { this.step(from + (to - from) * i / all.length, 'القراءات الحية'); const x = this.best(await e.obd('01' + hex(all[i]))); if (x) r.live.push(...pidRead(all[i], x.d)); }
    r.pids = all;
  }
  async mode06(from, to, want) {
    const e = this.e, r = this.r, sup = await this.supported('06'); const all = [...new Set(Object.values(sup).flatMap(s => [...s]))].filter(m => !want || want(m));
    for (let i = 0; i < all.length; i++) { this.step(from + (to - from) * i / all.length, 'فحوصات المصنع الداخلية'); for (const x of await e.ask('06' + hex(all[i])).then(y => y.all)) if (x.d[0] === 0x46 && !x.bad) r.tests.push(...parse06(x.d.slice(1)).filter(t => t.run)); }
  }
  async oldTests() { this.r.notes.push('فحوصات المصنع الداخلية تختلف في السيارات القديمة، فما تنقرأ هنا.'); }
  async performance() { // كم مرة اكتمل كل فحص
    const e = this.e; if (!e.can) return; const x = this.best(await e.obd('0908')); if (!x || x.d.length < 9) return; const d = x.d.slice(1), n = ['', '', 'دبة التلوث صف 1', 'دبة التلوث صف 2', 'حساس الأكسجين صف 1', 'حساس الأكسجين صف 2', 'تدوير العادم أو توقيت الصمامات', 'الهواء الثانوي', 'بخار الوقود'];
    this.r.perf = { ign: w(d, 2), cond: w(d, 0), list: [] }; for (let i = 2; i < 9 && i * 4 - 4 + 3 < d.length; i++) { const k = 4 + (i - 2) * 4; if (d[k + 3] !== undefined && w(d, k + 2)) this.r.perf.list.push({ ar: n[i], n: w(d, k), of: w(d, k + 2) }); }
  }
  // ———— كل كمبيوترات السيارة ————
  async modules(sweep, from, to, only) {
    const e = this.e, r = this.r, B = brandOf(this.car.make); let list = [...BASE, ...B.m];
    if (e.b29) list = list.filter(m => m.h.length > 3).concat(x29('10|المحرك|Engine\n18|الجير|Transmission').filter(m => !B.m.some(q => q.h === m.h)));
    else if (B !== BR.honda && B !== BR.chr) list = list.filter(m => m.h.length === 3);
    if (only) list = list.filter(m => only.test(m.n));
    const mid = sweep ? from + (to - from) * .45 : to, seen = new Set();
    for (let i = 0; i < list.length; i++) {
      const m = { ...list[i] }, y = ecuName(m.h, this.car.make, this.selfName(m.h)); if (y && !m.e) [m.n, m.en] = y; this.step(from + (mid - from) * i / list.length, 'كمبيوتر: ' + m.n);
      const u = await this.unit(m, B); if (u) { r.ecus.push(u); seen.add(m.h + m.e); }
    }
    if (!sweep || e.b29) return;
    // بحث عن كمبيوترات غير معروفة: سؤال «هل أنت موجود؟» فقط
    const ids = []; for (const [a, b] of B.sweep) for (let h = a; h <= b; h++) { const s = h.toString(16).toUpperCase(); if (h !== 0x7DF && !seen.has(s) && !list.some(m => m.h === s && !m.e) && !list.some(m => m.r === s)) ids.push(s); }
    const found = []; await e.time('14'); let noisy = 0;
    for (let i = 0; i < ids.length; i++) {
      if (i % 6 === 0) this.step(mid + (to - mid) * .7 * i / ids.length, `بحث شامل ${i} من ${ids.length}`);
      await e.raw1(false); await e.at('SH' + ids[i]); if (!i) { await e.at('FCSM0'); await e.at('CF400'); await e.at('CM400'); } e.hdr = '';
      const fr = e.frames(await e.cmd('3E00', 3000)); if (fr.length > 6 && ++noisy > 2) { r.notes.push('حركة البيانات في المنفذ عالية، فتوقف البحث الشامل قبل نهايته.'); break; }
      const y = fr.find(f => (f.d[0] === 2 && f.d[1] === 0x7E) || (f.d[0] === 3 && f.d[1] === 0x7F && f.d[2] === 0x3E) || (f.d[0] === 1 && f.d[1] === 0x7E)); if (y && y.id !== ids[i]) found.push({ h: ids[i], r: y.id, e: '', n: 'كمبيوتر ' + ids[i], en: 'Module ' + ids[i] });
    }
    await e.time('32'); await e.functional(true);
    for (let i = 0; i < found.length; i++) { this.step(mid + (to - mid) * (.7 + .3 * i / found.length), found[i].n); const u = await this.unit(found[i], B, true); if (u) r.ecus.push(u); }
  }
  /** قراءة كمبيوتر واحد: موجود؟ أعطاله؟ نسخة برنامجه؟ */
  async unit(m, B, known) {
    const e = this.e, gm = B.gm && /^2/.test(m.h); await e.time('19');
    let a = await e.one('3E00', m); if (a.none && !known) { a = await e.one('3E', m); if (a.none) return null; }
    await e.time('32'); const u = { h: m.h + (m.e ? '/' + m.e : ''), n: m.n, en: m.en, codes: 0, info: [], read: false };
    if (gm) await this.gmCodes(m, u); else {
      let y = await e.one('1902FF', m);
      if (y.nrc === 0x31 || y.nrc === 0x12) { const z = await e.one('19020D', m); if (z.d) y = z; }
      if (y.d) { u.read = true; for (let i = 3; i + 3 < y.d.length; i += 4) { const s = stU(y.d[i + 3]); if (s && (y.d[i] || y.d[i + 1])) this.code(u, dtcName(y.d[i], y.d[i + 1]), s, y.d[i + 2]); } if (y.bad) this.r.notes.push(`رد ${m.n} وصل ناقصاً. أعد الفحص للتأكد.`); }
      else {
        let k = await e.one('1802FF00', m); if (!k.d) k = await e.one('1800FF00', m);
        if (k.d) { u.read = true; for (let i = 2; i + 2 < k.d.length; i += 3) if (k.d[i] || k.d[i + 1]) this.code(u, dtcName(k.d[i], k.d[i + 1]), k.d[i + 2] & 0x20 && (k.d[i + 2] & 0x60) === 0x60 ? 'active' : 'stored'); }
        else if (B.kwp13) { k = await e.one('1380', m); if (k.d) { u.read = true; const b = k.d.slice(1); pairs(b.length % 2 ? b.slice(1) : b).forEach(c => this.code(u, c, 'stored')); } }
      }
      if (!u.read) u.why = NRC[y.nrc] || 'لا يسمح بقراءة أعطاله من هذا المنفذ';
    }
    // أرقام البرنامج والقطعة: المهم منها فقط
    for (const [q, n] of gm ? [['1AC1', 'رقم البرنامج'], ['1ACB', 'رقم القطعة']] : [['22F188', 'رقم البرنامج'], ['22F189', 'نسخة البرنامج'], ['22F187', 'رقم القطعة'], ['22F191', 'رقم العتاد'], ['22F197', 'اسم النظام'], ['1A88', 'رقم البرنامج']]) {
      if (q === '1A88' && u.info.length) continue; const y = await e.one(q, m); if (!y.d) { if (y.nrc === 0x11 && q === '22F188') { const z = await e.one('1A88', m); if (z.d) u.info.push(['رقم البرنامج', ascii(z.d.slice(2)) || hx(z.d.slice(2))]); break; } continue; }
      const d = y.d.slice(q.length / 2), s = ascii(d), v = gm && d.length === 4 ? String(d.reduce((x, b) => x * 256 + b, 0)) : s.length >= d.length * .6 && s ? s : hx(d); if (v && !/^F+$|^0+$/.test(v)) u.info.push([n, v.slice(0, 40)]);
    }
    return u;
  }
  code(u, c, s, ft) { u.codes++; const o = { c, s, ecu: u.n, h: u.h }; if (ft) o.f = hex(ft); this.add(o); }
  async gmCodes(m, u) { // جنرال موتورز: الأعطال تصل أسطراً مستقلة من عنوان ثانٍ
    const e = this.e, t = { h: m.h, r: off(0x300)(m.h), e: '' }; await e.target(t); await e.raw1(true); await e.time('64');
    const fr = e.frames(await e.cmd('03A98112', 6000)).filter(f => f.d[0] === 0x81); await e.raw1(false); await e.time('32');
    if (fr.length) { u.read = true; for (const f of fr) if (f.d[1] || f.d[2]) this.code(u, dtcName(f.d[1], f.d[2]), f.d[4] & 2 ? 'active' : 'stored', f.d[3]); } else u.why = 'لا يسمح بقراءة أعطاله من هذا المنفذ';
  }
  /** قراءات المصنع الخاصة بالموديل من قاعدة البيانات المفتوحة */
  async maker(rx, from, to, all) {
    const e = this.e, r = this.r, L = sigList(this.sigs, this.car.model).filter(c => !rx || c[5].some(s => rx.test(s[0]))); if (!L.length) { r.notes.push('ما عندنا قراءات مصنع خاصة لهذا الموديل، فاعتمدنا القراءات القياسية.'); return; }
    const by = {}; L.forEach(c => (by[c.slice(0, 4).join('/')] = by[c.slice(0, 4).join('/')] || []).push(c)); const G = Object.values(by), total = L.length; let k = 0; const t0 = Date.now(), cap = (all ? 12 : rx ? 3 : 6) * 60e3;
    for (const g of G) {
      const t = sigTarget(g[0], e.b29); if (!t) { k += g.length; continue; } let miss = 0, hit = 0;
      const cells = {}; await e.time('19');
      for (const c of g) {
        k++; if (Date.now() - t0 > cap) { r.notes.push('وقفنا قراءات المصنع عند الحد الزمني. الباقي يظهر في فحص القسم المختار.'); return; }
        if (!hit && miss > 7) continue; if (k % 3 === 0) this.step(from + (to - from) * k / total, `قراءات المصنع ${k} من ${total}`);
        const y = await e.one(c[4], t); if (!y.d) { miss++; if (y.nrc !== undefined && miss < 8) miss -= .9; continue; } hit++; if (y.bad) continue;
        for (const s of sigRead(c, y.d.slice(c[4].length / 2))) r.mfr.push({ ...s, h: c[0], q: c[4] });
      }
    }
    await e.time('32');
    const u = {}; r.mfr = r.mfr.filter(x => { const q = x.en + x.v; if (u[q]) return false; return u[q] = true; });
  }
}
const sigList = (S, model) => { if (!S) return []; const m = S.m[model] || S.m['*'] || Object.values(S.m)[0] || []; return m.flatMap(x => Array.isArray(x) ? S.c.slice(x[0], x[1] + 1) : [S.c[x]]); };
/** عنوان الطلب حسب صيغة قاعدة البيانات */
function sigTarget(c, b29) {
  let [h, r, e, p] = c; e = e || ''; r = r || ''; if (h.length === 3) return b29 ? null : { h, r: r.length === 3 ? r : e ? '' : /^7[EF0-9A-F]/.test(h) ? off(8)(h) : '', e };
  p = p || '18'; const tail = h === 'FC00' ? r.slice(-2) : /^D0/.test(h) ? '35' : 'F1'; if (!tail) return null;
  return { h: h + tail, r: r.length === 8 ? r : r.length === 6 ? p + r : h.startsWith('DA') ? p + 'DAF1' + h.slice(2) : '', e, p };
}
/** فك بتات القراءة */
function sigRead(c, d) {
  const o = []; for (const [en, ar, bix = 0, len, mul = 1, div = 1, add = 0, sign = 0, lo = 0, hi = 0, unit = '', map = 0] of c[5]) {
    if (bix + len > d.length * 8) continue; let v = 0; for (let i = bix; i < bix + len; i++) v = v * 2 + (d[i >> 3] >> (7 - i % 8) & 1);
    if (sign && v >= 2 ** (len - 1)) v -= 2 ** len; const raw = v; v = v * mul / div + add;
    if (map) { if (map[raw] === undefined) continue; o.push({ ar: ar || '', en, v: map[raw], u: '' }); continue; }
    if (unit === '?') { o.push({ ar: ar || '', en, v: raw ? 'نعم' : 'لا', u: '' }); continue; }
    if ((hi && v > hi + 1e-6) || (lo !== hi && v < lo - 1e-6)) continue;
    let u = UNITS[unit] !== undefined ? UNITS[unit] : unit; if (unit === 'fahrenheit') { v = (v - 32) / 1.8; u = '°C'; } if (unit === 'miles') { v *= 1.609; u = 'km'; }
    o.push({ ar: ar || '', en, v: Math.round(v * 1000) / 1000, u });
  } return o;
}
const UNITS = { volts: 'V', celsius: '°C', percent: '%', degrees: '°', kilopascal: 'kPa', rpm: 'rpm', kilometersPerHour: 'km/h', amps: 'A', bars: 'bar', kilometers: 'km', newtonMeters: 'Nm', psi: 'psi', milliseconds: 'ms', seconds: 's', milliohms: 'mΩ', kilowatts: 'kW', ampereHours: 'Ah', milliamps: 'mA', ohms: 'Ω', gramsPerSecond: 'g/s', metersPerSecondSquared: 'm/s²', liters: 'L', megaohms: 'MΩ', watts: 'W', millimeters: 'mm', minutes: 'min', gravity: 'g', kilogramsPerHour: 'kg/h', millivolts: 'mV', hours: 'h', milligramsPerStroke: 'mg', kilowattHours: 'kWh', hertz: 'Hz', litersPerHour: 'L/h', meters: 'm' };
/** مسح الأعطال. all = كل الكمبيوترات التي وجدنا فيها أعطالاً */
async function clearCodes(e, scan, all) {
  const S = new Scan(e); const sp = await S.val(13), rp = await S.val(12); if (sp > 0) throw new Error('moving'); if (rp > 0) throw new Error('running');
  const out = { engine: (await e.ask('04')).all.some(x => x.d[0] === 0x44), units: [] };
  if (all && e.can) for (const u of scan.ecus.filter(x => x.codes && !/^2/.test(x.h))) { const [h, x] = u.h.split('/'), B = brandOf(scan.car.make), m = [...BASE, ...B.m].find(q => q.h === h && q.e === (x || '')) || { h, r: off(8)(h), e: '' }; const y = await e.one('14FFFFFF', m); out.units.push([u.n, !!y.d]); }
  await e.functional(true); return out;
}
if (typeof module !== 'undefined') module.exports = { Scan, dtcName, sigRead, sigList, sigTarget, clearCodes, NRC };
