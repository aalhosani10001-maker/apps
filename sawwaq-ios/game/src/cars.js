// السيارات: هياكل مرسومة بالكود (مقاطع متتابعة) + خيارات التعديل. الأمام = +z ، اليسار = +x
import * as T from 'three';
import { mergeGeometries, toCreasedNormals } from 'three/addons/utils/BufferGeometryUtils.js';

const lerp = (a, b, t) => a + (b - a) * t, clamp = (v, a, b) => Math.max(a, Math.min(b, v));
// منحنى تكعيبي رتيب (بلا تموجات) بين نقاط [z,v] مرتبة تصاعدياً
function curve(p) {
  const n = p.length, d = [], m = []; for (let i = 0; i < n - 1; i++) d.push((p[i + 1][1] - p[i][1]) / (p[i + 1][0] - p[i][0] || 1e-6));
  for (let i = 0; i < n; i++) m.push(i === 0 ? d[0] : i === n - 1 ? d[n - 2] : d[i - 1] * d[i] <= 0 ? 0 : 2 * d[i - 1] * d[i] / (d[i - 1] + d[i]));
  return z => { if (z <= p[0][0]) return p[0][1]; for (let i = 0; i < n - 1; i++) if (z <= p[i + 1][0]) { const h = p[i + 1][0] - p[i][0], t = (z - p[i][0]) / h, a = t * t, b = a * t; return (2 * b - 3 * a + 1) * p[i][1] + (b - 2 * a + t) * h * m[i] + (3 * a - 2 * b) * p[i + 1][1] + (b - a) * h * m[i + 1]; } return p[n - 1][1]; };
}

// top = خط الغطاء من الخلف للأمام، roof = خط السقف، win = مناطق الزجاج الجانبي
export const CARS = [
  { id: 'haiba', name: 'الهيبة', type: 'جيب عائلي كبير', L: 5.2, W: 2.02, wb: 3.0, zf: 1.62, wr: .42, ww: .3, sill: .42, kmh: 210, acc: 7.4, grip: 1, off: .88,
    top: [[-2.6, 1.02], [-2.45, 1.16], [.95, 1.16], [1.2, 1.2], [2.25, 1.13], [2.5, 1.02], [2.6, .86]], plan: [[-2.6, .9], [-2.35, .985], [0, 1], [2.1, .985], [2.45, .93], [2.6, .84]],
    roof: [[-2.52, 1.12], [-2.3, 1.86], [-1.9, 1.93], [-.2, 1.96], [.25, 1.9], [1.15, 1.17]], cb: .93, ct: .76, win: [[-2.12, -1.28], [-1.2, -.3], [-.2, .72]], rack: 1, step: 1, flare: 1, face: 'suv' },
  { id: 'shaheen', name: 'شاهين', type: 'دفع رباعي للبر', L: 4.6, W: 1.95, wb: 2.75, zf: 1.48, wr: .45, ww: .31, sill: .52, kmh: 175, acc: 6.6, grip: .95, off: 1,
    top: [[-2.1, 1.2], [-2.05, 1.25], [.8, 1.25], [.95, 1.27], [2.05, 1.22], [2.22, 1.16], [2.3, .96]], plan: [[-2.3, .95], [-2.2, .98], [1.9, .98], [2.2, .93], [2.3, .88]],
    roof: [[-2.16, 1.2], [-2.08, 1.98], [-1.95, 2.03], [.3, 2.03], [.48, 1.97], [.9, 1.24]], cb: .9, ct: .82, win: [[-1.95, -1.15], [-1.05, -.25], [-.15, .56]], spare: 1, step: 1, flare: 1.3, face: 'retro', colorTop: '#f4f1e8' },
  { id: 'wanet', name: 'الشديد', type: 'وانيت غمارتين', L: 5.5, W: 1.98, wb: 3.3, zf: 1.75, wr: .42, ww: .3, sill: .48, kmh: 185, acc: 6.8, grip: .93, off: .95, bed: [-2.6, -1.0],
    top: [[-2.75, 1.12], [1, 1.14], [1.3, 1.18], [2.4, 1.1], [2.62, 1], [2.75, .84]], plan: [[-2.75, .96], [-2.6, .99], [2.2, .985], [2.6, .93], [2.75, .85]],
    roof: [[-.96, 1.12], [-.82, 1.8], [-.6, 1.87], [.35, 1.88], [.6, 1.82], [1.3, 1.16]], cb: .92, ct: .77, win: [[-.78, .0], [.1, .95]], step: 1, flare: 1.2, face: 'suv' },
  { id: 'fazaa', name: 'الفزعة', type: 'وانيت بر غمارة', L: 5.1, W: 1.86, wb: 3.1, zf: 1.68, wr: .46, ww: .29, sill: .56, kmh: 165, acc: 6.4, grip: .9, off: 1, bed: [-2.45, -.42],
    top: [[-2.55, 1.2], [.9, 1.22], [1.15, 1.26], [2.25, 1.21], [2.45, 1.14], [2.55, .95]], plan: [[-2.55, .98], [2, .96], [2.4, .88], [2.55, .82]],
    roof: [[-.4, 1.2], [-.32, 1.95], [-.2, 2], [.5, 2], [.68, 1.94], [1.12, 1.23]], cb: .86, ct: .78, win: [[-.2, .8]], step: 1, flare: 1.4, snorkel: 1, face: 'retro' },
  { id: 'raqi', name: 'الراقي', type: 'سيدان فخمة', L: 5.15, W: 1.9, wb: 3.1, zf: 1.7, wr: .37, ww: .25, sill: .25, kmh: 250, acc: 8.6, grip: 1.08, off: .5,
    top: [[-2.57, .84], [-2.45, .96], [-1.6, .99], [.9, .93], [2, .82], [2.42, .7], [2.57, .55]], plan: [[-2.57, .84], [-2.3, .95], [-1, 1], [1.6, .98], [2.3, .9], [2.57, .74]],
    roof: [[-1.95, .96], [-1.15, 1.38], [-.5, 1.46], [.1, 1.46], [.45, 1.4], [1.35, .92]], cb: .84, ct: .6, win: [[-1.35, -.42], [-.32, .85]], face: 'lux' },
  { id: 'sahm', name: 'السهم', type: 'سبورت كوبيه', L: 4.6, W: 1.96, wb: 2.65, zf: 1.42, wr: .36, ww: .3, sill: .2, kmh: 315, acc: 11.5, grip: 1.3, off: .32,
    top: [[-2.3, .76], [-2.15, .88], [-1.3, .93], [-.2, .86], [.6, .88], [1.45, .87], [2.05, .7], [2.3, .5]], plan: [[-2.3, .84], [-1.9, .97], [-1.3, 1], [-.3, .95], [1.4, .99], [2, .92], [2.3, .72]],
    roof: [[-2.0, .86], [-1.2, 1.14], [-.6, 1.25], [-.25, 1.26], [.05, 1.21], [.85, .87]], cb: .8, ct: .55, win: [[-1.05, .5]], face: 'sport', wing: 1 },
  { id: 'barq', name: 'البرق', type: 'سوبر كار', L: 4.5, W: 2.02, wb: 2.65, zf: 1.35, wr: .36, ww: .33, sill: .16, kmh: 350, acc: 13.5, grip: 1.42, off: .25,
    top: [[-2.25, .78], [-2.05, .9], [-1.3, .95], [-.3, .82], [.8, .83], [1.4, .85], [1.95, .62], [2.25, .4]], plan: [[-2.25, .9], [-1.7, 1], [-1.2, 1], [-.2, .93], [1.3, .98], [1.9, .92], [2.25, .72]],
    roof: [[-1.75, .9], [-.7, 1.1], [-.2, 1.15], [.1, 1.13], [.4, 1.05], [1.25, .82]], cb: .74, ct: .47, win: [[-.5, .75]], face: 'super', wing: 1 },
  { id: 'wahsh', name: 'الوحش', type: 'سيارة عضلات', L: 4.8, W: 1.95, wb: 2.75, zf: 1.5, wr: .38, ww: .31, sill: .24, kmh: 280, acc: 10.6, grip: 1.14, off: .42,
    top: [[-2.4, .86], [-2.3, .99], [-1.2, 1.02], [0, .93], [.7, .96], [2.0, .93], [2.28, .86], [2.4, .64]], plan: [[-2.4, .9], [-2.1, .97], [-1.3, 1], [-.3, .95], [1.5, .99], [2.2, .94], [2.4, .86]],
    roof: [[-1.85, 1], [-1.05, 1.28], [-.5, 1.36], [-.1, 1.36], [.15, 1.29], [.8, .95]], cb: .83, ct: .62, win: [[-.85, .45]], face: 'muscle', scoop: 1, wing: .6 },
  { id: 'asfoor', name: 'العصفور', type: 'صغيرة وسريعة', L: 3.85, W: 1.74, wb: 2.45, zf: 1.22, wr: .33, ww: .22, sill: .24, kmh: 195, acc: 7.6, grip: 1.12, off: .55,
    top: [[-1.92, .84], [-1.8, .96], [.8, .95], [1.5, .86], [1.8, .72], [1.92, .5]], plan: [[-1.92, .86], [-1.6, .97], [0, 1], [1.3, .97], [1.75, .86], [1.92, .72]],
    roof: [[-1.86, .92], [-1.6, 1.42], [-1.2, 1.5], [-.2, 1.52], [.15, 1.46], [1.05, .93]], cb: .78, ct: .6, win: [[-1.3, -.45], [-.35, .7]], face: 'mini', wing: .5 },
  { id: 'qannas', name: 'القناص', type: 'جيب رياضي', L: 4.85, W: 2.02, wb: 2.92, zf: 1.54, wr: .41, ww: .32, sill: .34, kmh: 290, acc: 10.8, grip: 1.16, off: .76,
    top: [[-2.42, 1.0], [-2.3, 1.12], [-1.2, 1.12], [.9, 1.06], [1.2, 1.07], [2.0, 1.0], [2.3, .88], [2.42, .7]], plan: [[-2.42, .86], [-2.1, .97], [-1.3, 1], [-.2, .97], [1.5, 1], [2.15, .92], [2.42, .78]],
    roof: [[-2.28, 1.1], [-1.75, 1.42], [-.9, 1.64], [-.2, 1.69], [.2, 1.65], [1.1, 1.06]], cb: .9, ct: .68, win: [[-1.6, -.5], [-.38, .72]], face: 'suv', wing: .5 },
  { id: 'maha', name: 'المها', type: 'كهربائية فخمة', L: 4.95, W: 1.95, wb: 2.95, zf: 1.58, wr: .38, ww: .28, sill: .24, kmh: 270, acc: 12.6, grip: 1.18, off: .45,
    top: [[-2.47, .84], [-2.35, .95], [-1.5, 1.0], [.2, .92], [1.0, .9], [1.9, .82], [2.3, .68], [2.47, .5]], plan: [[-2.47, .84], [-2.1, .96], [-1.3, 1], [-.1, .97], [1.5, .99], [2.15, .91], [2.47, .72]],
    roof: [[-2.2, .95], [-1.3, 1.25], [-.6, 1.4], [0, 1.43], [.45, 1.34], [1.5, .88]], cb: .83, ct: .58, win: [[-1.45, -.42], [-.3, .95]], face: 'ev', quiet: 1 },
  { id: 'isaar', name: 'الإعصار', type: 'هايبر كار', L: 4.6, W: 2.06, wb: 2.7, zf: 1.4, wr: .37, ww: .35, sill: .15, kmh: 400, acc: 16, grip: 1.55, off: .22,
    top: [[-2.3, .84], [-2.1, .95], [-1.35, .98], [-.5, .84], [.3, .8], [1.0, .85], [1.45, .86], [2.0, .6], [2.3, .36]], plan: [[-2.3, .9], [-1.8, 1], [-1.3, 1.0], [-.35, .9], [.5, .9], [1.35, 1], [2.0, .9], [2.3, .7]],
    roof: [[-2.0, .95], [-1.0, 1.1], [-.3, 1.15], [.1, 1.12], [.45, 1.02], [1.3, .84]], cb: .72, ct: .42, win: [[-.55, .8]], face: 'super', wing: 1, fin: 1 },
  { id: 'nahla', name: 'النحلة', type: 'باقي الكثبان', L: 3.7, W: 1.95, wb: 2.55, zf: 1.22, wr: .46, ww: .38, sill: .42, kmh: 170, acc: 10.5, grip: 1.02, off: 1.05, open: 1,
    top: [[-1.8, .95], [-1.6, 1.05], [-.7, .9], [.5, .84], [1.2, .82], [1.65, .72], [1.8, .6]], plan: [[-1.8, .5], [-1.5, .58], [-.5, .72], [.5, .7], [1.2, .5], [1.8, .36]],
    roof: [[-1.0, .95], [-.8, 1.7], [-.5, 1.76], [.1, 1.76], [.3, 1.7], [.95, .88]], cb: .66, ct: .5, win: [[-.6, .4]], face: 'buggy' },
  { id: 'dawriya', name: 'الدورية', type: 'شرطة مع سارينة', L: 5.0, W: 1.98, wb: 2.95, zf: 1.6, wr: .41, ww: .3, sill: .38, kmh: 260, acc: 10, grip: 1.12, off: .84, siren: 1,
    top: [[-2.5, 1.02], [-2.38, 1.14], [.95, 1.1], [1.2, 1.13], [2.1, 1.06], [2.4, .95], [2.5, .78]], plan: [[-2.5, .9], [-2.25, .98], [0, 1], [2.0, .985], [2.35, .92], [2.5, .82]],
    roof: [[-2.42, 1.1], [-2.15, 1.72], [-1.7, 1.8], [-.2, 1.82], [.25, 1.76], [1.15, 1.12]], cb: .91, ct: .73, win: [[-2.0, -1.2], [-1.1, -.3], [-.2, .74]], flare: 1, face: 'suv' },
];
export const carById = id => CARS.find(c => c.id === id) || CARS[0];

export const PAINTS = [['أبيض لؤلؤي', '#f5f4ef'], ['فضي', '#b9bec4'], ['رمادي', '#565c63'], ['أسود', '#0d0e11'], ['أحمر', '#c3121f'], ['عنابي', '#5e0d1c'], ['برتقالي', '#ef6a10'], ['أصفر', '#f7c410'],
  ['أخضر', '#15803d'], ['زيتي', '#4b5a33'], ['فيروزي', '#0fa3a8'], ['سماوي', '#4fb3ea'], ['أزرق', '#1247c4'], ['كحلي', '#101f4a'], ['بنفسجي', '#6a2bbd'], ['وردي', '#ec5fa0'], ['بيج رملي', '#cdb488'], ['بني', '#5d3b22'], ['ذهبي', '#c79a3a'], ['أخضر فاقع', '#9be412']];
export const FINISH = [['لامع', { roughness: .22, metalness: .35 }], ['معدني', { roughness: .3, metalness: .8 }], ['مطفي', { roughness: .75, metalness: .15 }], ['كروم', { roughness: .05, metalness: 1 }]];
export const RIMS = ['خماسي', 'مروحة', 'نجمة', 'شبك', 'بر'];
export const TINTS = [['فاتح', '#50646e', .05, .42], ['وسط', '#1a2329', .05, .7], ['أسود', '#050608', .06, .95], ['مرايا', '#9fb4c8', .02, .94], ['أزرق', '#163a78', .04, .74]];
export const LIFTS = [['منخفض', -.06, 1], ['عادي', 0, 1], ['مرفوع', .18, 1.14], ['عملاق', .75, 1.85]];
export const STRIPES = ['بدون', 'خطين', 'خط عريض', 'خط جانبي'];
export const DECALS = ['بدون', 'رقم', 'نجمة', 'برق', 'علم الإمارات', 'لهب'];
export const WINGS = ['بدون', 'صغير', 'كبير'];
export const NEONS = [['بدون', null], ['أزرق', '#1e7bff'], ['أخضر', '#22ff66'], ['بنفسجي', '#b03bff'], ['أحمر', '#ff2a2a'], ['أبيض', '#ffffff']];

export function defaultTune(id) {
  const c = carById(id);
  const paint = { haiba: '#f5f4ef', shaheen: '#cdb488', wanet: '#565c63', fazaa: '#f5f4ef', raqi: '#0d0e11', sahm: '#c3121f', barq: '#f7c410', wahsh: '#1247c4', asfoor: '#0fa3a8', qannas: '#5e0d1c', maha: '#b9bec4', isaar: '#ef6a10', nahla: '#f7c410', dawriya: '#f5f4ef' }[id];
  return { paint, finish: 0, roof: c.colorTop || '', rim: { haiba: 0, shaheen: 4, wanet: 2, fazaa: 4, raqi: 1, sahm: 0, barq: 1, wahsh: 0, asfoor: 3, qannas: 0, maha: 1, isaar: 2, nahla: 4, dawriya: 2 }[id], rimColor: id === 'sahm' || id === 'wahsh' ? '#16181b' : '#c9ced3',
    tint: 1, lift: 1, stripes: 0, stripeColor: '#f5f4ef', decal: 0, num: 7, wing: 0, rack: 0, bar: 0, lamps: 0, neon: 0, plate: '2026', exhaust: id === 'maha' ? 0 : 1, horn: id === 'dawriya' ? 4 : 0 };
}

/* ---------- مجمّع الأشكال حسب الخامة ---------- */
export class Bag {
  constructor() { this.m = {}; }
  add(key, g, mtx) {
    if (g.index) g = g.toNonIndexed();
    for (const k of Object.keys(g.attributes)) if (!['position', 'normal', 'uv'].includes(k)) g.deleteAttribute(k);
    if (!g.attributes.uv) g.setAttribute('uv', new T.BufferAttribute(new Float32Array(g.attributes.position.count * 2), 2));
    g.clearGroups(); if (mtx) g.applyMatrix4(mtx);
    (this.m[key] ||= []).push(g); return this;
  }
  box(key, x, y, z, w, h, d, rx = 0, ry = 0, rz = 0) { return this.add(key, new T.BoxGeometry(w, h, d), mat(x, y, z, rx, ry, rz)); }
  cyl(key, x, y, z, r1, r2, h, n = 12, rx = 0, ry = 0, rz = 0) { return this.add(key, new T.CylinderGeometry(r1, r2, h, n), mat(x, y, z, rx, ry, rz)); }
  ball(key, x, y, z, r, sx = 1, sy = 1, sz = 1, n = 10) { const g = new T.SphereGeometry(r, n, Math.ceil(n * .7)); g.scale(sx, sy, sz); return this.add(key, g, mat(x, y, z)); }
  geo(key) { return this.m[key] && mergeGeometries(this.m[key]); }
  build(mats, shadow = true) {
    const g = new T.Group();
    for (const k in this.m) { const me = new T.Mesh(mergeGeometries(this.m[k]), mats[k]); me.castShadow = shadow; me.receiveShadow = false; me.name = k; g.add(me); }
    return g;
  }
}
export function mat(x, y, z, rx = 0, ry = 0, rz = 0) { return new T.Matrix4().compose(new T.Vector3(x, y, z), new T.Quaternion().setFromEuler(new T.Euler(rx, ry, rz)), new T.Vector3(1, 1, 1)); }

function gridGeo(secs, cls, bag, crease = .55) {
  // secs: مصفوفة مقاطع، كل مقطع نقاط [x,y,z]؛ cls(i,j) يرجع الخامة
  const n = secs[0].length, pos = [], keys = [], col = [];
  const names = [];
  for (let i = 0; i < secs.length - 1; i++) for (let j = 0; j < n - 1; j++) {
    const k = cls(i, j); if (!k) continue;
    let id = names.indexOf(k); if (id < 0) { names.push(k); id = names.length - 1; }
    const a = secs[i][j], b = secs[i + 1][j], c = secs[i + 1][j + 1], d = secs[i][j + 1];
    pos.push(...a, ...c, ...b, ...a, ...d, ...c); keys.push(id, id);
  }
  let g = new T.BufferGeometry(); g.setAttribute('position', new T.Float32BufferAttribute(pos, 3));
  g = toCreasedNormals(g, crease);
  const P = g.attributes.position.array, N = g.attributes.normal.array;
  names.forEach((k, id) => {
    const p = [], q = [];
    keys.forEach((kk, t) => { if (kk === id) for (let v = t * 9; v < t * 9 + 9; v++) { p.push(P[v]); q.push(N[v]); } });
    const o = new T.BufferGeometry(); o.setAttribute('position', new T.Float32BufferAttribute(p, 3)); o.setAttribute('normal', new T.Float32BufferAttribute(q, 3)); bag.add(k, o);
  });
}

/* ---------- الجنوط ---------- */
function wheelBag(r, w, rim, offroad, low) {
  const b = new Bag(), R = r, ri = r * (rim === 4 ? .6 : offroad ? .64 : .76), h = w / 2, Z = Math.PI / 2, seg = low ? 18 : 40;
  // مقطع الإطار: كتف مدور وجوانب منتفخة
  const prof = [[ri * .97, -h * .78], [ri * 1.02, -h * .9], [lerp(ri, R, .45), -h * 1.02], [lerp(ri, R, .8), -h * .98], [R * .975, -h * .84], [R, -h * .6], ...(low ? [] : [[R, -h * .34], [R * .972, -h * .32], [R * .972, -h * .26], [R, -h * .24], [R, h * .24], [R * .972, h * .26], [R * .972, h * .32], [R, h * .34]]), [R, h * .6], [R * .975, h * .84], [lerp(ri, R, .8), h * .98], [lerp(ri, R, .45), h * 1.02], [ri * 1.02, h * .9], [ri * .97, h * .78]].map(p => new T.Vector2(p[0], p[1]));
  b.add('tire', new T.LatheGeometry(prof, seg), mat(0, 0, 0, 0, 0, Z));
  const nb = low ? 0 : offroad ? 22 : 44; for (let i = 0; i < nb; i++) { const a = i / nb * Math.PI * 2; for (const s of [1, -1]) { const q = a + (s > 0 ? .5 / nb * 6.283 : 0); b.box('tire', s * h * .72, Math.cos(q) * R * (offroad ? .99 : .975), Math.sin(q) * R * (offroad ? .99 : .975), h * .5, offroad ? .05 : .022, offroad ? .06 : .02, q); } }
  b.add('rimdark', new T.CylinderGeometry(ri * .97, ri * .97, w * .5, low ? 16 : 28, 1, true), mat(0, 0, 0, 0, 0, Z)); b.cyl('rimdark', 0, 0, 0, ri * .97, ri * .97, .03, low ? 16 : 28, 0, 0, Z);
  for (const s of low ? [1] : [1, -1]) {
    const X = s * h * .5, f = s * h * .86;
    if (!low) { b.cyl('disc', s * h * .22, 0, 0, ri * .68, ri * .68, .035, 28, 0, 0, Z); }
    b.add('rim', new T.TorusGeometry(ri * .955, ri * .05, 8, seg), mat(f, 0, 0, 0, Z, 0)); if (!low) b.add('rim', new T.CylinderGeometry(ri * .95, ri * .9, h * .4, seg, 1, true), mat(s * h * .68, 0, 0, 0, 0, s * Z * -1));
    // الأذرع مائلة للداخل نحو المركز فتعطي عمقاً
    const spoke = (a, w2, len, tilt = 0, d = .055) => b.add('rim', new T.BoxGeometry(d, len, w2), new T.Matrix4().multiplyMatrices(mat(0, 0, 0, a, 0, 0), new T.Matrix4().multiplyMatrices(mat(s * h * .6, len * .5 + ri * .1, 0, 0, 0, -s * .13), mat(0, 0, 0, tilt))));
    if (rim === 0) for (let i = 0; i < 5; i++) { spoke(i / 5 * Math.PI * 2, ri * .2, ri * .86); if (!low) spoke(i / 5 * Math.PI * 2, ri * .07, ri * .86, 0, .085); }
    if (rim === 1) for (let i = 0; i < 14; i++) spoke(i / 14 * Math.PI * 2, ri * .07, ri * .86, .18);
    if (rim === 2) for (let i = 0; i < 7; i++) { spoke(i / 7 * Math.PI * 2, ri * .07, ri * .88, .15); spoke(i / 7 * Math.PI * 2, ri * .07, ri * .88, -.15); }
    if (rim === 3) for (let i = 0; i < 11; i++) { const a = i / 11 * Math.PI * 2; spoke(a, ri * .05, ri * .9, .34); spoke(a, ri * .05, ri * .9, -.34, .04); }
    if (rim === 4) { b.cyl('rim', X * 1.15, 0, 0, ri * .9, ri * .9, .03, 24, 0, 0, Z); for (let i = 0; i < 8; i++) { const a = i / 8 * Math.PI * 2; b.cyl('rimdark', X * 1.22, Math.cos(a) * ri * .62, Math.sin(a) * ri * .62, ri * .13, ri * .13, .04, 10, 0, 0, Z); } }
    b.cyl('rim', X * 1.15, 0, 0, ri * .2, ri * .24, .07, 16, 0, 0, Z); b.cyl('rimdark', X * 1.15 + s * .035, 0, 0, ri * .11, ri * .11, .02, 12, 0, 0, Z);
    if (!low) for (let i = 0; i < 5; i++) { const a = i / 5 * 6.283 + .6; b.cyl('chrome', X * 1.15 + s * .036, Math.cos(a) * ri * .155, Math.sin(a) * ri * .155, ri * .025, ri * .025, .02, 6, 0, 0, Z); }
  }
  return b;
}

/* ---------- ملصقات ---------- */
const cnv = (w, h, f) => { const c = document.createElement('canvas'); c.width = w; c.height = h; f(c.getContext('2d'), w, h); const t = new T.CanvasTexture(c); t.colorSpace = T.SRGBColorSpace; t.anisotropy = 4; return t; };
export { cnv };
export function decalTexture(kind, num, color) {
  return cnv(256, 256, (g) => {
    g.translate(128, 128);
    if (kind === 9) { g.fillStyle = '#14389c'; g.fillRect(-128, -34, 256, 68); g.fillStyle = '#fff'; g.font = '400 66px Lalezar, sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText('شرطة', 0, 6); } if (kind === 1) { g.fillStyle = '#fff'; g.beginPath(); g.arc(0, 0, 112, 0, 7); g.fill(); g.lineWidth = 10; g.strokeStyle = '#111'; g.stroke(); g.fillStyle = '#111'; g.font = '700 130px Changa, sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(String(num), 0, 8); }
    if (kind === 2) { g.fillStyle = color; g.beginPath(); for (let i = 0; i < 10; i++) { const r = i % 2 ? 48 : 116, a = i / 10 * Math.PI * 2 - Math.PI / 2; g.lineTo(Math.cos(a) * r, Math.sin(a) * r); } g.closePath(); g.fill(); }
    if (kind === 3) { g.fillStyle = color; g.beginPath();[[30, -115], [-65, 15], [-8, 15], [-35, 115], [68, -22], [8, -22]].forEach(p => g.lineTo(...p)); g.closePath(); g.fill(); g.lineWidth = 8; g.strokeStyle = 'rgba(0,0,0,.5)'; g.stroke(); }
    if (kind === 4) { const c = ['#00843d', '#fff', '#000']; c.forEach((k, i) => { g.fillStyle = k; g.fillRect(-120, -60 + i * 40, 240, 40); }); g.fillStyle = '#ef3340'; g.fillRect(-120, -60, 62, 120); }
    if (kind === 5) { for (const [k, s] of [[color, 1], ['#ffd23a', .6]]) { g.fillStyle = k; g.beginPath(); g.moveTo(-125, 55 * s); g.quadraticCurveTo(-40, 70 * s, 20, 40 * s); g.quadraticCurveTo(70, 45 * s, 124 * s, 10 * s); g.quadraticCurveTo(60, 14 * s, 20, 0); g.quadraticCurveTo(70, -12 * s, 95 * s, -45 * s); g.quadraticCurveTo(30, -30 * s, -20, -24 * s); g.quadraticCurveTo(0, -50 * s, 20 * s, -75 * s); g.quadraticCurveTo(-60, -60 * s, -125, -55 * s); g.fill(); } }
  });
}
function plateTexture(txt) {
  return cnv(256, 64, g => { g.fillStyle = '#f7f7f2'; g.fillRect(0, 0, 256, 64); g.strokeStyle = '#222'; g.lineWidth = 5; g.strokeRect(3, 3, 250, 58); g.fillStyle = '#111'; g.font = '700 46px Changa, sans-serif'; g.textAlign = 'center'; g.textBaseline = 'middle'; g.fillText(txt || ' ', 128, 35); });
}

const shared = {};
function sharedMats() {
  if (shared.black) return shared;
  const S = (o) => new T.MeshStandardMaterial(o);
  shared.black = S({ color: '#15171a', roughness: .7, metalness: .1 });
  shared.chrome = S({ color: '#dfe3e6', roughness: .16, metalness: 1 });
  shared.tire = S({ color: '#1b1c1e', roughness: .92 });
  shared.rimdark = S({ color: '#0e0f11', roughness: .6, metalness: .4 });
  shared.disc = S({ color: '#8d9398', roughness: .35, metalness: .9 }); shared.liner = S({ color: '#26282b', roughness: .95, side: T.BackSide }); shared.white = S({ color: '#efeee8', roughness: .9 }); shared.skin = S({ color: '#b9835a', roughness: .8 }); shared.hair = S({ color: '#16130f', roughness: .9 }); shared.shade = S({ color: '#1a1c1f', roughness: .75 }); shared.tdark = S({ color: '#3a0508', roughness: .18, metalness: .2 });
  shared.seat = S({ color: '#3a2f28', roughness: .8 });
  shared.lampamber = S({ color: '#f08a1a', roughness: .3, emissive: '#b85400', emissiveIntensity: .25 });
  return shared;
}

/* ---------- بناء السيارة ---------- */
export function buildCar(id, tune, opt = {}) {
  const c = carById(id), t = { ...defaultTune(id), ...tune }, S = sharedMats(), b = new Bag(), low = opt.low;
  const lift = LIFTS[t.lift] || LIFTS[1], big = lift[2], wr = c.wr * big, ww = c.ww * (big > 1.5 ? 1.5 : big > 1 ? 1.1 : 1), zf = c.zf, zr = c.zf - c.wb, hub0 = c.wr;
  const topY = curve(c.top), plan = curve(c.plan), roofY = curve(c.roof), hw = c.W / 2, Lh = c.L / 2;
  const arch = c.wr * 1.17, crown = c.face === 'suv' || c.face === 'retro' ? .03 : .05;
  /* الجسم السفلي */
  const zs = new Set(); const step = low ? .24 : .07;
  for (let z = -Lh; z <= Lh + 1e-6; z += c.L / Math.round(c.L / step)) zs.add(+z.toFixed(4));
  for (const zw of [zf, zr]) { const n = low ? 8 : 22; for (let i = 0; i <= n; i++) zs.add(+(zw - Math.cos(i / n * Math.PI) * arch).toFixed(4)); zs.add(+(zw - arch - .004).toFixed(4)); zs.add(+(zw + arch + .004).toFixed(4)); }
  if (c.bed) for (const z of c.bed) { zs.add(z); zs.add(+(z + .006).toFixed(4)); }
  const Z = [...zs].filter(z => z >= -Lh && z <= Lh).sort((a, b) => a - b).filter((z, i, a) => !i || z - a[i - 1] > .003);
  const sillAt = z => {
    let s = c.sill + .16 * Math.pow(clamp((z - (Lh - .35)) / .35, 0, 1), 2) + .16 * Math.pow(clamp((-Lh + .35 - z) / .35, 0, 1), 2);
    for (const zw of [zf, zr]) { const d = Math.abs(z - zw); if (d <= arch) s = Math.max(s, hub0 + Math.sqrt(arch * arch - d * d)); }
    return s;
  };
  const inBed = z => c.bed && z > c.bed[0] + .003 && z < c.bed[1] + .003;
  const half = z => {
    const y1 = topY(z), s = Math.min(sillAt(z), y1 - .1), bump = Math.max(...[zf, zr].map(q => Math.exp(-Math.pow((z - q) / (arch * 1.25), 4)))) * (c.flare || c.open ? 0 : .026), w = hw * plan(z);
    const F0 = [0, .12, .3, .5, .7, .745, .88, 1], bul = [.945, .972, .988, .998, 1.002, .986, .982, .984], p = []; for (let i = 0; i < 8; i++) p.push([w * bul[i] + bump * Math.sin(Math.PI * (.15 + F0[i] * .75)), lerp(s, y1 - .085, F0[i])]);
    p.push([w * .97 + bump * .5, y1 - .036], [w * .935 + bump * .2, y1 - .008], [w * .86, y1 + .004]);
    if (inBed(z)) p.push([w * .855, c.sill + .3], [w * .4, c.sill + .3], [0, c.sill + .3]); else { const k = c.face === 'muscle' && z > .9 ? .03 : 0; p.push([w * .6, y1 + crown * .55], [w * .3, y1 + crown * .9 + k], [0, y1 + crown + k * .4]); }
    return p;
  };
  const secs = Z.map(z => { const h = half(z); return [...h.map(p => [p[0], p[1], z]), ...h.slice(0, -1).reverse().map(p => [-p[0], p[1], z])]; });
  const nh = 14, last = nh * 2 - 3, cabZ = [c.roof[0][0] + .12, c.roof[c.roof.length - 1][0] - .12];
  const clad = c.flare >= 1.2;
  gridGeo(secs, (i, j) => {
    const jj = j > nh - 2 ? last - j : j;
    if (clad && jj === 0) return 'black';
    if (!clad && jj === 0 && t.roof === undefined) return 'black';
    if (jj >= 10 && inBed(Z[i]) && inBed(Z[i + 1])) return 'black';
    if (jj >= 10 && !low && Z[i] > cabZ[0] && Z[i + 1] < cabZ[1]) return 'shade'; // أرضية المقصورة تحت الزجاج
    return 'paint';
  }, b, .7);
  // أغطية الأطراف
  for (const e of [0, secs.length - 1]) {
    const s = secs[e], pos = [], n = s.length;
    for (let j = 0; j < (n - 1) / 2; j++) { const a = s[j], d = s[j + 1], A = s[n - 1 - j], D = s[n - 2 - j]; const q = e ? [a, d, D, a, D, A] : [a, D, d, a, A, D]; q.forEach(p => pos.push(...p)); }
    const g = new T.BufferGeometry(); g.setAttribute('position', new T.Float32BufferAttribute(pos, 3)); g.computeVertexNormals(); b.add('paint', g);
  }
  /* المقصورة */
  const Bar = (k, p, q, r) => { const A = new T.Vector3(...p), B = new T.Vector3(...q); b.add(k, new T.CylinderGeometry(r, r, A.distanceTo(B), low ? 6 : 10), new T.Matrix4().compose(A.clone().add(B).multiplyScalar(.5), new T.Quaternion().setFromUnitVectors(new T.Vector3(0, 1, 0), B.clone().sub(A).normalize()), new T.Vector3(1, 1, 1))); };
  const rf = c.roof, z0 = rf[0][0], z1 = rf[rf.length - 1][0], cz = new Set();
  for (let i = 0; i <= (low ? 18 : 56); i++) cz.add(+lerp(z0, z1, i / (low ? 18 : 56)).toFixed(4));
  rf.forEach(p => cz.add(p[0])); c.win.forEach(w => w.forEach(z => { cz.add(z); }));
  const CZ = [...cz].sort((a, b) => a - b).filter((z, i, a) => !i || z - a[i - 1] > .003);
  const cabW = z => Math.min(1, plan(z) + .04) * (1 - .1 * Math.pow(clamp((-z - .4) / 2, 0, 1), 1.5) * (c.face === 'sport' || c.face === 'super' || c.face === 'lux' ? 1.6 : .3));
  const Hmax = Math.max(...rf.map(p => p[1]));
  const csec = CZ.map(z => {
    const yb = topY(z) - .03, yt = Math.max(yb + .005, roofY(z)), W = cabW(z), hh = Hmax - yb, x = y => lerp(c.cb, c.ct, clamp((y - yb) / hh, 0, 1)) * W;
    const h = [0, .1, .9, 1].map((f, i) => { const y = lerp(yb, yt, f); return [x(y) - (i === 3 ? .035 * clamp((yt - yb) / .3, 0, 1) : 0), y]; });
    const xt = h[3][0]; h.push([xt - .075, yt + .012], [xt * .5, yt + .03], [0, yt + .035]);
    return [...h.map(p => [p[0], p[1], z]), ...h.slice(0, -1).reverse().map(p => [-p[0], p[1], z])];
  });
  const slope = CZ.map((z, i) => i < CZ.length - 1 ? Math.abs((roofY(CZ[i + 1]) - roofY(z)) / (CZ[i + 1] - z)) : 0);
  const sporty = c.face === 'sport' || c.face === 'super';
  const cabCls = (i, j) => {
    const jj = j > 5 ? 11 - j : j, zm = (CZ[i] + CZ[i + 1]) / 2;
    const roofK = t.roof ? 'roof' : 'paint';
    if (jj === 1) {
      const w = c.win.some(w => zm > w[0] && zm < w[1]);
      if (w) return 'glass';
      if (zm > c.win[0][0] && zm < c.win[c.win.length - 1][1]) return 'shade';
      return roofK;
    }
    if (jj >= 4) {
      const front = zm > 0, k = slope[i];
      if (k > (c.face === 'super' ? .16 : .27) && (front || !sporty || zm > z0 + .25)) return 'glass';
      return roofK;
    }
    return jj === 0 ? 'paint' : roofK;
  };
  if (!c.open) { gridGeo(csec, cabCls, b, .6); if (!low) { const lb = new Bag(); gridGeo(csec, (i, j) => cabCls(i, j) === 'glass' ? null : 'liner', lb, .6); lb.m.liner && (b.m.liner = lb.m.liner); } }
  /* تفاصيل */
  const F = z => hw * plan(z), front = Lh, yT = topY(front), bumper = c.sill + .12;
  b.box('black', 0, c.sill + .1, 0, c.W * .8, .16, c.L * .84); // أسفل
  if (!c.open) for (const zw of [zf, zr]) b.add('black', new T.CylinderGeometry(arch * .985, arch * .985, c.W * .9, 20, 1, false, 0, Math.PI), mat(0, hub0, zw, 0, 0, Math.PI / 2));
  if (!low) {
    for (const s of [1, -1]) {
      // مرايا ومقابض وخطوط أبواب
      const mz = c.win[c.win.length - 1][1] + .02, my = topY(mz) + .1;
      if (!c.open) { b.ball('paint', s * (c.cb * cabW(mz) + .17), my + .03, mz, .12, .95, .68, .62, 16); b.box('glass', s * (c.cb * cabW(mz) + .17), my + .03, mz - .07, .17, .11, .012); Bar('black', [s * c.cb * cabW(mz) * .96, my - .06, mz + .02], [s * (c.cb * cabW(mz) + .14), my - .01, mz], .022); }
      c.win.slice(c.bed || c.win.length < 3 ? 0 : 1).forEach(w => { const z = w[0] + .17, y = topY(z) - .19; b.add(c.face === 'super' || c.open ? 'shade' : 'chrome', new T.CapsuleGeometry(.014, .15, 3, 8), mat(s * (F(z) * .985 + .018), y, z, Math.PI / 2)); });
      if (!c.open) { const ln = (z, y0, y1) => { for (let q = 0; q < 5; q++) { const a = lerp(y0, y1, q / 5), d = lerp(y0, y1, (q + 1) / 5); b.box('shade', s * (F(z) * [.978, .993, 1.0, .988, .984][q] - .001), (a + d) / 2, z, .01, d - a, .008); } }; for (const w of c.win) { const z = w[0] - .04, y0 = Math.max(sillAt(z) + .03, c.sill + .05), y1 = topY(z) - .07; if (y1 - y0 > .22) ln(z, y0, y1); } const zl = c.win[c.win.length - 1][1] + .1; if (Math.abs(zl - zf) > arch * .98) ln(zl, c.sill + .05, topY(zl) - .07);
        // إطار النوافذ ومقبض الوقود
        const w0 = c.win[0][0], w1 = c.win[c.win.length - 1][1]; for (let q = 0; q < 10; q++) { const a = lerp(w0, w1, q / 10), d = lerp(w0, w1, (q + 1) / 10); Bar(c.face === 'lux' || c.face === 'suv' ? 'chrome' : 'shade', [s * (c.cb * cabW(a) + .004), topY(a) + .005, a], [s * (c.cb * cabW(d) + .004), topY(d) + .005, d], .011); } }
      if (c.step) b.box('black', s * (hw * .98), c.sill - .06, (zf + zr) / 2, .18, .05, c.wb - arch * 2 - .1);
      if (c.flare) for (const zw of [zf, zr]) b.add('black', new T.TorusGeometry(arch * 1.04, .045 * c.flare, 8, low ? 8 : 30, Math.PI), mat(s * F(zw) * .985, hub0, zw, 0, Math.PI / 2, 0));
    }
  }
  /* الواجهة */
  const fz = front + .005, lampW = { suv: .4, retro: .3, lux: .46, sport: .42, super: .5, muscle: .34, mini: .36, ev: .5, buggy: .2 }[c.face];
  const fw = F(front), hlY = { suv: .9, retro: .99, lux: .66, sport: .63, super: .56, muscle: .75, mini: .68, ev: .68, buggy: .72 }[c.face];
  const noseZ = y => { for (let z = Lh; z > Lh - 1.2; z -= .02) if (topY(z) >= y + .05) return z; return Lh; };
  // رقعة تلتصق بانحناء المقدمة (للمصابيح)
  const surfZ = (x, y) => { for (let z = Lh; z > Lh - 1.4; z -= .01) if (x <= F(z) * .985 && y <= topY(z) - .012) return z; return Lh - 1.4; };
  const patch = (key, s, x0, x1, y0, y1, up, off) => {
    const nx = low ? 4 : 12, ny = low ? 1 : 3, pos = [], P = (i, j) => { const u = i / nx, x = lerp(x0, x1, u), y = lerp(y0, y1, j / ny) + up * u; return [s * (x + off * .6), y, surfZ(x, y) + off]; };
    for (let i = 0; i < nx; i++) for (let j = 0; j < ny; j++) { const a = P(i, j), q = P(i + 1, j), r = P(i + 1, j + 1), d = P(i, j + 1); (s > 0 ? [a, q, r, a, r, d] : [a, r, q, a, d, r]).forEach(p => pos.push(...p)); }
    const g = new T.BufferGeometry(); g.setAttribute('position', new T.Float32BufferAttribute(pos, 3)); g.computeVertexNormals(); b.add(key, g);
  };
  for (const s of [1, -1]) {
    const zz = noseZ(hlY), x = s * Math.min(F(zz - .06) - lampW / 2 + .015, fw + .02);
    if (c.face === 'buggy') { for (const q of [0]) { b.cyl('head', s * .3, .98, 1.0, .11, .11, .05, 18, Math.PI / 2); b.cyl('black', s * .3, .98, .95, .125, .1, .1, 18, Math.PI / 2); } }
    else if (c.face === 'retro') { b.cyl('head', s * fw * .72, hlY, zz + .015, .115, .115, .06, 18, Math.PI / 2); b.add('chrome', new T.TorusGeometry(.12, .018, 6, 20), mat(s * fw * .72, hlY, zz + .04)); b.box('lampamber', s * fw * .72, hlY - .2, zz + .01, .16, .06, .04); }
    else if (c.face === 'muscle') { b.box('black', x, hlY, zz - .02, lampW + .04, .17, .1, 0, s * .16); for (const d of [-.08, .08]) b.cyl('head', x + d, hlY, zz + .035, .062, .062, .05, 14, Math.PI / 2); }
    else {
      const th = { suv: .18, lux: .13, sport: .115, super: .09, mini: .2, ev: .06 }[c.face];
      const x1 = F(Lh - .32) * .97, x0 = x1 - lampW, up = { suv: .02, lux: .05, sport: .07, super: .08, mini: .05, ev: .03 }[c.face];
      patch('shade', s, x0 - .025, x1 + .015, hlY - th / 2 - .02, hlY + th / 2 + .02, up, .014);
      if (low || c.face === 'ev' || c.face === 'super') patch('head', s, x0, x1, hlY - th / 2, hlY + th / 2, up, .028);
      else { patch('head', s, x0, x1, hlY + th * .22, hlY + th / 2, up, .026); for (const q of [.3, .68]) { const x = lerp(x0, x1, q), y = hlY - th * .16 + up * q, z = surfZ(x, y) + (c.face === 'sport' || c.face === 'lux' ? .022 : .004); b.ball('head', s * x, y, z, th * .27, 1, 1, .7, 14); b.add('chrome', new T.TorusGeometry(th * .29, .008, 6, 18), mat(s * x, y, z + .022, -.1, s * .3)); } }
    }
    // خلفي
    const ry2 = topY(-Lh) - (c.face === 'suv' || c.face === 'retro' ? .16 : .09), bw = F(-Lh), tall = c.bed || c.face === 'retro' || c.face === 'mini' || c.open;
    const suvTall = c.id === 'haiba' || c.id === 'dawriya';
    { const T2 = tall || suvTall, tw = T2 ? .15 : .42, tt = T2 ? .34 : .11, tx = s * (bw - (T2 ? .1 : .24)), ty = ry2 - (T2 ? .08 : 0), rz = s * -.06; if (low) b.box('tail', tx, ty, -Lh - .004, tw, tt, .06, 0, rz); else { b.box('tdark', tx, ty, -Lh + .004, tw, tt, .07, 0, rz); if (T2) for (const q of [-1, 0, 1]) b.box('tail', tx, ty + q * tt * .3, -Lh - .03, tw * .8, tt * .2, .02, 0, rz); else for (const q of [-1, 1]) b.box('tail', tx, ty + q * tt * .24, -Lh - .03, tw * .93, tt * .26, .02, 0, rz); b.box('chrome', tx, ty - tt * .5 - .02, -Lh - .02, tw * .6, .022, .02, 0, rz); } }
    if (!low) { b.add('chrome', new T.CylinderGeometry(.05, .05, .16, 16, 1, true), mat(s * bw * .62, bumper + .01, -Lh - .01, Math.PI / 2)); b.cyl('black', s * bw * .62, bumper + .01, -Lh - .01, .044, .044, .12, 14, Math.PI / 2); }
    if (c.face === 'sport' || c.face === 'super' || c.face === 'muscle') b.box('black', s * (fw * .72), bumper + .1, fz - .02, .3, .13, .06);
  }
  if (['sport', 'super', 'lux', 'ev'].includes(c.face)) b.box('tail', 0, topY(-Lh) - .09, -Lh - .002, F(-Lh) * 1.2, .035, .05);
  const G = { suv: [1.02, .3, .84], retro: [1.0, .26, .98], lux: [.86, .24, .56], sport: [.8, .2, .4], super: [.5, .1, .3], muscle: [.9, .16, .74], mini: [.8, .16, .42], ev: [.9, .1, .34], buggy: [.01, .01, .6] }[c.face];
  b.box('black', 0, G[2], fz - .02, G[0], G[1], .07);
  if (!low) {
    if (c.face === 'suv') { for (let i = -1; i <= 1; i++) b.box('chrome', 0, G[2] + i * .085, fz + .02, G[0] * .95, .028, .03); for (const s of [1, -1]) b.box('chrome', s * G[0] * .5, G[2], fz + .015, .04, G[1] * 1.05, .035); }
    if (c.face === 'retro') for (let i = -3; i <= 3; i++) b.box('chrome', i * .13, G[2], fz + .015, .025, G[1] * .9, .03);
    if (c.face === 'lux') { for (let i = -4; i <= 4; i++) b.box('chrome', i * .085, G[2], fz + .015, .018, G[1] * .92, .03); for (const s of [1, -1]) b.box('chrome', 0, G[2] + s * G[1] * .5, fz + .012, G[0], .022, .035); }
    if (c.face === 'sport') for (let i = -5; i <= 5; i++) b.box('chrome', i * .07, G[2], fz + .012, .01, G[1] * .86, .02);
    if (c.face === 'muscle') b.box('chrome', 0, G[2], fz + .014, G[0] * .95, .012, .02);
  }
  if (!low && !c.open) { const gy = G[2] + (c.face === 'suv' || c.face === 'retro' ? .0 : G[1] * .5 + .1); if (c.face !== 'retro') { b.cyl('chrome', 0, gy, fz + (c.face === 'suv' ? .035 : -.0), .055, .055, .03, 24, Math.PI / 2); b.cyl('shade', 0, gy, fz + (c.face === 'suv' ? .05 : .014), .04, .04, .012, 20, Math.PI / 2); } for (const s of [1, -1]) if (c.face === 'suv') { b.box('shade', s * fw * .78, bumper + .13, fz - .03, .24, .1, .06); b.cyl('head', s * fw * .78, bumper + .13, fz + .002, .035, .035, .02, 14, Math.PI / 2); } if (c.face === 'suv' || c.face === 'retro') b.box('chrome', 0, c.sill - .02, fz - .1, fw * .9, .05, .16, .3); }
  if (c.open) { // هيكل الباقي: أنابيب وزنبركات
    const y = .95; for (const s of [1, -1]) { Bar('paint', [s * .62, y - .1, -.95], [s * .5, 1.72, -.6], .035); Bar('paint', [s * .5, 1.72, -.6], [s * .46, 1.7, .2], .035); Bar('paint', [s * .46, 1.7, .2], [s * .6, y - .08, .95], .035); Bar('paint', [s * .5, 1.72, -.6], [s * .42, 1.05, -1.6], .03); Bar('paint', [s * .66, .55, -.9], [s * .66, .55, .95], .04); for (const z of [zf, zr]) { Bar('black', [s * .3, .58, z], [s * hw * .86, .46, z], .035); Bar('gold', [s * .38, 1.0, z], [s * hw * .78, .5, z], .045); } } for (const z of [-.6, .2]) Bar('paint', [-.48, 1.71, z], [.48, 1.71, z], .035); b.box('chrome', 0, 1.0, -1.35, .6, .34, .5); for (const s of [1, -1]) Bar('chrome', [s * .2, 1.05, -1.5], [s * .26, 1.25, -1.95], .035); b.box('paint', 0, 1.74, -.2, .9, .03, .8); }
  b.box('black', 0, bumper - .02, fz - .05, fw * 1.7, c.face === 'suv' || c.face === 'retro' ? .16 : .07, .14);
  b.box('black', 0, bumper, -Lh + .03, F(-Lh) * 1.75, c.face === 'suv' || c.face === 'retro' ? .17 : .12, .12);
  if (c.face === 'retro') b.box('chrome', 0, bumper + .04, fz + .05, fw * 1.95, .13, .1);
  if (c.scoop) b.box('black', 0, topY(1.2) + .06, 1.2, .5, .07, .55, -.02);
  if (c.snorkel) { b.box('black', -hw * .93, 1.55, 1.0, .07, .9, .07, -.45); b.box('black', -hw * .93, 1.98, .77, .1, .14, .12); }
  if (c.spare) { b.cyl('tire', .18, 1.12, -Lh - .02, .38, .38, .24, 22, Math.PI / 2); b.cyl('rim', .18, 1.12, -Lh - .16, .24, .24, .06, 18, Math.PI / 2); b.cyl('rimdark', .18, 1.12, -Lh - .19, .08, .08, .05, 10, Math.PI / 2); }
  if (!low) {
    const by = topY(0), zs2 = c.win[c.win.length - 1][0] + .1, hs = Math.min(.34, Hmax - by - .12); const seatAt = (x, z) => { b.box('seat', x, by + hs * .3, z, .44, hs * 1.1, .12, -.18); b.box('seat', x, by + hs * .95, z - .07, .22, .13, .09, -.18); };
    for (const s of [1, -1]) seatAt(s * c.cb * .45, zs2); if (c.win.length > 1 && !c.bed) b.box('seat', 0, by + hs * .25, c.win[0][0] + .45, c.cb * 1.35, hs, .13, -.18); b.box('shade', 0, by + .04, z1 - .42, c.cb * 1.5, .12, .4);
    const dx = c.cb * .45, dz = zs2 + .17, sc = Math.min(1, (Hmax - by - .06) / .58); // السائق بالكندورة
    b.add('driver', new T.CapsuleGeometry(.17, .22, 4, 10), mat(dx, by - .02, dz)); b.ball('dskin', dx, by + .36 * sc, dz + .03, .105, .95, 1.15, 1, 14); b.ball('driver', dx, by + .4 * sc, dz, .128, 1, .95, 1.05, 14); b.cyl('dhair', dx, by + .45 * sc, dz, .125, .125, .03, 18); for (const s of [1, -1]) { Bar('driver', [dx + s * .18, by + .1, dz], [dx + s * .14, by + .06, dz + .42], .045); } b.add('dwheel', new T.TorusGeometry(.17, .016, 8, 24), mat(dx, by + .1, dz + .46, -.35));
  }
  if (c.siren) { const y = Hmax + .1, z = -.1; b.box('shade', 0, y - .03, z, c.ct * 1.5, .05, .3); b.box('sirenR', c.ct * .4, y + .04, z, c.ct * .62, .1, .24); b.box('sirenB', -c.ct * .4, y + .04, z, c.ct * .62, .1, .24); b.box('chrome', 0, y + .04, z, .12, .1, .24); }
  if (c.fin && !low) b.box('paint', 0, topY(-1.5) + .07, -1.5, .03, .16, 1.2, -.05);
  /* إضافات */
  const flatZ = [rf.filter(p => p[1] > Hmax - .12)[0][0], rf.filter(p => p[1] > Hmax - .12).slice(-1)[0][0]], rz = (flatZ[0] + flatZ[1]) / 2, rl = Math.max(.6, flatZ[1] - flatZ[0]), rw = c.ct * 1.5;
  if (c.rack && !t.rack) for (const s of [1, -1]) b.box('black', s * c.ct * .84, Hmax + .07, rz, .04, .035, rl * .95);
  if (t.rack) {
    for (const s of [1, -1]) { b.box('black', s * rw / 2, Hmax + .17, rz, .035, .035, rl); b.box('black', s * rw / 2, Hmax + .08, rz, .035, .035, rl); for (const k of [-1, 0, 1]) b.box('black', s * rw / 2, Hmax + .1, rz + k * rl * .46, .035, .17, .035); }
    for (let i = 0; i <= 6; i++) b.box('black', 0, Hmax + .08, rz + (i / 6 - .5) * rl, rw, .03, .035);
    b.box('seat', .2 * rw, Hmax + .2, rz + rl * .12, rw * .42, .22, rl * .4); b.cyl('lampamber', -.25 * rw, Hmax + .2, rz, .1, .1, rl * .55, 10, Math.PI / 2);
  }
  if (t.lamps) { const y = Hmax + (t.rack ? .26 : .1), z = flatZ[1] - .05; b.box('black', 0, y, z, c.ct * 1.5, .09, .08); for (let i = 0; i < 6; i++) b.box('head', (i - 2.5) * c.ct * .24, y, z + .04, c.ct * .19, .06, .03); }
  if (t.bar) {
    const y = c.sill + .12, z = Lh + .14;
    for (const s of [1, -1]) { b.cyl('black', s * .34, y + .22, z, .035, .035, .56, 10); b.cyl('black', s * fw * .72, y + .06, z - .03, .03, .03, .34, 8); b.box('black', s * .34, y, z - .1, .08, .1, .24); }
    b.cyl('black', 0, y + .48, z, .035, .035, .7, 10, 0, 0, Math.PI / 2); b.cyl('black', 0, y + .16, z, .035, .035, fw * 1.5, 10, 0, 0, Math.PI / 2);
    for (const s of [1, -1]) b.cyl('head', s * .17, y + .3, z + .03, .085, .085, .07, 14, Math.PI / 2);
  }
  if (t.wing) {
    const hasTop = c.face === 'suv' || c.face === 'retro' || c.face === 'mini', y = c.bed ? topY(-Lh) : hasTop ? Hmax : topY(-Lh + .1), z = c.bed ? -Lh + .25 : hasTop ? flatZ[0] - .1 : -Lh + .2, w = hasTop && !c.bed ? c.ct * 1.6 : c.W * .84;
    if (t.wing === 1) b.box('paint', 0, y + .05, z - .04, w, .04, .24, .18);
    else { const h = hasTop && !c.bed ? .16 : .34; b.box('black', 0, y + h, z - .06, w * 1.04, .035, .32, .16); for (const s of [1, -1]) { b.box('black', s * w * .34, y + h / 2, z - .03, .03, h, .16); b.box('paint', s * w * .52, y + h, z - .06, .025, .17, .36); } }
  }
  // خطوط على الغطاء والسقف
  if (t.stripes && !low) {
    const strip = (x0, x1) => {
      const pos = [], pts = [];
      for (let z = -Lh + .04; z <= Lh - .04; z += .06) { if (inBed(z)) { pts.push(null); continue; } const cab = z > z0 && z < z1 && roofY(z) > topY(z) + .03; const y = Math.max(topY(z) + crown, cab ? roofY(z) + .033 : 0) + (c.face === 'muscle' && z > .86 ? .05 : .016); const gl = cab && !(z >= flatZ[0] - .12 && z <= flatZ[1] + .08); pts.push(gl ? null : [z, y]); }
      for (let i = 0; i < pts.length - 1; i++) { const a = pts[i], d = pts[i + 1]; if (!a || !d || Math.abs(a[1] - d[1]) > .12) continue; pos.push(x0, a[1], a[0], x0, d[1], d[0], x1, d[1], d[0], x0, a[1], a[0], x1, d[1], d[0], x1, a[1], a[0]); }
      const g = new T.BufferGeometry(); g.setAttribute('position', new T.Float32BufferAttribute(pos, 3)); g.computeVertexNormals();
      return g;
    };
    if (t.stripes === 1) { b.add('stripe', strip(-.3, -.1)); b.add('stripe', strip(.1, .3)); }
    if (t.stripes === 2) b.add('stripe', strip(-.3, .3));
    if (t.stripes === 3) for (const s of [1, -1]) {
      const pos = [], y = c.sill + (topY(0) - c.sill) * .42;
      for (let z = zr + arch + .02; z < zf - arch - .06; z += .08) { const z2 = Math.min(z + .08, zf - arch - .02), xa = s * (F(z) + .006), xb = s * (F(z2) + .006), q = [[xa, y - .06, z], [xb, y - .06, z2], [xb, y + .06, z2], [xa, y - .06, z], [xb, y + .06, z2], [xa, y + .06, z]]; (s > 0 ? [0, 2, 1, 3, 5, 4] : [0, 1, 2, 3, 4, 5]).forEach(k => pos.push(...q[k])); }
      const g = new T.BufferGeometry(); g.setAttribute('position', new T.Float32BufferAttribute(pos, 3)); g.computeVertexNormals(); b.add('stripe', g);
    }
  }
  /* الخامات */
  const fin = (FINISH[t.finish] || FINISH[0])[1], tint = TINTS[t.tint] || TINTS[1], own = [];
  const glossy = !low && t.finish !== 2, M = (o, K = T.MeshStandardMaterial) => { const m = new K(o); own.push(m); return m; };
  const mats = { ...S,
    paint: M({ color: t.paint, ...fin, ...(glossy ? { clearcoat: 1, clearcoatRoughness: .04 } : {}) }, glossy ? T.MeshPhysicalMaterial : undefined), roof: M({ color: t.roof || t.paint, ...fin, ...(glossy ? { clearcoat: 1, clearcoatRoughness: .04 } : {}) }, glossy ? T.MeshPhysicalMaterial : undefined), stripe: M({ color: t.stripeColor, ...fin, polygonOffset: true, polygonOffsetFactor: -2, side: T.DoubleSide }),
    glass: M({ color: tint[1], roughness: tint[2], metalness: .5, transparent: !low, opacity: low ? 1 : tint[3], envMapIntensity: 1.5 }), driver: S.white, dwheel: S.shade, dskin: S.skin, dhair: S.hair, gold: M({ color: '#d8a52e', roughness: .35, metalness: .8 }), sirenR: M({ color: '#b3121a', roughness: .2, emissive: '#ff1a1a', emissiveIntensity: .3 }), sirenB: M({ color: '#1240c0', roughness: .2, emissive: '#1f5bff', emissiveIntensity: .3 }), rim: M({ color: t.rimColor, roughness: .28, metalness: .85 }),
    head: M({ color: '#f4f8fb', roughness: .12, metalness: .2, emissive: '#fff3d6', emissiveIntensity: .25 }), tail: M({ color: '#a30d12', roughness: .25, emissive: '#ff1414', emissiveIntensity: .25 }) };
  const body = b.build(mats), root = new T.Group(), chassis = new T.Group(); root.add(chassis); chassis.add(body);
  const bodyLift = lift[1]; body.position.y = bodyLift;
  // لوحات
  if (!low) {
    const pt = plateTexture(t.plate); const pm = M({ map: pt, roughness: .6 }); own.push(pt);
    const p1 = new T.Mesh(new T.PlaneGeometry(.5, .125), pm); p1.position.set(0, c.face === 'suv' || c.face === 'retro' ? bumper + .04 : bumper + .03, Lh + (c.face === 'retro' ? .108 : .035)); body.add(p1);
    const p2 = p1.clone(); p2.rotation.y = Math.PI; p2.position.set(c.spare ? -.5 : 0, c.spare ? .8 : Math.max(bumper + .16, topY(-Lh) - .33), -Lh - .02); body.add(p2);
    const dk = t.decal || (c.siren ? 9 : 0);
    if (dk) {
      const dt = decalTexture(dk, t.num, t.stripeColor), dm = M({ map: dt, transparent: true, roughness: .4, polygonOffset: true, polygonOffsetFactor: -3 }); own.push(dt);
      const sz = dk === 9 ? .95 : clamp((topY(0) - c.sill) * .78, .4, .6), z = (c.win[c.win.length - 1][0] + Math.min(c.win[c.win.length - 1][1], zf - arch - .1)) / 2 + .02;
      for (const s of [1, -1]) { const m = new T.Mesh(new T.PlaneGeometry(sz, sz), dm); m.position.set(s * (F(z) + .016), lerp(c.sill, topY(z), .5), z); m.rotation.y = s * Math.PI / 2; if (s < 0 && t.decal === 5) m.scale.x = 1; body.add(m); }
      if (t.decal === 1) { const m = new T.Mesh(new T.PlaneGeometry(.62, .62), dm); m.rotation.set(-Math.PI / 2 + .03, 0, 0); m.position.set(0, topY(zf - .25) + crown + .03, zf - .2); body.add(m); }
    }
  }
  /* العجلات */
  const wb = wheelBag(wr, ww, t.rim, c.off > .85 || big > 1.1, low), wheels = [], track = hw - ww * .5 + (big > 1.5 ? .22 : .015);
  const tmpl = wb.build(mats); if (low) tmpl.children.forEach(m => m.castShadow = false);
  // قرص ضبابي يظهر مع السرعة بدل وميض الأذرع + كاليبر ثابت
  let blurM = null; if (!low) { const ri = wr * .78, bt = cnv(128, 128, g => { const q = g.createRadialGradient(64, 64, 4, 64, 64, 62), k = new T.Color(t.rimColor).getStyle(); q.addColorStop(0, k); q.addColorStop(.2, 'rgba(30,32,35,.85)'); q.addColorStop(.75, 'rgba(60,64,68,.6)'); q.addColorStop(.9, k); q.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = q; g.fillRect(0, 0, 128, 128); }); own.push(bt); blurM = M({ map: bt, transparent: true, opacity: 0, depthWrite: false, roughness: .5, side: T.DoubleSide }); mats.blur = blurM; tmpl.userData.bg = new T.CircleGeometry(ri, 28); }
  const cal = M({ color: ['sport', 'super', 'muscle', 'ev'].includes(c.face) ? '#d3121f' : '#4a4d52', roughness: .4 });
  for (const [x, z, f] of [[1, zf, 1], [-1, zf, 1], [1, zr, 0], [-1, zr, 0]]) { const piv = new T.Group(), sp = tmpl.clone(); piv.add(sp); if (!low) { const d = new T.Mesh(tmpl.userData.bg, blurM); d.rotation.y = Math.PI / 2; d.position.x = x * ww * .46; d.renderOrder = 2; piv.add(d); const k = new T.Mesh(new T.BoxGeometry(.07, wr * .34, wr * .2), cal); k.position.set(x * ww * .12, 0, -wr * .5); piv.add(k); } piv.position.set(x * track, wr, z); root.add(piv); wheels.push({ piv, sp, front: !!f, y: wr }); }
  if (big > 1.5) for (const z of [zf, zr]) { const a = new T.Mesh(new T.CylinderGeometry(.07, .07, track * 2, 8), S.black); a.rotation.z = Math.PI / 2; a.position.set(0, wr, z); root.add(a); const k = new T.Mesh(new T.BoxGeometry(1, .7, .12), S.black); k.position.set(0, wr + .4, z); root.add(k); }
  // نيون
  const nc = (NEONS[t.neon] || NEONS[0])[1]; let neon = null;
  if (nc && !low) {
    const nt = cnv(64, 64, g => { const r = g.createRadialGradient(32, 32, 6, 32, 32, 32); r.addColorStop(0, '#fff'); r.addColorStop(.5, 'rgba(255,255,255,.55)'); r.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = r; g.fillRect(0, 0, 64, 64); });
    own.push(nt); neon = new T.Mesh(new T.PlaneGeometry(c.W * 1.9, c.L * 1.3), M({ map: nt, color: nc, transparent: true, depthWrite: false, blending: T.AdditiveBlending }, T.MeshBasicMaterial)); neon.rotation.x = -Math.PI / 2; neon.position.y = .06; root.add(neon);
  }
  /* الداخلية (لكاميرا السائق) */
  let cockpit = null, sw = null;
  if (opt.cockpit) {
    const k = new Bag(), dz = z1 - .2, dy = topY(z1) - .02;
    k.box('black', 0, dy - .06, dz - .12, c.cb * 1.75, .2, .5, .1); k.box('seat', 0, dy - .2, dz - .4, c.cb * 1.75, .2, .12); k.box('paint', 0, dy - .115, dz - .4, c.cb * 1.6, .018, .14);
    k.box('black', 0, dy - .02, dz - .37, .34, .2, .05, -.15); k.box('screen', 0, dy - .02, dz - .402, .3, .16, .01, -.15);
    for (const s of [1, -1]) { const a = new T.Vector3(s * c.cb * .97, topY(z1), z1 - .02), zz = flatZ[1], e = new T.Vector3(s * c.ct * .9, Hmax - .05, zz); const m = a.clone().add(e).multiplyScalar(.5), g = new T.BoxGeometry(.07, a.distanceTo(e) + .1, .07); const q = new T.Quaternion().setFromUnitVectors(new T.Vector3(0, 1, 0), e.clone().sub(a).normalize()); k.add('black', g, new T.Matrix4().compose(m, q, new T.Vector3(1, 1, 1))); k.box('seat', s * c.cb * .97, dy - .12, dz - 1, .08, .3, 1.5); }
    k.box('black', 0, Hmax + .05, flatZ[1] + .02, c.ct * 1.9, .05, .1); k.box('glass', 0, Hmax - .07, flatZ[1] + .04, .24, .07, .03); for (let q = 0; q < 8; q++) { const zq = z1 - .5 - q * .35; k.box('black', 0, topY(zq) + .01, zq, c.cb * 1.96, .12, .37); }
    cockpit = k.build({ ...mats, screen: M({ color: '#0b2a3a', emissive: '#1d87b5', emissiveIntensity: .8 }) }, false);
    sw = new T.Group(); const w = new Bag(); w.add('black', new T.TorusGeometry(.185, .02, 8, 30)); w.cyl('black', 0, 0, 0, .06, .06, .04, 16, Math.PI / 2); w.box('chrome', 0, 0, .012, .34, .03, .015); w.box('chrome', 0, -.09, .012, .03, .16, .015); sw.add(w.build(mats, false));
    const swp = new T.Group(); swp.add(sw); swp.position.set(c.cb * .45, dy + .07, dz - .42); swp.rotation.set(.35, Math.PI, 0); cockpit.add(swp); cockpit.visible = false; cockpit.position.y = bodyLift; chassis.add(cockpit);
  }
  const eye = new T.Vector3(c.cb * .45, Math.min(Hmax - .14, topY(z1) + .36) + bodyLift, Math.min(z1 - 1.28, flatZ[1] - .3));
  return { id, spec: c, tune: t, root, chassis, body, wheels, mats, cockpit, sw, eye, hood: new T.Vector3(0, topY(z1) + .22 + bodyLift, z1 - .1), wr, track, zf, zr, hw: hw + (big > 1.5 ? .25 : 0), Lh, height: Hmax + bodyLift, neon,
    headPos: new T.Vector3(0, hlY + bodyLift, Lh),
    inside(on) { if (cockpit) cockpit.visible = on; for (const m of body.children) if (['liner', 'dskin', 'dhair', 'dwheel'].includes(m.name)) m.visible = !on; },
    spinBlur(v) { if (mats.blur) mats.blur.opacity = clamp((Math.abs(v) - 11) / 14, 0, .88); }, sirenFx(t, on) { const k = on ? (t * 5 | 0) % 2 : -1; mats.sirenR.emissiveIntensity = k === 0 ? 4 : .25; mats.sirenB.emissiveIntensity = k === 1 ? 5 : .25; },
    lights(on, brake) { mats.head.emissiveIntensity = on ? 2.6 : .25; mats.tail.emissiveIntensity = brake ? 3.2 : on ? 1.1 : .2; },
    dispose() { root.traverse(o => { if (o.geometry) o.geometry.dispose(); }); own.forEach(m => m.dispose()); } };
}
