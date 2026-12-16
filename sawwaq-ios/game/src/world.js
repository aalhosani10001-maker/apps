// العوالم: مدينة ، ريف ، صحراء — أرض وطرق ومباني ونباتات وحواجز تصادم
import * as T from 'three';
import { Bag, cnv, mat } from './cars.js';
import { lerp, clamp, smooth, rng, noise, fbm, Path, catmull, rounded } from './util.js';

export const SCENES = [{ id: 'city', name: 'المدينة', sub: 'أبراج وشوارع وكورنيش' }, { id: 'farm', name: 'الريف', sub: 'مزارع وتلال وبحيرة' }, { id: 'desert', name: 'الصحراء', sub: 'كثبان وخيام وواحة' }];
export const TIMES = [['day', 'نهار'], ['sunset', 'غروب'], ['night', 'ليل']];
export const WEATHERS = [['clear', 'صحو'], ['rain', 'مطر'], ['fog', 'ضباب']];

const SKY = {
  day: { top: '#2f7fd6', mid: '#86c0ee', low: '#dcebf2', sun: '#fff4dc', si: 3.0, hemi: 1.05, dir: [.45, .75, .35], cloud: '255,255,255', ca: .85, exp: 1 },
  sunset: { top: '#3a4a8a', mid: '#d98a78', low: '#ffd9a8', sun: '#ffc48a', si: 2.5, hemi: .95, dir: [.82, .26, .42], cloud: '255,190,150', ca: .7, exp: 1.02 },
  night: { top: '#050a1c', mid: '#101c3c', low: '#24335a', sun: '#9db8ff', si: 1.0, hemi: .8, dir: [-.4, .7, -.45], cloud: '60,75,115', ca: .35, exp: 1.12 },
};
export function makeSky(time, weather, scene) {
  const k = { ...SKY[time] };
  if (weather === 'rain') { const n = time === 'night'; Object.assign(k, { top: n ? '#070b14' : '#6d7a86', mid: n ? '#131a26' : '#98a4ad', low: n ? '#222b38' : '#bcc5ca', si: k.si * .35, hemi: k.hemi * .95, cloud: n ? '40,48,60' : '120,130,140', ca: 1 }); }
  const dust = scene === 'desert';
  if (weather === 'fog') { const n = time === 'night'; k.low = k.mid = dust ? (n ? '#2a241c' : '#d9b98a') : n ? '#1b2330' : '#cfd8dc'; k.si *= .5; k.ca *= .3; }
  const tex = cnv(1024, 512, (g, w, h) => {
    const gr = g.createLinearGradient(0, 0, 0, h); gr.addColorStop(0, k.top); gr.addColorStop(.36, k.mid); gr.addColorStop(.5, k.low); gr.addColorStop(.51, k.low); gr.addColorStop(1, k.low); g.fillStyle = gr; g.fillRect(0, 0, w, h);
    const r = rng(7), d = new T.Vector3(...k.dir).normalize(), sx = ((Math.atan2(d.z, -d.x) / (2 * Math.PI)) + .5) % 1 * w, sy = (Math.acos(d.y) / Math.PI) * h;
    if (time === 'night' && weather === 'clear') { for (let i = 0; i < 500; i++) { g.fillStyle = `rgba(255,255,255,${r() * .9})`; g.fillRect(r() * w, r() * h * .48, r() < .1 ? 1.6 : 1, 1); } }
    if (weather === 'clear') { const R = time === 'night' ? 60 : 130, q = g.createRadialGradient(sx, sy, 0, sx, sy, R); q.addColorStop(0, time === 'night' ? 'rgba(220,230,255,.6)' : 'rgba(255,246,220,.95)'); q.addColorStop(.12, time === 'night' ? 'rgba(150,170,220,.2)' : 'rgba(255,236,190,.5)'); q.addColorStop(1, 'rgba(255,230,180,0)'); g.fillStyle = q; g.fillRect(sx - R, sy - R, R * 2, R * 2); g.fillStyle = time === 'night' ? '#f4f6ff' : '#fffdf2'; g.beginPath(); g.arc(sx, sy, time === 'night' ? 7 : 9, 0, 7); g.fill(); }
    const nC = weather === 'rain' ? 60 : scene === 'desert' ? 9 : 22;
    for (let i = 0; i < nC; i++) { const cx = r() * w, cy = h * (.2 + r() * .24), s = 18 + r() * 34; for (let j = 0; j < 16; j++) { const x = cx + (r() - .5) * s * 4, y = cy + (r() - .6) * s * .5, R = s * (.3 + r() * .5); for (const o of [0, w, -w]) { const q = g.createRadialGradient(x + o, y, 0, x + o, y, R); q.addColorStop(0, `rgba(${k.cloud},${k.ca * .34})`); q.addColorStop(1, `rgba(${k.cloud},0)`); g.fillStyle = q; g.fillRect(x + o - R, y - R, R * 2, R * 2); } } }
  });
  tex.mapping = T.EquirectangularReflectionMapping; tex.wrapS = T.RepeatWrapping;
  return { tex, ...k };
}

const N = 220; // شبكة الأرض
export class World {
  constructor(id, time, weather, q) {
    this.id = id; this.time = time; this.weather = weather; this.q = q; this.R = rng(id.length * 977 + 5); this.group = new T.Group(); this.S = id === 'city' ? 1500 : 1300; this.half = this.S / 2; this.cell = this.S / N;
    this.col = new Map(); this.roads = []; this.spin = []; this.anim = []; this.ramps = []; this.night = time === 'night'; this.own = []; this.roadW = 7;
    this.M = this.mats();
    if (id === 'city') this.city(); else this.nature(id);
    this.group.traverse(o => { o.matrixAutoUpdate = !!o.userData.live; if (!o.userData.live) o.updateMatrix(); });
  }
  mats() {
    const S = (color, roughness = .85, metalness = 0, o = {}) => { const m = new T.MeshStandardMaterial({ color, roughness, metalness, ...o }); this.own.push(m); return m; };
    const nt = this.night, win = (bg, fr, glass, cols, rows, seed, lit) => {
      const paint = em => cnv(256, 256, (g, w, h) => { const r = rng(seed); g.fillStyle = em ? '#000' : bg; g.fillRect(0, 0, w, h); const cw = w / cols, ch = h / rows; for (let i = 0; i < cols; i++) for (let j = 0; j < rows; j++) { const on = r() < lit, a = r(); if (em) { if (on) { g.fillStyle = a < .5 ? '#ffd48a' : a < .8 ? '#fff1cf' : '#a9d2ff'; g.fillRect(i * cw + cw * fr, j * ch + ch * fr, cw * (1 - 2 * fr), ch * (1 - 2 * fr)); } } else { const q = g.createLinearGradient(0, j * ch, 0, j * ch + ch); q.addColorStop(0, glass[0]); q.addColorStop(1, glass[1]); g.fillStyle = q; g.fillRect(i * cw + cw * fr, j * ch + ch * fr, cw * (1 - 2 * fr), ch * (1 - 2 * fr)); g.fillStyle = `rgba(255,255,255,${a * .12})`; g.fillRect(i * cw + cw * fr, j * ch + ch * fr, cw * (1 - 2 * fr), ch * (1 - 2 * fr)); } } });
      const map = paint(0), o = { map }; map.wrapS = map.wrapT = T.RepeatWrapping; this.own.push(map);
      if (nt) { const e = paint(1); e.wrapS = e.wrapT = T.RepeatWrapping; o.emissiveMap = e; o.emissive = '#ffffff'; o.emissiveIntensity = 1.1; this.own.push(e); } return o;
    };
    const lamp = { emissive: '#ffe2a0', emissiveIntensity: nt ? 3 : .05 };
    const M = {
      white: S('#f1eee6'), sand: S('#d8c19a'), cream: S('#e7d9bd'), red: S('#b5382c'), brown: S('#6d4a2f'), dark: S('#24272b', .7, .2), grey: S('#8f9499'), conc: S('#b9b7b0'), green: S('#3f7d3a'), blue: S('#2c6ea8', .5), yellow: S('#f2bd1d', .6), orange: S('#ef6b1a', .6), black: S('#141210', .9), metal: S('#c3c9cd', .35, .8), gold: S('#c79a3a', .35, .8), skin: S('#b9835a'),
      side: S('#c9c4b8', .9), grass: S('#6fa052', 1), lamp: S('#fff2cf', .4, 0, lamp), glassB: S('#5f8fae', .08, .75), water: S('#2b7f9e', .06, .35), flame: S('#ff8a1e', .5, 0, { emissive: '#ff6a00', emissiveIntensity: 2.5 }), hay: S('#d8ad4b', 1), wood: S('#8a6238'), roofR: S('#a3402c', .8), stripeT: S('#e8e0d0'), carpet: S('#9c1f2b'), neonB: S('#39c6ff', .4, 0, { emissive: '#1fa9ff', emissiveIntensity: nt ? 2.4 : .3 }), gRed: S('#ef3340', .7, 0, { side: 2 }), gGreen: S('#00843d', .7, 0, { side: 2 }), gWhite: S('#ffffff', .7, 0, { side: 2 }), gBlack: S('#111', .7, 0, { side: 2 }),
    };
    if (this.id === 'city') {
      M.f1 = S('#fff', .55, .05, win('#d9cdb6', .2, ['#4f6f86', '#2c4152'], 6, 6, 3, .4)); M.f2 = S('#fff', .18, .55, win('#5b7f97', .05, ['#7fb0cf', '#3c6d8f'], 5, 8, 4, .35));
      M.f3 = S('#fff', .6, .05, win('#f0ece2', .24, ['#577186', '#33475a'], 5, 5, 5, .45)); M.f4 = S('#fff', .25, .5, win('#2d3640', .07, ['#526b7d', '#1f2d38'], 4, 9, 6, .3)); M.f5 = S('#fff', .6, .05, win('#b98d68', .25, ['#4b6170', '#2b3a46'], 6, 5, 8, .4));
    }
    return M;
  }
  /* ---- تصادم ---- */
  _put(k, o) { (this.col.get(k) || this.col.set(k, []).get(k)).push(o); }
  circle(x, z, r) { const o = { x, z, r }; for (let i = Math.floor((x - r) / 20); i <= Math.floor((x + r) / 20); i++) for (let j = Math.floor((z - r) / 20); j <= Math.floor((z + r) / 20); j++) this._put(i * 1000 + j, o); }
  rect(x, z, hx, hz, a = 0) { const o = { x, z, hx, hz, c: Math.cos(a), s: Math.sin(a), b: 1 }, r = Math.hypot(hx, hz); for (let i = Math.floor((x - r) / 20); i <= Math.floor((x + r) / 20); i++) for (let j = Math.floor((z - r) / 20); j <= Math.floor((z + r) / 20); j++) this._put(i * 1000 + j, o); }
  hit(x, z, r) { // أقرب خروج من الحواجز
    const l = this.col.get(Math.floor(x / 20) * 1000 + Math.floor(z / 20)); if (!l) return null; let best = null;
    for (const o of l) {
      if (!o.b) { const dx = x - o.x, dz = z - o.z, d = Math.hypot(dx, dz), p = r + o.r - d; if (p > 0 && (!best || p > best.p)) best = { p, nx: dx / (d || 1), nz: dz / (d || 1) }; }
      else { const dx = x - o.x, dz = z - o.z, lx = dx * o.c - dz * o.s, lz = dx * o.s + dz * o.c, cx = clamp(lx, -o.hx, o.hx), cz = clamp(lz, -o.hz, o.hz); let ex = lx - cx, ez = lz - cz, d = Math.hypot(ex, ez), p;
        if (d > 1e-5) { p = r - d; if (p <= 0) continue; ex /= d; ez /= d; } else { const ax = o.hx - Math.abs(lx), az = o.hz - Math.abs(lz); if (ax < az) { ex = Math.sign(lx) || 1; ez = 0; p = ax + r; } else { ex = 0; ez = Math.sign(lz) || 1; p = az + r; } }
        if (!best || p > best.p) best = { p, nx: ex * o.c + ez * o.s, nz: -ex * o.s + ez * o.c }; }
    } return best;
  }
  /* ---- ارتفاع الأرض ---- */
  terrain(x, z) { if (!this.H) return 0; const f = clamp((x + this.half) / this.cell, 0, N - .001), g = clamp((z + this.half) / this.cell, 0, N - .001), i = Math.floor(f), j = Math.floor(g), u = f - i, v = g - j, w = N + 1, H = this.H, a = H[j * w + i], b = H[j * w + i + 1], c = H[(j + 1) * w + i], d = H[(j + 1) * w + i + 1]; return u + v < 1 ? a + (b - a) * u + (c - a) * v : d + (c - d) * (1 - u) + (b - d) * (1 - v); }
  ground(x, z) { let h = this.terrain(x, z); for (const r of this.ramps) { const dx = x - r.x, dz = z - r.z, l = dx * r.s + dz * r.c, w = dx * r.c - dz * r.s; if (l > -r.L && l < r.L && Math.abs(w) < r.W) h = Math.max(h, r.y + (l + r.L) / (2 * r.L) * r.H); } return h; }
  roadDist(x, z) { if (!this.D) { // مدينة
      const g = 120, a = Math.abs(x - Math.round(x / g) * g), b = Math.abs(z - Math.round(z / g) * g), L = 480 + 8; if (Math.abs(x) > L || Math.abs(z) > L) return 99; return Math.min(a, b); }
    const i = clamp(Math.round((x + this.half) / this.cell), 0, N), j = clamp(Math.round((z + this.half) / this.cell), 0, N); return this.D[j * (N + 1) + i]; }
  surface(x, z) { const d = this.roadDist(x, z); return d < this.roadW + .8 ? 'road' : this.id === 'city' ? (Math.abs(x) < 490 && Math.abs(z) < 490 ? 'road' : 'sand') : this.id === 'desert' ? 'sand' : 'grass'; }
  ramp(x, z, a, L = 4.5, W = 2.6, H = 1.7) {
    const y = this.terrain(x, z), r = { x, z, s: Math.sin(a), c: Math.cos(a), L, W, H, y }; this.ramps.push(r);
    const g = new T.BufferGeometry(), v = [[-W, 0, -L], [W, 0, -L], [W, 0, L], [-W, 0, L], [W, H, L], [-W, H, L]], f = [0, 5, 4, 0, 4, 1, 2, 3, 5, 2, 5, 4].slice(0), tri = [0, 5, 4, 0, 4, 1, 3, 2, 4, 3, 4, 5, 1, 4, 2, 0, 3, 5]; g.setAttribute('position', new T.Float32BufferAttribute(tri.flatMap(i => v[i]), 3)); g.computeVertexNormals();
    const m = new T.Mesh(g, this.M.orange); m.material.side = T.DoubleSide; m.position.set(x, y + .02, z); m.rotation.y = a; m.castShadow = true; this.group.add(m);
    for (const s of [-.5, .5]) { const q = new T.Mesh(new T.BoxGeometry(.35, .03, Math.hypot(2 * L, H) * .9), this.M.white); q.position.set(s * W, H / 2 + .02, 0); q.rotation.x = -Math.atan2(H, 2 * L); m.add(q); }
  }
  inst(geoBag, list, shadow = true, mats = this.M) { // list: [x,y,z,ry,scale]
    if (!list.length) return; const m = new T.Matrix4(), q = new T.Quaternion(), up = new T.Vector3(0, 1, 0);
    // تقسيم لمناطق لتخفيف الرسم
    const cells = {}; for (const l of list) (cells[Math.floor((l[0] + 2000) / 260) + '_' + Math.floor((l[2] + 2000) / 260)] ||= []).push(l);
    const geos = {}; for (const k in geoBag.m) geos[k] = geoBag.geo(k);
    for (const c in cells) for (const k in geos) { const L = cells[c], im = new T.InstancedMesh(geos[k], mats[k], L.length); L.forEach((l, i) => { const s = l[4] || 1; m.compose(new T.Vector3(l[0], l[1], l[2]), q.setFromAxisAngle(up, l[3] || 0), new T.Vector3(s, s * (l[5] || 1), s)); im.setMatrixAt(i, m); }); im.castShadow = shadow; im.computeBoundingSphere(); this.group.add(im); }
  }
  addBag(b, shadow = true, recv = false) { const g = b.build(this.M, shadow); if (recv) g.children.forEach(c => c.receiveShadow = true); this.group.add(g); return g; }

  /* ---- نباتات ومجسمات ---- */
  palm(dates = true) {
    const b = new Bag(); for (let i = 0; i < 6; i++) b.cyl('trunk', Math.sin(i * .5) * .12, .55 + i * 1.1, 0, .2 - i * .012, .25 - i * .012, 1.15, 7);
    const top = 6.7, pos = []; for (let f = 0; f < 13; f++) { const a = f / 13 * 6.283 + (f % 2) * .2, up = f % 3 === 0 ? 1.1 : f % 3 === 1 ? .55 : .1, L = 3.1, pts = []; for (let k = 0; k <= 5; k++) { const t = k / 5; pts.push([t * L, up * t * 1.9 - t * t * (1.9 + (1 - up) * .9), .52 * Math.sin(Math.PI * Math.min(1, t * .82 + .14))]); } for (let k = 0; k < 5; k++) for (const s of [1, -1]) { const p = pts[k], q = pts[k + 1], V = (r, y, w) => [Math.cos(a) * r - Math.sin(a) * w * s, top + y - w * .45, Math.sin(a) * r + Math.cos(a) * w * s]; const A = V(p[0], p[1], 0), B = V(q[0], q[1], 0), C = V(q[0], q[1], q[2]), D = V(p[0], p[1], p[2]); pos.push(...A, ...B, ...C, ...A, ...C, ...D); } }
    const g = new T.BufferGeometry(); g.setAttribute('position', new T.Float32BufferAttribute(pos, 3)); g.computeVertexNormals(); b.add('frond', g); if (dates) for (const s of [0, 2.1, 4.2]) b.ball('date', Math.cos(s) * .42, top - .55, Math.sin(s) * .42, .24, 1, 1.5, 1, 6); return b;
  }
  tree(k) { const b = new Bag(); b.cyl('trunk', 0, 1, 0, .16, .24, 2.1, 7); const R = rng(k); if (k === 3) { for (let i = 0; i < 4; i++) b.cyl('leaf2', 0, 1.9 + i * 1.05, 0, .05, 1.65 - i * .33, 1.6, 8); } else for (let i = 0; i < 6; i++) { const g = new T.IcosahedronGeometry(1.05 + R() * .5, 1); b.add(i % 2 ? 'leaf' : 'leaf2', g, mat((R() - .5) * 1.9, 2.7 + R() * 1.5, (R() - .5) * 1.9)); } return b; }
  plants() { const S = (c, o = {}) => { const m = new T.MeshStandardMaterial({ color: c, roughness: .9, ...o }); this.own.push(m); return m; }; Object.assign(this.M, { trunk: S('#7a5a3c'), frond: S('#4f8a37', { side: T.DoubleSide }), date: S('#a4551c'), leaf: S('#5c9a3c', { flatShading: true }), leaf2: S('#467f34', { flatShading: true }), rock: S(this.id === 'desert' ? '#a97c52' : '#8d8f8c', { flatShading: true }), dry: S('#8c8f4a', { flatShading: true }) }); }
  flag(b, x, y, z, h = 12) { b.cyl('metal', x, y + h / 2, z, .07, .1, h, 8); const w = 3.2, f = 1.7; b.box('gGreen', x + w / 2 + .5, y + h - .4, z, w - .8, f / 3, .04); b.box('gWhite', x + w / 2 + .5, y + h - .4 - f / 3, z, w - .8, f / 3, .04); b.box('gBlack', x + w / 2 + .5, y + h - .4 - 2 * f / 3, z, w - .8, f / 3, .04); b.box('gRed', x + .5, y + h - .4 - f / 3, z, .85, f, .04); }
  person(b, x, y, z, a = 0) { const m = (dx, dy, dz) => [x + dx * Math.cos(a) + dz * Math.sin(a), y + dy, z - dx * Math.sin(a) + dz * Math.cos(a)]; b.cyl('white', ...m(0, .68, 0), .19, .31, 1.36, 10); b.ball('skin', ...m(0, 1.55, 0), .16); b.ball('white', ...m(0, 1.63, -.03), .19, 1, .85, 1); b.cyl('white', ...m(0, 1.45, -.12), .13, .22, .4, 8); b.cyl('black', ...m(0, 1.7, 0), .185, .185, .06, 12); b.cyl('white', ...m(.27, 1.05, .03), .055, .07, .62, 6, 0, 0, .18); b.cyl('white', ...m(-.27, 1.05, .03), .055, .07, .62, 6, 0, 0, -.18); }

  roadMesh(path, w, tex, closedLift = .14) {
    const n = path.n, pos = [], uv = [], idx = [], cols = 4; for (let i = 0; i <= n; i++) { const p = path.p[i % n], h = path.h[i % n]; for (let j = 0; j <= cols; j++) { const o = (j / cols - .5) * 2 * w, x = p[0] - Math.cos(h) * o, z = p[1] + Math.sin(h) * o; pos.push(x, this.terrain(x, z) + closedLift, z); uv.push(j / cols, i * path.gap / 16); } }
    for (let i = 0; i < n; i++) for (let j = 0; j < cols; j++) { const a = i * (cols + 1) + j, b = a + cols + 1; idx.push(a, a + 1, b, a + 1, b + 1, b); }
    const g = new T.BufferGeometry(); g.setAttribute('position', new T.Float32BufferAttribute(pos, 3)); g.setAttribute('uv', new T.Float32BufferAttribute(uv, 2)); g.setIndex(idx); g.computeVertexNormals();
    const nm = g.attributes.normal; if (nm.getY(0) < 0) { for (let i = 0; i < idx.length; i += 3) { const t = idx[i]; idx[i] = idx[i + 1]; idx[i + 1] = t; } g.setIndex(idx); g.computeVertexNormals(); }
    const wet = this.weather === 'rain', m = new T.Mesh(g, new T.MeshStandardMaterial({ map: tex, roughness: wet ? .28 : .9, metalness: wet ? .25 : 0, polygonOffset: true, polygonOffsetFactor: -1 })); m.receiveShadow = true; this.group.add(m); this.own.push(m.material, tex);
  }
  asphalt(kind) { return cnv(256, 512, (g, w, h) => { const r = rng(11); g.fillStyle = kind === 'farm' ? '#4d4f50' : '#4a4948'; g.fillRect(0, 0, w, h); for (let i = 0; i < 5000; i++) { const v = 50 + r() * 60; g.fillStyle = `rgba(${v},${v},${v},.35)`; g.fillRect(r() * w, r() * h, 2, 2); } g.fillStyle = '#f3f1ea'; g.fillRect(12, 0, 6, h); g.fillRect(w - 18, 0, 6, h); g.fillStyle = kind === 'desert' ? '#f5c518' : '#f3f1ea'; g.fillRect(w / 2 - 4, 0, 8, h * .55); if (kind === 'desert') { g.fillStyle = 'rgba(214,170,110,.5)'; for (let i = 0; i < 160; i++) g.fillRect(r() < .5 ? r() * 22 : w - r() * 22, r() * h, 10, 8); } }); }

  /* ================= ريف / صحراء ================= */
  nature(id) {
    const desert = id === 'desert', R = this.R; this.plants();
    const ctr = desert ? [[-380, -300], [-120, -400], [140, -330], [330, -400], [450, -190], [330, -20], [420, 190], [300, 400], [60, 330], [-60, 140], [-240, 210], [-330, 400], [-470, 250], [-400, 30], [-470, -140]]
      : [[-400, -330], [-180, -420], [60, -350], [190, -190], [380, -260], [460, -60], [350, 120], [430, 330], [200, 430], [60, 270], [-110, 330], [-260, 440], [-450, 300], [-360, 90], [-480, -100]];
    const loop = this.loop = new Path(catmull(ctr), 2.5), cross = this.cross = new Path(catmull(desert ? [[-400, 30], [-200, -60], [0, -110], [180, -30], [330, -20], [190, 30], [0, -50], [-200, 0]] : [[-360, 90], [-160, 30], [20, 60], [190, -190], [60, 20], [-160, 80]]), 3);
    this.roads = [loop]; const W = N + 1, H = this.H = new Float32Array(W * W), D = this.D = new Float32Array(W * W).fill(999), c = this.cell;
    const lake = this.lake = desert ? { x: 60, z: 60, r: 42 } : { x: 30, z: -110, r: 85 };
    const base = (x, z) => {
      const e = Math.max(Math.abs(x), Math.abs(z)) / this.half, edge = smooth(.84, 1, e) * 55; let h;
      if (desert) { const w = fbm(x * .004 + 3, z * .004, 2) * 2.2, a = Math.sin((x * .013 + z * .007) + w * 3.2), ridge = 1 - Math.abs(a); h = Math.pow(ridge, 1.6) * 15 * (.35 + noise(x * .005, z * .005)) + fbm(x * .012, z * .012) * 5; h += edge * (.5 + noise(x * .01, z * .01)); }
      else h = fbm(x * .0052 + 9, z * .0052 + 2, 3) * 30 - 6 + edge * (.6 + noise(x * .012, z * .012) * .9);
      const d = Math.hypot(x - lake.x, z - lake.z) / lake.r; h = lerp(h, desert ? 2 : 3, 1 - smooth(1.1, 2, d)); if (d < 1.15) h -= (1 - smooth(.5, 1.15, d)) * 4; return h;
    };
    // ارتفاع الطريق ناعم
    let rh = loop.p.map(p => base(p[0], p[1])); for (let k = 0; k < 3; k++) { const o = rh.slice(), n = rh.length, w = 24; let s = 0; for (let i = -w; i <= w; i++) s += o[(i + n) % n]; for (let i = 0; i < n; i++) { rh[i] = s / (2 * w + 1); s += o[(i + w + 1) % n] - o[(i - w + n) % n]; } }
    const RH = new Float32Array(W * W); loop.p.forEach((p, k) => { const ci = Math.round((p[0] + this.half) / c), cj = Math.round((p[1] + this.half) / c); for (let j = Math.max(0, cj - 6); j <= Math.min(N, cj + 6); j++) for (let i = Math.max(0, ci - 6); i <= Math.min(N, ci + 6); i++) { const d = Math.hypot(i * c - this.half - p[0], j * c - this.half - p[1]); if (d < D[j * W + i]) { D[j * W + i] = d; RH[j * W + i] = rh[k]; } } });
    for (let j = 0; j < W; j++) for (let i = 0; i < W; i++) { const q = j * W + i, x = i * c - this.half, z = j * c - this.half, b = base(x, z); H[q] = D[q] < 30 ? lerp(RH[q], b, smooth(11, 30, D[q])) : b; }
    // شبكة الأرض
    const pos = new Float32Array(W * W * 3), col = new Float32Array(W * W * 3), uv = new Float32Array(W * W * 2), idx = new Uint32Array(N * N * 6), C = new T.Color(), C2 = new T.Color();
    for (let j = 0; j < W; j++) for (let i = 0; i < W; i++) {
      const q = j * W + i, x = i * c - this.half, z = j * c - this.half, h = H[q]; pos.set([x, h, z], q * 3); uv.set([x / 9, z / 9], q * 2);
      const sl = Math.abs((H[j * W + Math.min(N, i + 1)] - H[j * W + Math.max(0, i - 1)])) / (2 * c);
      if (desert) { C.set('#d9a25e').lerp(C2.set('#eec488'), clamp(h / 17, 0, 1)).lerp(C2.set('#c07a3e'), clamp(sl * 1.1 + noise(x * .02, z * .02) * .3 - .1, 0, .8)); const d = Math.hypot(x - lake.x, z - lake.z) / lake.r; if (d < 1.7) C.lerp(C2.set('#7e9a4a'), 1 - smooth(1.15, 1.7, d)); }
      else { const fx = Math.floor((x + noise(x * .01, z * .01) * 40) / 62), fz = Math.floor((z + noise(z * .01, x * .01) * 40) / 48), t = noise(fx * 13.7 + .5, fz * 7.3 + .5); C.set('#6f9f45').lerp(C2.set('#8cb655'), noise(x * .02, z * .02)); const far = smooth(16, 26, D[q]); if (t > .62) C.lerp(C2.set('#d9bd5a'), .75 * far); else if (t < .3) C.lerp(C2.set('#4f8238'), .7 * far); else if (t < .38) C.lerp(C2.set('#8a6a45'), .6 * far); const e = Math.max(Math.abs(x), Math.abs(z)) / this.half; if (e > .84) C.lerp(C2.set('#4d7a3c'), smooth(.84, .95, e)); const dl = Math.hypot(x - lake.x, z - lake.z) / lake.r; if (dl < 1.25) C.lerp(C2.set('#c9b483'), 1 - smooth(1, 1.25, dl)); }
      col.set([C.r, C.g, C.b], q * 3);
    }
    let k = 0; for (let j = 0; j < N; j++) for (let i = 0; i < N; i++) { const a = j * W + i; idx.set([a, a + W, a + 1, a + 1, a + W, a + W + 1], k); k += 6; }
    const detail = cnv(256, 256, (g, w, h) => { const r = rng(3); g.fillStyle = '#eee'; g.fillRect(0, 0, w, h); if (desert) for (let y = 0; y < h; y++) { for (let x = 0; x < w; x += 4) { const v = 222 + 24 * Math.sin((y + 9 * Math.sin(x / w * 12.566)) / h * 2 * Math.PI * 11) + r() * 8; g.fillStyle = `rgb(${v},${v},${v})`; g.fillRect(x, y, 4, 1); } } else for (let i = 0; i < 9000; i++) { const v = 170 + r() * 85; g.fillStyle = `rgba(${v},${v},${v},.6)`; g.fillRect(r() * w, r() * h, 1.5, 4); } }); detail.wrapS = detail.wrapT = T.RepeatWrapping; detail.colorSpace = T.NoColorSpace;
    // أجزاء للأرض لتخفيف الرسم
    const tm = new T.MeshStandardMaterial({ vertexColors: true, map: detail, roughness: 1 }); this.own.push(tm, detail); const full = new T.BufferGeometry(); full.setAttribute('position', new T.BufferAttribute(pos, 3)); full.setAttribute('color', new T.BufferAttribute(col, 3)); full.setAttribute('uv', new T.BufferAttribute(uv, 2)); full.setIndex(new T.BufferAttribute(idx, 1)); full.computeVertexNormals();
    const B = 5, st = N / B; for (let bj = 0; bj < B; bj++) for (let bi = 0; bi < B; bi++) { const ix = []; for (let j = bj * st; j < (bj + 1) * st; j++) for (let i = bi * st; i < (bi + 1) * st; i++) { const a = j * W + i; ix.push(a, a + W, a + 1, a + 1, a + W, a + W + 1); } const g = new T.BufferGeometry(); for (const n of ['position', 'color', 'uv', 'normal']) g.setAttribute(n, full.attributes[n]); g.setIndex(ix); const x = (bi + .5) * st * c - this.half, z = (bj + .5) * st * c - this.half; g.boundingSphere = new T.Sphere(new T.Vector3(x, 15, z), st * c * .75 + 40); const m = new T.Mesh(g, tm); m.receiveShadow = true; this.group.add(m); }
    this.roadMesh(loop, this.roadW, this.asphalt(id));
    const wm = new T.Mesh(new T.CircleGeometry(lake.r * 1.15, 40), this.M.water); wm.rotation.x = -Math.PI / 2; wm.position.set(lake.x, desert ? .6 : 1.3, lake.z); this.group.add(wm); this.circle(lake.x, lake.z, lake.r * .8);
    const free = (x, z, m = 14) => this.roadDist(x, z) > m && Math.hypot(x - lake.x, z - lake.z) > lake.r * 1.12 && Math.max(Math.abs(x), Math.abs(z)) < this.half - 20;
    const scatter = (n, m, f, r0 = .84) => { const o = []; for (let t = 0; t < n * 4 && o.length < n; t++) { const x = (R() * 2 - 1) * this.half * r0, z = (R() * 2 - 1) * this.half * r0; if (!free(x, z, m) || (f && !f(x, z))) continue; if (o.some(p => (p[0] - x) ** 2 + (p[2] - z) ** 2 < 9)) continue; o.push([x, this.terrain(x, z) - .1, z, R() * 6.28, .8 + R() * .6]); } return o; };
    this.person_ = [];
    if (desert) this.desertStuff(scatter, free); else this.farmStuff(scatter, free);
    // أعمدة وعلامات على الطريق
    const post = new Bag(); post.box('white', 0, .45, 0, .12, .9, .12); post.box('red', 0, .75, 0, .13, .18, .13); const L = []; for (let s = 0; s < loop.len; s += 25) for (const o of [-1, 1]) { const p = loop.at(s, o * 8.6); if (this.roadDist(p.x, p.z) > 6) L.push([p.x, this.terrain(p.x, p.z), p.z, p.h]); } this.inst(post, L, false);
    for (let i = 0; i < 4; i++) { const p = loop.at(loop.len * (i + .4) / 4, 15); this.ramp(p.x, p.z, p.h); } for (let i = 0; i < 4; i++) { const x = (R() * 2 - 1) * 330, z = (R() * 2 - 1) * 330; if (free(x, z, 25)) this.ramp(x, z, R() * 6, 5.5, 3, 2.2); }
  }
  farmStuff(scatter, free) {
    const R = this.R, M = this.M, trees = scatter(this.q.low ? 260 : 460, 13, (x, z) => noise(x * .012 + 5, z * .012) > .42 || R() < .12), g = [[], [], []]; trees.forEach((t, i) => { g[i % 3].push(t); this.circle(t[0], t[2], .45); }); const tr = [this.tree(1), this.tree(2), this.tree(3)]; g.forEach((l, i) => this.inst(tr[i], l));
    const edge = []; for (let i = 0; i < 260; i++) { const a = i / 260 * 4, s = Math.floor(a), u = (a - s) * 2 - 1, r = this.half * (.88 + R() * .09), x = s === 0 ? u * r : s === 1 ? r : s === 2 ? -u * r : -r, z = s === 0 ? -r : s === 1 ? u * r : s === 2 ? r : -u * r; edge.push([x, this.terrain(x, z) - .2, z, R() * 6, 1.3 + R() * .7]); } this.inst(tr[2], edge, false);
    const rock = new Bag(); rock.add('rock', new T.DodecahedronGeometry(.8, 0), mat(0, .3, 0)); const rk = scatter(50, 12); rk.forEach(r => this.circle(r[0], r[2], .7 * r[4])); this.inst(rock, rk);
    const bush = new Bag(); bush.add('leaf', new T.IcosahedronGeometry(.6, 0), mat(0, .3, 0)); bush.add('leaf2', new T.IcosahedronGeometry(.45, 0), mat(.5, .25, .2)); this.inst(bush, scatter(150, 10), false);
    const fl = new Bag(); for (let i = 0; i < 9; i++) fl.ball(['red', 'yellow', 'white'][i % 3], Math.cos(i * 2.4) * i * .13, .3, Math.sin(i * 2.4) * i * .13, .09, 1, 1, 1, 5); fl.cyl('green', 0, .1, 0, .9, 1, .12, 8); this.inst(fl, scatter(120, 9.5), false);
    const hay = new Bag(); hay.cyl('hay', 0, .75, 0, .75, .75, 1.3, 14, 0, 0, Math.PI / 2); const hy = scatter(60, 16, (x, z) => noise(x * .02, z * .02) > .5); hy.forEach(h => this.circle(h[0], h[2], .9)); this.inst(hay, hy.map(h => [...h.slice(0, 4), 1]));
    const cow = (a, b2, s) => { const b = new Bag(); b.box(a, 0, .95 * s, 0, .62 * s, .62 * s, 1.35 * s); b.box(b2, .02, 1.02 * s, .2 * s, .64 * s, .4 * s, .4 * s); b.box(a, 0, 1.3 * s, .85 * s, .36 * s, .38 * s, .5 * s); b.box('skin', 0, 1.2 * s, 1.1 * s, .3 * s, .2 * s, .12 * s); for (const x of [-.22, .22]) for (const z of [-.5, .5]) b.box(b2, x * s, .33 * s, z * s, .13 * s, .66 * s, .13 * s); return b; };
    const herd = (n, s) => { const o = []; for (let h = 0; h < n; h++) { const c = scatter(1, 22)[0]; if (!c) continue; for (let i = 0; i < 6; i++) { const x = c[0] + (R() - .5) * 22, z = c[2] + (R() - .5) * 22; if (free(x, z, 14)) { o.push([x, this.terrain(x, z), z, R() * 6.28, s]); this.circle(x, z, .8 * s); } } } return o; };
    this.inst(cow('white', 'black', 1), herd(6, 1)); this.inst(cow('cream', 'dark', .62), herd(7, 1)); this.inst(cow('brown', 'brown', 1), herd(3, 1));
    // بيوت ومزارع على الطريق
    const L = this.loop; for (let i = 0; i < 11; i++) {
      const side = i % 2 ? 1 : -1, p = L.at(L.len * (i + .5) / 11, side * 34); if (!free(p.x, p.z, 24)) continue; const y = this.terrain(p.x, p.z) - .4, b = new Bag(), a = p.h + (side > 0 ? -1 : 1) * Math.PI / 2 * 0, red = i % 3 === 0, w = red ? 7 : 5, d = red ? 11 : 8, h = red ? 6 : 4.2;
      b.box(red ? 'red' : i % 3 === 1 ? 'cream' : 'white', 0, h / 2, 0, w * 2, h, d * 1.4); const rg = new T.CylinderGeometry(1, 1, d * 1.4 + 1.4, 3, 1); rg.rotateX(-Math.PI / 2); rg.scale(w * 1.33, red ? 3 : 2.4, 1); b.add(red ? 'dark' : 'roofR', rg, mat(0, h + (red ? 1.5 : 1.2), 0)); b.box('white', 0, 1.7, d * .7 + .03, red ? 4.4 : 1.6, 3.4, .1); b.box('brown', 0, 1.6, d * .7 + .06, red ? 4 : 1.3, 3.2, .1); for (const s of [-1, 1]) if (!red) { b.box('white', s * 3, 2.4, d * .7 + .03, 1.7, 1.5, .08); b.box(this.night ? 'lamp' : 'glassB', s * 3, 2.4, d * .7 + .06, 1.4, 1.2, .08); }
      if (red) { b.cyl('metal', w + 4, 5, -2, 2.2, 2.2, 10, 16); b.ball('metal', w + 4, 10, -2, 2.2, 1, .7, 1, 14); } const gr = this.addBag(b, true, true); gr.position.set(p.x, y, p.z); gr.rotation.y = a; this.rect(p.x, p.z, w, d * .7, a); if (red) this.circle(p.x + Math.cos(a) * (w + 4) - Math.sin(a) * 2, p.z - Math.sin(a) * (w + 4) - Math.cos(a) * 2, 2.3);
    }
    // طواحين
    for (let i = 0; i < 3; i++) { const p = L.at(L.len * (i + .2) / 3, -60); if (!free(p.x, p.z, 24)) continue; const b = new Bag(), y = this.terrain(p.x, p.z) - .5; b.cyl('white', 0, 8, 0, .9, 2.2, 16, 12); b.ball('dark', 0, 16.3, 0, 1.3); const g = this.addBag(b); g.position.set(p.x, y, p.z); const r = new Bag(); for (let k = 0; k < 4; k++) r.add('cream', new T.BoxGeometry(1.1, 7, .12), new T.Matrix4().multiplyMatrices(mat(0, 0, 0, 0, 0, k * Math.PI / 2), mat(.4, 3.9, 0))); r.cyl('dark', 0, 0, 0, .4, .4, .7, 10, Math.PI / 2); const rr = r.build(M); rr.position.set(p.x, y + 16, p.z + 1.6); rr.userData.live = 1; this.group.add(rr); this.spin.push(rr); this.circle(p.x, p.z, 2.3); }
    // أسوار خشب
    const f = new Bag(); f.box('wood', 0, .55, -1.5, .13, 1.1, .13); f.box('wood', 0, .85, 0, .06, .12, 3); f.box('wood', 0, .45, 0, .06, .12, 3); const fs = []; for (let i = 0; i < 9; i++) { const s0 = L.len * (i + .1) / 9, sd = i % 2 ? 1 : -1; for (let k = 0; k < 24; k++) { const p = L.at(s0 + k * 3, sd * 11.5); if (this.roadDist(p.x, p.z) < 9) continue; fs.push([p.x, this.terrain(p.x, p.z), p.z, p.h]); this.rect(p.x, p.z, .1, 1.5, p.h); } } this.inst(f, fs);
    const bb = new Bag(); bb.cyl('wood', 0, 1.1, 0, .1, .1, 3, 6); const ps = scatter(1, 20); this.inst(bb, ps);
  }
  desertStuff(scatter, free) {
    const R = this.R, palm = this.palm(), lk = this.lake, oa = []; for (let i = 0; i < 46; i++) { const a = R() * 6.28, r = lk.r * (1.15 + R() * .6), x = lk.x + Math.cos(a) * r, z = lk.z + Math.sin(a) * r; if (this.roadDist(x, z) < 12) continue; oa.push([x, this.terrain(x, z) - .2, z, R() * 6, .8 + R() * .5]); this.circle(x, z, .35); } this.inst(palm, oa);
    const rp = []; for (let s = 0; s < this.loop.len; s += 46) { const p = this.loop.at(s, (Math.round(s / 46) % 2 ? 1 : -1) * 13); if (s % 5 < 3 && this.roadDist(p.x, p.z) > 11) { rp.push([p.x, this.terrain(p.x, p.z) - .2, p.z, R() * 6, .8 + R() * .3]); this.circle(p.x, p.z, .35); } } this.inst(palm, rp);
    const ghaf = new Bag(); ghaf.cyl('trunk', 0, 1.1, 0, .15, .28, 2.4, 6, .1); for (let i = 0; i < 5; i++) ghaf.add('dry', new T.IcosahedronGeometry(1 + i * .1, 0).scale(1.2, .65, 1.2), mat(Math.cos(i * 1.3) * 1.1, 2.7 + (i % 2) * .5, Math.sin(i * 1.3) * 1.1)); const gh = scatter(70, 13); gh.forEach(t => this.circle(t[0], t[2], .4)); this.inst(ghaf, gh);
    const sh = new Bag(); for (let i = 0; i < 5; i++) sh.add('dry', new T.ConeGeometry(.14, .9, 4), mat(Math.cos(i * 1.3) * .3, .35, Math.sin(i * 1.3) * .3, Math.sin(i) * .5, 0, Math.cos(i) * .5)); this.inst(sh, scatter(260, 9), false);
    const rock = new Bag(); rock.add('rock', new T.DodecahedronGeometry(1, 0).scale(1.2, .8, 1), mat(0, .3, 0)); rock.add('rock', new T.DodecahedronGeometry(.6, 0), mat(1.1, .2, .4)); const rk = scatter(55, 14); rk.forEach(r => { r[4] *= 1.5; this.circle(r[0], r[2], 1.2 * r[4]); }); this.inst(rock, rk);
    // جِمال
    const cm = new Bag(), C = 'sand'; cm.ball(C, 0, 1.75, 0, .55, .75, .8, 1.5); cm.ball(C, 0, 2.25, -.05, .38, .8, 1, 1, 8); cm.cyl(C, 0, 2.05, 1.02, .13, .2, 1.15, 8, .75); cm.ball(C, 0, 2.5, 1.45, .2, .8, .85, 1.5, 8); for (const x of [-.24, .24]) for (const z of [-.5, .5]) cm.cyl(C, x, .72, z, .07, .1, 1.45, 7); cm.box('carpet', 0, 2.28, -.05, .5, .42, .5);
    const cl = []; const herd = (x, z, n) => { for (let i = 0; i < n; i++) { const a = x + (R() - .5) * 24, b = z + (R() - .5) * 24; if (free(a, b, 12)) { cl.push([a, this.terrain(a, b), b, R() * 6.28, .95 + R() * .2]); this.circle(a, b, .9); } } }; for (let i = 0; i < 9; i++) { const p = this.loop.at(this.loop.len * (i + .3) / 9, (i % 2 ? 1 : -1) * 32); herd(p.x, p.z, 4); } this.inst(cm, cl);
    // مخيمات
    for (let i = 0; i < 6; i++) {
      const sd = i % 2 ? 1 : -1, p = this.loop.at(this.loop.len * (i + .75) / 6, sd * 30); if (!free(p.x, p.z, 20)) continue; const b = new Bag(), y = this.terrain(p.x, p.z);
      for (let t = 0; t < 2; t++) { const ox = t * 11 - 5; const tri = new T.BufferGeometry(), w = 4, h = 2.9, e = 1.5, d = 3, v = [[-w, e, d], [w, e, d], [w, h, 0], [-w, h, 0], [-w, e, -d], [w, e, -d]]; tri.setAttribute('position', new T.Float32BufferAttribute([0, 1, 2, 0, 2, 3, 3, 2, 5, 3, 5, 4].flatMap(k => [v[k][0] + ox, v[k][1], v[k][2]]), 3)); tri.computeVertexNormals(); b.add('gBlack', tri); b.box('black', ox, .75, -d, w * 2, 1.5, .08); b.box('stripeT', ox, 1.0, -d + .06, w * 2, .16, .05); b.box('carpet', ox, .06, 0, w * 1.9, .08, d * 1.8); for (const s of [-1, 1]) { b.box('black', ox + s * w, .9, -1, .08, 1.8, d * 1.4); b.cyl('wood', ox + s * w * .98, e / 2, d, .06, .06, e, 6); b.box('carpet', ox + s * 2, .3, -1.6, 1.8, .35, .8); } }
      for (let k = 0; k < 5; k++) b.cyl('wood', Math.cos(k * 1.26) * .4 + .5, .15, 6 + Math.sin(k * 1.26) * .4, .07, .07, .9, 5, Math.PI / 2.4, k * 1.26); b.add('flame', new T.ConeGeometry(.3, .9, 6), mat(.5, .55, 6)); this.flag(b, 9, 0, 5, 9); this.person(b, -1.4, 0, 6.4, 1.2); this.person(b, 2.1, 0, 7, -1.8);
      const g = this.addBag(b, true, true); g.position.set(p.x, y - .05, p.z); const a = p.h + (sd > 0 ? Math.PI / 2 : -Math.PI / 2); g.rotation.y = a; const ox = 1; this.rect(p.x + Math.cos(a) * .5, p.z - Math.sin(a) * .5, 10, 3.2, a);
    }
    // أطلال حصن طيني
    const f = new Bag(), px = -150, pz = -130, y = this.terrain(px, pz) - .6; for (const [a, b] of [[-11, -11], [11, -11], [11, 11], [-11, 11]]) { f.cyl('sand', a, 4, b, 2.5, 3.1, 8.4, 14); for (let k = 0; k < 8; k++) f.box('sand', a + Math.cos(k * .785) * 2.2, 8.6, b + Math.sin(k * .785) * 2.2, .7, .9, .7); this.circle(px + a, pz + b, 3.1); } for (const [x, z, w, d] of [[0, -11, 20, 1.2], [11, 0, 1.2, 20], [-11, 0, 1.2, 20], [-6.5, 11, 7, 1.2], [6.5, 11, 7, 1.2]]) { f.box('cream', x, 2.8, z, w, 5.6, d); this.rect(px + x, pz + z, w / 2, d / 2); } this.flag(f, 0, 0, 0, 13); const g = this.addBag(f, true, true); g.position.set(px, y, pz);
  }

  /* ================= المدينة ================= */
  city() {
    const R = this.R, G = 120, K = 4, E = K * G, M = this.M; this.plants(); this.R0 = E;
    const gm = new T.Mesh(new T.PlaneGeometry(3000, 3000), new T.MeshStandardMaterial({ color: '#d9c59c', roughness: 1 })); gm.rotation.x = -Math.PI / 2; gm.position.set(-620, -.25, 0); gm.receiveShadow = true; this.group.add(gm);
    const sea = new T.Mesh(new T.PlaneGeometry(1600, 3000), M.water); sea.rotation.x = -Math.PI / 2; sea.position.set(E + 45 + 800, -.1, 0); this.group.add(sea); this.rect(E + 45 + 20, 0, 20, 1500);
    // الشوارع
    const tex = cnv(512, 512, (g, w) => { const r = rng(5), px = w / G, road = 7 * px; g.fillStyle = '#b8b3a7'; g.fillRect(0, 0, w, w); g.fillStyle = '#4b4d50'; const c = w / 2; g.fillRect(c - road, 0, road * 2, w); g.fillRect(0, c - road, w, road * 2); for (let i = 0; i < 5000; i++) { const v = 55 + r() * 50; g.fillStyle = `rgba(${v},${v},${v},.25)`; const a = r() * w, b = c - road + r() * road * 2; if (i % 2) g.fillRect(a, b, 2, 2); else g.fillRect(b, a, 2, 2); } g.fillStyle = '#f2f0e8'; const gap = road * 1.7; for (let p = 0; p < w; p += 17) if (Math.abs(p + 5 - c) > gap) { g.fillRect(c - 1, p, 2, 9); g.fillRect(p, c - 1, 9, 2); } for (const s of [-1, 1]) for (let k = -5; k < 6; k++) { g.fillRect(c + k * road / 5.6 - 1.6, c + s * road * 1.45 - 6, 3.4, 12); g.fillRect(c + s * road * 1.45 - 6, c + k * road / 5.6 - 1.6, 12, 3.4); } });
    tex.wrapS = tex.wrapT = T.RepeatWrapping; tex.repeat.set(2 * K + 1, 2 * K + 1); tex.anisotropy = 8; const wet = this.weather === 'rain', rm = new T.Mesh(new T.PlaneGeometry(G * (2 * K + 1), G * (2 * K + 1)), new T.MeshStandardMaterial({ map: tex, roughness: wet ? .25 : .88, metalness: wet ? .3 : 0 })); rm.rotation.x = -Math.PI / 2; rm.receiveShadow = true; this.group.add(rm); this.own.push(tex, rm.material, gm.material);
    const bags = {}, bag = (x, z) => bags[Math.floor((x + 600) / 240) + '_' + Math.floor((z + 600) / 240)] ||= new Bag();
    const palms = [], trees = [], lamps = [], cones = [];
    const bld = (b, k, x, z, w, h, d, u = 12, y = 0) => { const g = new T.BoxGeometry(w, h, d), U = g.attributes.uv, n = g.attributes.normal; for (let i = 0; i < U.count; i++) { const sx = Math.abs(n.getX(i)) > .5 ? d : w; if (Math.abs(n.getY(i)) > .5) U.setXY(i, .001, .001); else U.setXY(i, U.getX(i) * Math.max(1, Math.round(sx / u * 1)), U.getY(i) * Math.max(.5, Math.round(h / u * 2) / 2)); } b.add(k, g, mat(x, y + h / 2, z)); };
    const roof = (b, x, z, w, h, d) => { b.box('conc', x, h + .25, z, w + .5, .5, d + .5); if (R() < .7) b.box('grey', x + w * .2, h + 1.3, z - d * .15, w * .25, 2, d * .25); if (R() < .4) b.cyl('metal', x - w * .25, h + 1.2, z + d * .2, 1, 1, 1.8, 10); };
    const special = { '0_0': 'park', '-1_1': 'mosque', '1_-2': 'mall', '-3_-1': 'petrol', '2_1': 'pitch', '-2_-3': 'park', '1_3': 'petrol', '-3_2': 'lot', '-4_-4': 'mosque', '2_-4': 'lot' };
    for (let i = -K; i < K; i++) for (let j = -K; j < K; j++) {
      const cx = (i + .5) * G, cz = (j + .5) * G, b = bag(cx, cz), sp = special[i + '_' + j], hi = Math.max(0, 1 - Math.hypot(cx - 120, cz + 60) / 420);
      if (sp === 'park' || (!sp && R() < .06)) {
        b.box('grass', cx, .04, cz, 92, .1, 92); b.cyl('conc', cx, .25, cz, 9, 9.4, .6, 24); b.cyl('water', cx, .58, cz, 8.2, 8.2, .06, 24); b.cyl('conc', cx, 1.2, cz, .5, 1.1, 2.2, 12); b.cyl('conc', cx, 2.2, cz, 2.6, .6, .5, 16); this.circle(cx, cz, 9.4);
        b.box('side', cx, .08, cz, 5, .08, 92); b.box('side', cx, .085, cz, 92, .08, 5); for (let k = 0; k < 22; k++) { const x = cx + (R() - .5) * 84, z = cz + (R() - .5) * 84; if (Math.abs(x - cx) < 5 || Math.abs(z - cz) < 5 || Math.hypot(x - cx, z - cz) < 14) continue; (k % 3 ? trees : palms).push([x, 0, z, R() * 6, .9 + R() * .4]); this.circle(x, z, .45); } this.flag(b, cx + 16, 0, cz + 16, 18);
      } else if (sp === 'mosque') {
        b.box('side', cx, .06, cz, 90, .12, 90); b.box('cream', cx, 5, cz, 34, 10, 34); b.box('white', cx, 10.2, cz, 35, .6, 35); b.cyl('white', cx, 11.5, cz, 9, 9, 3, 28); const dm = new T.SphereGeometry(9.2, 28, 14, 0, Math.PI * 2, 0, Math.PI / 2); dm.scale(1, 1.05, 1); b.add('white', dm, mat(cx, 12.8, cz)); b.cyl('gold', cx, 23.4, cz, .12, .2, 2.6, 8); for (const s of [1, -1]) for (const q of [1, -1]) { const d2 = new T.SphereGeometry(3, 16, 8, 0, 6.283, 0, 1.571); b.add('white', d2, mat(cx + s * 12.5, 10.4, cz + q * 12.5)); }
        for (const s of [1, -1]) { const x = cx + s * 22, z = cz + 22; b.box('cream', x, 8, z, 4.4, 16, 4.4); b.cyl('cream', x, 23, z, 1.7, 1.9, 14, 12); b.cyl('white', x, 24, z, 2.6, 2.2, 1, 12); b.cyl('white', x, 30.6, z, 2.3, 1.9, .9, 12); b.cyl('cream', x, 32.4, z, 1.2, 1.2, 3, 10); b.add('white', new T.ConeGeometry(1.5, 3.4, 12), mat(x, 35.6, z)); b.cyl('gold', x, 38, z, .07, .12, 2, 6); this.rect(x, z, 2.3, 2.3); }
        for (let k = -3; k <= 3; k++) { b.box(this.night ? 'lamp' : 'glassB', cx + k * 4.4, 4.6, cz + 17.05, 1.5, 4.6, .2); b.ball(this.night ? 'lamp' : 'glassB', cx + k * 4.4, 6.9, cz + 17.05, .75, 1, 1, .15, 10); b.box(this.night ? 'lamp' : 'glassB', cx + 17.05, 4.6, cz + k * 4.4, .2, 4.6, 1.5); b.box(this.night ? 'lamp' : 'glassB', cx - 17.05, 4.6, cz + k * 4.4, .2, 4.6, 1.5); } this.rect(cx, cz, 17.4, 17.4); for (let k = 0; k < 10; k++) { const x = cx - 40 + k * 8.8; palms.push([x, 0, cz - 38, k, 1], [x, 0, cz + 40, k, 1]); this.circle(x, cz - 38, .4); this.circle(x, cz + 40, .4); }
      } else if (sp === 'petrol') {
        b.box('conc', cx, .05, cz, 92, .1, 92); b.box('white', cx, 6, cz, 34, 1, 20); b.box('gGreen', cx, 6, cz + 10.05, 34, .9, .2); b.box('gGreen', cx, 6, cz - 10.05, 34, .9, .2); b.box('lamp', cx, 5.46, cz, 24, .08, 12); for (const x of [-11, 0, 11]) { for (const z of [-5, 5]) { b.box('metal', cx + x, 3, cz + z, .5, 6, .5); b.box('gRed', cx + x, 1.1, cz + z + (z > 0 ? -1.6 : 1.6), 1, 2, .7); b.box('dark', cx + x, 1.5, cz + z + (z > 0 ? -1.6 : 1.6), .8, .6, .74); this.rect(cx + x, cz + z * .8, .7, 1.3); } } bld(b, 'f3', cx, cz - 34, 34, 6, 12, 8); roof(b, cx, cz - 34, 34, 6, 12); this.rect(cx, cz - 34, 17, 6); this.petrol = { x: cx, z: cz };
      } else if (sp === 'mall') {
        bld(b, 'f2', cx, cz, 76, 16, 56, 16); b.box('white', cx, 16.6, cz, 78, 1.4, 58); b.cyl('glassB', cx, 10, cz + 30, 13, 13, 20, 24); b.cyl('white', cx, 20.4, cz + 30, 13.6, 13.6, .9, 24); b.box('neonB', cx, 13, cz + 43.2, 10, 2, .4); this.rect(cx, cz, 38.3, 28.3); this.circle(cx, cz + 30, 13.3);
      } else if (sp === 'pitch') {
        b.box('grass', cx, .05, cz, 92, .1, 92); for (const [x, z, w, d] of [[0, 0, .3, 60], [0, 30, 80, .3], [0, -30, 80, .3], [40, 0, .3, 60], [-40, 0, .3, 60]]) b.box('white', cx + x, .12, cz + z, w, .04, d); b.add('white', new T.TorusGeometry(8, .15, 4, 32).rotateX(Math.PI / 2), mat(cx, .12, cz)); for (const s of [1, -1]) { for (const z of [-3.6, 3.6]) { b.cyl('white', cx + s * 40, 1.2, cz + z, .09, .09, 2.4, 8); this.circle(cx + s * 40, cz + z, .15); } b.cyl('white', cx + s * 40, 2.4, cz, .09, .09, 7.3, 8, Math.PI / 2); for (let t = 0; t < 4; t++) b.box(t % 2 ? 'blue' : 'white', cx, .5 + t * .8, cz + s * (36 + t * 1.6), 60, .8, 1.6); this.rect(cx, cz + s * 39, 30, 3.5); }
      } else if (sp === 'lot') {
        b.box('dark', cx, .02, cz, 92, .06, 92); for (let k = -9; k <= 9; k++) for (const z of [-34, -12, 12, 34]) b.box('white', cx + k * 4.4, .07, cz + z, .18, .03, 9); this.ramp(cx - 14, cz, Math.PI / 2, 5.5, 3, 2.2); this.ramp(cx + 24, cz, -Math.PI / 2, 5.5, 3, 2.2); for (let k = 0; k < 16; k++) cones.push([cx - 35 + k * 4.6, cz + (k % 2 ? 23 : 20)]);
      } else {
        // مباني سكنية وأبراج
        b.box('side', cx, .06, cz, 100, .14, 100); const n = hi > .55 ? 1 : 2; for (let a = 0; a < n; a++) for (let c = 0; c < n; c++) {
          const s = 96 / n, x = cx - 48 + s * (a + .5), z = cz - 48 + s * (c + .5), w = s * (n === 1 ? .42 : .62 + R() * .16), d = s * (n === 1 ? .42 : .62 + R() * .16); const mk = ['f1', 'f2', 'f3', 'f4', 'f5'][Math.floor(R() * 5)];
          if (n === 1) { const h = 70 + hi * 90 * (.5 + R() * .7), k = R() < .5 ? 'f2' : 'f4'; bld(b, 'f3', x, z, w * 1.5, 11, d * 1.5); b.box('conc', x, 11.2, z, w * 1.52, .5, d * 1.52); const t = Math.floor(R() * 3); if (t === 0) { bld(b, k, x, z, w, h * .6, d, 12, 11); bld(b, k, x, z, w * .75, h * .3, d * .75, 12, 11 + h * .6); bld(b, k, x, z, w * .45, h * .15, d * .45, 12, 11 + h * .9); b.cyl('metal', x, 11 + h * 1.05 + 9, z, .15, .6, 18, 8); } else if (t === 1) { const g = new T.CylinderGeometry(w * .5, w * .56, h, 20, 1), U = g.attributes.uv; for (let q = 0; q < U.count; q++) U.setXY(q, U.getX(q) * 8, U.getY(q) * Math.round(h / 12)); b.add(k, g, mat(x, 11 + h / 2, z)); b.cyl('white', x, 11 + h + 1, z, w * .35, w * .52, 2.4, 20); } else { bld(b, k, x - w * .28, z, w * .5, h, d, 12, 11); bld(b, k, x + w * .28, z, w * .5, h * .82, d, 12, 11); b.box('white', x, 11 + h * .5, z, w * .1, h * .98, d * .6); b.box('white', x - w * .28, 11 + h + .6, z, w * .54, 1.2, d * 1.04); } this.rect(x, z, w * .76, d * .76); }
          else { const h = 9 + R() * R() * 30 + hi * 45 * R(); bld(b, mk, x, z, w, h, d); roof(b, x, z, w, h, d); if (R() < .5) { b.box(['red', 'blue', 'green', 'gold'][Math.floor(R() * 4)], x, 3.6, z + d / 2 + .9, w * .8, .25, 1.8); } this.rect(x, z, w / 2 + .1, d / 2 + .1); }
        }
        for (const s of [1, -1]) for (let k = -2; k <= 2; k++) { if (R() < .6) { palms.push([cx + k * 20 + 4, 0, cz + s * 50.5, R() * 6, .85 + R() * .25]); this.circle(cx + k * 20 + 4, cz + s * 50.5, .35); } }
      }
    }
    for (let i = -K; i <= K; i++) for (let j = -K; j < K; j++) for (const s of [1, -1]) { const t = (j + .5) * G; for (const o of [-30, 30]) { lamps.push([i * G + s * 8.6, 0, t + o, s > 0 ? Math.PI : 0]); } }
    const lp = new Bag(); lp.cyl('grey', 0, 4, 0, .08, .13, 8, 8); lp.box('grey', 1.1, 8, 0, 2.3, .1, .12); lp.box('lamp', 2, 7.92, 0, .9, .08, .28); if (this.night) { const t = new T.MeshBasicMaterial({ map: cnv(64, 64, g => { const r = g.createRadialGradient(32, 32, 0, 32, 32, 32); r.addColorStop(0, 'rgba(255,214,140,.55)'); r.addColorStop(1, 'rgba(255,214,140,0)'); g.fillStyle = r; g.fillRect(0, 0, 64, 64); }), transparent: true, depthWrite: false, blending: T.AdditiveBlending }); M.pool = t; this.own.push(t); lp.add('pool', new T.PlaneGeometry(19, 19).rotateX(-Math.PI / 2), mat(2.6, .24, 0)); }
    lamps.forEach(l => this.circle(l[0], l[2], .16)); this.inst(lp, lamps, false);
    // إشارات في التقاطعات
    const tl = new Bag(); tl.cyl('dark', 0, 2.6, 0, .08, .1, 5.2, 8); tl.box('dark', 0, 5, 0, .42, 1.2, .36); tl.ball('gRed', 0, 5.35, .19, .13); tl.ball('yellow', 0, 5, .19, .13); tl.ball('gGreen', 0, 4.65, .19, .13); const ts = []; for (let i = -K + 1; i < K; i++) for (let j = -K + 1; j < K; j++) { ts.push([i * G + 9, 0, j * G + 9, 0], [i * G - 9, 0, j * G - 9, Math.PI]); this.circle(i * G + 9, j * G + 9, .15); this.circle(i * G - 9, j * G - 9, .15); } this.inst(tl, ts, false);
    for (const k in bags) this.addBag(bags[k], true, true);
    // الكورنيش
    const cb = new Bag(); cb.box('side', E + 24, .05, 0, 22, .16, 2 * E); cb.box('white', E + 35, .5, 0, .4, 1, 2 * E); for (let z = -E; z < E; z += 26) { palms.push([E + 18, 0, z, z, 1]); this.circle(E + 18, z, .4); cb.box('wood', E + 28, .5, z + 13, .6, .12, 2.4); cb.box('grey', E + 28, .22, z + 13, .4, .44, 1.8); } this.rect(E + 35, 0, .4, E); 
    const bt = (x, z, s) => { cb.box('white', x, .8 * s, z, 3 * s, 1.4 * s, 9 * s); cb.box('wood', x, 1.6 * s, z, 2.7 * s, .12, 8.4 * s); cb.cyl('wood', x, 5 * s, z, .1 * s, .14 * s, 8 * s, 8); const sl = new T.BufferGeometry(); sl.setAttribute('position', new T.Float32BufferAttribute([0, 1.8, -3, 0, 9, 1.5, .9, 2.2, 4, 0, 9, 1.5, 0, 1.8, -3, .9, 2.2, 4].map(v => v * s), 3)); sl.computeVertexNormals(); cb.add('gWhite', sl, mat(x, 0, z)); }; for (let i = 0; i < 9; i++) bt(E + 70 + R() * 120, -E + i * 110, 1.2 + R());
    this.addBag(cb, true, true);
    // عجلة ملاهي على الكورنيش
    const fw = new Bag(), fr = 20; fw.add('white', new T.TorusGeometry(fr, .35, 6, 40)); fw.add('neonB', new T.TorusGeometry(fr - 1.2, .18, 6, 40)); for (let k = 0; k < 12; k++) { const a = k / 12 * 6.283; fw.box('white', Math.cos(a) * fr / 2, Math.sin(a) * fr / 2, 0, fr, .16, .16, 0, 0, a); fw.ball(['red', 'yellow', 'blue', 'green'][k % 4], Math.cos(a) * fr, Math.sin(a) * fr, 0, 1.5, 1, 1, 1, 10); } const fg = fw.build(M); fg.position.set(E + 62, 23, 60); fg.rotation.y = Math.PI / 2; fg.userData.live = 1; fg.userData.slow = 1; this.group.add(fg); this.spin.push(fg); const leg = new Bag(); for (const s of [1, -1]) for (const q of [1, -1]) { leg.add('metal', new T.CylinderGeometry(.35, .45, 25, 8), mat(E + 62 + q * 2, 11.5, 60 + s * 5, s * -.42)); } leg.box('conc', E + 62, 0, 60, 16, 1.2, 24); this.addBag(leg);
    // الأطراف
    for (const [x, z, hx, hz] of [[-E - 62, 0, 2, 900], [0, -E - 62, 900, 2], [0, E + 62, 900, 2]]) this.rect(x, z, hx, hz); const wl = new Bag(); wl.box('cream', -E - 62, 1, 0, 3, 2.4, 2 * E + 124); wl.box('cream', 20, 1, -E - 62, 2 * E + 160, 2.4, 3); wl.box('cream', 20, 1, E + 62, 2 * E + 160, 2.4, 3); this.addBag(wl);
    for (let i = 0; i < 60; i++) { const s = i % 3, u = (R() * 2 - 1) * E, x = s === 0 ? -E - 25 - R() * 30 : u, z = s === 0 ? u : (s === 1 ? 1 : -1) * (E + 25 + R() * 30); palms.push([x, -.2, z, R() * 6, .9 + R() * .4]); this.circle(x, z, .4); }
    this.inst(this.palm(), palms); this.inst(this.tree(2), trees); this.cones = cones;
    const far = new Bag(); for (let i = 0; i < 40; i++) { const a = Math.PI * (.55 + i / 40 * .9), r = 760 + R() * 160, h = 20 + R() * R() * 130; bld(far, ['f1', 'f2', 'f4', 'f3'][i % 4], Math.cos(a) * r, Math.sin(a) * r, 26 + R() * 20, h, 26 + R() * 20); } this.addBag(far, false);
    this.loop = new Path(rounded([[-480, -360], [-120, -360], [-120, -480], [360, -480], [360, -240], [480, -240], [480, 120], [240, 120], [240, 360], [480, 360], [480, 480], [-240, 480], [-240, 240], [-480, 240]], 22), 2.5);
    const sq = (a, b, c, d) => new Path(rounded([[a, b], [c, b], [c, d], [a, d]], 13), 2.5), T1 = [sq(-360, -360, 120, 0), sq(-120, -240, 360, 240), sq(-480, 0, 0, 480), sq(0, -480, 480, 360), sq(-240, -480, 240, -120), sq(-360, 120, 360, 360), sq(120, 0, 480, 480), sq(-480, -480, 480, 480)]; this.traffic = T1;
  }
  spot(R = Math.random, off = 10.5) { // نقطة قرب الطريق
    if (this.id === 'city') { const i = Math.floor(R() * 9) - 4, j = Math.floor(R() * 8) - 4, t = (j + .2 + R() * .6) * 120; return R() < .5 ? { x: i * 120, z: t, h: 0 } : { x: t, z: i * 120, h: Math.PI / 2 }; }
    return this.loop.at(R() * this.loop.len, 0);
  }
  update(dt) { for (const s of this.spin) s.rotation.z += dt * (s.userData.slow ? .12 : .7); }
  dispose() { this.group.traverse(o => { if (o.geometry) o.geometry.dispose(); if (o.isInstancedMesh) o.dispose(); }); this.own.forEach(m => m.dispose()); }
}
