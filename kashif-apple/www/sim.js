'use strict';
/* سيارة وهمية: تشغّل وضع التجربة داخل التطبيق، وتختبر المحرك هنا */
class SimCar {
  constructor(o = {}) { Object.assign(this, { open: true, delay: 2, b29: false, rpm: 0, clone: false }, o); this.s = { e: 1, h: 0, caf: 1, sh: '7DF', cra: '', cf: '', cm: '' }; this.n = 0; this.log = []; this.units = o.units || SIMCAR(this); }
  write(t) { const c = t.replace(/\s/g, '').toUpperCase(); this.log.push(c); setTimeout(() => this.onData && this.onData(this.run(c) + '\r\r>'), this.delay); }
  run(c) {
    const s = this.s; if (!c) return '?'; if (c.startsWith('AT')) {
      const a = c.slice(2); if (a === 'Z') { this.s = { e: 1, h: 0, caf: 1, sh: '7DF', cra: '', cf: '', cm: '' }; return 'ELM327 v1.5'; } if (a === 'I') return 'ELM327 v1.5'; if (a === 'RV') return this.rpm ? '14.1V' : '12.4V'; if (a === 'DPN') return 'A6';
      if (this.clone && /^(FCS|AL|CRA$)/.test(a)) return '?';
      if (a.startsWith('SH')) { s.sh = a.slice(2); if (!this.b29 && s.sh.length > 3) s.sh = (parseInt(s.sh, 16) & 0x7FF).toString(16).toUpperCase().padStart(3, '0'); (this.heard = this.heard || new Set()).add(s.sh); } else if (a.startsWith('CRA')) { s.cra = a.slice(3); s.cf = s.cm = ''; } else if (a === 'AR') { s.cra = s.cf = s.cm = ''; } else if (a.startsWith('CF')) { s.cf = a.slice(2); s.cra = ''; } else if (a.startsWith('CM')) s.cm = a.slice(2); else if (a.startsWith('CAF')) s.caf = +a[3]; return 'OK';
    } if (c === 'STI') return '?';
    let d = (c.match(/../g) || []).map(x => parseInt(x, 16)), out = []; const fun = s.sh === '7DF';
    for (const u of this.units) {
      if (!(fun ? u.obd : u.h === s.sh)) continue; let q = d; if (s.caf && u.e) continue; if (!s.caf) { if (u.e) { if (q[0] !== parseInt(u.e, 16)) continue; q = q.slice(1); } else if (/^2/.test(u.h) && q[1] === 0xA9) { (u.gm || []).concat([[0, 0, 0, 0]]).forEach(g => out.push([u.gr, [0x81, ...g, 0, 0, 0]])); continue; } q = q.slice(1, 1 + q[0]); }
      const r = u.on(q, fun); if (!r) continue; const pre = u.e ? [parseInt(u.e, 16)] : [], room = 8 - pre.length - 1;
      if (r.length <= room) out.push([u.r, [...pre, r.length, ...r]]); else { out.push([u.r, [...pre, 0x10 | r.length >> 8, r.length & 255, ...r.slice(0, room - 1)]]); let k = room - 1, i = 1; while (k < r.length) { const z = r.slice(k, k + room); while (z.length < room) z.push(0xAA); out.push([u.r, [...pre, 0x20 | i++ & 15, ...z]]); k += room; } }
    }
    out = out.filter(([id]) => s.cra ? id === s.cra : s.cm ? (parseInt(id, 16) & parseInt(s.cm, 16)) === (parseInt(s.cf, 16) & parseInt(s.cm, 16)) : /^7E[89A-F]$/.test(id));
    return out.length ? out.map(([id, b]) => id + b.map(x => x.toString(16).toUpperCase().padStart(2, '0')).join('')).join('\r') : 'NO DATA';
  }
}
function SIMCAR(car) {
  const S = s => [...s].map(c => c.charCodeAt(0)), t0 = Date.now(), W = v => [v >> 8 & 255, v & 255];
  const map = (b, l) => { const o = [0, 0, 0, 0]; l.forEach(p => { const i = p - b - 1; if (i >= 0 && i < 32) o[i >> 3] |= 1 << (7 - i % 8); }); if (l.some(p => p > b + 32)) o[3] |= 1; return o; };
  const live = () => { const t = (Date.now() - t0) / 1000, r = car.rpm ? car.rpm + Math.sin(t * 2) * 35 : 0; return { 1: [car.cleared ? 0 : 0x82, 7, 0xE5, 0x20], 4: [car.rpm ? 72 : 0], 5: [131], 6: [car.rpm ? 134 : 128], 7: [109], 8: [128], 9: [119], 11: [car.rpm ? 34 : 100], 12: W(Math.round(r * 4)), 13: [0], 14: [146], 15: [74], 16: W(car.rpm ? 412 : 0), 17: [36], 21: [130, 255], 25: [140, 255], 31: W(1200), 33: W(12), 35: W(380), 36: [0x80, 0, 0x60, 0], 40: [0x7F, 0xA0, 0x5F, 0], 47: [70], 48: [40], 49: W(1846), 51: [101], 60: W(4900), 66: W(car.rpm ? 14080 : 12350), 67: W(60), 70: [72], 92: [134], 164: [1, 1, 3538 >> 8, 3538 & 255], 166: [0, 0x16, 0xE3, 0x60] }; };
  const row = (m, t, u, v, lo, hi) => [m, t, u, ...W(v), ...W(lo), ...W(hi)], cyl = [43, 0, 4, 0, 44, 1];
  const m06 = { 1: [row(1, 0x81, 0x0B, 720, 0, 65535)], 0x21: [row(0x21, 0x84, 5, 9000, 0, 14000)], 0x3D: [row(0x3D, 0x82, 0x9C + 0, 100, 0, 500)] }; cyl.forEach((c, i) => m06[0xA2 + i] = [row(0xA2 + i, 0x0B, 0x24, Math.round(c * .6), 0, 65535), row(0xA2 + i, 0x0C, 0x24, c, 0, 65535)]);
  const neg = (s, n) => [0x7F, s, n];
  const uds = (list, id) => q => { const [s, a, b] = q; if (s === 0x3E) return a === 0 ? [0x7E, 0] : neg(0x3E, 0x12); if (s === 0x19 && a === 2) return [0x59, 2, 0xFF, ...(car.cleared ? [] : list).flat()]; if (s === 0x14) { car.cleared = true; return [0x54]; } if (s === 0x22 && a === 0xF1 && b === 0x88 && id) return [0x62, 0xF1, 0x88, ...S(id)]; if (s === 0x22) return neg(0x22, 0x31); return neg(s, 0x11); };
  const eng = (q, fun) => {
    const [s, p] = q, L = live(); if (s === 1) { if (p % 32 === 0) return [0x41, p, ...map(p, Object.keys(L).map(Number))]; return L[p] ? [0x41, p, ...L[p]] : fun ? null : neg(1, 0x12); }
    if (s === 2) return p === 2 ? [0x42, 2, 0, 3, 1] : L[p] ? [0x42, p, 0, ...L[p]] : null; if (s === 3) return car.cleared ? [0x43, 0] : [0x43, 2, 3, 1, 1, 0x72]; if (s === 7) return [0x47, 0]; if (s === 10) return [0x4A, 0]; if (s === 4) { car.cleared = true; return [0x44]; }
    if (s === 6) { if (p % 32 === 0) return [0x46, p, ...map(p, Object.keys(m06).map(Number))]; return m06[p] ? [0x46, ...m06[p].flat()] : null; }
    if (s === 9) return p === 2 ? [0x49, 2, 1, ...S('JTMHY7AJ0K4000000')] : p === 4 ? [0x49, 4, 1, ...S('30A1234567890000')] : p === 10 ? [0x49, 10, 1, ...S('ECM\0-EngineControl  ')] : null;
    if (s === 0x21 && p === 1) return [0x61, 1, ...Array.from({ length: 24 }, (_, i) => 40 + i)]; if (s === 0x21) return neg(0x21, 0x12);
    return uds([[3, 1, 0, 0x2F], [1, 0x72, 0, 0x28]], '89661-0R123')(q);
  };
  const U = (h, on, o = {}) => ({ h, r: (parseInt(h, 16) + 8).toString(16).toUpperCase(), on, ...o });
  return [U('7E0', eng, { obd: 1 }), U('7E1', (q, fun) => fun ? (q[0] === 1 && q[1] === 0 ? [0x41, 0, 0x80, 0, 0, 0] : q[0] === 1 && q[1] === 1 ? [0x41, 1, 0, 0, 0, 0] : q[0] === 3 ? [0x43, 0] : null) : uds([], '89530-60000')(q), { obd: 1 }),
    U('7B0', uds([[0x42, 0, 0x13, 0x09], [0x42, 0x10, 0, 0x50]], '89540-60B20')), U('7C0', q => q[0] === 0x3E ? [0x7E] : q[0] === 0x13 ? [0x53, 0xC1, 0x29] : neg(q[0], 0x11)), U('750', uds([[0x92, 0x44, 0x11, 0x08]]), { e: '40' }), U('7A8', uds([[0xC1, 0, 0x87, 0x08]], 'TEST-7A8'))];
}
if (typeof module !== 'undefined') module.exports = { SimCar };
