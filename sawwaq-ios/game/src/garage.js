// مشهد الكراج: منصة دوارة وإضاءة استوديو
import * as T from 'three';
import { buildCar } from './cars.js';
export class Garage {
  constructor(ren) {
    this.ren = ren; const s = this.scene = new T.Scene(); s.background = new T.Color('#1a2430'); s.fog = new T.Fog('#1a2430', 14, 34); this.cam = new T.PerspectiveCamera(32, 1, .1, 80); this.a = .75; this.va = 0; this.drag = false;
    const e = new T.Scene(); e.background = new T.Color('#2a3440'); const L = (x, y, z, w, h, i, c = '#fff') => { const m = new T.Mesh(new T.PlaneGeometry(w, h), new T.MeshBasicMaterial({ color: new T.Color(c).multiplyScalar(i), side: 2 })); m.position.set(x, y, z); m.lookAt(0, 0, 0); e.add(m); }; L(0, 9, 0, 9, 5, 5); L(9, 4, 4, 3, 7, 3.5, '#dfeeff'); L(-9, 4, 3, 3, 7, 3, '#ffe3bd'); L(0, 3, -10, 14, 3, 1.6, '#9fc4ff'); L(0, 2.5, 11, 12, 2, 1.8); const f = new T.Mesh(new T.PlaneGeometry(60, 60), new T.MeshBasicMaterial({ color: '#20262d' })); f.rotation.x = -Math.PI / 2; f.position.y = -2; e.add(f); const pm = new T.PMREMGenerator(ren); s.environment = pm.fromScene(e, .02).texture; pm.dispose();
    const fl = new T.Mesh(new T.CircleGeometry(30, 48), new T.MeshStandardMaterial({ color: '#27323d', roughness: .35, metalness: .3 })); fl.rotation.x = -Math.PI / 2; fl.receiveShadow = true; s.add(fl);
    const p = new T.Mesh(new T.CylinderGeometry(3.7, 3.85, .16, 64), new T.MeshStandardMaterial({ color: '#3b4855', roughness: .3, metalness: .5 })); p.position.y = .08; p.receiveShadow = true; s.add(p); const r = new T.Mesh(new T.TorusGeometry(3.78, .035, 8, 80), new T.MeshBasicMaterial({ color: '#ffb41f' })); r.rotation.x = Math.PI / 2; r.position.y = .16; s.add(r);
    for (let i = 0; i < 9; i++) { const b = new T.Mesh(new T.BoxGeometry(.16, 4.6, .1), new T.MeshBasicMaterial({ color: i % 2 ? '#31506e' : '#ffb41f', fog: true })); const a = -Math.PI * .9 + i / 8 * Math.PI * .8; b.position.set(Math.cos(a) * 12, 2.3, Math.sin(a) * 12); b.rotation.y = -a; s.add(b); }
    const d = new T.DirectionalLight('#fff3df', 2.1); d.position.set(5, 9, 6); d.castShadow = true; d.shadow.mapSize.setScalar(1024); Object.assign(d.shadow.camera, { left: -5, right: 5, top: 5, bottom: -5, far: 25 }); d.shadow.bias = -.0005; d.shadow.normalBias = .03; s.add(d);
  }
  show(id, tune) { if (this.car) { this.scene.remove(this.car.root); this.car.dispose(); } this.car = buildCar(id, tune); this.car.root.position.y = .16; this.car.lights(false, false); this.scene.add(this.car.root); }
  update(dt, w, h, port) { if (!this.drag) { this.va += (.28 - this.va) * Math.min(1, dt * 1.5); this.a += this.va * dt; } if (this.car) this.car.root.rotation.y = this.a; const c = this.cam; c.aspect = w / h; const big = this.car && this.car.tune.lift === 3 ? 1.25 : 1; if (port) { c.fov = 44; c.position.set(0, 3.4, Math.max(12.5, 8.2 * h / w) * big); c.setViewOffset(w, h, 0, h * .24, w, h); } else { c.fov = 32; c.position.set(0, 2.5, (w / h > 1.6 ? 13 : 16) * big); c.setViewOffset(w, h, w * .215, h * -.015, w, h); } c.lookAt(0, .8 * big, 0); c.updateProjectionMatrix(); }
  render() { this.ren.toneMappingExposure = 1; this.ren.render(this.scene, this.cam); }
}
