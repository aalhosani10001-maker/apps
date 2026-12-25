'use strict';
/* الحالة، الحفظ، اللغة، والجسر مع تطبيق الآيفون */
const VERSION = '1.4.0', KEY = 'liwalay.data', NATIVE = !!(window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.app);
const native = (cmd, data) => { if (NATIVE) window.webkit.messageHandlers.app.postMessage({ cmd, ...(data || {}) }); };
const DEF = { lang: 'ar', theme: 'auto', name: '', remind: false, before: 1, hour: 9, lock: false, pin: '', lastBackup: '', monthly: 0 };
const blank = () => ({ v: 1, settings: { ...DEF }, debts: [], circles: [] });
const LOG = []; const log = m => { LOG.push(new Date().toISOString().slice(0, 19) + ' ' + m); if (LOG.length > 60) LOG.shift(); };
window.addEventListener('error', e => log('error: ' + e.message + ' @' + (e.filename || '').split('/').pop() + ':' + e.lineno));
window.addEventListener('unhandledrejection', e => log('promise: ' + e.reason));

let S = blank();
function applySettings(s) {
  const o = { ...DEF }, L = s || {};
  if (L.lang === 'en') o.lang = 'en'; if (['light', 'dark'].includes(L.theme)) o.theme = L.theme;
  o.name = String(L.name || '').slice(0, 60); o.remind = !!L.remind; o.before = [0, 1, 2, 3, 7].includes(L.before) ? L.before : 1; o.hour = L.hour >= 0 && L.hour < 24 ? L.hour | 0 : 9;
  o.lock = !!L.lock; o.pin = /^[0-9a-f]{1,16}$/.test(L.pin || '') ? L.pin : ''; o.lastBackup = Core.validDate(L.lastBackup) ? L.lastBackup : ''; o.monthly = L.monthly > 0 ? Math.round(L.monthly) : 0;
  return o;
}
function readRaw(text) { const c = Core.clean(JSON.parse(text)); if (c) c.settings = applySettings(c.settings); return c; }
let loadFailed = false;
/* الخزنة: حفظ تلقائي يبقى بعد حذف التطبيق (آيفون). VAULT = نسخة سابقة تنتظر قرار المستخدم */
let VSTATE = window.__VAULTAT__ ? { at: window.__VAULTAT__ } : {}, VAULT = null;
const hasData = s => s.debts.length + s.circles.length > 0;
(function load() {
  if (window.__VAULT__) try { VAULT = readRaw(window.__VAULT__); } catch (e) { log('vault: ' + e); }
  const boot = window.__BOOT__; // تطبيق الآيفون يمرّر الملف المحفوظ هنا
  let raw = null; try { raw = boot || localStorage.getItem(KEY); } catch (e) { log('storage: ' + e); }
  if (!raw) return;
  try { const c = readRaw(raw); if (c) S = c; else throw new Error('bad data'); }
  catch (e) { loadFailed = true; log('load: ' + e); try { localStorage.setItem(KEY + '.damaged', raw); } catch (_) {} native('keepDamaged'); }
})();
function save() {
  const t = JSON.stringify(S);
  try { localStorage.setItem(KEY, t); } catch (e) { log('save: ' + e); if (!NATIVE) toast(L('امتلأت مساحة الحفظ. خذ نسخة احتياطية الآن.', 'Storage is full. Back up now.')); }
  native('save', { json: t, data: hasData(S) }); syncReminders();
}

const L = (ar, en) => S.settings.lang === 'en' ? en : ar;
const esc = s => String(s == null ? '' : s).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const now = () => Core.today();
const num = n => `<bdi class="n">${n}</bdi>`;
const cur = () => L('د.إ', 'AED');
const money = f => `<span class="amt">${num(Core.fmt(f))}<span class="cur">${cur()}</span></span>`;
const moneyT = f => Core.fmt(f) + ' ' + L('درهم', 'AED');
const MON = { ar: ['يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', 'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر'], en: ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'] };
const month = i => MON[S.settings.lang][i];
const date = s => `${+s.slice(8)} ${month(+s.slice(5, 7) - 1)} ${s.slice(0, 4)}`;
const dateS = s => s.slice(0, 4) === now().slice(0, 4) ? `${+s.slice(8)} ${month(+s.slice(5, 7) - 1)}` : date(s);
const cnt = (n, one, two, few, many, en1, enN) => S.settings.lang === 'en' ? `${n} ${n === 1 ? en1 : enN}` : n === 1 ? one : n === 2 ? two : n % 100 >= 3 && n % 100 <= 10 ? `${n} ${few}` : `${n} ${many}`;
const days = n => cnt(n, 'يوم', 'يومين', 'أيام', 'يوماً', 'day', 'days');
const ORD = ['الأول', 'الثاني', 'الثالث', 'الرابع', 'الخامس', 'السادس', 'السابع', 'الثامن', 'التاسع', 'العاشر'];
const ordAdd = n => S.settings.lang === 'en' ? `Amount ${n}` : 'المبلغ ' + (ORD[n - 1] || n);
const months = n => cnt(n, 'شهر', 'شهرين', 'أشهر', 'شهراً', 'month', 'months');
const parts = n => cnt(n, 'دفعة واحدة', 'دفعتين', 'دفعات', 'دفعة', 'payment', 'payments');
const when = d => d === 0 ? L('اليوم', 'Today') : d === 1 ? L('بكرة', 'Tomorrow') : d > 0 ? L('بعد ', 'In ') + days(d) : L('متأخر ', '') + days(-d) + L('', ' late');
const EVERY = () => [['w', L('كل أسبوع', 'Every week')], ['2w', L('كل أسبوعين', 'Every 2 weeks')], ['m', L('كل شهر', 'Every month')], ['2m', L('كل شهرين', 'Every 2 months')], ['3m', L('كل 3 أشهر', 'Every 3 months')], ['6m', L('كل 6 أشهر', 'Every 6 months')], ['y', L('كل سنة', 'Every year')]];
const everyName = k => (EVERY().find(x => x[0] === k) || [, ''])[1];

const IC = {
  via: '<circle cx="5" cy="12" r="2.500"/><circle cx="19" cy="12" r="2.500"/><path d="M8.500 9.500c2-3 5-3 7 0M14 8.800l1.700.900.300-2M15.500 14.500c-2 3-5 3-7 0M10 15.200l-1.700-.9-.3 2"/>',
  home: '<path d="M4 7h16M12 4v15M8 20h8M4 7l-2 6h4.5zM20 7l-2.5 6H22z"/>', in: '<path d="M12 4v12M7 11l5 5 5-5M5 20h14"/>', out: '<path d="M12 16V4M7 9l5-5 5 5M5 20h14"/>', ring: '<circle cx="12" cy="12" r="8.5"/><path d="M12 3.5V8M20 14l-4.300-1M5 16.500l3.600-2.500"/>', more: '<path d="M5 6h14M5 12h14M5 18h9"/>',
  plus: '<path d="M12 5v14M5 12h14"/>', back: '<path d="M15 5l-7 7 7 7"/>', x: '<path d="M6 6l12 12M18 6L6 18"/>', check: '<path d="M5 12.500l4.500 4.500L19 7.500"/>', edit: '<path d="M4 20l1-4L16 5l3 3L8 19z"/>', trash: '<path d="M5 7h14M10 7V4h4v3M7 7l1 13h8l1-13"/>', pdf: '<path d="M7 3h7l5 5v13H7zM14 3v5h5M10 13h6M10 17h6"/>',
  chat: '<path d="M4 20l1.300-4A8 8 0 1112 20a8 8 0 01-4-1z"/>', people: '<circle cx="9" cy="8" r="3.500"/><path d="M3 20c0-3.500 2.700-6 6-6s6 2.500 6 6M16 5a3.500 3.500 0 010 6.500M18 14.500c1.800.8 3 2.800 3 5.500"/>', cal: '<path d="M4 6h16v15H4zM4 10h16M8 3v4M16 3v4"/>', gear: '<circle cx="12" cy="12" r="3.200"/><path d="M12 3v3M12 18v3M3 12h3M18 12h3M5.600 5.600l2.100 2.100M16.300 16.300l2.100 2.100M18.400 5.600l-2.100 2.100M7.700 16.300l-2.100 2.100"/>', save: '<path d="M12 3v11M8 10l4 4 4-4M4 16v4h16v-4"/>', open: '<path d="M12 14V3M8 7l4-4 4 4M4 16v4h16v-4"/>', flag: '<path d="M6 21V4h11l-2 4 2 4H6"/>', bulb: '<path d="M9 18h6M10 21h4M8 14a6 6 0 118 0c-.7.700-1 1.500-1 2.500H9c0-1-.3-1.800-1-2.500z"/>', star: '<path d="M12 4l2.500 5 5.500.8-4 3.900.9 5.500L12 16.600l-4.900 2.600.9-5.500-4-3.900 5.500-.8z"/>', up: '<path d="M6 14l6-6 6 6"/>', go: '<path d="M9 5l7 7-7 7"/>', dice: '<path d="M4 8h4c4 0 4 8 8 8h4M4 16h4c1.500 0 2.500-1 3.200-2.500M13 10c.7-1.300 1.600-2 3-2h4M18 5l3 3-3 3M18 13l3 3-3 3"/>', search: '<circle cx="11" cy="11" r="6.500"/><path d="M16 16l4.500 4.500"/>', stop: '<circle cx="12" cy="12" r="8.500"/><path d="M9 9h6v6H9z"/>', book: '<path d="M5 4h14v16H5zM9 4v16"/>'
};
const ic = (n, c) => `<svg class="i ${c || ''}" viewBox="0 0 24 24" aria-hidden="true">${IC[n]}</svg>`;

/* ————— تنبيه سفلي مع تراجع ————— */
let toastT;
function toast(text, undo) {
  const el = document.getElementById('toast'); clearTimeout(toastT);
  el.innerHTML = `<div><span>${esc(text)}</span>${undo ? `<button type="button">${L('تراجع', 'Undo')}</button>` : ''}</div>`;
  if (undo) el.querySelector('button').onclick = () => { el.innerHTML = ''; undo(); };
  toastT = setTimeout(() => { el.innerHTML = ''; }, undo ? 7000 : 3500);
}
/** تعديل مع إمكانية التراجع الكامل */
function change(fn, text) {
  const before = JSON.stringify(S); fn(); save(); render();
  if (text) toast(text, () => { S = readRaw(before); save(); render(); });
}

/* ————— ملفات: مشاركة في التطبيق، تنزيل في المتصفح ————— */
function giveFile(name, text, mime) {
  if (NATIVE) return native('share', { name, text });
  const f = new File([text], name, { type: mime });
  const dl = () => { const a = document.createElement('a'), u = URL.createObjectURL(f); a.href = u; a.download = name; document.body.append(a); a.click(); a.remove(); setTimeout(() => URL.revokeObjectURL(u), 9e3); };
  if (/iPhone|iPad|Android/.test(navigator.userAgent) && navigator.canShare && navigator.canShare({ files: [f] })) navigator.share({ files: [f] }).catch(e => { if (e.name !== 'AbortError') dl(); }); else dl();
}
const openURL = u => NATIVE ? native('open', { url: u }) : window.open(u, '_blank', 'noopener');
function waNumber(p) { let d = Core.digits(p).replace(/[^\d+]/g, ''); if (d.startsWith('+')) d = d.slice(1); else if (d.startsWith('00')) d = d.slice(2); else if (/^05\d{8}$/.test(d)) d = '971' + d.slice(1); else if (/^5\d{8}$/.test(d)) d = '971' + d; return /^\d{8,15}$/.test(d) ? d : ''; }
const whatsapp = (phone, text) => openURL('https://wa.me/' + waNumber(phone) + '?text=' + encodeURIComponent(text));

/* ————— التذكيرات (إشعارات الآيفون) ————— */
const circleName = n => S.settings.lang === 'en' || /^\s*جمعي/.test(n) ? n : 'جمعية ' + n;
function eventText(e) {
  const a = moneyT(e.amount);
  if (e.type === 'payout') return L(`دورك في ${circleName(e.person)}: تستلم ${a}`, `Your turn in ${e.person}: you receive ${a}`);
  if (e.type === 'circle') return L(`قسط ${circleName(e.person)}: ${a}`, `${e.person} circle payment: ${a}`);
  const w = e.person || e.title; return e.dir === 'in' ? L(`موعد تحصيل ${a} من ${w}`, `Collect ${a} from ${w}`) : L(`موعد دفع ${a} إلى ${w}`, `Pay ${a} to ${w}`);
}
function syncReminders() {
  if (!NATIVE) return; const s = S.settings, t = now(), out = [];
  if (s.remind) Core.events(S, t, Core.addDays(t, 120)).forEach(e => {
    [...new Set([s.before, 0])].forEach(b => { const d = Core.addDays(e.date, -b); if (d >= t) out.push({ date: d, hour: s.hour, title: b ? L('باقي ', 'In ') + days(b) : L('موعد اليوم', 'Due today'), body: eventText(e) }); });
  });
  out.sort((a, b) => a.date < b.date ? -1 : 1); native('notify', { items: out.slice(0, 60) });
}
