'use strict';
/* مرشد الفحص: خطوات قبل وبعد، لمن لا يعرف. التطبيق يتأكد بنفسه من حالة السيارة قبل البدء. */
const GI = {
  park: '<path d="M18 74h84M28 74V60l10-20h44l10 20v14M38 60h44"/><circle cx="40" cy="76" r="8"/><circle cx="80" cy="76" r="8"/><path class="hl" d="M54 30V8h9a7 7 0 010 14h-9"/>',
  off: '<circle cx="60" cy="46" r="34"/><path class="hl" d="M60 24v22M46 32a19 19 0 1028 0"/>',
  plug: '<path d="M22 30h76l-8 32H30z"/><path class="hl" d="M38 41h.1M49 41h.1M60 41h.1M71 41h.1M82 41h.1M43 51h.1M54 51h.1M66 51h.1M77 51h.1"/><path d="M60 88V72M52 79l8-8 8 8"/>',
  on: '<rect x="14" y="20" width="92" height="50" rx="12"/><path class="hl" d="M30 52h12l3-9 6 14 4-5h6"/><circle class="hl" cx="82" cy="46" r="10"/><path d="M82 41v6M82 51h.1"/>',
  link: '<rect x="40" y="8" width="40" height="78" rx="8"/><path class="hl" d="M50 38l20 20-10 9V29l10 9-20 20"/>',
  run: '<path d="M30 40h12l8-10h22v10h12l8 9v20H42l-12-9z"/><path class="hl" d="M61 40l-9 13h12l-6 11M8 78c6-6 10 6 16 0s10 6 16 0"/>',
  unplug: '<path d="M22 14h76l-8 30H30z"/><path class="hl" d="M60 54v28M52 74l8 8 8-8"/>',
  check: '<circle cx="60" cy="46" r="36"/><path class="hl" d="M43 47l12 12 23-25"/>'
};
const RUNSEC = ['ign', 'inj', 'air', 'o2', 'cool', 'cam', 'trans', 'batt', 'ac'];
const Guide = {
  g: null,
  /** هل يحتاج هذا الفحص المحرك شغالاً؟ */
  needRun: (lv, part) => lv === 'full' || (lv === 'part' && RUNSEC.includes(part)),
  before(lv, part) {
    const run = Guide.needRun(lv, part), on = C.st === 'on', L = [];
    if (!on) L.push({ i: 'park', t: 'وقّف السيارة', p: ['مكان مستوٍ وآمن.', 'القير على وقوف، واسحب فرامل الوقوف.'], w: 'لا تفحص والسيارة تمشي.' },
      { i: 'off', t: 'طفّ كل شيء', p: ['طفّ المحرك والمكيف والأنوار والمسجل.'], w: 'لا تركّب القطعة والمحرك شغال.' },
      { i: 'plug', obd: 1, t: 'ركّب القطعة', p: ['دوّر على الفتحة تحت الطبلون جهة السائق، فوق الدعسات.', 'ادفع القطعة بشويش لين تدخل للآخر. تدخل من جهة وحدة فقط.'], w: 'إذا ما دخلت، اقلبها. لا تضغط بقوة.' });
    if (!on) L.push({ i: 'on', t: 'افتح السويتش بدون تشغيل', p: ['سيارة بزر: اضغط الزر مرة أو مرتين بدون ما تدوس الفرامل، لين تولع لمبات الطبلون.', 'سيارة بمفتاح: لفّه لين تولع اللمبات، وقف قبل التشغيل.'], w: 'لا تشغّل المحرك الحين.' }, { i: 'link', link: 1, t: 'اشبك التطبيق بالقطعة', p: ['اضغط «اشبك» واختر القطعة من القائمة.'], w: 'لا تربطها من إعدادات البلوتوث في الآيفون.' });
    if (run) L.push({ i: 'run', t: 'شغّل المحرك', p: ['شغّل السيارة وخلها دقيقتين على وقوف، والمكيف مطفي.', 'هذا الفحص يحتاج المحرك شغالاً حتى تطلع القراءات الصحيحة.'], w: 'لازم مكان مفتوح. دخان العادم في كراج مسكّر خطر على الحياة.' });
    L.push({ i: 'check', live: 1, t: 'نتأكد قبل ما نبدأ', p: [] });
    return Guide.show({ L, run, lv, part, title: scanName({ level: lv, part }) });
  },
  show(o) { if (Guide.g) Guide.end(false); return new Promise(ok => { Guide.g = { n: 0, ok, ...o }; let e = $('#guide'); if (!e) { e = document.createElement('div'); e.id = 'guide'; document.body.append(e); } Guide.draw(); }); },
  /** انفصلنا في صفحة التأكد: نرجع لخطوة الشبك إذا موجودة */
  toLink() { const g = Guide.g, i = g ? g.L.findIndex(x => x.link) : -1; if (i < 0) return false; g.n = i; Guide.draw(); return true; },
  end(v) { const g = Guide.g; if (!g) return; g.dead = true; Guide.g = null; const e = $('#guide'); if (e) e.remove(); const done = () => { g.ok(v); }; g.poll ? g.poll.then(done) : done(); },
  go(d) { const g = Guide.g; if (!g) return; g.n = Math.max(0, g.n + d); while (g.L[g.n] && g.L[g.n].link && C.st === 'on') g.n += d < 0 ? -1 : 1; if (g.n >= g.L.length) return Guide.end(true); Guide.draw(); },
  /** يناديها رسم الشاشة عند تغير الاتصال */
  refresh() { const g = Guide.g; if (!g) return; const x = g.L[g.n]; if (x.link && C.st === 'on') return Guide.go(1); if (x.live && ['off', 'half'].includes(C.st) && Guide.toLink()) return; if (x.link || (x.live && g.st !== C.st + C.msg)) Guide.draw(); },
  draw() {
    const g = Guide.g, x = g.L[g.n], e = $('#guide'), last = g.n === g.L.length - 1;
    e.innerHTML = `<div class="gh"><button class="ib" onclick="Guide.end(false)" aria-label="إغلاق">${ic('x')}</button><span class="grow"><b class="k">${esc(g.title)}</b><br><span class="sm mute">خطوة ${num(g.n + 1)} من ${num(g.L.length)}</span></span></div><div class="gp">${g.L.map((_, i) => `<i class="${i <= g.n ? 'on' : ''}"></i>`).join('')}</div>
    <div class="gb"><svg class="gi" viewBox="0 0 120 92" aria-hidden="true">${GI[x.i]}</svg><h1>${esc(x.t)}</h1>${x.p.map(p => `<p>${esc(p)}</p>`).join('')}${x.obd ? '<div id="gobd"></div>' : ''}${x.live ? '<div class="card" id="glive"><p class="pad">نقرأ حالة السيارة…</p></div>' : ''}${x.w ? `<div class="note w">${esc(x.w)}</div>` : ''}${x.link && C.msg ? `<div class="note">${esc(C.msg)}</div>` : ''}</div>
    <div class="gf">${x.ask ? `<button class="btn" onclick="Guide.after2(true)">نعم، كل شيء طبيعي</button><button class="btn alt" onclick="Guide.after2(false)">لا، فيه مشكلة</button>` : x.link ? `<button class="btn" ${C.st === 'go' ? 'disabled' : ''} onclick="${C.st === 'half' ? 'A.retry()' : 'A.link()'}">${C.st === 'go' ? 'لحظة' : C.st === 'half' ? 'السويتش مفتوح، جرّب مرة ثانية' : 'اشبك'}</button>` : `<button class="btn" id="gok" ${x.live ? 'disabled' : ''} onclick="Guide.go(1)">${x.live ? 'ابدأ الفحص' : x.done || (last ? 'تم' : 'سويتها، التالي')}</button>`}${g.n && !x.ask ? '<button class="btn alt" onclick="Guide.go(-1)">السابق</button>' : ''}</div>`;
    g.st = C.st + C.msg; e.scrollTop = 0; if (x.obd) setTimeout(Guide.obd, 40); if (x.live) { if (g.poll) g.redo = 1; else g.poll = Guide.poll(g).catch(er => { log('guide: ' + (er.stack || er)); Guide.fail('صار خلل في التطبيق.'); }).then(() => { g.poll = null; if (g.redo && !g.dead) { g.redo = 0; Guide.draw(); } }); }
    if (x.enter && !x.did) { x.did = 1; x.enter(); }
  },
  obd() { const e = $('#gobd'), c = curCar(); if (!e || !c) return; try { const u = LOC.image(c, { id: 'obd' }, null); if (u) e.innerHTML = `<img alt="مكان فتحة الفحص" src="${u}"><p class="sm mute">مكان تقريبي. ممكن يكون عليها غطاء صغير.</p>`; } catch (x) { log('obd img: ' + x.message); } },
  /** يتأكد حياً. أي تعثر يظهر للمستخدم مع حل، ولا تبقى الصفحة معلقة */
  async poll(g) {
    const e = C.elm; let j = null; const here = () => !g.dead && Guide.g === g && g.L[g.n].live && !(j && j.stop) && C.elm === e;
    if (C.st === 'go') return Guide.live([['نعيد الاتصال', 2, C.msg]], false);
    if (C.st !== 'on') return Guide.fail(C.msg || 'الاتصال مفصول.');
    if (C.demo) C.io.rpm = g.run ? 760 : 0;
    j = await Job.take('guide'); if (!j) return Guide.fail(BUSY); if (!here()) return Job.free(j);
    e.stop = false; e.ms = 3000; e.lim = 2; e.lost = 0; let err = null, n = 0; log('guide start');
    try {
      const s = new Scan(e, {}), deep = g.lv === 'deep' || g.lv === 'max', wait = 'نقرأها الحين';
      while (here() && C.st === 'on') {
        const v = await e.volts(), first = !n++; if (!here()) break;
        if (first) Guide.live([['القطعة ترد', 1, ''], ['البطارية', v ? 1 : 2, v ? `${v} فولت` : 'ما انقرأت'], ['المحرك والسرعة', 2, wait]], false);
        const rp = await s.val(12), sp = await s.val(13), is = rp > 300, low = v && v < (deep ? 11.9 : 11.5) && !is;
        if (first) log(`guide ok v=${v} rpm=${rp} speed=${sp}`); if (!here()) break; const no = rp === null && sp === null;
        const R = [['السيارة واقفة', sp > 0 ? 0 : sp === null ? 2 : 1, sp > 0 ? 'السيارة تمشي. وقّف أول' : sp === null ? 'ما انقرأت السرعة، تأكد بنفسك' : ''], ['البطارية', v ? (low ? 0 : 1) : 2, v ? `${v} فولت${low ? '. اشحنها أول' : ''}` : 'ما انقرأت'], no ? ['كمبيوتر المحرك', deep ? 0 : 2, 'ما رد. تأكد أن السويتش مفتوح ولمبات الطبلون شغالة'] : [g.run ? 'المحرك شغال' : 'المحرك مطفي', is === g.run && rp !== null ? 1 : deep && is ? 0 : 2, deep && is ? 'طفّ المحرك وخل السويتش مفتوحاً' : rp === null ? 'اللفات ما انقرأت' : is === g.run ? '' : g.run ? 'شغّل المحرك لقراءات أدق' : 'الأفضل تطفي المحرك وتفتح السويتش']];
        Guide.live(R, R.every(x => x[1])); for (let i = 0; i < 12 && here(); i++) await new Promise(k => setTimeout(k, 100));
      }
    } catch (x) { err = x; } finally { e.ms = e.lim = 0; Job.free(j); }
    if (!err || !here()) return; log('guide: ' + (err.stack || err.message) + ' | ' + e.raw.slice(-8).map(hideVin).join(' || '));
    if (!g.re && C.dev && !C.demo && C.st === 'on') { g.re = 1; return setTimeout(Guide.again, 0); }
    Guide.fail(C.st === 'on' ? 'القطعة شابكة مع الآيفون، بس ما ترد على الأوامر.' : C.msg || MSG.gone);
  },
  again() { const g = Guide.g, d = C.dev || S.last; if (!g || C.st === 'go' || ['scan', 'clear'].includes(C.busy)) return; if (!d) return A.link(); log('guide reconnect'); connect(d); },
  fail(t) {
    const e = $('#glive'), b = $('#gok'); if (!e) return; if (b) b.disabled = true;
    e.innerHTML = `<div class="pad"><h3>ما قدرنا نقرأ</h3><p>${esc(t)}</p><p>1. تأكد أن السويتش مفتوح ولمبات الطبلون شغالة.</p><p>2. اسحب القطعة، وانتظر 10 ثواني، وركبها للآخر.</p><p>3. اضغط «أعد الاتصال».</p><button class="btn" onclick="Guide.again()">أعد الاتصال</button><button class="btn alt" style="margin-top:10px" onclick="A.copyLog()">انسخ سجل التشخيص</button></div>`;
  },
  live(R, ok) { const e = $('#glive'), b = $('#gok'); if (!e) return; e.innerHTML = R.map(x => `<div class="kv"><span>${esc(x[0])}${x[2] ? `<br><span class="sm mute">${esc(x[2])}</span>` : ''}</span><span class="tag ${['s3', 'ok', 's2'][x[1]]}">${['لازم تتعدل', 'تمام', 'انتبه'][x[1]]}</span></div>`).join(''); if (b) b.disabled = !ok; },
  /** بعد الفحص */
  done(r) { sheet(`${shBar('اكتمل الفحص')}<p style="margin:0 4px 16px">النتيجة محفوظة. لا تسحب القطعة قبل ما تتبع خطوات الفصل، ولا تتركها مركبة في السيارة.</p><button class="btn" onclick="A.close()">شوف النتيجة</button><button class="btn alt" style="margin-top:10px" onclick="A.close();Guide.after('${r.id}')">خلصت، ورني خطوات الفصل</button>`); },
  async after(id) {
    const L = [{ i: 'link', t: 'نفصل الاتصال', p: ['التطبيق ينهي الاتصال مع السيارة بشكل نظيف قبل ما تسحب القطعة.'], done: 'التالي', enter: () => A.off() }, { i: 'off', t: 'طفّ السويتش', p: ['طفّ المحرك والسويتش، وانتظر 10 ثواني.'], w: 'لا تسحب القطعة والسويتش مفتوح.' }, { i: 'unplug', t: 'اسحب القطعة', p: ['اسحبها مستقيمة بشويش، ورجّع الغطاء إذا موجود.'], w: 'لا تتركها مركبة. ممكن تسحب البطارية.' }, { i: 'run', ask: 1, t: 'شغّل السيارة وتأكد', p: ['شغّل المحرك وانتظر دقيقة. لمبات الطبلون تولع لحظة وتطفي.', 'السيارة اشتغلت طبيعي، وما طلعت لمبة ما كانت موجودة قبل الفحص؟'] }];
    Guide.id = id; await Guide.show({ L, title: 'بعد الفحص' });
  },
  after2(ok) {
    const r = S.scans.find(x => x.id === Guide.id); if (r) { r.after = ok ? 'ok' : 'bad'; save(); Cloud.queue(r); } Guide.end(true); if (ok) return toast('تمام. السيارة جاهزة.');
    sheet(`${shBar('خلنا نرجعها طبيعي')}<div class="card pad"><p>1. طفّ السيارة، وتأكد أن القطعة مفصولة.</p><p>2. انتظر 5 دقائق والأبواب مسكرة، حتى تنام الكمبيوترات.</p><p>3. شغّلها مرة ثانية.</p></div><div class="note w"><b>إذا ما اشتغلت:</b> لا تعيد الفحص ولا تركّب القطعة. اتصل بميكانيكي أو ونش.<br><b>إذا لمبة الزيت أو الحرارة أو الفرامل حمراء:</b> لا تمشي بالسيارة.<br><b>إذا اشتغلت وبقت لمبة صفراء:</b> صوّرها، وراجع الميكانيكي قريب.</div><p class="sm mute" style="margin:0 4px 14px">سجلنا أن المشكلة ظهرت بعد الفحص، وتطلع مع نتيجته.</p><button class="btn" onclick="A.close();draw()">فهمت</button>`);
  }
};
