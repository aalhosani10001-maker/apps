export const lerp = (a, b, t) => a + (b - a) * t, clamp = (v, a, b) => v < a ? a : v > b ? b : v;
export const smooth = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
export function rng(seed) { let s = seed >>> 0; return () => { s = s + 0x6D2B79F5 | 0; let t = Math.imul(s ^ s >>> 15, 1 | s); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; }; }
const hash = (x, y) => { let h = Math.imul(x, 374761393) + Math.imul(y, 668265263) | 0; h = Math.imul(h ^ h >>> 13, 1274126177); return ((h ^ h >>> 16) >>> 0) / 4294967296; };
export function noise(x, y) { const xi = Math.floor(x), yi = Math.floor(y); let u = x - xi, v = y - yi; u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v); return lerp(lerp(hash(xi, yi), hash(xi + 1, yi), u), lerp(hash(xi, yi + 1), hash(xi + 1, yi + 1), u), v); }
export const fbm = (x, y, o = 3) => { let s = 0, a = .5, t = 0; for (let i = 0; i < o; i++) { s += a * noise(x, y); t += a; a *= .5; x = x * 2.03 + 17; y = y * 2.03 + 31; } return s / t; };
export const wrapA = a => { while (a > Math.PI) a -= 2 * Math.PI; while (a < -Math.PI) a += 2 * Math.PI; return a; };

// مسار مغلق بنقاط متساوية المسافة
export class Path {
  constructor(pts, gap = 2) { // pts [[x,z]]
    const P = [], n = pts.length; let acc = 0, prev = pts[0]; P.push([...prev]);
    for (let i = 1; i <= n; i++) { const b = pts[i % n]; let dx = b[0] - prev[0], dz = b[1] - prev[1], L = Math.hypot(dx, dz); while (acc + L >= gap) { const t = (gap - acc) / L; prev = [prev[0] + dx * t, prev[1] + dz * t]; P.push(prev); dx = b[0] - prev[0]; dz = b[1] - prev[1]; L = Math.hypot(dx, dz); acc = 0; } acc += L; prev = b; }
    if (Math.hypot(P[P.length - 1][0] - P[0][0], P[P.length - 1][1] - P[0][1]) < gap * .6) P.pop();
    this.p = P; this.n = P.length; this.gap = gap; this.len = this.n * gap;
    this.h = P.map((a, i) => { const b = P[(i + 1) % this.n], c = P[(i - 1 + this.n) % this.n]; return Math.atan2(b[0] - c[0], b[1] - c[1]); });
    this.k = this.h.map((a, i) => Math.abs(wrapA(this.h[(i + 4) % this.n] - this.h[(i - 4 + this.n) % this.n])) / (8 * gap)); // الانحناء
  }
  at(s, off = 0, out = {}) { // off موجب = يمين الاتجاه
    let f = ((s % this.len) + this.len) % this.len / this.gap, i = Math.floor(f); f -= i; i %= this.n; const j = (i + 1) % this.n, a = this.p[i], b = this.p[j];
    const h = this.h[i] + wrapA(this.h[j] - this.h[i]) * f;
    out.x = lerp(a[0], b[0], f) - Math.cos(h) * off; out.z = lerp(a[1], b[1], f) + Math.sin(h) * off; out.h = h; out.k = this.k[i]; return out;
  }
  curveAhead(s, d) { let m = 0; const i = Math.floor(s / this.gap); for (let q = 0; q < d / this.gap; q += 3) m = Math.max(m, this.k[(((i + q) % this.n) + this.n) % this.n]); return m; }
  near(x, z) { let b = 1e9, k = 0; for (let i = 0; i < this.n; i += 2) { const d = (this.p[i][0] - x) ** 2 + (this.p[i][1] - z) ** 2; if (d < b) { b = d; k = i; } } return { s: k * this.gap, d: Math.sqrt(b) }; }
}
export function catmull(c, per = 24) { const o = [], n = c.length; for (let i = 0; i < n; i++) { const a = c[(i - 1 + n) % n], b = c[i], d = c[(i + 1) % n], e = c[(i + 2) % n]; for (let k = 0; k < per; k++) { const t = k / per, t2 = t * t, t3 = t2 * t; o.push([0, 1].map(q => .5 * (2 * b[q] + (d[q] - a[q]) * t + (2 * a[q] - 5 * b[q] + 4 * d[q] - e[q]) * t2 + (3 * b[q] - a[q] - 3 * d[q] + e[q]) * t3))); } } return o; }
export function rounded(c, r) { // مضلع بزوايا مدورة
  const o = [], n = c.length; for (let i = 0; i < n; i++) { const a = c[(i - 1 + n) % n], b = c[i], d = c[(i + 1) % n], u = Math.hypot(a[0] - b[0], a[1] - b[1]), v = Math.hypot(d[0] - b[0], d[1] - b[1]), p = [b[0] + (a[0] - b[0]) / u * r, b[1] + (a[1] - b[1]) / u * r], q = [b[0] + (d[0] - b[0]) / v * r, b[1] + (d[1] - b[1]) / v * r]; for (let k = 0; k <= 10; k++) { const t = k / 10, m = 1 - t; o.push([m * m * p[0] + 2 * m * t * b[0] + t * t * q[0], m * m * p[1] + 2 * m * t * b[1] + t * t * q[1]]); } } return o;
}
