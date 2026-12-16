// منطق اللعب: فيزياء السيارة، الكاميرات، المرور، السباق، النجوم، التوصيل
import * as T from 'three';
import { buildCar, defaultTune, carById, CARS, PAINTS, cnv, Bag } from './cars.js';
import { World, makeSky } from './world.js';
import { lerp, clamp, smooth, wrapA, Path } from './util.js';
export const MODES = [{ id: 'free', name: 'تجوال حر', sub: 'سُق على كيفك بدون وقت' }, { id: 'race', name: 'سباق', sub: 'ضد 3 سيارات' }, { id: 'stars', name: 'صيد النجوم', sub: 'أكبر عدد قبل انتهاء الوقت' }, { id: 'taxi', name: 'توصيل', sub: 'وصّل الركاب لوجهتهم' }];
export const CAMS = ['خلف السيارة', 'بعيدة', 'على الغطاء', 'من داخل السيارة'];
export const LEVELS = [['سهل', 120], ['وسط', 180], ['محترف', 999]];
const V = (x, y, z) => new T.Vector3(x, y, z);

class Player {
  constructor(car, w) { this.car = car; this.w = w; this.x = this.z = this.y = 0; this.h = 0; this.vx = this.vz = this.vy = 0; this.st = 0; this.gear = 1; this.rpm = 900; this.rev = false; this.air = 0; this.pitch = this.roll = 0; this.spin = 0; this.slip = 0; this.sus = 0; this.susv = 0; this.lean = 0; this.dive = 0; this.shift = 0; }
  put(x, z, h) { Object.assign(this, { x, z, h, vx: 0, vz: 0, vy: 0, st: 0, rev: false, gear: 1 }); this.y = this.gy(x, z); this.prev = this.y; }
  gy(x, z) { const w = this.w, d = w.roadDist(x, z); let h = w.ground(x, z); if (w.id === 'city') { if (Math.abs(x) < 560 && Math.abs(z) < 540) h += .13 * smooth(9.6, 10.1, d); } else h += .14 * (1 - smooth(w.roadW, w.roadW + 1.6, d)); return h; }
  get v() { return this.vx * Math.sin(this.h) + this.vz * Math.cos(this.h); }
  step(dt, inp, g) {
    const c = this.car.spec, w = this.w, s = Math.sin(this.h), k = Math.cos(this.h); let vf = this.vx * s + this.vz * k, vr = -this.vx * k + this.vz * s;
    const surf = w.surface(this.x, this.z), off = surf !== 'road', sf = off ? lerp(.42, .97, c.off) : 1, wet = w.weather === 'rain' ? .8 : 1, big = this.car.tune.lift === 3;
    const vmaxCar = c.kmh / 3.6, lim = g.level[1] / 3.6, vmax = Math.min(vmaxCar, lim) * (off ? lerp(.3, .78, c.off) : 1); this.off = off;
    const grounded = this.air < .06;
    // القير الأوتوماتيك
    const tops = [.17, .3, .45, .62, .8, 1.03].map(t => t * vmaxCar), av = Math.abs(vf); if (!this.rev) { if (this.gear < 6 && av > tops[this.gear - 1] * .95 && inp.gas > .1) { this.gear++; this.shift = .16; } else if (this.gear > 1 && av < tops[this.gear - 2] * .72) this.gear--; } else this.gear = 1; this.shift = Math.max(0, this.shift - dt);
    const tr = 900 + clamp(av / (this.rev ? tops[0] : tops[this.gear - 1]), 0, 1.05) * 6200, idle = av < 2 ? inp.gas * 1800 : 0; this.rpm = lerp(this.rpm, Math.min(7400, tr + idle), 1 - Math.exp(-dt * 10));
    if (grounded) {
      const dir = this.rev ? -1 : 1, vm = this.rev ? 12 : vmax; let a = 0;
      if (inp.gas > 0 && !this.shift) a = dir * inp.gas * c.acc * sf * wet * Math.max(0, 1 - Math.pow(clamp(vf * dir / vm, 0, 1.2), 2.2)) * (av < 6 ? 1.1 : 1);
      if (vf * dir > vm) a -= dir * 5;
      if (inp.brake > 0) { const b = 15 * inp.brake * sf * wet; if (Math.abs(vf) < b * dt) vf = 0; else a -= Math.sign(vf) * b; }
      if (inp.hb) a -= Math.sign(vf) * Math.min(av * 2, 5);
      a -= vf * (off ? lerp(.32, .07, c.off) : .025) + Math.sign(vf) * Math.min(av, .45); // احتكاك
      a -= Math.sin(this.pitch) * 7 * (inp.gas || av > 2 ? .7 : 0);
      vf += a * dt; this.dive = lerp(this.dive, clamp(-a * .0045, -.05, .06), 1 - Math.exp(-dt * 6));
      const want = inp.steer, rate = Math.abs(want) < .02 ? 9 : 6; this.st = lerp(this.st, want, 1 - Math.exp(-dt * rate));
      const maxS = .58 / (1 + Math.pow(av / 17, 1.25)), gr = c.grip * sf * wet; let yaw = -vf / c.wb * Math.tan(this.st * maxS); const cap = 15 * gr / Math.max(5, av); if (!inp.hb) yaw = clamp(yaw, -cap, cap); else yaw *= 1.75;
      this.h = wrapA(this.h + yaw * dt); this.yaw = yaw;
      // تدوير السرعة مع تثبيت جانبي
      const s2 = Math.sin(this.h), k2 = Math.cos(this.h); const wx = s * vf - k * vr, wz = k * vf + s * vr; vf = wx * s2 + wz * k2; vr = -wx * k2 + wz * s2; vr *= Math.exp(-dt * (inp.hb ? 1.1 : 6.5 * gr * gr)); this.vx = s2 * vf - k2 * vr; this.vz = k2 * vf + s2 * vr; this.slip = Math.abs(vr) + (inp.brake > .8 && av > 8 ? 4 : 0); this.lean = lerp(this.lean, clamp(yaw * vf * .0045, -.09, .09) * (big ? 1.5 : 1), 1 - Math.exp(-dt * 6));
    } else { this.slip = 0; }
    this.x += this.vx * dt; this.z += this.vz * dt; this.spin += vf / this.car.wr * dt;
    this.collide(g, dt);
    // الارتفاع والميلان
    const S = Math.sin(this.h), C = Math.cos(this.h), q = this.car, f = this.gy(this.x + S * q.zf, this.z + C * q.zf), b = this.gy(this.x + S * q.zr, this.z + C * q.zr), l = this.gy(this.x + C * q.track, this.z - S * q.track), r = this.gy(this.x - C * q.track, this.z + S * q.track), gy = Math.max((f + b) / 2, (l + r) / 2);
    if (f - this.y > 1.15 && vf > 1 && grounded && this.air <= 0) { this.vx *= -.3; this.vz *= -.3; this.x -= S * .4; this.z -= C * .4; g.bump(.5); }
    const slopeV = (gy - this.prev) / dt; this.prev = gy;
    if (this.air > 0 || this.vy - 17 * dt > slopeV + .6) { this.vy -= 17 * dt; this.y += this.vy * dt; this.air += dt; if (this.y <= gy) { const im = -(this.vy - slopeV); this.y = gy; this.vy = Math.max(0, slopeV); if (this.air > .25) { this.susv -= Math.min(im, 14) * .12; g.landed(this.air, im); } this.air = 0; } } else { this.y = gy; this.vy = clamp(slopeV, -14, 14); }
    const p = Math.atan2(f - b, q.zf - q.zr), ro = Math.atan2(l - r, 2 * q.track); const kk = 1 - Math.exp(-dt * (this.air > .1 ? 1 : 11)); this.pitch = lerp(this.pitch, p, kk); this.roll = lerp(this.roll, ro, kk);
    this.susv += (-this.sus * 130 - this.susv * 11) * dt; this.sus = clamp(this.sus + this.susv * dt, -.16, .12); if (off && av > 4 && grounded) this.susv += (Math.random() - .5) * Math.min(av, 25) * .035;
  }
  collide(g) {
    const S = Math.sin(this.h), C = Math.cos(this.h), r = this.car.hw * .98, L = this.car.Lh - r;
    for (const o of [L, 0, -L]) { const h = this.w.hit(this.x + S * o, this.z + C * o, r); if (!h) continue; this.x += h.nx * h.p; this.z += h.nz * h.p; const vn = this.vx * h.nx + this.vz * h.nz; if (vn < 0) { this.vx -= h.nx * vn * 1.35; this.vz -= h.nz * vn * 1.35; this.vx *= .985; this.vz *= .985; if (vn < -2.5) { g.bump(-vn / 18); this.h = wrapA(this.h + (C * h.nx - S * h.nz) * Math.sign(o || 1) * .05 * Math.min(3, -vn / 6)); } } }
    const lim = this.w.half * .93; for (const a of ['x', 'z']) if (this.w.id !== 'city' && Math.abs(this[a]) > lim) { this[a] = Math.sign(this[a]) * lim; this['v' + a] *= -.3; }
  }
  draw(inp, dt) {
    const q = this.car; q.root.position.set(this.x, this.y, this.z); q.root.rotation.set(0, this.h, 0, 'YXZ'); q.root.rotation.x = -this.pitch; q.root.rotation.z = this.roll; q.chassis.position.y = this.sus; q.chassis.rotation.set(this.dive, 0, this.lean);
    for (const w of q.wheels) { w.sp.rotation.x = this.spin; if (w.front) w.piv.rotation.y = -this.st * .5; w.piv.position.y = w.y - (this.air > .1 ? .08 : 0); } if (q.sw) q.sw.rotation.z = -this.st * 2.2;
  }
}

class Bot { // سيارة تتبع مساراً
  constructor(w, path, id, tune, off, low) { this.w = w; this.path = path; this.car = buildCar(id, tune, { low }); this.off = off; this.s = 0; this.v = 0; this.ox = this.oz = 0; this.kx = this.kz = 0; this.o = {}; this.spin = 0; this.x = this.z = this.h = 0; this.lap = 0; this.yy = null; this.wob = Math.random() * 9; }
  move(dt, target, acc) { this.v += clamp(target - this.v, -16 * dt, acc * dt); this.v = Math.max(0, this.v); const p = this.s; this.s += this.v * dt; this.ox += this.kx * dt; this.oz += this.kz * dt; const e = Math.exp(-dt * 2.4); this.kx *= e; this.kz *= e; const r = Math.exp(-dt * .9); this.ox *= r; this.oz *= r; this.path.at(this.s, this.off, this.o); this.x = this.o.x + this.ox; this.z = this.o.z + this.oz; const dh = wrapA(this.o.h - this.h); this.h += dh * (1 - Math.exp(-dt * 8)); this.dh = dh; this.spin += this.v / this.car.wr * dt; }
  draw(dt, cam) { const d = (this.x - cam.x) ** 2 + (this.z - cam.z) ** 2, r = this.car.root; r.visible = d < 360 * 360; if (!r.visible) { this.yy = null; return; } const w = this.w, S = Math.sin(this.h), C = Math.cos(this.h), g = (x, z) => w.ground(x, z) + (w.id === 'city' ? 0 : .14), f = g(this.x + S * 1.4, this.z + C * 1.4), b = g(this.x - S * 1.4, this.z - C * 1.4), y = (f + b) / 2; this.yy = this.yy === null ? y : lerp(this.yy, y, 1 - Math.exp(-dt * 18)); r.position.set(this.x, this.yy, this.z); r.rotation.set(-Math.atan2(f - b, 2.8), this.h, 0, 'YXZ'); for (const k of this.car.wheels) { k.sp.rotation.x = this.spin; if (k.front) k.piv.rotation.y = clamp(this.dh * 2, -.4, .4); } }
}

export class Game {
  constructor(ren, snd, set, native) { this.ren = ren; this.snd = snd; this.set = set; this.native = native; this.cam = new T.PerspectiveCamera(62, 1, .12, 2200); this.inp = { steer: 0, gas: 0, brake: 0, hb: false }; this.on = { hud() { }, msg() { }, end() { }, count() { } }; this.camMode = 0; this.cp = V(0, 0, 0); this.ch = 0; }
  get level() { return LEVELS[this.set.level ?? 0]; }
  start(cfg) {
    this.end(); this.cfg = cfg; const low = this.set.gfx === 0, s = this.scene = new T.Scene(), sky = this.sky = makeSky(cfg.time, cfg.weather, cfg.scene);
    s.background = sky.tex; const pm = new T.PMREMGenerator(this.ren); this.env = pm.fromEquirectangular(sky.tex); pm.dispose(); s.environment = this.env.texture; s.environmentIntensity = sky.hemi * .62; const fog = cfg.weather === 'fog'; s.fog = new T.Fog(sky.low, fog ? 12 : cfg.weather === 'rain' ? 60 : 150, fog ? 150 : cfg.weather === 'rain' ? 520 : 1050); this.ren.toneMappingExposure = sky.exp; this.cam.far = fog ? 400 : 1700;
    const w = this.w = new World(cfg.scene, cfg.time, cfg.weather, { low }); s.add(w.group);
    const d = this.sun = new T.DirectionalLight(sky.sun, sky.si); this.sunDir = V(...sky.dir).normalize(); d.castShadow = !low; d.shadow.mapSize.setScalar(this.set.gfx === 2 ? 2048 : 1024); const R = this.set.gfx === 2 ? 60 : 42; Object.assign(d.shadow.camera, { left: -R, right: R, top: R, bottom: -R, near: 10, far: 320 }); d.shadow.bias = -.0006; d.shadow.normalBias = .06; s.add(d, d.target);
    if (cfg.time === 'sunset') s.add(new T.AmbientLight('#8ea8e0', .75)); const car = buildCar(cfg.car, cfg.tune, { cockpit: true }); s.add(car.root); this.p = new Player(car, w); this.lightsOn = cfg.time === 'night' || cfg.weather !== 'clear'; this.p.car.lights(this.lightsOn, false);
    const hl = this.hl = new T.SpotLight('#fff1d0', cfg.time === 'night' ? 420 : 120, 75, .62, .7, 1.5); hl.position.copy(car.headPos); hl.target.position.set(0, -2.2, car.headPos.z + 26); car.chassis.add(hl, hl.target); hl.visible = this.lightsOn;
    this.lap = 0; this.bots = []; this.traffic = []; this.time = 0; this.score = 0; this.dist = 0; this.state = 'run'; this.mode = cfg.mode; this.camMode = this.set.cam || 0; this.maxv = 0; this.combo = 0; this.offT = 0;
    const L = w.loop; this.ps = 0; const a = L.at(cfg.mode === 'race' ? -6 : 12, 3.5); this.p.put(a.x, a.z, a.h);
    this.props(); this.fx(); this.makeStars(); this.marker();
    if (cfg.mode === 'race') this.setupRace(); else this.setupTraffic(low ? .5 : 1); if (cfg.mode === 'stars') { this.left = 90; this.count = 3.2; } if (cfg.mode === 'taxi') { this.left = 120; this.done = 0; this.nextFare(); }
    if (cfg.mode === 'race') this.count = 3.9; this.ch = this.p.h; this.snapCam(); this.hudT = 0; this.ren.shadowMap.needsUpdate = true;
  }
  end() { if (!this.scene) return; this.w.dispose(); this.p.car.dispose(); [...this.bots, ...this.traffic].forEach(b => b.car.dispose()); this.sky.tex.dispose(); this.env.dispose(); this.sun.shadow.map?.dispose(); this.scene.traverse(o => { if (o.geometry) o.geometry.dispose(); }); this.scene = null; this.ren.renderLists.dispose(); }

  /* ---- أقماع وصناديق ---- */
  props() {
    const w = this.w, c = [], r = Math.random; if (w.cones) w.cones.forEach(p => c.push({ x: p[0], z: p[1], k: 0 })); const L = w.loop; for (let i = 0; i < 9; i++) { const s = L.len * (i + .3 + r() * .4) / 9; for (let j = 0; j < 5; j++) { const p = L.at(s + j * 3, (i % 2 ? 1 : -1) * (w.roadW + 1)); c.push({ x: p.x, z: p.z, k: i % 3 === 0 ? 1 : 0 }); } }
    const g0 = new Bag(), g1 = new Bag(); g0.add('c', new T.ConeGeometry(.2, .66, 12)); g0.box('c', 0, -.33, 0, .48, .05, .48); g1.box('b', 0, 0, 0, .8, .8, .8); const t = cnv(64, 64, g => { g.fillStyle = '#ff6a13'; g.fillRect(0, 0, 64, 64); g.fillStyle = '#fff'; g.fillRect(0, 22, 64, 12); }), t2 = cnv(64, 64, g => { g.fillStyle = '#c08a4e'; g.fillRect(0, 0, 64, 64); g.fillStyle = '#e2c38d'; g.fillRect(26, 0, 12, 64); g.strokeStyle = '#7a5228'; g.lineWidth = 3; g.strokeRect(1, 1, 62, 62); });
    this.pr = [0, 1].map(k => { const l = c.filter(q => q.k === k); const m = new T.InstancedMesh((k ? g1 : g0).geo(k ? 'b' : 'c'), new T.MeshStandardMaterial({ map: k ? t2 : t, roughness: .7 }), Math.max(1, l.length)); m.castShadow = true; m.frustumCulled = false; this.scene.add(m); l.forEach((q, i) => { q.h = k ? .4 : .34; q.y = w.ground(q.x, q.z) + q.h + (w.id === 'city' ? .05 : .05); q.e = new T.Euler(0, r() * 6, 0); this.setM(m, i, q); }); return { m, l }; });
  }
  setM(m, i, q) { m.setMatrixAt(i, new T.Matrix4().compose(V(q.x, q.y, q.z), new T.Quaternion().setFromEuler(q.e), V(1, 1, 1))); m.instanceMatrix.needsUpdate = true; }
  stepProps(dt) { const p = this.p, v = Math.hypot(p.vx, p.vz); for (const { m, l } of this.pr) l.forEach((q, i) => { const dx = q.x - p.x, dz = q.z - p.z; if (dx * dx + dz * dz < 9 && p.air < .3) { const S = Math.sin(p.h), C = Math.cos(p.h), a = dx * S + dz * C, b = dx * C - dz * S; if (Math.abs(a) < p.car.Lh + .25 && Math.abs(b) < p.car.hw + .25 && v > 1 && !(q.t > 0 && q.vy > 0)) { q.vx = p.vx * 1.15 + dx * 1.2; q.vz = p.vz * 1.15 + dz * 1.2; q.vy = 2.5 + v * .16; q.t = 3; q.r = [Math.random() * 9, Math.random() * 9, Math.random() * 9]; this.snd.cone(); this.native.tap(1); } } if (q.t > 0) { q.t -= dt; q.vy -= 14 * dt; q.x += q.vx * dt; q.y += q.vy * dt; q.z += q.vz * dt; q.e.x += q.r[0] * dt; q.e.z += q.r[2] * dt; const g = this.w.ground(q.x, q.z) + .25; if (q.y < g) { q.y = g; q.vy *= -.35; q.vx *= .6; q.vz *= .6; q.r = q.r.map(n => n * .5); } this.setM(m, i, q); } }); }

  /* ---- مؤثرات: غبار وآثار ومطر ---- */
  fx() {
    const tex = cnv(64, 64, g => { const r = g.createRadialGradient(32, 32, 2, 32, 32, 31); r.addColorStop(0, 'rgba(255,255,255,.8)'); r.addColorStop(1, 'rgba(255,255,255,0)'); g.fillStyle = r; g.fillRect(0, 0, 64, 64); }); const n = this.set.gfx === 0 ? 14 : 34; this.puffs = Array.from({ length: n }, () => { const s = new T.Sprite(new T.SpriteMaterial({ map: tex, transparent: true, depthWrite: false, opacity: 0 })); s.visible = false; s.t = 0; this.scene.add(s); return s; }); this.pi = 0; this.pt = 0; this.dust = new T.Color({ sand: '#e0b987', grass: '#b9a67c', road: '#e8e8e8' }.sand);
    const K = this.K = 260, g = new T.BufferGeometry(); g.setAttribute('position', new T.BufferAttribute(new Float32Array(K * 2 * 18), 3)); this.sk = new T.Mesh(g, new T.MeshBasicMaterial({ color: '#0c0c0c', transparent: true, opacity: .42, depthWrite: false, polygonOffset: true, polygonOffsetFactor: -4, side: T.DoubleSide })); this.sk.frustumCulled = false; this.scene.add(this.sk); this.si = 0; this.lastS = null;
    if (this.cfg.weather === 'rain') { const c = 700, a = new Float32Array(c * 6); for (let i = 0; i < c; i++) { const x = (Math.random() - .5) * 44, y = Math.random() * 22, z = (Math.random() - .5) * 44; a.set([x, y, z, x + .05, y + .75, z], i * 6); } const q = new T.BufferGeometry(); q.setAttribute('position', new T.BufferAttribute(a, 3)); this.rain = new T.LineSegments(q, new T.LineBasicMaterial({ color: '#cfe2ee', transparent: true, opacity: .42, fog: false })); this.rain.frustumCulled = false; this.scene.add(this.rain); } else this.rain = null;
  }
  stepFx(dt) {
    const p = this.p, v = Math.abs(p.v), sf = this.w.surface(p.x, p.z), make = p.air < .05 && (p.slip > 3.2 || (sf !== 'road' && v > 7)); this.pt -= dt;
    if (make && this.pt <= 0) { this.pt = .045; const S = Math.sin(p.h), C = Math.cos(p.h); for (const s of [1, -1]) { const q = this.puffs[this.pi++ % this.puffs.length]; q.visible = true; q.t = q.T = .9; q.position.set(p.x + S * p.car.zr + C * s * p.car.track, p.y + .25, p.z + C * p.car.zr - S * s * p.car.track); q.v = [p.vx * .25 + Math.random() - .5, .9, p.vz * .25 + Math.random() - .5]; q.material.color.set(sf === 'sand' ? '#dfb47c' : sf === 'grass' ? '#b8a67c' : this.cfg.time === 'night' ? '#6b7080' : '#eeeeee'); if (this.cfg.time !== 'day') q.material.color.multiplyScalar(this.cfg.time === 'night' ? .45 : .8); } }
    for (const q of this.puffs) if (q.visible) { q.t -= dt; if (q.t <= 0) { q.visible = false; continue; } const k = 1 - q.t / q.T; q.position.x += q.v[0] * dt; q.position.y += q.v[1] * dt; q.position.z += q.v[2] * dt; q.scale.setScalar(.7 + k * 2.6); q.material.opacity = (1 - k) * .4; }
    if (p.slip > 3.4 && p.air < .05 && sf !== 'grass') { const S = Math.sin(p.h), C = Math.cos(p.h), e = [1, -1].map(s => { const x = p.x + S * p.car.zr + C * s * p.car.track, z = p.z + C * p.car.zr - S * s * p.car.track; return [x, p.gy(x, z) + .03, z]; }); if (this.lastS && Math.hypot(e[0][0] - this.lastS[0][0], e[0][2] - this.lastS[0][2]) < .35) { } else { if (this.lastS && Math.hypot(e[0][0] - this.lastS[0][0], e[0][2] - this.lastS[0][2]) < 3) { const A = this.sk.geometry.attributes.position, w = .13; for (let i = 0; i < 2; i++) { const a = this.lastS[i], b = e[i], o = (this.si % this.K) * 36 + i * 18, r = [C * w, -S * w]; A.array.set([a[0] - r[0], a[1], a[2] - r[1], a[0] + r[0], a[1], a[2] + r[1], b[0] + r[0], b[1], b[2] + r[1], a[0] - r[0], a[1], a[2] - r[1], b[0] + r[0], b[1], b[2] + r[1], b[0] - r[0], b[1], b[2] - r[1]], o); } A.needsUpdate = true; this.si++; } this.lastS = e; } } else this.lastS = null;
    if (this.rain) { const c = this.cam.position; this.ry = ((this.ry || 0) + dt * 26) % 22; const a = this.rain.geometry.attributes.position.array; for (let i = 0; i < a.length; i += 6) { a[i + 1] -= dt * 26; if (a[i + 1] < -6) a[i + 1] += 22; a[i + 4] = a[i + 1] + .75; } this.rain.geometry.attributes.position.needsUpdate = true; this.rain.position.set(c.x + p.vx * .12, c.y - 4, c.z + p.vz * .12); }
  }

  /* ---- النجوم ---- */
  makeStars() {
    const sh = new T.Shape(); for (let i = 0; i < 10; i++) { const r = i % 2 ? .34 : .78, a = i / 10 * 6.283 + Math.PI / 2; sh[i ? 'lineTo' : 'moveTo'](Math.cos(a) * r, Math.sin(a) * r); } const g = new T.ExtrudeGeometry(sh, { depth: .16, bevelEnabled: true, bevelSize: .06, bevelThickness: .06, bevelSegments: 2 }); g.translate(0, 0, -.08);
    const n = this.mode === 'race' ? 0 : this.mode === 'stars' ? 70 : 46; this.sn = n; this.stars = []; this.starM = new T.InstancedMesh(g, new T.MeshStandardMaterial({ color: '#ffc21a', metalness: .6, roughness: .25, emissive: '#ff9a00', emissiveIntensity: .55 }), Math.max(1, n)); this.starM.frustumCulled = false; this.starM.count = n; this.scene.add(this.starM); for (let i = 0; i < n; i++) this.stars.push(this.placeStar({}, i));
  }
  placeStar(s, i) { const w = this.w, R = Math.random; if (w.id === 'city') { const a = w.spot(); s.x = a.x + (a.h ? 0 : (R() < .5 ? -3.5 : 3.5)); s.z = a.z + (a.h ? (R() < .5 ? -3.5 : 3.5) : 0); } else { const a = w.loop.at(R() < .8 ? i / this.sn * w.loop.len + R() * 40 : R() * w.loop.len, (R() - .5) * 9); s.x = a.x; s.z = a.z; } s.y = w.ground(s.x, s.z) + 1.25; s.w = 0; return s; }
  stepStars(dt) { const p = this.p, m = new T.Matrix4(), q = new T.Quaternion().setFromEuler(new T.Euler(0, this.time * 2.4, 0)); this.combo = Math.max(0, this.combo - dt); this.stars.forEach((s, i) => { if (s.w > 0) { s.w -= dt; if (s.w <= 0) this.placeStar(s, i); } else if ((s.x - p.x) ** 2 + (s.z - p.z) ** 2 < 7.5 && Math.abs(s.y - p.y) < 3) { s.w = 4; this.score++; this.snd.star(); this.native.tap(0); this.on.hud({ star: 1 }); if (this.mode === 'stars') this.left += 1.2; } m.compose(V(s.x, s.y + Math.sin(this.time * 2 + i) * .12, s.z), q, s.w > 0 ? V(0, 0, 0) : V(1, 1, 1)); this.starM.setMatrixAt(i, m); }); this.starM.instanceMatrix.needsUpdate = true; }

  /* ---- علامة الهدف والسهم ---- */
  marker() {
    const g = new T.CylinderGeometry(6, 6, 9, 32, 1, true), t = cnv(8, 64, c => { const r = c.createLinearGradient(0, 0, 0, 64); r.addColorStop(0, 'rgba(255,255,255,0)'); r.addColorStop(1, 'rgba(255,255,255,.85)'); c.fillStyle = r; c.fillRect(0, 0, 8, 64); }); this.mk = new T.Mesh(g, new T.MeshBasicMaterial({ map: t, color: '#2dff8f', transparent: true, side: T.DoubleSide, depthWrite: false, fog: false })); this.mk.visible = false; this.scene.add(this.mk);
    const s = new T.Shape();[[0, .9], [.62, 0], [.24, 0], [.24, -.7], [-.24, -.7], [-.24, 0], [-.62, 0]].forEach((p, i) => s[i ? 'lineTo' : 'moveTo'](...p)); const a = new T.ExtrudeGeometry(s, { depth: .14, bevelEnabled: false }); a.rotateX(Math.PI / 2); this.arrow = new T.Mesh(a, new T.MeshBasicMaterial({ color: '#2dff8f', fog: false })); this.arrow.visible = false; this.scene.add(this.arrow); this.goal = null;
  }
  setGoal(g, color = '#2dff8f') { this.goal = g; this.mk.visible = !!g; this.arrow.visible = !!g; if (g) { this.mk.position.set(g.x, this.w.ground(g.x, g.z) + 4, g.z); this.mk.material.color.set(color); this.arrow.material.color.set(color); } }
  stepGoal() { const g = this.goal; if (!g) return; const p = this.p; this.arrow.visible = this.camMode < 2; this.arrow.position.set(p.x, p.y + p.car.height + 1.15 + Math.sin(this.time * 4) * .08, p.z); this.arrow.rotation.y = Math.atan2(g.x - p.x, g.z - p.z); this.mk.rotation.y = this.time; }

  /* ---- التوصيل ---- */
  nextFare() { const w = this.w, p = this.p, pick = (mn, mx) => { let b; for (let i = 0; i < 60; i++) { const a = w.spot(), o = w.id === 'city' ? { x: a.x + (a.h ? 0 : 5), z: a.z + (a.h ? 5 : 0), h: a.h } : w.loop.at(Math.random() * w.loop.len, 5), d = Math.hypot(o.x - p.x, o.z - p.z); b = { x: o.x, z: o.z, h: o.h }; if (d > mn && d < mx) break; } return b; }; this.fare = { a: pick(60, 230), b: null, in: false }; const g = new Bag(); w.person(g, 0, 0, 0); this.man = g.build(w.M); const a = this.fare.a, q = 8.9; let x = a.x, z = a.z; if (w.id === 'city') { x += a.h ? 0 : 5.2; z += a.h ? 5.2 : 0; } else { const n = w.loop.near(a.x, a.z), o = w.loop.at(n.s, q); x = o.x; z = o.z; } this.man.position.set(x, p.gy(x, z), z); this.scene.add(this.man); this.fare.pick = pick; this.setGoal(a, '#ffd21f'); this.on.msg('راكب ينتظرك، اتبع السهم الأصفر'); }
  stepTaxi(dt) { const f = this.fare, p = this.p, g = this.goal, d = Math.hypot(g.x - p.x, g.z - p.z), v = Math.abs(p.v); if (this.man && !f.in) { this.man.rotation.y = Math.atan2(p.x - this.man.position.x, p.z - this.man.position.z); this.man.position.y = this.p.gy(this.man.position.x, this.man.position.z) + Math.abs(Math.sin(this.time * 5)) * .16; } if (d < 7.5 && v < 2.2) { if (!f.in) { f.in = true; this.scene.remove(this.man); f.b = f.pick(150, 480); this.setGoal(f.b); this.left += 12; this.snd.beep(700, .15, 'triangle', .2); this.snd.beep(930, .2, 'triangle', .2, .12); this.on.msg('ركب! وصّله للدائرة الخضراء'); } else { this.done++; this.score += 5; this.left += 18; this.snd.win(); this.on.hud({ star: 1 }); this.on.msg('وصلتوا بالسلامة! +5 نجوم'); this.nextFare(); } } else if (d < 9 && v > 2.2) this.hint = 'وقّف داخل الدائرة'; }

  /* ---- المرور والسباق ---- */
  setupTraffic(k) {
    const w = this.w, cols = PAINTS.map(p => p[1]), ids = CARS.map(c => c.id), paths = w.traffic || [w.loop], n = Math.round((w.id === 'city' ? 22 : 9) * k), rev = new Map(); for (let i = 0; i < n; i++) { let P = paths[i % paths.length]; const back = w.id !== 'city' ? i % 2 : Math.floor(i / paths.length) % 2; if (back) { if (!rev.has(P)) rev.set(P, new Path([...P.p].reverse(), P.gap)); P = rev.get(P); } const id = ids[(i * 4 + 1) % ids.length], t = { ...defaultTune(id), paint: cols[(i * 7 + 2) % cols.length], rim: 0 }; const b = new Bot(w, P, id, t, 3.5, true); b.s = P.len * (((i * .618) % 1)); b.cruise = (w.id === 'city' ? 11 : 15) + (i % 4) * 1.6; b.v = b.cruise; b.i = i; b.car.lights(this.lightsOn, false); P.at(b.s, 3.5, b.o); b.x = b.o.x; b.z = b.o.z; b.h = b.o.h; if (Math.hypot(b.x - this.p.x, b.z - this.p.z) < 40) b.s += 60; this.scene.add(b.car.root); this.traffic.push(b); }
  }
  stepTraffic(dt) { const p = this.p; for (const b of this.traffic) { let t = Math.min(b.cruise, Math.sqrt(5.5 / Math.max(.002, b.path.curveAhead(b.s, 18)))); const S = Math.sin(b.h), C = Math.cos(b.h), look = 9 + b.v * .7, chk = (x, z, h, mine) => { const dx = x - b.x, dz = z - b.z, a = dx * S + dz * C, l = Math.abs(dx * C - dz * S); if (a > 0 && a < look && l < 2.3 + a * .05) { const same = Math.cos(h - b.h) > .4; if (mine || same) t = Math.min(t, Math.max(0, (a - 6.5) * 1.1)); } }; chk(p.x, p.z, p.h, true); if (t === 0 && b.v < .5) { b.wait = (b.wait || 0) + dt; if (b.wait > 2.5) { b.wait = -4; if (Math.hypot(p.x - b.x, p.z - b.z) < 18) { this.snd.beep(420, .25, 'square', .06); this.snd.beep(420, .3, 'square', .06, .32); } } } for (const o of this.traffic) if (o !== b) { if (Math.abs(o.x - b.x) < 40 && Math.abs(o.z - b.z) < 40) { chk(o.x, o.z, o.h, o.i < b.i && Math.cos(o.h - b.h) > -.4); } } b.move(dt, t, 4); this.hitBot(b); } }
  hitBot(b) {
    const p = this.p, dx = b.x - p.x, dz = b.z - p.z; if (dx * dx + dz * dz > 49 || Math.abs((b.yy ?? p.y) - p.y) > 2.2) return; const S = Math.sin(p.h), C = Math.cos(p.h), s = Math.sin(b.h), c = Math.cos(b.h); let best = 0, nx, nz; const r = p.car.hw * .95 + .92, l1 = p.car.Lh - .95, l2 = b.car.Lh - .95;
    for (const i of [l1, 0, -l1]) for (const j of [l2, 0, -l2]) { const x = b.x + s * j - p.x - S * i, z = b.z + c * j - p.z - C * i, d = Math.hypot(x, z), o = r - d; if (o > best) { best = o; nx = x / d; nz = z / d; } } if (!best) return; p.x -= nx * best * .6; p.z -= nz * best * .6; b.ox += nx * best * .4; b.oz += nz * best * .4; const rv = (p.vx - s * b.v - b.kx) * nx + (p.vz - c * b.v - b.kz) * nz; if (rv > 0) { p.vx -= nx * rv * .75; p.vz -= nz * rv * .75; b.kx += nx * rv * .8; b.kz += nz * rv * .8; b.v *= .75; if (rv > 2) this.bump(rv / 20); }
  }
  setupRace() {
    const w = this.w, L = w.loop; this.laps = L.len > 3300 ? 1 : 2; const me = this.cfg.car, sp = me === 'barq' || me === 'sahm' || me === 'wahsh', pool = (sp ? ['sahm', 'barq', 'wahsh', 'raqi'] : ['haiba', 'shaheen', 'wanet', 'fazaa', 'asfoor']).filter(i => i !== me), cols = ['#c3121f', '#1247c4', '#f7c410', '#15803d']; for (let i = 0; i < 3; i++) { const id = pool[i % pool.length], b = new Bot(w, L, id, { ...defaultTune(id), paint: cols[i], decal: 1, num: [23, 45, 88][i], stripes: i }, i % 2 ? 3 : -3, false); b.s = [6, 0, -14][i]; b.off = [-3.4, 3.4, -3.4][i]; b.s = [2, 10, -10][i]; b.name = ['سيف', 'راشد', 'حمد'][i]; b.sk = [.97, 1.0, .93][i]; b.o = L.at(b.s, b.off); b.h = b.o.h; b.car.lights(this.lightsOn, false); this.scene.add(b.car.root); this.bots.push(b); b.move(.0001, 0, 1); }
    this.ps = L.len - 6; this.lap = -1; this.ps = -6;
    // بوابات
    const b = new Bag(); for (let i = 0; i < 8; i++) { const p = L.at(L.len * i / 8, 0), y = w.ground(p.x, p.z), C = Math.cos(p.h), S = Math.sin(p.h), q = w.roadW + 1.6, big = i === 0; for (const s of [1, -1]) { b.box(big ? 'dark' : 'orange', p.x + C * q * s, y + 3.2, p.z - S * q * s, .5, 6.6, .5, 0, p.h); w.circle(p.x + C * q * s, p.z - S * q * s, .4); } if (!big) b.box('orange', p.x, y + 6.3, p.z, q * 2 + .5, .7, .4, 0, p.h); } w.addBag(b); w.group.children.slice(-1)[0].traverse(o => o.updateMatrix());
    const p = L.at(0, 0), ct = cnv(512, 64, g => { for (let i = 0; i < 32; i++) for (let j = 0; j < 4; j++) { g.fillStyle = (i + j) % 2 ? '#111' : '#fff'; g.fillRect(i * 16, j * 16, 16, 16); } }), bn = new T.Mesh(new T.BoxGeometry(w.roadW * 2 + 3.7, 1.5, .4), new T.MeshStandardMaterial({ map: ct, roughness: .7 })); bn.position.set(p.x, w.ground(p.x, p.z) + 6.4, p.z); bn.rotation.y = p.h; this.scene.add(bn); const ln = new T.Mesh(new T.PlaneGeometry(w.roadW * 2, 1.8), bn.material); ln.rotation.set(-Math.PI / 2, 0, p.h, 'YXZ'); ln.rotation.set(-Math.PI / 2, 0, 0); const h = new T.Group(); h.position.set(p.x, w.ground(p.x, p.z) + .19, p.z); h.rotation.y = p.h; h.add(ln); this.scene.add(h);
  }
  trackS() { const L = this.w.loop, p = this.p; let b = 1e9, bi = 0; const c = Math.round(this.ps / L.gap); for (let i = -14; i <= 22; i++) { const q = L.p[(((c + i) % L.n) + L.n) % L.n], d = (q[0] - p.x) ** 2 + (q[1] - p.z) ** 2; if (d < b) { b = d; bi = c + i; } } this.offD = Math.sqrt(b); if (this.offD < 45) this.ps = bi * L.gap; }
  stepRace(dt) {
    const L = this.w.loop, go = !(this.count > 0); this.trackS(); const tot = L.len * this.laps; for (const b of this.bots) { const diff = b.s - this.ps, lim = Math.min(this.level[1], b.car.spec.kmh, this.p.car.spec.kmh * 1.02) / 3.6 * [.8, .9, .97][this.set.level ?? 0] * b.sk; let t = Math.min(lim * clamp(1 - diff / 260, .72, 1.12), Math.sqrt([8, 10, 13][this.set.level ?? 0] / Math.max(.001, L.curveAhead(b.s, 14 + b.v * .9)))); if (!go) t = 0; for (const o of this.bots) if (o !== b && o.s > b.s && o.s - b.s < 9 && Math.abs(o.off - b.off) < 2.2) b.off = clamp(b.off + (b.off > o.off ? 1 : -1) * dt * 3, -4.8, 4.8); const pd = this.ps - b.s; if (pd > 0 && pd < 14) { const q = this.sideOf(); if (Math.abs(q - b.off) < 2.4) b.off = clamp(b.off + (b.off > q ? 1 : -1) * dt * 3.5, -4.8, 4.8); } b.move(dt, t, 7.5); this.hitBot(b); if (b.s >= tot && !b.fin) { b.fin = this.time; } }
    this.pos = 1 + this.bots.filter(b => b.fin || b.s > this.ps).length; this.lap = clamp(Math.floor(this.ps / L.len) + 1, 1, this.laps); if (this.ps >= tot) this.finish(); if (go && this.offD > 22) { this.offT += dt; if (this.offT > 2) this.hint = 'ارجع للطريق أو اضغط زر الإرجاع'; } else this.offT = 0;
  }
  sideOf() { const L = this.w.loop, o = L.at(this.ps, 0); return (this.p.x - o.x) * -Math.cos(o.h) + (this.p.z - o.z) * Math.sin(o.h); }
  finish() { if (this.state !== 'run') return; this.state = 'done'; const r = { mode: this.mode, score: this.score, time: this.time, maxv: this.maxv * 3.6 }; if (this.mode === 'race') { r.pos = this.bots.filter(b => b.fin).length + 1; r.stars = [20, 12, 7, 3][r.pos - 1]; } else r.stars = this.score; if (this.mode === 'taxi') r.done = this.done; this.snd.win(); this.on.end(r); }

  /* ---- عام ---- */
  bump(p) { if (this.time - (this.lb || -1) < .12) return; this.lb = this.time; this.snd.crash(clamp(p, 0, 1)); this.native.tap(p > .4 ? 2 : 1); this.shake = Math.min(.5, p * .6); } landed(a, im) { this.snd.land(); this.native.tap(1); if (a > .8) this.on.msg(`قفزة! ${a.toFixed(1)} ثانية في الهواء`); }
  rescue() { const p = this.p, w = this.w; let a; if (this.mode === 'race') a = w.loop.at(this.ps, 0); else if (w.id === 'city') { const g = 120, i = clamp(Math.round(p.x / g), -4, 4), j = clamp(Math.round(p.z / g), -4, 4); if (Math.abs(p.x - i * g) < Math.abs(p.z - j * g)) a = { x: i * g - 3.5 * Math.sign(Math.cos(p.h) || 1), z: clamp(p.z, -470, 470), h: Math.cos(p.h) >= 0 ? 0 : Math.PI }; else a = { x: clamp(p.x, -470, 470), z: j * g + 3.5 * Math.sign(Math.sin(p.h) || 1), h: Math.sin(p.h) >= 0 ? Math.PI / 2 : -Math.PI / 2 }; } else { const n = w.loop.near(p.x, p.z); a = w.loop.at(n.s, 3.5); } p.put(a.x, a.z, a.h); p.air = 0; p.pitch = p.roll = 0; this.ch = a.h; this.snapCam(); }
  toggleLights() { this.lightsOn = !this.lightsOn; this.hl.visible = this.lightsOn; }
  setCam(i) { this.camMode = (i + 4) % 4; this.set.cam = this.camMode; this.snapCam(); }
  snapCam() { this.camStep(1, true); }
  camStep(dt, snap) {
    const p = this.p, m = this.camMode, c = this.cam, car = p.car, v = p.v, inside = m === 3; if (car.cockpit) car.cockpit.visible = inside; if (m >= 2) {
      car.root.updateMatrixWorld(true); const e = (inside ? car.eye : car.hood).clone(); c.position.copy(car.chassis.localToWorld(e)); const t = car.chassis.localToWorld(V(inside ? car.eye.x * .75 : 0, (inside ? car.eye.y - (c.aspect > 1.6 ? 1.1 : -1.5) : car.hood.y - 1.1), 24)); c.up.set(0, 1, 0).applyQuaternion(car.root.quaternion).lerp(V(0, 1, 0), .5); c.lookAt(t); c.fov = lerp(c.fov, (inside ? 68 : 70) + Math.min(10, v * .12), snap ? 1 : .1); this.look = null;
    } else {
      const tall = car.height, D = (m ? 11.5 : 6.6) + tall * .45 + car.Lh * .2, H = (m ? 4.6 : 1.75) + tall * .62, mv = Math.hypot(p.vx, p.vz), th = p.h + (v < -1 ? 0 : 0) + (mv > 4 ? clamp(wrapA(Math.atan2(p.vx, p.vz) - p.h), -.5, .5) * .5 * (v > 0 ? 1 : 0) : 0); this.ch = snap ? th : this.ch + wrapA(th - this.ch) * (1 - Math.exp(-dt * 5.2)); const S = Math.sin(this.ch), C = Math.cos(this.ch); let d = D + Math.min(2.2, Math.max(0, v) * .03);
      for (let k = 2.5; k <= d; k += .7) if (this.w.hit(p.x - S * k, p.z - C * k, .35)) { d = Math.max(2.6, k - .6); break; } this.cd = snap || d < (this.cd || d) ? (snap ? d : lerp(this.cd || d, d, .3)) : lerp(this.cd || d, d, 1 - Math.exp(-dt * 2.5)); d = this.cd;
      const x = p.x - S * d, z = p.z - C * d; let y = p.y + H; y = Math.max(y, this.w.ground(x, z) + 1.1); this.cy = snap ? y : lerp(this.cy, y, 1 - Math.exp(-dt * 7)); c.position.set(x, this.cy, z); c.up.set(0, 1, 0); c.lookAt(p.x + S * 5, p.y + tall * (c.aspect < 1 ? .5 : .28), p.z + C * 5); c.fov = lerp(c.fov, 60 + Math.min(16, Math.max(0, v) * .24), snap ? 1 : 1 - Math.exp(-dt * 3));
    }
    if (c.aspect < 1) c.fov = Math.min(88, c.fov * 1.25); if (this.shake > 0) { c.position.x += (Math.random() - .5) * this.shake; c.position.y += (Math.random() - .5) * this.shake; this.shake -= dt; } c.updateProjectionMatrix();
  }
  update(dt) {
    if (!this.scene) return; dt = Math.min(dt, .05); this.hint = ''; const p = this.p; let inp = this.inp; const locked = this.count > 0 || this.state !== 'run';
    if (this.count > 0) { const a = Math.ceil(this.count); this.count -= dt; const b = Math.ceil(this.count); if (a !== b || !this.cn) { this.cn = 1; if (b <= 3) { this.on.count(b); this.snd.count(b <= 0); } } if (this.count <= 0) this.cn = 0; } else if (this.state === 'run') { this.time += dt; }
    if (locked) inp = { steer: this.count > 0 ? this.inp.steer : 0, gas: 0, brake: this.state === 'run' ? 0 : .5, hb: this.count > 0 };
    p.rev = !locked && !!this.inp.rev; const n = dt > .02 ? 3 : 2; for (let i = 0; i < n; i++) p.step(dt / n, inp, this); if (this.count > 0) p.rpm = lerp(p.rpm, 900 + this.inp.gas * 5200, .12); p.draw(inp, dt); const v = p.v; this.maxv = Math.max(this.maxv, v); this.dist += Math.abs(v) * dt;
    p.car.lights(this.lightsOn, inp.brake > .05 || inp.hb); if (this.mode === 'race') this.stepRace(dt); else { this.stepTraffic(dt); this.stepStars(dt); } if (this.state === 'run' && !locked) { if (this.mode === 'taxi') this.stepTaxi(dt); if (this.left !== undefined && this.mode !== 'race' && this.mode !== 'free') { const a = Math.ceil(this.left); this.left -= dt; if (a <= 6 && Math.ceil(this.left) !== a && a > 1) this.snd.count(); if (this.left <= 0) { this.left = 0; this.finish(); } } }
    this.stepProps(dt); this.stepFx(dt); this.stepGoal(); this.w.update(dt); this.camStep(dt); for (const b of [...this.bots, ...this.traffic]) b.draw(dt, this.cam.position);
    this.sun.target.position.set(p.x + Math.sin(this.ch) * 14, p.y, p.z + Math.cos(this.ch) * 14); this.sun.position.copy(this.sun.target.position).addScaledVector(this.sunDir, 150);
    this.snd.engine(p.rpm, inp.gas, Math.abs(v), p.slip, this.state === 'run', p.car.tune.exhaust ?? 1, !p.off, this.rain ? 1 : 0);
  }
  render() { if (this.scene) this.ren.render(this.scene, this.cam); }
}
