import * as T from 'three';
import { OrbitControls } from 'three/addons/controls/OrbitControls.js';
import { RoomEnvironment } from 'three/addons/environments/RoomEnvironment.js';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { MODELS, DIM, VSTYLE, CHECKED } from './shapes.js';
// المحاور بالمتر: y فوق، z مقدمة السيارة، x يسار السيارة (جهة السائق)
const V = (x, y, z) => new T.Vector3(x, y, z), PI = Math.PI, lerp = T.MathUtils.lerp, clamp = T.MathUtils.clamp;
let R, S, cam, M, cur = null, curKey = '';
const std = (c, m = 0, r = .6) => new T.MeshStandardMaterial({ color: c, metalness: m, roughness: r, side: T.DoubleSide });
function init() {
  if (R) return; const c = document.createElement('canvas');
  R = new T.WebGLRenderer({ canvas: c, antialias: true, preserveDrawingBuffer: true, powerPreference: 'high-performance' }); R.toneMapping = T.ACESFilmicToneMapping; R.toneMappingExposure = 1.05;
  S = new T.Scene(); S.background = new T.Color('#dfe4e0'); S.environment = new T.PMREMGenerator(R).fromScene(new RoomEnvironment(), .03).texture; S.environmentIntensity = .8;
  const sun = new T.DirectionalLight('#fff4e2', 2.2); sun.position.set(3, 6, 4); S.add(sun); cam = new T.PerspectiveCamera(34, 1, .03, 60);
  M = { paint: new T.MeshPhysicalMaterial({ color: '#5d6d78', metalness: .5, roughness: .38, clearcoat: 1, side: T.DoubleSide }), glass: new T.MeshPhysicalMaterial({ color: '#1a252d', roughness: .05, side: T.DoubleSide }), black: std('#15181b', .1, .6), rub: std('#1a1c1e', 0, .9), plast: std('#30363b', .05, .6), alu: std('#b9bfc4', .85, .42), cast: std('#8d949a', .7, .58), steel: std('#6a7076', .9, .4), dark: std('#2c3136', .4, .6), exh: std('#9b8468', .85, .45), leather: std('#a3957d', 0, .8), lamp: std('#eef4f7', .2, .1), tail: std('#a30d16', 0, .2), white: std('#efece4', 0, .5), hot: new T.MeshStandardMaterial({ color: '#a81c00', emissive: '#e02400', emissiveIntensity: .7, roughness: .7, envMapIntensity: .3 }) };
  const f = new T.Mesh(new T.CircleGeometry(20, 48), std('#cfd5d0', 0, .9)); f.rotation.x = -PI / 2; S.add(f);
}
const mk = (g, m) => new T.Mesh(g, m), box = (w, h, d, m, r = .01) => mk(new RoundedBoxGeometry(w, h, d, 2, Math.min(r, w / 2.01, h / 2.01, d / 2.01)), m), cy = (a, b, h, m, n = 24) => mk(new T.CylinderGeometry(a, b, h, n), m);
const tube = (p, r, m, n = 30) => mk(new T.TubeGeometry(new T.CatmullRomCurve3(p.map(q => V(...q))), n, r, 8), m);
const put = (to, o, x, y, z, rx = 0, ry = 0, rz = 0) => { o.position.set(x, y, z); o.rotation.set(rx, ry, rz); to.add(o); return o; };
const curve = ks => z => { if (z >= ks[0][0]) return ks[0][1]; for (let i = 1; i < ks.length; i++) if (z >= ks[i][0]) { const [a, b] = ks[i - 1], [c, d] = ks[i], t = T.MathUtils.smoothstep((z - c) / (a - c), 0, 1); return lerp(d, b, (t + (z - c) / (a - c)) / 2); } return ks[ks.length - 1][1]; };
/* شكل الهيكل لكل نوع، بنِسب من الطول والارتفاع: خط الكتف وخط السقف */
const SH = {
  S: { sh: [[.5, .5], [.42, .57], [.2, .655], [0, .67], [-.35, .715], [-.5, .7]], rf: [[.2, .665], [.07, .93], [-.02, 1], [-.17, .985], [-.27, .87], [-.37, .72]] },
  C: { sh: [[.5, .5], [.42, .58], [.2, .68], [0, .7], [-.35, .76], [-.5, .74]], rf: [[.17, .685], [.04, .94], [-.05, 1], [-.17, .96], [-.4, .77]] },
  H: { sh: [[.5, .5], [.42, .58], [.24, .655], [0, .67], [-.4, .7], [-.5, .68]], rf: [[.24, .665], [.09, .93], [0, 1], [-.25, .985], [-.4, .92], [-.49, .69]] },
  U: { sh: [[.5, .54], [.43, .6], [.22, .655], [0, .665], [-.4, .685], [-.5, .67]], rf: [[.21, .665], [.08, .93], [0, .985], [-.2, 1], [-.4, .97], [-.49, .68]] },
  P: { sh: [[.5, .54], [.44, .6], [.24, .65], [0, .665], [-.5, .67]], rf: [[.21, .665], [.1, .93], [.03, 1], [-.1, .99], [-.15, .67]] },
  V: { sh: [[.5, .42], [.44, .5], [.33, .57], [0, .6], [-.5, .6]], rf: [[.35, .585], [.17, .93], [.08, .99], [-.3, 1], [-.46, .97], [-.495, .6]] }
};
function body(g, t, L, W, H) {
  const q = SH[t], sh = z => H * curve(q.sh)(z / L), rf = z => H * curve(q.rf)(z / L), r = t === 'U' || t === 'P' ? .385 : t === 'V' ? .35 : .335, FA = L * (t === 'V' ? .3 : .305), RA = -L * (t === 'P' ? .235 : .27), low = t === 'U' || t === 'P' ? .27 : .19, hw = W / 2;
  const plan = u => { const a = u * PI, c = Math.cos(a), s = Math.sin(a), n = 2 / 7; return [hw * Math.sign(s) * Math.abs(s) ** n, L / 2 * Math.sign(c) * Math.abs(c) ** n]; }; // نصف محيط من الأمام للخلف
  const grid = (nu, nv, f, keep) => { const p = [], ix = []; for (let i = 0; i <= nu; i++) for (let j = 0; j <= nv; j++) p.push(...f(i / nu, j / nv)); for (let i = 0; i < nu; i++) for (let j = 0; j < nv; j++) { if (keep && !keep((i + .5) / nu, (j + .5) / nv)) continue; const a = i * (nv + 1) + j, b = a + nv + 1; ix.push(a, b, a + 1, b, b + 1, a + 1); } const e = new T.BufferGeometry(); e.setAttribute('position', new T.Float32BufferAttribute(p, 3)); e.setIndex(ix); e.computeVertexNormals(); return e; };
  const arch = z => { let b = low; for (const w of [FA, RA]) { const k = (r + .06) ** 2 - (z - w) ** 2; if (k > 0) b = Math.max(b, r + Math.sqrt(k)); } return b; };
  const uOf = z => { let a = 0, b = 1; for (let i = 0; i < 24; i++) { const m = (a + b) / 2; if (plan(m)[1] > z) a = m; else b = m; } return a; };
  const surf = (u, y, o = 0) => { const [x, z] = plan(u), s = sh(z), k = clamp((y - s * .72) / (s * .28), 0, 1), d = .05 * k * k + (y < .4 ? .04 * ((.4 - y) / .2) ** 2 : 0) - o, e = Math.abs(z) / (L / 2); return [Math.max(0, x - d * (1 - .4 * e)), y, z - Math.sign(z) * Math.max(0, e - .9) * 10 * (d + .16 * k * k)]; };
  const zr0 = q.rf[0][0] * L, zr1 = q.rf[q.rf.length - 1][0] * L, glassG = M.glass, bed = t === 'P';
  for (const sd of [1, -1]) {
    const m = f => { const e = f; if (sd < 0) { const a = e.attributes.position; for (let i = 0; i < a.count; i++) a.setX(i, -a.getX(i)); e.computeVertexNormals(); } return e; };
    g.add(mk(m(grid(240, 16, (u, v) => { const z = plan(u)[1]; return surf(u, lerp(arch(z), sh(z), v)); })), M.paint));
    const patch = (z0, z1, y0, y1, mat, o = .006) => g.add(mk(m(grid(30, 4, (u, v) => { const k = lerp(uOf(z0), uOf(z1), u); const s = sh(plan(k)[1]); return surf(k, lerp(y0, y1, v) * s, o); })), mat));
    patch(L * .5, L * .485, .45, .82, M.black); patch(L * .492, L * .43, .84, .97, M.lamp, .012); patch(-L * .43, -L * .497, .78, .95, M.tail, .012);
    const ln = (z, a, b) => g.add(tube([0, .25, .5, .75, 1].map(k => { const p = surf(uOf(z), lerp(a, b, k) * sh(z), .002); return [p[0] * sd, p[1], p[2]]; }), .004, M.black, 12)); ln(L * .17, .28, .99); ln(-L * .05, .28, .99); if (t !== 'C' && t !== 'P') ln(-L * .2, .62, .99);
    // الجوانب الزجاجية
    const wb = z => surf(uOf(z), sh(z))[0] - .02, top = hw * (t === 'V' ? .84 : t === 'U' ? .76 : .68), zz = u => lerp(zr0, zr1, u);
    const side = (keep, mat) => g.add(mk(m(grid(90, 10, (u, v) => { const z = zz(u), a = sh(z), b = Math.max(a, rf(z) - .03), k = clamp((b - a) / (H * .3), 0, 1); return [lerp(wb(z), lerp(wb(z), top, k), v), lerp(a, b, v), z]; }, keep)), mat));
    const pill = u => Math.abs(zz(u) + L * .05) < .05 || Math.abs(zz(u) + L * .2) < .05 && t !== 'P'; side((u, v) => v < .88 && !pill(u) && u < (t === 'U' || t === 'H' || t === 'V' ? .93 : .86), glassG); side((u, v) => !(v < .88 && !pill(u) && u < (t === 'U' || t === 'H' || t === 'V' ? .93 : .86)), M.paint);
    for (const z of [FA, RA]) { const w = new T.Group(); w.add(mk(new T.LatheGeometry([[r * .68, -.11], [r * .95, -.11], [r, -.07], [r, .07], [r * .95, .11], [r * .68, .11]].map(p => new T.Vector2(...p)), 40), M.rub)); for (let i = 0; i < 10; i++) { const p = new T.Group(); put(p, box(r * .62, .025, .045, M.alu), r * .36, .08, 0); p.rotation.y = i * PI / 5; w.add(p); } put(w, cy(r * .2, r * .2, .03, M.alu), 0, .09, 0); put(w, cy(r * .5, r * .5, .02, M.steel, 36), 0, .02, 0); put(g, w, sd * (hw - .12), r, z, 0, 0, -sd * PI / 2); }
    put(g, box(.13, .1, .09, M.paint, .03), sd * (hw + .05), sh(L * .15) + .06, L * .145);
  }
  const hoodF = (z0, z1) => grid(50, 24, (u, v) => { const z = lerp(z0, z1, u), k = v * 2 - 1, p = surf(uOf(Math.min(z, L * .497)), sh(z)); return [p[0] * k, p[1] + .04 * (1 - k * k), Math.min(p[2], z)]; });
  const hood = mk(hoodF(L * .497, zr0), M.paint); g.add(hood); if (!bed && zr1 > -L * .45) g.add(mk(hoodF(zr1, -L * .497), M.paint));
  const topW = hw * (t === 'V' ? .84 : t === 'U' ? .76 : .68), rx = (u, v) => { const z = lerp(zr0, zr1, u), a = sh(z), b = Math.max(a, rf(z)), k = clamp((b - a) / (H * .3), 0, 1), x = lerp(surf(uOf(z), a)[0] - .02, topW, k), c = v * 2 - 1; return [x * c, b - .03 * c * c, z]; }, flat = u => { const z = lerp(zr0, zr1, u); return rf(z) > H * .955; };
  g.add(mk(grid(80, 24, rx, (u, v) => flat(u)), M.paint)); g.add(mk(grid(80, 24, rx, (u, v) => !flat(u)), glassG));
  if (bed) { put(g, box(W * .86, .04, L * .33, M.black), 0, sh(-L * .3) * .72, -L * .325); put(g, box(W * .86, sh(0) * .4, .04, M.paint), 0, sh(0) * .8, -L * .16); put(g, box(W * .84, sh(0) * .36, .05, M.paint), 0, sh(0) * .8, -L * .485); }
  return { sh, rf, r, FA, RA, low, hw, L, W, H, zr0 };
}
/* المحرك في محاوره: طوله على x، والسير جهة -x، والجهة +z هي الأمام في المحرك العرضي */
function engine(e, mb) {
  const g = new T.Group(), P = {}, t = e.eng[0], n = +e.eng.slice(1) || 0, add = (id, o) => { (P[id] = P[id] || []).push(o); return o; }; g.userData.P = P; if (t === 'E' || !n) return g;
  const banks = t === 'I' ? 1 : 2, per = n / banks, sp = .1, len = per * sp + .06, X = i => -((per - 1) / 2) * sp + i * sp, tilt = t === 'V' ? (n === 8 ? PI / 4 : PI / 6) : t === 'H' ? PI / 2 : 0;
  put(g, box(len + .04, .2, .26, M.cast, .03), 0, -.02, 0); add('oil', put(g, box(len, .1, .23, M.dark, .03), 0, -.16, 0));
  for (let b = 0; b < banks; b++) { // b=0 الخلفي (أو جهة الراكب في الطولي قبل الدوران)
    const s = banks === 1 ? 0 : b ? 1 : -1, k = new T.Group(); k.rotation.x = s * tilt; g.add(k); const side = s || 1; k.userData.b = b;
    put(k, box(len, .2, .15, M.cast, .015), 0, .16, 0); const hd = put(k, box(len + .01, .1, .19, M.alu, .015), 0, .31, 0); add('head' + b, hd); add('cover' + b, put(k, box(len, .055, .175, M.dark, .02), 0, .385, 0));
    for (let i = 0; i < per; i++) { const id = b + '-' + i; add('coil' + id, put(k, box(.05, .035, .08, M.plast), X(i), .43, 0)); add('coil' + id, put(k, cy(.016, .013, .08, M.rub), X(i), .39, 0)); add('plug' + id, put(k, cy(.012, .009, .11, M.white), X(i), .33, 0)); add('inj' + id, put(k, cy(.013, .011, .08, M.steel), X(i), .32, -side * .12, -side * .9)); add('cyl' + id, put(k, cy(.044, .044, .19, M.cast), X(i), .17, side * .035)); }
    add('rail' + b, put(k, cy(.012, .012, len - .04, M.steel), 0, .36, -side * .15, 0, 0, PI / 2)); add('vvt' + b, put(k, cy(.03, .03, .05, M.alu), -len / 2 - .01, .39, .045, 0, 0, PI / 2)); add('cam' + b, put(k, box(.035, .03, .03, M.black), len / 2 - .02, .425, -.06));
    const out = side * (t === 'H' ? -.02 : .13), ex = new T.Group(); k.add(ex); for (let i = 0; i < per; i++) ex.add(tube([[X(i), .3, out], [X(i) * .8, .27, out + side * .06], [X(i) * .3, .2, out + side * .09]], .017, M.exh, 12)); add('exh' + b, ex);
  }
  g.updateMatrixWorld(true);
  const w = (b, x, y, z) => { const s = banks === 1 ? 0 : b ? 1 : -1; return V(x, y, z).applyEuler(new T.Euler(s * tilt, 0, 0)); };
  for (let b = 0; b < banks; b++) { const s = banks === 1 || b ? 1 : -1, p = w(b, 0, .2, s * (t === 'H' ? .07 : .22)); if (banks === 1) p.y = .16; p.y = Math.max(p.y, .04); const y = p.y; add('cat' + b, put(g, cy(.06, .06, .16, M.exh), p.x, y - .1, p.z)); add('o2-' + b + '-1', put(g, cy(.013, .013, .07, M.steel), p.x + .05, y + .005, p.z + s * .04, 0, 0, -1)); add('o2-' + b + '-2', put(g, cy(.013, .013, .07, M.steel), p.x + .06, y - .2, p.z + s * .03, 0, 0, -1)); if (e.turbo && (b === 0 || t !== 'I')) add('turbo', put(g, mk(new T.TorusGeometry(.055, .035, 12, 24), M.alu), p.x - .1, y + .02, p.z + s * .03, 0, .4)); }
  const iy = t === 'I' ? .3 : t === 'H' ? .3 : .47, iz = t === 'I' ? -.22 : 0; add('intake', put(g, box(len, .08, t === 'I' ? .12 : .2, M.plast, .035), 0, iy, iz)); for (let i = 0; i < Math.max(per, 3); i++) add('intake', put(g, box(.028, .03, t === 'I' ? .1 : .24, M.dark), X(i) * .95, iy - .04, iz + (t === 'I' ? .1 : 0)));
  add('thr', put(g, cy(.042, .042, .07, M.alu), -len / 2 - .035, iy, iz, 0, 0, PI / 2)); add('purge', put(g, cy(.018, .018, .06, M.black), len / 2 - .05, iy + .07, iz)); add('map', put(g, box(.04, .025, .03, M.black), 0, iy + .055, iz));
  if (!e.nobelt) { const pul = [[-.02, 0, .07], [.12, .13, .045], [.05, -.13, .05], [.2, .03, .035]]; for (const [y, z, r] of pul) put(g, cy(r, r, .025, M.steel, 28), -len / 2 - .05, y, z, 0, 0, PI / 2); put(g, box(.04, .3, .3, M.alu, .03), -len / 2 - .015, .1, 0); }
  add('alt', put(g, cy(.06, .06, .12, M.alu), -len / 2 + .06, .1, .2, 0, 0, PI / 2)); add('starter', put(g, cy(.038, .038, .16, M.steel), len / 2 - .05, -.05, .17, 0, 0, PI / 2)); add('wpump', put(g, cy(.05, .05, .05, M.alu), -len / 2 - .02, .2, .1, 0, 0, PI / 2)); add('therm', put(g, cy(.032, .032, .06, M.alu), -len / 2 + .02, .27, .16)); add('ect', put(g, cy(.012, .012, .05, M.black), -len / 2 + .07, .3, .16)); add('knock', put(g, cy(.02, .02, .025, M.black), 0, .06, .14, PI / 2)); add('crank', put(g, box(.035, .03, .04, M.black), len / 2 - .02, -.06, -.15)); add('oilp', put(g, cy(.015, .015, .05, M.black), -.08, -.02, .15, PI / 2)); add('filter', put(g, cy(.038, .038, .09, M.white), .06, -.1, .16, .5));
  g.userData.len = len; g.userData.banks = banks; g.userData.per = per; return g;
}
const adj = (car, q) => q.id === 'turbo' ? { ...car, tb: 1 } : q.id === 'hv' || q.id === 'inv' ? { ...car, hyb: 1 } : car;
export function spec(car, seen) {
  const k = car.make + '/' + String(car.model || '').replace(/^(GX)-\d+$/, '$1'), d = MODELS[car.make + '/' + car.model] || MODELS[k], y = +car.year || 0, b = d || { body: 'S', dir: 'T', eng: 'I4', len: 4.75 }; let eng = car.eng || '', from = eng ? 'user' : '';
  if (!eng && seen) { const n = seen.n; if (n) { from = 'scan'; eng = +b.eng.slice(1) === n ? b.eng : n <= 5 ? 'I' + n : n === 6 ? (/^(BMW|Mercedes-Benz)$/.test(car.make) ? 'I6' : 'V6') : 'V' + n; } }
  if (!eng) { eng = b.eng; from = 'def'; } const hyb = /hyb|هايبرد|هجين/i.test(car.name || '') || !!car.hyb, ck = CHECKED.filter(c => c.k === k && y >= c.from && y <= c.to && (!c.eng || c.eng === eng) && (!c.hyb || hyb));
  const vs = VSTYLE[car.make] || ['alt', {}], turbo = !!car.tb || car.make === 'Mercedes-Benz' && y > 2012 || /BMW|Audi|Volkswagen|Porsche|Volvo|Mini|Land-Rover|Jaguar|Genesis/.test(car.make) && eng[0] !== 'E';
  const rear = car.make === 'Porsche' && /^(911|718|Cayman)$/.test(car.model) || car.model === 'Corvette' && y >= 2020; return { rear, known: !!d, body: b.body, dir: b.dir, eng, engFrom: from, len: b.len, num: vs[0], side: b.dir === 'T' ? 'B' : (vs[1][eng] ?? ''), turbo, nobelt: car.make === 'Mercedes-Benz' && eng === 'I6' && y > 2016, ck, hyb, key: [b.body, b.dir, eng, b.len, vs[0], vs[1][eng], turbo, hyb, ck.map(c => JSON.stringify(c.pos || 0)).join()].join('|') };
}
/** موقع السلندر: [الصف، ترتيبه من جهة السير]. الصف 0 = الخلفي أو جهة الراكب */
function cylAt(s, n) {
  const t = s.eng[0], N = +s.eng.slice(1); if (t === 'I') return [0, n - 1]; const per = N / 2; let bank, i;
  if (t === 'H') { bank = (n - 1) % 2; i = (n - 1) >> 1; } else if (s.num === 'seq') { bank = n > per ? 1 : 0; i = (n - 1) % per; } else { bank = (n - 1) % 2; i = (n - 1) >> 1; }
  return [bankAt(s, bank + 1), i];
}
const bankAt = (s, b) => s.eng[0] === 'I' ? 0 : s.side === 'L' ? 2 - b : b - 1; // L: الصف 1 جهة السائق
function build(s) {
  if (cur && curKey === s.key) return cur; if (cur) { S.remove(cur.root); cur.root.traverse(o => o.geometry && o.geometry.dispose()); }
  const root = new T.Group(), shell = new T.Group(), inn = new T.Group(), P = {}; root.add(shell, inn); S.add(root); const [, W, H] = DIM[s.body], B = body(shell, s.body, s.len, W, H), L = s.len, g0 = B.low, add = (id, o) => { (P[id] = P[id] || []).push(o); return o; }, at = (id, o, x, y, z, a, b, c) => add(id, put(inn, o, x, y, z, a, b, c)), hy = B.sh(L * .33), bay0 = B.zr0 + .02, bay1 = L * .465, ey = g0 + .26 + (s.body === 'U' || s.body === 'P' ? .06 : 0);
  const E = engine(s), T0 = s.dir === 'T', eL = E.userData.len || .4; let ez = T0 ? (bay0 + bay1) / 2 + .02 : Math.min(bay1 - .2 - eL / 2, (bay0 + bay1) / 2 + .1); const rear = /Porsche/.test(s.mk || '') && /[H]/.test(s.eng);
  put(inn, E, T0 ? -.1 : 0, ey, ez, 0, T0 ? 0 : PI / 2); for (const k in E.userData.P) P[k] = E.userData.P[k]; const mxh = hy - .04, top = ey + .52; if (top > mxh) E.scale.y = clamp((mxh - ey) / .52, .7, 1);
  // الجير وخط الدفع
  if (s.eng[0] !== 'E') { const tr = new T.Group(); if (T0) { put(tr, cy(.2, .16, .12, M.alu, 32), eL / 2 - .04, -.02, 0, 0, 0, -PI / 2); put(tr, box(.26, .27, .3, M.alu, .06), eL / 2 + .13, -.03, 0); put(tr, box(.22, .05, .24, M.dark, .02), eL / 2 + .13, -.18, 0); put(inn, tr, -.1, ey, ez); } else { put(tr, cy(.12, .2, .2, M.alu, 32), 0, -.02, -eL / 2 - .12, PI / 2); put(tr, box(.24, .22, .55, M.alu, .07), 0, -.04, -eL / 2 - .45); put(tr, box(.2, .05, .4, M.dark, .02), 0, -.17, -eL / 2 - .42); put(tr, cy(.032, .032, Math.max(.3, ez - eL / 2 - .75 - B.RA), M.steel), 0, -.05, (B.RA + ez - eL / 2 - .7) / 2 - ez, PI / 2); put(inn, tr, 0, ey, ez); at('diff', mk(new T.SphereGeometry(.12, 20, 14), M.cast), 0, B.r, B.RA); } add('trans', tr); }
  else { at('motor', cy(.14, .14, .34, M.alu, 32), 0, B.r + .03, B.FA, 0, 0, PI / 2); at('motor', cy(.14, .14, .34, M.alu, 32), 0, B.r + .03, B.RA, 0, 0, PI / 2); at('inv', box(.5, .18, .4, M.alu, .03), 0, hy - .22, B.FA + .05); }
  if (s.eng[0] === 'E' || s.hyb) { if (s.eng[0] === 'E') at('hv', box(W * .72, .13, B.FA - B.RA - .85, M.steel, .03), 0, g0 + .07, (B.FA + B.RA) / 2); else { at('hv', box(W * .6, .2, .42, M.steel, .03), 0, g0 + .27, B.RA + .35); at('inv', box(.32, .16, .26, M.alu, .02), .42, hy - .17, ez); } }
  // حجرة المحرك
  const bx = B.hw - .33, by = hy - .16, fz = bay1 - .22; at('air', box(.26, .18, .26, M.plast, .02), -bx, by, fz); const a0 = [-bx, by + .08, fz - .12], th = T0 ? [-.1 - eL / 2 - .06, ey + (s.eng[0] === 'I' ? .3 : .47) * E.scale.y, ez] : [-.02, ey + .42 * E.scale.y, ez + eL / 2 + .06]; add('duct', inn.add(tube([a0, [lerp(a0[0], th[0], .4), Math.min(hy - .05, by + .1), lerp(a0[2], th[2], .35)], th], .04, M.rub)) && inn.children[inn.children.length - 1]); at('maf', box(.06, .045, .05, M.black), lerp(a0[0], th[0], .13), by + .14, lerp(a0[2], th[2], .12));
  at('rad', box(W * .5, .42, .035, M.cast), 0, g0 + .33, bay1 + .01); for (const x of [.21, -.21]) at('fan', mk(new T.TorusGeometry(.18, .018, 8, 32), M.black), x, g0 + .33, bay1 - .05); at('tankw', box(.16, .14, .15, M.white, .03), -bx, by, (bay0 + fz) / 2 - .05);
  at('ecm', box(.2, .15, .04, M.alu), bx, by, bay1 - .08); at('fuse', box(.18, .1, .2, M.plast), bx, by + .02, (bay0 + fz) / 2 + .05); at('brk', cy(.12, .12, .1, M.black, 32), .4, hy - .15, bay0 + .06, PI / 2); at('brk', box(.07, .06, .12, M.white, .02), .4, hy - .1, bay0 + .16); at('abs', box(.12, .11, .14, M.alu), .47, hy - .3, bay0 + .24); at('accomp', cy(.06, .06, .16, M.alu), T0 ? -.1 - eL / 2 + .1 : -.2, ey - .06, T0 ? ez + .22 : ez + eL / 2 - .1, 0, 0, PI / 2);
  const pos = Object.assign({}, ...s.ck.map(c => c.pos || {})), seatY = g0 + .1; const bat = { bay: [bx, by, fz], seatL: [.38, seatY, L * .02], floorRR: [-.4, seatY, -L * .13], trunkR: [-B.hw + .35, g0 + .3, -L * .4] }; const bp = bat[pos.batt] || (s.eng[0] === 'E' ? [bx, by, fz] : bat.bay), bb = at('batt', box(.18, .19, .26, M.black), ...bp); for (const z of [-.08, .08]) { const q = at('batt', cy(.012, .012, .03, M.steel), bp[0] + .04, bp[1] + .11, bp[2] + z); q.userData.sub = 1; } if (pos.batt48 && s.eng !== 'I4') at('batt48', box(.3, .1, .2, M.dark), ...bat.floorRR); if (pos.batt && pos.batt !== 'bay') at('jump', box(.08, .05, .06, M.plast), bx, by + .05, fz);
  // المقصورة
  const dz = B.zr0 - .28, dy = B.sh(0) - .12; put(inn, box(W * .74, .2, .3, M.plast, .05), 0, dy, dz); for (const x of [.38, -.38]) { const q = L * .0; put(inn, box(.48, .15, .5, M.leather, .05), x, g0 + .26, q); put(inn, box(.46, .58, .13, M.leather, .05), x, g0 + .57, q - .28, -.2); } add('seatL', inn.children[inn.children.length - 4]); add('seatR', inn.children[inn.children.length - 2]); if (s.body !== 'C') { put(inn, box(W * .66, .15, .48, M.leather, .05), 0, g0 + .27, -L * .17); put(inn, box(W * .66, .52, .13, M.leather, .05), 0, g0 + .55, -L * .17 - .28, -.25); }
  at('wheelst', mk(new T.TorusGeometry(.18, .017, 10, 36), M.black), .38, dy + .05, dz - .25, -.4); at('cluster', box(.3, .12, .05, M.black), .38, dy + .13, dz - .06); at('screen', box(.26, .15, .03, M.black), 0, dy + .1, dz - .15); at('bcm', box(.15, .12, .05, M.alu), .52, dy - .2, dz - .02); at('gw', box(.12, .08, .04, M.alu), .25, dy - .22, dz); at('obd', box(.06, .03, .03, M.white), .42, dy - .24, dz - .13); at('hvac', box(.34, .26, .24, M.dark, .04), -.05, dy - .22, dz + .1); at('srs', box(.12, .05, .16, M.steel), 0, g0 + .12, dz - .3); at('shift', box(.05, .12, .05, M.black), 0, g0 + .38, dz - .4); at('pedal', box(.06, .14, .02, M.black), .28, g0 + .2, dz + .12, -.4); at('fuse2', box(.05, .16, .14, M.plast), B.hw - .22, dy - .02, dz);
  // الأسفل والخلف
  at('rack', cy(.03, .03, W * .6, M.steel), 0, B.r - .02, B.FA - .16, 0, 0, PI / 2); at('rack', box(.12, .1, .12, M.alu), .2, B.r + .02, B.FA - .16); at('tank', box(W * .55, .2, .45, M.plast, .06), 0, g0 + .13, B.RA + .48); at('pump', cy(.05, .05, .16, M.black), 0, g0 + .22, B.RA + .48); at('canister', box(.2, .12, .16, M.black), .3, g0 + .14, B.RA - .32); const px = plan2(B); at('cap', cy(.075, .075, .03, M.black, 28), -px, B.sh(B.RA) * .84, B.RA + .1, 0, 0, PI / 2);
  if (s.eng[0] !== 'E') { const z0 = T0 ? ez - .3 : ez - .1; inn.add(tube([[T0 ? -.1 : -.16, g0 + .08, z0], [-.18, g0 + .04, z0 - .5], [-.18, g0 + .05, 0], [-.18, g0 + .08, B.RA + .85], [-.42, g0 + .1, B.RA], [-.42, g0 + .1, -L * .42]], .028, M.exh, 60)); at('muf', box(.4, .16, .24, M.exh, .06), -.4, g0 + .12, -L * .43); }
  const wn = { FL: [1, B.FA], FR: [-1, B.FA], RL: [1, B.RA], RR: [-1, B.RA] }; for (const k in wn) { const [d, z] = wn[k]; at('disc' + k, cy(.16, .16, .025, M.steel, 36), d * (B.hw - .2), B.r, z, 0, 0, PI / 2); at('wss' + k, cy(.018, .018, .07, M.black), d * (B.hw - .29), B.r + .1, z, 0, 0, PI / 2); at('tpms' + k, box(.05, .03, .05, M.black), d * (B.hw - .13), B.r * 1.62, z); at('strut' + k, cy(.045, .045, .42, M.dark), d * (B.hw - .3), B.r + .33, z); } for (const x of T0 ? [-.1 - eL / 2 - .1, -.1 + eL / 2 + .24] : [.24, -.24]) at('mount', box(.12, .09, .11, M.rub, .03), x, ey + (T0 ? .12 : -.06), ez); at('radar', box(.12, .09, .05, M.black), 0, B.sh(L * .48) * .62, L * .478); at('fcam', box(.1, .05, .07, M.black), 0, H * .9, L * .06); for (const d of [1, -1]) { at('lampF' + (d > 0 ? 'L' : 'R'), box(.26, .1, .12, M.lamp, .03), d * (B.hw - .24), B.sh(L * .45) * .9, L * .455); at('lampR' + (d > 0 ? 'L' : 'R'), box(.2, .12, .08, M.tail, .03), d * (B.hw - .2), B.sh(-L * .45) * .85, -L * .468); at('door' + (d > 0 ? 'L' : 'R'), box(.05, .3, .6, M.plast, .02), d * (B.hw - .1), B.sh(0) * .7, L * .05); }
  root.updateMatrixWorld(true); return cur = { root, shell, inn, P, B, s, L }, curKey = s.key, cur;
}
const plan2 = B => B.hw - .02;
/* رمز القطعة ← أسماء الأجسام */
function objs(c, q) {
  const P = c.P, s = c.s, g = k => P[k] || []; const both = s.dir === 'L' && s.eng[0] === 'V' && !s.side; if (['coil', 'plug', 'inj', 'cyl'].includes(q.id)) { if (q.n && q.n <= +s.eng.slice(1)) { const [b, i] = cylAt(s, q.n); if (both) return [...g(q.id + '0-' + i), ...g(q.id + '1-' + i)]; return g(q.id + b + '-' + i); } return Object.keys(P).filter(k => k.startsWith(q.id) && /\d-\d$/.test(k)).flatMap(g); }
  if (['cat', 'vvt', 'cam', 'rail', 'exh'].includes(q.id)) return q.bank && !both ? g(q.id + bankAt(s, q.bank)) : [...g(q.id + '0'), ...g(q.id + '1')];
  if (q.id === 'o2') return both && q.bank ? [0, 1].flatMap(b => g(`o2-${b}-${q.s === 2 ? 2 : 1}`)) : q.bank ? g(`o2-${bankAt(s, q.bank)}-${q.s === 2 ? 2 : 1}`) : Object.keys(P).filter(k => k.startsWith('o2')).flatMap(g);
  if (['wss', 'tpms', 'disc', 'strut'].includes(q.id)) return q.w ? g(q.id + q.w) : ['FL', 'FR', 'RL', 'RR'].flatMap(w => g(q.id + w)); if (['lampF', 'lampR', 'door', 'seat'].includes(q.id)) return q.w ? g(q.id + q.w) : [...g(q.id + 'L'), ...g(q.id + 'R')]; if (q.id === 'engine') return Object.keys(P).filter(k => /^(cover|head)\d$/.test(k)).flatMap(g); return g(q.id);
}
const HIDE = { plug: ['coil', 'intake', 'duct', 'cover', 'rail', 'purge', 'map', 'thr'], inj: ['intake', 'duct', 'purge', 'map', 'thr'], cyl: ['coil', 'intake', 'duct', 'cover', 'rail', 'purge', 'map', 'head', 'thr'], coil: ['intake', 'duct', 'purge', 'map', 'thr'], cat: ['alt'], knock: ['intake', 'duct'], o2: ['alt'], starter: [], vvt: ['duct'], cam: ['duct'] };
const xm = new Map(); const ghost = (m, o) => { const k = m.uuid + o; if (!xm.has(k)) { const c = m.clone(); c.transparent = true; c.opacity = o; c.depthWrite = false; xm.set(k, c); } return xm.get(k); };
/** يلوّن القطعة ويشفّف الباقي. mode: car كل السيارة، near قريب */
function paintAs(c, q, mode) {
  const O = objs(c, q), hot = new Set(O.flatMap(o => { const l = []; o.traverse(x => x.isMesh && l.push(x)); return l; })), hide = new Set((HIDE[q.id] || []).flatMap(h => Object.keys(c.P).filter(k => k.replace(/[\d-].*$/, '') === h).flatMap(k => c.P[k])).flatMap(o => { const l = []; o.traverse(x => l.push(x)); return l; }));
  c.root.traverse(o => { if (!o.isMesh) return; o.userData.m = o.userData.m || o.material; const sh = isIn(o, c.shell); o.visible = !(hide.has(o) && !hot.has(o)) && !(sh && mode === 'near' && !q.out); o.material = hot.has(o) ? M.hot : sh ? ghost(o.userData.m, o.userData.m === M.rub || o.userData.m === M.alu ? .55 : .2) : mode === 'car' ? ghost(o.userData.m, .5) : o.userData.m; o.renderOrder = hot.has(o) ? 2 : sh ? 3 : 1; });
  const b = new T.Box3(); O.forEach(o => b.expandByObject(o)); return O.length ? b : null;
}
const isIn = (o, g) => { while (o) { if (o === g) return true; o = o.parent; } return false; };
const LOWP = /^(o2|cat|tank|pump|canister|rack|starter|knock|oil|oilp|filter|crank|hv|batt48|trans|mount|wss|disc|strut|diff|motor|muf|accomp)$/, REAR = /^(tank|pump|canister|cap|lampR|muf|diff)$/, CAB = /^(cluster|bcm|gw|obd|hvac|srs|shift|pedal|fuse2|screen|wheelst|seat|door)$/;
function camFor(c, q, bx, mode, asp) {
  const ctr = bx.getCenter(V(0, 0, 0)), sz = bx.getSize(V(0, 0, 0)).length(), rear = ctr.z < -c.L * .1; let d, tgt, dist;
  if (mode === 'car') { tgt = V(0, c.B.H * .42, 0); d = V(ctr.x < -.15 ? -.62 : .62, .42, rear ? -1 : 1).normalize(); dist = c.L * 1.42 * Math.max(1, 1.02 / asp); }
  else { tgt = ctr; const back = c.s.dir === 'T' && (q.id === 'o2' || q.id === 'cat') && ctr.z < c.B.FA; d = CAB.test(q.id) ? V(.25, .55, -1) : REAR.test(q.id) ? V(ctr.x < 0 ? -1 : .7, .6, -.9) : LOWP.test(q.id) ? V(ctr.x < 0 ? -1 : 1, .35, back ? -.5 : .8) : V(ctr.x < -.2 ? -.45 : .35, 1, .85); if (/^(batt)$/.test(q.id) && ctr.z < .5) d = V(.9, .9, .7); d.normalize(); dist = clamp(sz * 1.6 + .75, .95, 3.2) * Math.max(1, 1.25 / asp); }
  return { p: tgt.clone().addScaledVector(d, dist), t: tgt };
}
/** يشفّف أي شيء يغطي القطعة عن العين */
const ray = new T.Raycaster();
function clear(c, q, bx, eye) {
  c.root.updateMatrixWorld(true); const m = bx.getCenter(V(0, 0, 0)), h = bx.getSize(V(0, 0, 0)).multiplyScalar(.4), hot = new Set(), all = []; c.root.traverse(o => { if (!o.isMesh || !o.visible) return; if (o.material === M.hot) hot.add(o); else all.push(o); });
  for (const [a, b, d] of [[0, 0, 0], [1, 1, 1], [-1, 1, 1], [1, 1, -1], [-1, 1, -1], [1, -1, 1], [-1, -1, 1], [1, 0, 0], [-1, 0, 0]]) { const t = m.clone().add(V(a * h.x, b * h.y, d * h.z)), v = t.clone().sub(eye), l = v.length(); ray.set(eye, v.normalize()); ray.near = .02; ray.far = l - .015; for (const x of ray.intersectObjects(all, false)) { x.object.material = ghost(x.object.userData.m, .16); x.object.renderOrder = 4; } }
}
function snap(w, h) { R.setPixelRatio(1); R.setSize(w, h, false); cam.aspect = w / h; cam.updateProjectionMatrix(); R.render(S, cam); return R.domElement; }
const mark = (x, bx, w, h, big) => { const c = bx.getCenter(V(0, 0, 0)).project(cam), px = (c.x + 1) / 2 * w, py = (1 - c.y) / 2 * h, r = big; x.lineWidth = 5; x.strokeStyle = '#fff'; x.beginPath(); x.arc(px, py, r + 2, 0, 7); x.stroke(); x.lineWidth = 3; x.strokeStyle = '#d42a06'; x.beginPath(); x.arc(px, py, r, 0, 7); x.stroke(); };
/** صورة واحدة: القطعة عن قرب، وبجنبها السيارة كاملة */
export function image(car, q, seen, W = 900, H = 520) {
  car = adj(car, q);
  init(); const s = spec(car, seen); if (s.rear && ENGP.test(q.id)) return null; const c = build(s), cv = document.createElement('canvas'); cv.width = W; cv.height = H; const x = cv.getContext('2d'), wL = Math.round(W * .54); let bx = paintAs(c, q, 'near'); if (!bx) return null;
  let k = camFor(c, q, bx, 'near', wL / H); cam.position.copy(k.p); cam.lookAt(k.t); clear(c, q, bx, k.p); x.drawImage(snap(wL, H), 0, 0); 
  bx = paintAs(c, q, 'car'); const w2 = W - wL - 4; k = camFor(c, q, bx, 'car', w2 / H); cam.position.copy(k.p); cam.lookAt(k.t); x.fillStyle = '#fff'; x.fillRect(wL, 0, 4, H); x.drawImage(snap(w2, H), wL + 4, 0); x.save(); x.translate(wL + 4, 0); mark(x, bx, w2, H, 30); { const bk = cam.position.z < 0, f = V(0, .02, (bk ? -1 : 1) * (c.L / 2 + .25)).project(cam), t = bk ? 'الخلف' : 'الأمام'; x.font = '600 24px Plex, sans-serif'; x.direction = 'rtl'; x.textAlign = 'center'; const fx = clamp((f.x + 1) / 2 * w2, 50, w2 - 50), fy = clamp((1 - f.y) / 2 * H + 26, 30, H - 14); x.fillStyle = '#1D2420'; x.fillText(t, fx, fy); } x.restore(); return cv.toDataURL('image/jpeg', .82);
}
/** عارض تفاعلي داخل عنصر. يرجع دالة إغلاق */
export function open(el, car, q, seen) {
  car = adj(car, q);
  init(); const c = build(spec(car, seen)); let mode = 'near', bx, on = true, fly = null; const cv = R.domElement; cv.style.cssText = 'width:100%;height:100%;display:block;touch-action:none'; el.append(cv); const ctl = new OrbitControls(cam, cv); ctl.enableDamping = true; ctl.minDistance = .35; ctl.maxDistance = 11; ctl.maxPolarAngle = PI * .6;
  const size = () => { const w = el.clientWidth, h = el.clientHeight; R.setPixelRatio(Math.min(devicePixelRatio, 2)); R.setSize(w, h, false); cam.aspect = w / h; cam.updateProjectionMatrix(); }; const go = (m, now) => { mode = m; bx = paintAs(c, q, m); if (!bx) return; const k = camFor(c, q, bx, m, cam.aspect); if (m === 'near') clear(c, q, bx, k.p); if (now) { cam.position.copy(k.p); ctl.target.copy(k.t); } else fly = { a: cam.position.clone(), b: ctl.target.clone(), k, t: 0 }; }; size(); go('near', true);
  cv.addEventListener('pointerdown', () => fly = null); const ro = new ResizeObserver(size); ro.observe(el); let last = performance.now(); const tick = n => { if (!on) return; requestAnimationFrame(tick); const d = Math.min(.05, (n - last) / 1000); last = n; if (fly) { fly.t = Math.min(1, fly.t + d / .9); const e = T.MathUtils.smootherstep(fly.t, 0, 1); cam.position.lerpVectors(fly.a, fly.k.p, e); ctl.target.lerpVectors(fly.b, fly.k.t, e); if (fly.t >= 1) fly = null; } M.hot.emissiveIntensity = .75 + .4 * Math.sin(n / 260); ctl.update(); R.render(S, cam); }; requestAnimationFrame(tick);
  return { go, close() { on = false; ro.disconnect(); ctl.dispose(); cv.remove(); M.hot.emissiveIntensity = .7; } };
}
export const models = MODELS;
const OKC = { coil: 'cyl', plug: 'cyl', inj: 'cyl', cyl: 'cyl', cat: 'o2', vvt: 'o2' };
/** وصف المكان بالكلام + درجة التأكد + المصادر */
export function where(car, q, seen) {
  car = adj(car, q);
  const s = spec(car, seen); if (s.rear && ENGP.test(q.id)) return { text: 'محرك هذه السيارة في الخلف أو الوسط، وما عندنا مجسم له', sure: false, src: [], s }; const t = s.eng[0], T0 = s.dir === 'T', cat = OKC[q.id] || q.id, ck = s.ck.filter(c => c.ok.includes(cat)), n = +s.eng.slice(1); let a = '', doubt = !s.known;
  const row = b => t === 'I' ? '' : T0 ? (b ? 'الصف الأمامي جهة الراديتر' : 'الصف الخلفي جهة المقصورة') : (b ? 'الصف اللي جهة السائق' : 'الصف اللي جهة الراكب');
  if (q.n && t !== 'E') { if (q.n > n) return { text: '', sure: false, src: [], s }; const [b, i] = cylAt(s, q.n), per = t === 'I' ? n : n / 2, o = T0 ? (i === 0 ? 'الأقرب لجهة الراكب' : i === per - 1 ? 'الأقرب لجهة السائق' : `رقم ${i + 1} من جهة الراكب`) : (i === 0 ? 'الأول من جهة الراديتر' : i === per - 1 ? 'الأخير جهة المقصورة' : `رقم ${i + 1} من جهة الراديتر`); a = [T0 || s.side || t === 'I' ? row(b) : '', o].filter(Boolean).join('، '); }
  else if (q.bank && t !== 'I' && t !== 'E') a = (T0 || s.side ? row(bankAt(s, q.bank)) : 'في أحد الصفين') + (q.id === 'o2' ? (q.s === 2 ? '، بعد دبة التلوث' : '، قبل دبة التلوث') : ''); else if (q.id === 'o2') a = q.s === 2 ? 'في العادم بعد دبة التلوث' : 'في العادم قبل دبة التلوث';
  if ((q.n || q.bank) && t !== 'I' && !T0 && !s.side) { doubt = true; a += '. ما تأكدنا أي صف، فلوّنا الجهتين'; }
  const W = { batt: s.ck.some(c => c.pos && c.pos.batt === 'seatL') ? 'تحت أرضية كرسي السائق' : s.ck.some(c => c.pos && c.pos.batt === 'trunkR') ? 'يمين الشنطة' : 'في حجرة المحرك غالباً. بعض السيارات تحطها في الشنطة أو تحت الكرسي', batt48: 'تحت أرضية الصف الثاني يمين', fuse: 'حجرة المحرك يسار، وعلبة ثانية في طرف الطبلون', maf: 'بين علبة فلتر الهواء والثروتل', air: 'في حجرة المحرك', thr: 'بين خرطوم الهواء ومانيفولد الدخول', purge: 'قريب من مانيفولد الدخول', obd: 'تحت الطبلون جهة السائق', trans: T0 ? 'جنب المحرك جهة السائق' : 'خلف المحرك تحت المقصورة', abs: 'في حجرة المحرك قريب من سيرفو الفرامل', cap: 'جانب السيارة الخلفي', tank: 'تحت الكرسي الخلفي', pump: 'داخل خزان الوقود', srs: 'تحت الكونسول بين الكرسيين', bcm: 'تحت الطبلون', cluster: 'قدام السائق', ecm: 'في حجرة المحرك غالباً', therm: 'عند خرطوم الراديتر في المحرك', ect: 'على المحرك قريب من الثرموستات', knock: 'على بلوك المحرك', crank: 'أسفل المحرك جهة الجير', oilp: 'على بلوك المحرك', alt: 'على سير المحرك', starter: 'أسفل المحرك جهة الجير', hvac: 'خلف الطبلون', rack: 'تحت خلف المحرك', turbo: 'على مجرى العادم', radar: 'خلف الشبك الأمامي', fcam: 'أعلى الزجاج الأمامي', hv: t === 'E' ? 'تحت أرضية السيارة' : 'تحت أو خلف الكرسي الخلفي', mount: 'بين المحرك والشاصي' }; const FW = { FL: 'العجلة الأمامية جهة السائق', FR: 'العجلة الأمامية جهة الراكب', RL: 'العجلة الخلفية جهة السائق', RR: 'العجلة الخلفية جهة الراكب' };
  if (!a) a = FW[q.w] || W[q.id] || ''; const E = { I: 'مستقيم', V: 'على شكل في', H: 'بوكسر' }[t], sure = ck.length > 0 && !(q.n && s.engFrom === 'def' && !s.ck.some(c => c.eng));
  return { text: a, sure, doubt, src: ck.flatMap(c => c.src), note: ck.map(c => c.note).join(' '), eng: t === 'E' ? 'كهربائي' : `${n} سلندر ${E}`, engFrom: s.engFrom, known: s.known, s };
}
const ENGP = /^(coil|plug|inj|cyl|cat|o2|vvt|cam|crank|knock|maf|air|thr|map|purge|intake|therm|ect|oilp?|filter|alt|starter|wpump|turbo|trans|mount|engine|accomp|batt|ecm|fuse|exh|rail)$/;
export const has = (car, q, seen) => { init(); car = adj(car, q); const s = spec(car, seen); return !(s.rear && ENGP.test(q.id)) && objs(build(spec(car, seen)), q).length > 0; };
