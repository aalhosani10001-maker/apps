// أصوات المحرك والمؤثرات + مشغّل الراديو (محطات + أغاني الجهاز)
import { STATIONS, track, length } from './music.js';
export const HORNS = ['عادي', 'شاحنة', 'نغمة', 'ضحكة', 'سارينة'];
const db = () => new Promise((ok, no) => { const r = indexedDB.open('sawwaq', 1); r.onupgradeneeded = () => r.result.createObjectStore('songs', { keyPath: 'id', autoIncrement: true }); r.onsuccess = () => ok(r.result); r.onerror = () => no(r.error); });
const tx = async (mode, f) => { const d = await db(); return new Promise((ok, no) => { const t = d.transaction('songs', mode), r = f(t.objectStore('songs')); t.oncomplete = () => ok(r.result); t.onerror = () => no(t.error); }); };
export class Sound {
  constructor(st) { this.st = st; this.radio = { on: st.radioOn !== false, st: st.station || 0, tr: st.track || 0 }; this.songs = []; this.onradio = () => { }; tx('readonly', s => s.getAll()).then(r => { this.songs = r || []; this.onradio(); }).catch(() => { }); }
  init() {
    if (this.c) { if (this.c.state !== 'running') this.c.resume(); return; } const C = window.AudioContext || window.webkitAudioContext; if (!C) return; const c = this.c = new C(); c.resume();
    this.sfx = c.createGain(); this.mus = c.createGain(); this.sfx.connect(c.destination); this.mus.connect(c.destination); this.vol();
    const n = this.nb = c.createBuffer(1, c.sampleRate * 2, c.sampleRate), d = n.getChannelData(0); let b = 0; for (let i = 0; i < d.length; i++) { const w = Math.random() * 2 - 1; d[i] = w; }
    // المحرك
    const E = this.eng = {}; E.g = c.createGain(); E.g.gain.value = 0; E.f = c.createBiquadFilter(); E.f.type = 'lowpass'; E.f.Q.value = 1; E.sh = c.createWaveShaper(); const cv = new Float32Array(257); for (let i = 0; i < 257; i++) cv[i] = Math.tanh((i / 128 - 1) * 2.6); E.sh.curve = cv; E.sh.connect(E.f); E.f.connect(E.g); E.g.connect(this.sfx);
    E.o = [['sawtooth', 1, .34], ['square', .5, .3], ['sawtooth', 2.01, .12], ['triangle', .25, .3]].map(([t, m, g]) => { const o = c.createOscillator(), q = c.createGain(); o.type = t; q.gain.value = g; o.connect(q); q.connect(E.sh); o.start(); return [o, m]; });
    const loop = (ft, fq, q) => { const s = c.createBufferSource(), f = c.createBiquadFilter(), g = c.createGain(); s.buffer = n; s.loop = true; f.type = ft; f.frequency.value = fq; f.Q.value = q; g.gain.value = 0; s.connect(f); f.connect(g); g.connect(this.sfx); s.start(); return { f, g }; };
    this.wind = loop('lowpass', 500, .5); this.skid = loop('bandpass', 1500, 5); this.rain = loop('highpass', 2500, .3);
    if (this.radio.on) this.play();
  }
  vol() { if (!this.c) return; const t = this.c.currentTime; this.sfx.gain.setTargetAtTime((this.st.sfxVol ?? .8), t, .05); this.mus.gain.setTargetAtTime((this.st.musVol ?? .6) * .75, t, .05); }
  engine(rpm, load, v, slip, on, ex = 1, road = true, rain = 0) {
    if (!this.c) return; const t = this.c.currentTime, f = rpm / 60 * [1.5, 2, 1.5, 6][ex], E = this.eng; E.o.forEach(([o, m]) => o.frequency.setTargetAtTime(Math.max(8, f * m), t, .03)); E.f.frequency.setTargetAtTime(220 + rpm * .16 * [.7, 1, 1.5, 2][ex] + load * 900, t, .05); E.g.gain.setTargetAtTime(on ? (.05 + .1 * load + rpm / 7000 * .06) * [.7, 1, 1.35, .22][ex] : 0, t, .06);
    this.wind.g.gain.setTargetAtTime(on ? Math.min(.24, v * .0034) * (road ? 1 : 1.8) : 0, t, .1); this.wind.f.frequency.setTargetAtTime(road ? 300 + v * 14 : 220 + v * 8, t, .1); this.skid.g.gain.setTargetAtTime(on && slip > 3 ? Math.min(.22, (slip - 3) * .03) * (road ? 1 : .25) : 0, t, .05); this.rain.g.gain.setTargetAtTime(on ? rain * .035 : 0, t, .3);
  }
  beep(f, d = .12, ty = 'sine', g = .25, w = 0, f2) { if (!this.c) return; const t = this.c.currentTime + w, o = this.c.createOscillator(), q = this.c.createGain(); o.type = ty; o.frequency.setValueAtTime(f, t); if (f2) o.frequency.exponentialRampToValueAtTime(f2, t + d); q.gain.setValueAtTime(.0001, t); q.gain.linearRampToValueAtTime(g, t + .008); q.gain.exponentialRampToValueAtTime(.0005, t + d); o.connect(q); q.connect(this.sfx); o.start(t); o.stop(t + d + .02); }
  noise(d, g, fq, ty = 'lowpass') { if (!this.c) return; const t = this.c.currentTime, s = this.c.createBufferSource(), f = this.c.createBiquadFilter(), q = this.c.createGain(); s.buffer = this.nb; f.type = ty; f.frequency.value = fq; q.gain.setValueAtTime(g, t); q.gain.exponentialRampToValueAtTime(.0005, t + d); s.connect(f); f.connect(q); q.connect(this.sfx); s.start(t, Math.random()); s.stop(t + d); }
  tap() { this.beep(620, .05, 'triangle', .12); } star() { this.beep(988, .09, 'triangle', .25); this.beep(1319, .22, 'triangle', .25, .07); }
  crash(p) { this.noise(.25 + p * .2, Math.min(.7, .2 + p * .5), 900); this.beep(110, .2, 'triangle', .35 * Math.min(1, p + .3), 0, 45); } cone() { this.beep(340, .12, 'square', .1, 0, 180); this.noise(.1, .2, 1800); }
  count(go) { this.beep(go ? 1046 : 523, go ? .6 : .18, 'square', .16); } win() { [523, 659, 784, 1046, 784, 1046].forEach((f, i) => this.beep(f, .22, 'triangle', .28, i * .13)); } land() { this.noise(.18, .4, 300); }
  horn(k, on) { if (!this.c) return; if (!on) { if (this.hn) { this.hn.g.gain.setTargetAtTime(0, this.c.currentTime, .03); const h = this.hn; setTimeout(() => h.o.forEach(o => o.stop()), 200); this.hn = null; } return; } if (k === 2) return [659, 659, 784, 659, 1046, 988].forEach((f, i) => this.beep(f, .13, 'square', .14, i * .14)); if (k === 3) return [0, 1, 2, 3, 4].forEach(i => this.beep(520 - i * 40, .12, 'sawtooth', .13, i * .13, 330 - i * 25)); if (this.hn) return; const g = this.c.createGain(); g.gain.value = 0; g.gain.setTargetAtTime(.17, this.c.currentTime, .01); g.connect(this.sfx); this.hn = { g, o: (k === 1 ? [146, 185, 220] : [392, 494]).map(f => { const o = this.c.createOscillator(); o.type = k === 1 ? 'sawtooth' : 'square'; o.frequency.value = f; const q = this.c.createGain(); q.gain.value = .4; o.connect(q); q.connect(g); o.start(); return o; }) }; }
  /* الراديو */
  get stations() { return [...STATIONS, { id: 'mine', name: 'أغانيّ', icon: '📁', tracks: this.songs.map(s => s.name) }]; }
  now() { const s = this.stations[this.radio.st] || STATIONS[0]; return { s, t: s.tracks.length ? s.tracks[this.radio.tr % s.tracks.length] : 'أضف أغانيك من الملفات' }; }
  // صوت السارينة المستمر
  sirenOn(on) { if (!this.c) return; if (this.sr) { this.sr.g.gain.setTargetAtTime(0, this.c.currentTime, .05); const s = this.sr; setTimeout(() => s.o.forEach(o => o.stop()), 300); this.sr = null; } if (!on) return; const c = this.c, o = c.createOscillator(), l = c.createOscillator(), lg = c.createGain(), g = c.createGain(), f = c.createBiquadFilter(); o.type = 'sawtooth'; o.frequency.value = 900; l.type = 'triangle'; l.frequency.value = .55; lg.gain.value = 380; f.type = 'lowpass'; f.frequency.value = 2600; l.connect(lg); lg.connect(o.frequency); o.connect(f); f.connect(g); g.gain.value = .07; g.connect(this.sfx); o.start(); l.start(); this.sr = { g, o: [o, l] }; }
  stop() { this.tok = (this.tok || 0) + 1; if (this.src) { this.src.forEach(q => { q.onended = null; try { q.stop(); } catch { } q.disconnect(); }); this.mg.disconnect(); this.src = null; } if (this.el) { this.el.pause(); URL.revokeObjectURL(this.el.src); this.el = null; } }
  async play() {
    this.stop(); const k = this.tok; this.st.station = this.radio.st; this.st.track = this.radio.tr; this.st.radioOn = this.radio.on; this.onradio(); if (!this.c || !this.radio.on) return; const { s } = this.now(); if (!s.tracks.length) return; const i = this.radio.tr % s.tracks.length;
    this.noise(.16, .06, 3000, 'bandpass');
    if (s.id === 'mine') { const a = this.el = new Audio(URL.createObjectURL(this.songs[i].blob)); try { this.c.createMediaElementSource(a).connect(this.mus); } catch { } a.onended = () => this.next(1); a.play().catch(() => { }); return; }
    let b; try { const r = await fetch(`music/${s.id}${i}.mp3`); if (!r.ok) throw 0; b = await this.c.decodeAudioData(await r.arrayBuffer()); } catch { b = await track(s.id, i); } // احتياط: توليد مباشر
    if (k !== this.tok) return; const t = this.c.currentTime + .05, L = length(s.id, i), g = this.mg = this.c.createGain(); g.connect(this.mus); g.gain.setValueAtTime(1, t + 3 * L - 2.5); g.gain.linearRampToValueAtTime(0, t + 3 * L);
    this.src = [0, 1, 2].map(n => { const q = this.c.createBufferSource(); q.buffer = b; q.connect(g); q.start(t + n * L); return q; }); this.src[2].onended = () => { if (k === this.tok) this.next(1); };
  }
  toggle(v) { this.radio.on = v ?? !this.radio.on; this.play(); } next(d) { const n = this.now().s.tracks.length || 1; this.radio.tr = (this.radio.tr % n + d + n) % n; this.radio.on = true; this.play(); } station(i) { const n = this.stations.length; this.radio.st = (i + n) % n; this.radio.tr = 0; this.radio.on = true; this.play(); }
  async add(files) { for (const f of files) { const o = { name: f.name.replace(/\.[^.]+$/, ''), blob: f }; try { o.id = await tx('readwrite', s => s.add({ name: o.name, blob: f })); } catch { } this.songs.push(o); } this.radio.st = STATIONS.length; this.radio.tr = this.songs.length - files.length; this.radio.on = true; this.play(); }
  async del(i) { const s = this.songs.splice(i, 1)[0]; if (s?.id) tx('readwrite', q => q.delete(s.id)).catch(() => { }); this.radio.tr = 0; this.play(); }
  pause(p) { if (!this.c) return; if (p) { this.c.suspend(); this.el?.pause(); } else { this.c.resume(); if (this.radio.on) this.el?.play().catch(() => { }); } }
}
