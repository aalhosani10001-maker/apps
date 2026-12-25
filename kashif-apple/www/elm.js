'use strict';
/* لغة قطعة الفحص: إرسال الأوامر وترتيب الردود. بلا واجهة، ويُختبر على جهاز الكمبيوتر. */
const hex = (n, w = 2) => n.toString(16).toUpperCase().padStart(w, '0');
const bytes = s => (s.match(/../g) || []).map(x => parseInt(x, 16));
const hx = a => a.map(b => hex(b)).join('');
const ERR = /NO DATA|UNABLE TO CONNECT|CAN ERROR|BUS ERROR|BUS BUSY|BUS INIT: ?\.*ERROR|FB ERROR|BUFFER FULL|STOPPED|LV RESET|ACT ALERT|LP ALERT|ERR\d\d|^\?$/;
class Stopped extends Error { constructor() { super('stopped'); this.stopped = true; } }

/** عناوين فحص جنرال موتورز المعروفة خارج المدى القياسي */
const GMDIAG = ['241', '242', '243', '244', '247', '24C', '251', '257', '258'];
class Elm {
  constructor(io) {
    this.io = io; this.buf = ''; this.wait = null; this.raw = []; this.stop = false; this.cap = {}; this.lost = 0; this.bytes = 0; this.reset();
    io.onData = t => {
      this.buf += t.replace(/\0/g, '');
      if (this.wait && this.buf.includes('>')) { const w = this.wait, b = this.buf.slice(0, this.buf.indexOf('>')); this.buf = ''; this.wait = null; clearTimeout(w.t); w.ok(b); }
    };
  }
  reset() { this.hdr = ''; this.rx = null; this.ext = ''; this.pri = ''; this.caf = 1; this.st = ''; this.proto = 0; }
  get can() { return this.proto >= 6; }
  get b29() { return this.proto === 7 || this.proto === 9; }
  log(s) { this.raw.push(s); if (this.raw.length > 6000) this.raw.splice(0, 1000); }
  /** حارس العناوين: لا نرسل للسيارة إلا على عناوين الفحص. القطعة تقص العنوان الطويل في سيارات العناوين القصيرة،
      فيتحول إلى عنوان رسالة حقيقية للسيارة (وضع التشغيل، دعسة البريك). ممنوع نهائياً */
  safe(h) { try { this.guard(h); return true; } catch (x) { return false; } }
  guard(h) {
    if (!/^[0-9A-F]+$/.test(h)) throw new Error('badaddr'); if (!this.can) return;
    const n = parseInt(h, 16); if (this.b29 ? h.length === 6 || h.length === 8 : h.length === 3 && ((n >= 0x600 && n <= 0x7EF) || GMDIAG.includes(h))) return;
    throw new Error('badaddr');
  }
  /** بعد أي تأخير: ننتظر رد التعريف بالضبط، حتى لا ينحسب رد متأخر على سؤال ثاني */
  async sync() {
    for (let k = 0; k < 4; k++) {
      const b = await new Promise(ok => { const t = setTimeout(() => { this.wait = null; ok(this.buf); this.buf = ''; }, 900); this.wait = { ok, t }; this.io.write('ATI\r'); });
      if (/ELM|OBD|STN|v\d/i.test(b)) { await new Promise(ok => setTimeout(ok, 120)); this.buf = ''; return true; } if (this.stop || !this.io.open) return false;
    } return false;
  }
  /** أمر واحد حتى علامة الجاهزية */
  async cmd(s, ms = 2500) {
    if (this.stop) throw new Stopped();
    if (!this.io.open) throw new Error('disconnected');
    if (this.wait) throw new Error('busy');
    if (s.startsWith('ATSH')) this.guard(s.slice(4));
    this.buf = '';
    let to = false;
    const r = await new Promise(ok => { const t = setTimeout(() => { to = true; this.wait = null; ok(this.buf); }, ms); this.wait = { ok, t }; this.io.write(s + '\r'); });
    if (to) { // نوقف القطعة إذا بقيت تسمع، وننتظر رجوعها
      this.lost++; if (!await this.sync()) this.lost++;
      if (this.lost > (this.lim || 6)) throw new Error('timeout');
    } else this.lost = 0;
    const lines = r.split(/[\r\n]+/).map(x => x.trim()).filter(x => x && x.replace(/ /g, '') !== s.replace(/ /g, '') && !/^SEARCHING/.test(x));
    this.log(s + ' → ' + (lines.join(' | ') || (to ? 'timeout' : '-')));
    return lines;
  }
  async at(s, ms) { const r = await this.cmd('AT' + s, ms); return r.join(' '); }
  async ok(s, key) { const r = await this.at(s); const y = /OK/.test(r); if (key) this.cap[key] = y; return y; }

  async init() {
    this.reset(); this.lost = 0;
    let id = await this.at('Z', 5000); if (!/ELM|OBD|STN|v\d/i.test(id)) id = await this.at('Z', 5000);
    await this.at('E0'); await this.at('L0'); await this.at('S0'); await this.at('H1');
    this.cap = { id: (id.match(/(ELM327[^|]*|OBD[^|]*|STN\S*.*)/i) || [id])[0].slice(0, 40) };
    const st = (await this.cmd('STI', 1500)).join(' '); if (st && !/\?/.test(st)) this.cap.stn = st.slice(0, 40);
    this.cap.volt = await this.volts();
    await this.ok('AL', 'long'); await this.ok('AT1', 'adaptive'); await this.ok('CAF1', 'caf');
    return this.cap;
  }
  async volts() { const m = (await this.at('RV', 1500)).match(/(\d+\.\d+)/); return m ? +m[1] : null; }

  /** يبحث عن لغة السيارة. يرجع اسمها أو يرمي خطأ */
  async link(on = () => {}, list = ['0', '0']) {
    const good = l => l.some(x => /41 ?00/.test(x));
    for (const p of list) {
      on(p); await this.at('SP' + p);
      if (good(await this.cmd('0100', p === '0' ? 12000 : 7000))) {
        const n = parseInt((await this.at('DPN')).replace(/[^0-9A-F]/gi, '').slice(-1), 16) || +p; this.proto = n || 6;
        if (this.can) { // قدرات القطعة: تحدد عمق الفحص الممكن
          const h = this.b29 ? 'DA10F1' : '7E0';
          await this.ok('SH' + h, 'header'); await this.ok('CRA' + (this.b29 ? '18DAF110' : '7E8'), 'filter');
          await this.ok('FCSH' + h, 'flow'); await this.ok('CAF0', 'rawmode'); await this.ok('CAF1'); this.caf = 1;
          await this.functional(true);
        }
        this.pn = PROTO[this.proto] || ''; return this.pn;
      }
    }
    throw new Error('nolink');
  }
  async time(st) { if (this.st !== st) { this.st = st; await this.at('ST' + st); } }
  async raw1(on) { const v = on ? 0 : 1; if (this.caf !== v) { this.caf = v; await this.at('CAF' + v); } }
  /** مخاطبة عامة: كل كمبيوترات المحرك والجير ترد */
  async functional(force) {
    if (!this.can) return; if (this.hdr === 'F' && !force) return;
    await this.raw1(false); await this.at('FCSM0');
    if (this.b29) { await this.at('CP18'); await this.at('SHDB33F1'); } else await this.at('SH7DF');
    if (!/OK/.test(await this.at('CRA'))) await this.at('AR');
    this.hdr = 'F'; this.rx = null; this.ext = ''; await this.time('32');
  }
  /** مخاطبة كمبيوتر واحد. t = {h: عنوان الإرسال, r: عنوان الرد, e: عنوان فرعي, p: أولوية} */
  async target(t) {
    const key = [t.p, t.h, t.r, t.e].join('/'); if (this.hdr === key) return;
    const long = t.h.length > 3;
    if (long) { const p = t.p || '18'; if (this.pri !== p) { await this.at('CP' + p); this.pri = p; } }
    await this.at('SH' + t.h);
    if (t.r) await this.at('CRA' + t.r); else { await this.at('CF' + (long ? '00000000' : '400')); await this.at('CM' + (long ? '00000000' : '400')); }
    await this.at('FCSH' + t.h); await this.at('FCSD' + (t.e || '') + '300000'); await this.at('FCSM1');
    this.hdr = key; this.ext = t.e || '';
  }
  frames(lines) {
    const out = [];
    for (let l of lines) {
      if (ERR.test(l)) continue; l = l.replace(/[ <>]|DATA ERROR|RX ERROR/g, ''); if (!/^[0-9A-F]+$/i.test(l)) continue;
      if (this.can) { const n = this.b29 || l.length % 2 === 0 ? 8 : 3; if (l.length > n) out.push({ id: l.slice(0, n).toUpperCase(), d: bytes(l.slice(n)) }); }
      else { const b = bytes(l); if (b.length > 4) out.push({ id: hex(b[2]), d: b.slice(3, -1) }); }
    }
    return out;
  }
  /** تجميع الردود الطويلة. يرجع [{id, d:[بايتات]}] */
  join(fr, ext) {
    if (!this.can) { // الخطوط القديمة: رد متعدد الأسطر برقم تسلسل (رقم الهيكل) أو أسطر مستقلة
      const o = []; for (const f of fr) { const p = o.find(x => x.id === f.id && x.d[0] === f.d[0] && f.d[0] === 0x49 && x.d[1] === f.d[1]); if (p) p.d.push(...f.d.slice(3)); else o.push({ id: f.id, d: [...f.d] }); }
      return o;
    }
    const out = [], open = {};
    for (const f of fr) {
      if (ext && f.d[0] !== 0xF1 && f.d[0] !== parseInt(ext, 16)) continue; const d = ext ? f.d.slice(1) : f.d; if (!d.length) continue; const t = d[0] >> 4;
      if (t === 0 && d[0] > 0 && d[0] < 8) out.push({ id: f.id, d: d.slice(1, 1 + d[0]) });
      else if (t === 1) { const o = { id: f.id, n: (d[0] & 15) * 256 + d[1], d: d.slice(2), sq: 1 }; open[f.id] = o; out.push(o); }
      else if (t === 2 && open[f.id]) { const o = open[f.id]; if ((d[0] & 15) === (o.sq & 15)) { o.d.push(...d.slice(1)); o.sq++; if (o.d.length >= o.n) { o.d.length = o.n; delete open[f.id]; } } else { o.bad = true; delete open[f.id]; } }
    }
    for (const o of Object.values(open)) o.bad = true;
    return out;
  }
  /** طلب واحد ← كل الردود. يعيد المحاولة إذا طلب الكمبيوتر وقتاً */
  async ask(req, t) {
    if (t) await this.target(t); else await this.functional();
    const ext = t && t.e; await this.raw1(!!ext);
    const line = ext ? ext + hex(req.length / 2) + req : req;
    for (let i = 0; i < 3; i++) {
      const L = await this.cmd(line, this.ms || 6000), all = this.join(this.frames(L), ext), pend = all.filter(x => x.d[0] === 0x7F && x.d[2] === 0x78), rest = all.filter(x => !(x.d[0] === 0x7F && x.d[2] === 0x78));
      if (rest.length || !pend.length) return { err: rest.length ? '' : (L.find(x => ERR.test(x)) || 'NO DATA'), all: rest };
      await this.time('FF');
    }
    return { err: 'PENDING', all: [] };
  }
  /** رد كمبيوتر واحد: {d} عند القبول، {nrc} عند الرفض، {none} إذا ما رد */
  async one(req, t) {
    const sv = parseInt(req.slice(0, 2), 16), a = (await this.ask(req, t)).all;
    const y = a.find(x => x.d[0] === sv + 0x40); if (y) return { d: y.d, id: y.id, bad: y.bad };
    const n = a.find(x => x.d[0] === 0x7F); return n ? { nrc: n.d[2] || 0, id: n.id } : { none: true };
  }
  /** قراءة قياسية عامة: يرجع لكل كمبيوتر بياناته بعد رأس الرد */
  async obd(req) {
    const sv = parseInt(req.slice(0, 2), 16), k = req.slice(2, 4), L = (await this.ask(req)).all;
    return L.filter(x => x.d[0] === sv + 0x40 && (!k || x.d[1] === parseInt(k, 16))).map(x => ({ id: x.id, d: x.d.slice(k ? 2 : 1), bad: x.bad }));
  }
  /** نترك السيارة نظيفة: نوقف الاتصال ولا نتركه معلقاً */
  async close() { this.stop = false; try { await this.functional(true); await this.at('PC', 1500); } catch (e) { /* انقطع أصلاً */ } this.hdr = ''; }
}
const PROTO = { 1: 'SAE J1850 PWM', 2: 'SAE J1850 VPW', 3: 'ISO 9141-2', 4: 'ISO 14230 KWP', 5: 'ISO 14230 KWP', 6: 'CAN 11/500', 7: 'CAN 29/500', 8: 'CAN 11/250', 9: 'CAN 29/250' };
if (typeof module !== 'undefined') module.exports = { Elm, hex, hx, bytes, PROTO };
