'use strict';
/* الحالة والحفظ والجسر مع الآيفون والاتصال بالقطعة */
const VERSION = '1.3.0', NATIVE = !!(window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.app);
const native = (cmd, d) => { if (NATIVE) window.webkit.messageHandlers.app.postMessage({ cmd, ...(d || {}) }); };
const LOG = [], log = m => { LOG.push(new Date().toISOString().slice(11, 19) + ' ' + m); if (LOG.length > 150) LOG.shift(); };
window.addEventListener('error', e => log('error: ' + e.message + ' @' + (e.filename || '').split('/').pop() + ':' + e.lineno));
window.addEventListener('unhandledrejection', e => log('promise: ' + (e.reason && e.reason.stack || e.reason)));
const blank = () => ({ v: 1, theme: 'auto', cars: [], car: '', scans: [], last: null, host: '192.168.0.10', port: 35000, cloud: { on: false }, gauges: ['12', '5', '6', '7', '14', '66'], tests: [] });
const cleanState = o => { const s = { ...blank(), ...(o && typeof o === 'object' ? o : {}) }; for (const k of ['cars', 'scans', 'gauges', 'tests']) if (!Array.isArray(s[k])) s[k] = []; if (!s.cloud || typeof s.cloud !== 'object') s.cloud = { on: false }; s.cars = s.cars.filter(c => c && c.id); s.scans = s.scans.filter(r => r && r.id && r.car && Array.isArray(r.dtc)); s.scans.forEach(r => ['live', 'tests', 'mfr', 'ecus', 'notes', 'find', 'cal'].forEach(k => { if (!Array.isArray(r[k])) r[k] = []; })); return s; };
let S = blank();
(() => { let t = window.__BOOT__; if (!t && !NATIVE) try { t = localStorage.getItem('kashif'); } catch (e) { /* متصفح يمنع الحفظ */ } if (t) try { S = cleanState(JSON.parse(t)); } catch (e) { log('load: ' + e); native('keepDamaged'); } })();
function save() {
  S.scans.forEach((r, i) => { if (i > 25 && r.raw) delete r.raw; }); if (S.scans.length > 200) S.scans.length = 200;
  const t = JSON.stringify(S); if (NATIVE) native('save', { json: t }); else try { localStorage.setItem('kashif', t); } catch (e) { log('save: ' + e); }
}
const $ = q => document.querySelector(q), esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const num = n => `<bdi class="n">${esc(n)}</bdi>`, en = s => s ? `<bdi class="en">${esc(s)}</bdi>` : '';
const MON = ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'];
const when = iso => { const d = new Date(iso); return `${d.getDate()} ${MON[d.getMonth()]} ${d.getFullYear()}، ${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`; };
const AR = { rpm: 'لفة', 'km/h': 'كم/س', km: 'كم', s: 'ثانية', min: 'دقيقة', V: 'فولت', '°C': 'درجة', kPa: 'كيلو باسكال', psi: 'رطل', bar: 'بار', 'g/s': 'جم/ث', 'L/h': 'لتر/س', L: 'لتر', A: 'أمبير', mA: 'ملي أمبير', Nm: 'نيوتن متر', ms: 'ملي ثانية', '°': 'درجة' };
const unit = u => AR[u] || u || '', fmt = v => typeof v === 'number' ? String(Math.abs(v) >= 100 ? Math.round(v) : Math.abs(v) >= 10 ? Math.round(v * 10) / 10 : Math.round(v * 100) / 100) : v;
const val = x => typeof x.v === 'number' ? `${num(fmt(x.v))} ${unit(x.u) === x.u && x.u ? num(x.u) : esc(unit(x.u))}` : esc(x.v);
const LVN = { basic: 'الفحص الأساسي', full: 'الفحص الدقيق', deep: 'الفحص العميق', max: 'الفحص الأعمق', part: 'فحص قسم' };
const scanName = r => r.level === 'part' ? 'فحص: ' + ((SECTIONS[r.part] || {}).ar || '') : LVN[r.level];
const carName = c => c ? [c.name || [MAKEAR[c.make] || c.make, (c.model || '').replace(/-/g, ' ')].filter(Boolean).join(' '), c.year].filter(Boolean).join(' ') : 'سيارة غير محددة';
const curCar = () => S.cars.find(c => c.id === S.car) || null;
let toastT; function toast(t) { const e = $('#toast'); clearTimeout(toastT); e.innerHTML = `<div>${esc(t)}</div>`; toastT = setTimeout(() => e.innerHTML = '', 4500); }
function giveFile(name, text, mime) { name = name.replace(/[^\p{L}\p{N} ._-]/gu, ' '); if (NATIVE) return native('share', { name, text }); const a = document.createElement('a'), u = URL.createObjectURL(new Blob([text], { type: mime })); a.href = u; a.download = name; document.body.append(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(u), 9e3); }
/** قراءات المصنع للشركة: ملف واحد يُحمّل عند الحاجة */
const loadSig = mk => new Promise(ok => { if (!mk || !MAKES[mk]) return ok(null); if (SIG[mk]) return ok(SIG[mk]); const s = document.createElement('script'); s.src = `data/sig/${mk}.js`; s.onload = () => ok(SIG[mk] || null); s.onerror = () => { log('sig ' + mk); ok(null); }; document.head.append(s); });

/* ————— الاتصال ————— */
const C = { st: 'off', dev: null, elm: null, devs: [], msg: '', demo: false, get busy() { return Job.cur ? Job.cur.name : ''; } };
/* عملية وحدة فقط تكلم القطعة. الجديدة توقف القديمة وتنتظرها، ولا يبقى قفل بلا صاحب */
const Job = {
  cur: null,
  start(name) { return Job.cur = { name, stop: false, at: Date.now() }; },
  async take(name) {
    for (let c; (c = Job.cur);) {
      if (c.name === 'scan' || c.name === 'clear') return null; c.stop = true;
      for (let i = 0; i < 150 && Job.cur === c; i++) await new Promise(k => setTimeout(k, 80));
      if (Job.cur === c) { log('job forced: ' + c.name); Job.cur = null; if (C.elm) C.elm.stop = true; }
    }
    return Job.start(name);
  },
  free(j) { if (j && Job.cur === j) Job.cur = null; }
};
/* قناة جديدة لكل اتصال: القديمة ما تقدر تكتب ولا تستقبل بعد ما تنتهي */
let IO = { open: false };
const newIO = () => { IO.open = false; const io = IO = { open: false, onData: null, write(t) { if (IO === io && io.open) native('write', { text: t }); } }; return io; };
const MSG = { off: 'البلوتوث مطفأ. شغّله من مركز التحكم.', denied: 'التطبيق ما عنده إذن البلوتوث. فعّله من إعدادات الآيفون ثم كاشف.', wifi: 'ما قدرنا نوصل للقطعة. تأكد أن الآيفون على شبكة القطعة، وأن إذن الشبكة المحلية مفعّل.', gone: 'انقطع الاتصال بالقطعة.', noserial: 'هذا الجهاز ما فيه قناة بيانات نعرفها، فغالباً مو قطعة فحص.', timeout: 'القطعة ما ردت. افصلها وركبها من جديد وجرّب.' };
function connect(d) {
  if (C.elm) C.elm.stop = true; if (Job.cur) Job.cur.stop = true; C.elm = null; C.io = null; newIO();
  C.st = 'go'; C.msg = 'نشبك مع القطعة'; C.dev = d; C.demo = !!d.demo; draw();
  if (d.demo) { const io = new SimCar({ rpm: 760 }); C.io = io; return ready(io); }
  native('connect', d.host ? { host: d.host, port: d.port } : { id: d.id });
}
async function ready(io) {
  const e = new Elm(io), mine = () => C.elm === e; if (C.elm) C.elm.stop = true;
  try {
    C.io = io; C.elm = e; C.msg = 'نتعرف على القطعة'; draw(); await e.init(); if (!mine()) return; C.msg = 'نكلم السيارة'; draw(); const known = !C.demo && !C.wide && S.last && S.last.id === C.dev.id && S.last.host === C.dev.host && S.last.proto; await e.link(undefined, C.wide ? ['0', '6', '7', '8', '9', '5', '4', '3'] : known ? [known, known] : undefined); C.wide = false; if (!mine()) return; C.msg = 'نقرأ رقم الهيكل'; draw();
    if (!C.demo) { S.last = { ...C.dev, proto: String(e.proto) }; save(); }
    const s = new Scan(e, {}); s.r = { dtc: [] }; await s.identity(); if (!mine()) return; C.st = 'on'; C.msg = ''; C.seen = Date.now(); if (!C.demo) matchCar(s.r.vi); draw();
  } catch (x) {
    if (!mine()) return; C.wide = false;
    log('ready: ' + x.message + ' | ' + (e ? e.raw.slice(-14).map(hideVin).join(' || ') : ''));
    if (x.message === 'nolink') { C.st = 'half'; C.msg = 'القطعة شابكة، بس السيارة ما ردت. افتح السويتش وتأكد أن القطعة داخلة للآخر.'; } else { drop(MSG[x.message] || (x.message === 'disconnected' ? MSG.gone : 'تعطل الاتصال: ' + x.message)); }
    draw();
  }
}
function drop(msg) { const was = C.elm; IO.open = false; if (was) was.stop = true; if (Job.cur) Job.cur.stop = true; C.io = null; C.st = 'off'; C.elm = null; C.demo = false; C.msg = msg || ''; native('disconnect'); draw(); }
/** هذا المصنع بهذه البداية من 2014 إلى 2020: إمبالا فقط */
const vinModel = v => /^2G11.{5}[EFGHJKL]/.test(v || '') ? 'Impala' : '';
function matchCar(v) {
  if (!v || v.vin.length !== 17) return; let c = S.cars.find(x => x.vin === v.vin);
  if (!c) { const cur = curCar(); if (cur && !cur.vin && (!v.make || cur.make === v.make)) { c = cur; c.vin = v.vin; if (!c.year && v.year) c.year = v.year; } else { c = { id: Date.now().toString(36), vin: v.vin, make: v.make, model: vinModel(v.vin), year: v.year || '', name: '' }; S.cars.push(c); toast(v.make ? `انضافت سيارة ${MAKEAR[v.make] || v.make}. اختر الموديل من صفحة السيارة.` : 'انضافت سيارة جديدة. حدد شركتها وموديلها.'); } }
  if (!c.model) c.model = vinModel(v.vin); S.car = c.id; save();
}
/* رسائل الآيفون */
function fromApp(k, d) {
  if (k === 'rx') { if (IO.open && IO.onData) IO.onData(d.t); return; }
  if (k === 'dev') { const i = C.devs.findIndex(x => x.id === d.id); if (i < 0) C.devs.push(d); else C.devs[i] = d; C.devs.sort((a, b) => b.ok - a.ok || b.rssi - a.rssi); if (window.V && V.devs) V.devs(); }
  else if (k === 'open') { if (C.st !== 'go' || IO.open) return log('open ignored'); IO.open = true; ready(IO); }
  else if (k === 'closed') { log('closed: ' + d.why + ' ' + (d.text || '')); if (C.st !== 'off' && !C.demo) drop(MSG[d.why] || MSG.gone); }
  else if (k === 'ble') { log('ble ' + d.why); C.msg = MSG[d.why] || ''; if (window.V && V.devs) V.devs(); }
  else if (k === 'cloud') Cloud.got(d); else if (k === 'imported') A.imported(d.json); else if (k === 'log' || k === 'error') log(k + ': ' + d.text);
}
/* نبضة كل 15 ثانية وقت الفراغ: تسأل القطعة نفسها فقط (لا ترسل شيئاً للسيارة). إذا سكتت، نقول مفصول بصدق */
async function beat() {
  if (C.st !== 'on' || C.demo || Job.cur || document.hidden) return; const j = Job.start('beat'), e = C.elm; let bad = false;
  try { e.stop = false; e.ms = 0; const v = await e.volts() || (j.stop ? 1 : await e.volts()); if (!v) bad = true; else if (v !== 1) e.cap.volt = v; } catch (x) { bad = !x.stopped; } finally { Job.free(j); }
  if (bad && C.elm === e && C.st === 'on') { log('beat lost'); drop('القطعة ما عادت ترد، فاعتبرناها مفصولة. اسحبها وركبها واشبك من جديد.'); }
}
setInterval(beat, 15000);
