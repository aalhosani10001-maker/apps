// محطات الراديو: موسيقى مولّدة بالكامل داخل اللعبة (بلا حقوق لأحد)
import { rng } from './util.js';
export const STATIONS = [
  { id: 'khaleeji', name: 'خليجية', icon: '🪘', tracks: ['طرب البر', 'ليالي السيف', 'فزعة'] },
  { id: 'hamas', name: 'حماسية', icon: '🔥', tracks: ['يا هلا بالتحدي', 'عاصفة', 'طبول النصر'] },
  { id: 'electro', name: 'إلكترونية', icon: '🎧', tracks: ['أضواء المدينة', 'نبض', 'سرعة الضوء'] },
  { id: 'rock', name: 'روك السباق', icon: '🎸', tracks: ['خط النهاية', 'دخان الإطارات', 'آخر لفة'] },
  { id: 'chill', name: 'هادئة', icon: '🌙', tracks: ['مشوار العصر', 'نسيم البحر', 'قهوة الغروب'] },
  { id: 'arcade', name: 'ألعاب', icon: '🕹️', tracks: ['المستوى الأول', 'النجمة الذهبية', 'الزعيم'] },
];
const HIJAZ = [0, 1, 4, 5, 7, 8, 10], MINOR = [0, 2, 3, 5, 7, 8, 10], MAJOR = [0, 2, 4, 5, 7, 9, 11], KURD = [0, 1, 3, 5, 7, 8, 10];
const CFG = {
  khaleeji: { bpm: [98, 88, 108], root: [50, 48, 52], scale: [HIJAZ, KURD, HIJAZ], prog: [[0, 0, 6, 0], [0, 5, 6, 0], [0, 3, 6, 0]] },
  hamas: { bpm: [128, 136, 120], root: [45, 47, 43], scale: [HIJAZ, MINOR, HIJAZ], prog: [[0, 0, 5, 6], [0, 5, 2, 6], [0, 0, 1, 0]] },
  electro: { bpm: [116, 122, 128], root: [45, 41, 43], scale: [MINOR, MINOR, MINOR], prog: [[0, 5, 2, 6], [0, 2, 5, 6], [0, 6, 5, 6]] },
  rock: { bpm: [132, 144, 150], root: [40, 42, 38], scale: [MINOR, MINOR, MINOR], prog: [[0, 0, 5, 6], [0, 2, 6, 5], [0, 5, 6, 0]] },
  chill: { bpm: [80, 76, 84], root: [48, 45, 50], scale: [MAJOR, MINOR, MAJOR], prog: [[0, 5, 3, 4], [0, 3, 5, 6], [3, 4, 2, 5]] },
  arcade: { bpm: [140, 150, 160], root: [48, 50, 45], scale: [MAJOR, MAJOR, MINOR], prog: [[0, 4, 5, 3], [0, 3, 4, 0], [0, 5, 6, 4]] },
};
// الطول الموسيقي الدقيق (16 مقياساً) — يُستخدم لوصل المقطع بنفسه بلا فجوة
export const length = (st, v) => 64 * 60 / CFG[st].bpm[v];
const cache = {};
export async function track(st, v) {
  const key = st + v; if (cache[key]) return cache[key];
  const c = CFG[st], bpm = c.bpm[v], root = c.root[v], sc = c.scale[v], prog = c.prog[v], R = rng(st.length * 131 + st.charCodeAt(0) * 7 + v * 977), B = 60 / bpm, bars = 16, dur = bars * 4 * B, SR = 44100, tail = 1.6;
  const X = new (window.OfflineAudioContext || window.webkitOfflineAudioContext)(2, Math.ceil((dur + tail) * SR), SR);
  const out = X.createDynamicsCompressor(); out.threshold.value = -14; out.ratio.value = 4; out.connect(X.destination);
  const dl = X.createDelay(1); dl.delayTime.value = B * .75; const fb = X.createGain(); fb.gain.value = .3; const wet = X.createGain(); wet.gain.value = .28; dl.connect(fb); fb.connect(dl); dl.connect(wet); wet.connect(out);
  const nb = X.createBuffer(1, SR, SR), nd = nb.getChannelData(0); for (let i = 0; i < SR; i++) nd[i] = R() * 2 - 1;
  const hz = m => 440 * Math.pow(2, (m - 69) / 12), deg = (d, o = 0) => root + sc[((d % 7) + 7) % 7] + 12 * (Math.floor(d / 7) + o);
  const env = (t, a, d, g, dest = out) => { const q = X.createGain(); q.gain.setValueAtTime(.0001, t); q.gain.linearRampToValueAtTime(g, t + a); q.gain.exponentialRampToValueAtTime(.0006, t + a + d); q.connect(dest); return q; };
  const osc = (ty, f, t, d, to, det = 0) => { const o = X.createOscillator(); o.type = ty; o.frequency.setValueAtTime(f, t); o.detune.value = det; o.connect(to); o.start(t); o.stop(t + d); return o; };
  const nz = (t, d, g, ft, fq, q = .7, dest = out) => { const s = X.createBufferSource(); s.buffer = nb; const f = X.createBiquadFilter(); f.type = ft; f.frequency.value = fq; f.Q.value = q; s.connect(f); f.connect(env(t, .001, d, g, dest)); s.start(t, R() * .5, d + .05); };
  const lp = (f0, f1, t, d, dest, q = 1) => { const f = X.createBiquadFilter(); f.type = 'lowpass'; f.Q.value = q; f.frequency.setValueAtTime(f0, t); f.frequency.exponentialRampToValueAtTime(f1, t + d); f.connect(dest); return f; };
  const K = {
    kick(t, g = .9) { const o = osc('sine', 150, t, .32, env(t, .002, .28, g)); o.frequency.exponentialRampToValueAtTime(44, t + .1); },
    snare(t, g = .5) { nz(t, .16, g, 'highpass', 1400); osc('triangle', 190, t, .12, env(t, .001, .1, g * .6)); },
    hat(t, g = .16, d = .04) { nz(t, d, g, 'highpass', 7500); },
    clap(t, g = .4) { for (const o of [0, .012, .026]) nz(t + o, o > .02 ? .13 : .02, g, 'bandpass', 1500, 1.2); },
    dum(t, g = .8) { const o = osc('sine', 130, t, .4, env(t, .003, .34, g)); o.frequency.exponentialRampToValueAtTime(72, t + .12); nz(t, .03, g * .25, 'lowpass', 700); },
    tak(t, g = .4) { nz(t, .07, g, 'bandpass', 2600, 2); osc('triangle', 420, t, .06, env(t, .001, .05, g * .5)); },
    ka(t, g = .2) { nz(t, .04, g, 'bandpass', 3800, 2.5); },
    bass(t, m, d, g = .42) { const e = env(t, .006, d, g), f = lp(900, 180, t, d, e, 3); osc('sawtooth', hz(m), t, d + .05, f); osc('sine', hz(m), t, d + .05, e); },
    oud(t, m, g = .34, d = .5) { const e = env(t, .003, d, g), f = lp(3400, 500, t, d * .6, e, 1.5); f.Q.value = 2; osc('sawtooth', hz(m), t, d + .05, f, -4); osc('sawtooth', hz(m), t, d + .05, f, 5); e.connect(dl); },
    lead(t, m, d, g = .2) { const e = env(t, .02, d, g), f = lp(3200, 1200, t, d, e, 2); const a = osc('sawtooth', hz(m), t, d + .1, f, -7), b = osc('square', hz(m), t, d + .1, f, 7); e.connect(dl); },
    flute(t, m, d, g = .2) { const e = env(t, .05, d, g); const o = osc('sine', hz(m), t, d + .1, e), p = X.createGain(); p.gain.value = .25; p.connect(e); osc('triangle', hz(m) * 2, t, d + .1, p); const l = X.createOscillator(), lg = X.createGain(); l.frequency.value = 5.2; lg.gain.value = hz(m) * .008; l.connect(lg); lg.connect(o.frequency); l.start(t); l.stop(t + d + .1); e.connect(dl); },
    pad(t, ms, d, g = .07) { for (const m of ms) { const q = X.createGain(); q.gain.setValueAtTime(.0001, t); q.gain.linearRampToValueAtTime(g, t + .25); q.gain.setValueAtTime(g, t + d - .2); q.gain.linearRampToValueAtTime(.0001, t + d + .25); const f = X.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = 1300; f.connect(q); q.connect(out); osc('sawtooth', hz(m), t, d + .3, f, -8); osc('sawtooth', hz(m), t, d + .3, f, 8); } },
    keys(t, ms, d, g = .13) { for (const m of ms) { const e = env(t, .008, d, g); osc('sine', hz(m), t, d, e); const p = X.createGain(); p.gain.value = .22; p.connect(e); osc('sine', hz(m) * 4, t, d * .3, p); } },
    gtr(t, m, d, g = .16) { const s = X.createWaveShaper(), cv = new Float32Array(257); for (let i = 0; i < 257; i++) cv[i] = Math.tanh((i / 128 - 1) * 9); s.curve = cv; const f = X.createBiquadFilter(); f.type = 'lowpass'; f.frequency.value = 2800; const pre = X.createGain(); pre.gain.value = .4; pre.connect(s); s.connect(f); f.connect(env(t, .004, d, g)); for (const k of [0, 7, 12]) osc('sawtooth', hz(m + k), t, d, pre, k); },
    sq(t, m, d, g = .12) { osc('square', hz(m), t, d, env(t, .002, d, g)); },
  };
  // لحن بتكرار مفهوم: أ أ ب أ
  const motif = (n, lo, hi, dens) => { const o = []; let p = Math.floor((lo + hi) / 2); for (let i = 0; i < n; i++) { if (R() < dens || i === 0) { p += [-2, -1, -1, 1, 1, 2, 0][Math.floor(R() * 7)]; p = Math.max(lo, Math.min(hi, p)); o.push([i, p]); } } if (o.length) o[o.length - 1][1] = lo < 1 ? 0 : 7; return o; };
  const dens = { khaleeji: .62, hamas: .5, electro: .45, rock: .4, chill: .32, arcade: .72 }[st], A = motif(16, 0, 9, dens), C = motif(16, 3, 11, dens), S = B / 4;
  for (let b = 0; b < bars; b++) {
    const t = b * 4 * B, sec = Math.floor(b / 4), ch = prog[b % 4], tri = [deg(ch, 1), deg(ch + 2, 1), deg(ch + 4, 1)], full = b >= 2, mel = (b % 8 < 2 || b % 8 >= 6 || sec % 2 === 0) ? A : C, fill = b % 4 === 3;
    const next = mel.map((n, i) => [t + n[0] * S, n[1], ((mel[i + 1] ? mel[i + 1][0] : 16) - n[0]) * S]);
    if (st === 'khaleeji') { [0, 6, 8, 14].forEach((s, i) => K.dum(t + s * S, i % 2 ? .55 : .85));[3, 4, 10, 11, 12].forEach(s => K.tak(t + s * S, s === 12 || s === 4 ? .42 : .24)); for (let s = 0; s < 16; s++) K.ka(t + s * S, s % 2 ? .07 : .12); if (full) { K.clap(t + 4 * S, .28); K.clap(t + 12 * S, .28); if (b % 2) K.clap(t + 14 * S, .2); } K.bass(t, deg(ch, -1), B * 1.2, .34); K.bass(t + 6 * S, deg(ch, -1), B * .8, .28); K.bass(t + 12 * S, deg(ch + 4, -2), B * .8, .28); next.forEach(([q, n, d]) => { K.oud(q, deg(n, 1), .3, Math.max(.28, d)); if (d > S * 2.5) { K.oud(q + S, deg(n, 1), .13, .2); K.oud(q + 2 * S, deg(n, 1), .16, .2); } }); if (sec % 2) next.filter((_, i) => i % 2 === 0).forEach(([q, n, d]) => K.flute(q, deg(n, 2), Math.max(.4, d), .1)); K.pad(t, tri.slice(0, 2), 4 * B, .03); }
    if (st === 'hamas') { [0, 4, 8, 12].forEach(s => K.kick(t + s * S, .8));[0, 3, 6, 8, 11, 14].forEach(s => K.dum(t + s * S, .5));[4, 12].forEach(s => { K.snare(t + s * S, .4); K.clap(t + s * S, .3); }); for (let s = 2; s < 16; s += 4) K.hat(t + s * S, .16, .08); if (fill) for (let s = 8; s < 16; s++) K.tak(t + s * S, .2 + s * .015); for (let s = 0; s < 16; s += 2) K.bass(t + s * S, deg(ch, -1) + (s % 8 === 6 ? 12 : 0), S * 1.8, .3); if (full) next.forEach(([q, n, d]) => { K.lead(q, deg(n, 1), Math.max(.2, d * .9), .14); K.lead(q, deg(n, 2), Math.max(.2, d * .9), .06); }); K.pad(t, tri, 4 * B, .04); }
    if (st === 'electro') { [0, 4, 8, 12].forEach(s => K.kick(t + s * S, .85));[4, 12].forEach(s => K.clap(t + s * S, .34)); for (let s = 0; s < 16; s++) K.hat(t + s * S, s % 4 === 2 ? .2 : .07, s % 4 === 2 ? .09 : .03); for (let s = 0; s < 16; s += 2) K.bass(t + s * S, deg(ch, -1) + (s % 4 ? 12 : 0), S * 1.7, .32); for (let s = 0; s < 16; s++) K.sq(t + s * S, tri[[0, 1, 2, 1][s % 4]] + (s % 8 > 5 ? 12 : 0), S * .9, .035); if (full && sec !== 2) next.forEach(([q, n, d]) => K.lead(q, deg(n, 1), Math.max(.25, d), .12)); K.pad(t, tri, 4 * B, .05); }
    if (st === 'rock') { [0, 6, 8, 10].forEach(s => K.kick(t + s * S, .85));[4, 12].forEach(s => K.snare(t + s * S, .6)); for (let s = 0; s < 16; s += 2) K.hat(t + s * S, .17, .05); if (b % 4 === 0) nz(t, .9, .22, 'highpass', 5000); if (fill) for (let s = 12; s < 16; s++) K.snare(t + s * S, .4); for (let s = 0; s < 16; s += 2) { K.gtr(t + s * S, deg(ch, 0), S * (s % 8 === 0 ? 3 : 1.5), s % 4 ? .1 : .15); K.bass(t + s * S, deg(ch, -1), S * 1.7, .3); } if (full && sec % 2) next.forEach(([q, n, d]) => K.lead(q, deg(n, 2), Math.max(.25, d), .12)); }
    if (st === 'chill') { [0, 7, 10].forEach((s, i) => K.kick(t + s * S, i ? .4 : .6));[4, 12].forEach(s => K.snare(t + s * S + .012, .24)); for (let s = 0; s < 16; s += 2) K.hat(t + s * S + (s % 4 ? .02 : 0), .08, .04); K.keys(t, [...tri, deg(ch + 6, 1)], B * 3.4, .1); K.keys(t + 10 * S, tri, B * 1.2, .06); K.bass(t, deg(ch, -1), B * 2, .34); K.bass(t + 10 * S, deg(ch, -1), B, .24); if (full) next.forEach(([q, n, d]) => K.flute(q, deg(n, 2), Math.max(.5, d), .12)); }
    if (st === 'arcade') { [0, 8, 10].forEach(s => K.kick(t + s * S, .7));[4, 12].forEach(s => K.snare(t + s * S, .34)); for (let s = 0; s < 16; s += 2) K.hat(t + s * S, .12, .025); for (let s = 0; s < 16; s += 2) K.sq(t + s * S, deg(ch, -1) + (s % 4 ? 12 : 0), S * 1.5, .11); for (let s = 0; s < 16; s++) K.sq(t + s * S, tri[s % 3] + 12, S * .7, .03); next.forEach(([q, n, d]) => K.sq(q, deg(n, 1) + 12, Math.max(.1, d * .85), .1)); }
  }
  const buf = await X.startRendering(), L = Math.floor(dur * SR), res = X.createBuffer(2, L, SR);
  let pk = 0; for (let c2 = 0; c2 < 2; c2++) { const s = buf.getChannelData(c2), d = res.getChannelData(c2); for (let i = 0; i < L; i++) d[i] = s[i]; for (let i = 0; i < buf.length - L; i++) d[i] += s[L + i]; for (let i = 0; i < L; i += 3) pk = Math.max(pk, Math.abs(d[i])); }
  for (let c2 = 0; c2 < 2; c2++) { const d = res.getChannelData(c2), g = .85 / (pk || 1); for (let i = 0; i < L; i++) d[i] *= g; }
  const ks = Object.keys(cache); if (ks.length > 3) delete cache[ks[0]]; // ذاكرة محدودة
  return cache[key] = res;
}
