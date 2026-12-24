'use strict';
/* التقرير: عربي للمستخدم، وبجنبه الاسم الإنجليزي للميكانيكي */
const VER = { ok: ['ما طلع عطل', 'حسب القراءات المتاحة في هذا الفحص.'], warn: ['فيه أشياء لازم تنفحص', 'السيارة تمشي، بس لا تأجل الفحص.'], bad: ['فيه عطل مهم', 'صلّحه قبل المشاوير الطويلة.'] };
const sorted = r => (r.find || []);
const R = {
  build(r, pics = []) {
    const c = r.car, F = sorted(r), sv = { 3: 'مهم', 2: 'يحتاج فحص', 1: 'للعلم' }, tb = (h, rows) => rows.length ? `<table><thead><tr>${h.map(x => `<th>${x}</th>`).join('')}</tr></thead><tbody>${rows.map(x => `<tr>${x.map(y => `<td>${y}</td>`).join('')}</tr>`).join('')}</tbody></table>` : '', nm = x => esc(x.ar || x.en) + (x.ar && x.en ? '<br>' + en(x.en) : '');
    return `<div class="ph"><div><h1>تقرير فحص السيارة</h1><div>${esc(carName(c))}${r.demo ? ' (بيانات تجريبية)' : ''}</div></div><div>${when(r.at)}<br>${esc(scanName(r))}${r.vin ? `<br>${num(r.vin)}` : ''}</div></div>
    <div class="vd ${r.score}">${VER[r.score][0]}. ${F.length ? `عدد الملاحظات: ${num(F.length)}` : VER.ok[1]}</div>
    ${F.length ? `<h2>المشاكل والحلول</h2>${F.map((f, i) => `<div class="fd s${f.sev}"><b>${esc(f.ar)}</b> ${f.code ? `<span class="code">${f.code}</span>` : ''} <span class="mute">${sv[f.sev]}${f.st ? '، ' + f.st.map(s => STAT[s][0]).join('، ') : ''}</span><br>${en(f.en)}${f.ecus && f.ecus.length ? `<p><b>سجّله كمبيوتر:</b> ${esc(f.ecus.join('، '))}</p>` : ''}${f.why ? `<p><b>المشكلة:</b> ${esc(f.why)}</p>` : ''}${f.fix ? `<p><b>الحل:</b> ${esc(f.fix)}</p>` : ''}${f.part ? `<p><b>القطع:</b> ${en(f.part)}</p>` : ''}${pics[i] ? `<img class="pic" src="${pics[i].u}"><p><b>المكان:</b> ${esc(partName(pics[i].q))}${pics[i].w.text ? '، ' + esc(pics[i].w.text) : ''} <span class="mute">(${pics[i].w.sure ? 'من مصدر: ' + pics[i].w.src.map(s => esc(s[0])).join('، ') : 'مكان تقريبي'})</span></p>` : ''}</div>`).join('')}` : ''}
    ${r.cyl && Object.keys(r.cyl).length ? `<h2>عداد التقطيع لكل سلندر</h2>${tb(['السلندر', 'آخر رحلة', 'متوسط آخر 10 رحلات'], Object.entries(r.cyl).map(([k, v]) => [num(k), num(v.last ?? '—'), num(v.avg ?? '—')]))}` : ''}
    ${r.ecus.length ? `<h2>كمبيوترات السيارة</h2>${tb(['الكمبيوتر', 'الأعطال', 'معلومات البرنامج'], r.ecus.map(u => [esc(u.n) + '<br>' + en(u.en), u.read ? (u.codes ? num(u.codes) : 'سليم') : esc(u.why || 'لم تُقرأ'), u.info.map(i => `${esc(i[0])}: ${num(i[1])}`).join('<br>')]))}` : ''}
    ${r.mon ? `<h2>فحوصات السيارة الذاتية</h2><p>${r.mon.list.map(m => `${esc(m.ar)}: ${m.done ? 'مكتمل' : 'غير مكتمل'}`).join('، ')}.</p>` : ''}
    ${r.live.length ? `<h2>القراءات</h2>${tb(['القراءة', 'القيمة'], r.live.map(x => [nm(x), val(x)]))}` : ''}
    ${r.tests.length ? `<h2>فحوصات المصنع الداخلية</h2>${tb(['الفحص', 'النتيجة', 'المسموح', 'الحكم'], r.tests.map(t => [nm(t), val(t), `${num(t.lo)} إلى ${num(t.hi)}`, t.ok ? 'ناجح' : 'راسب']))}` : ''}
    ${r.mfr.length ? `<h2>قراءات المصنع</h2>${tb(['القراءة', 'القيمة'], r.mfr.slice(0, 400).map(x => [nm(x), val(x)]))}` : ''}
    ${r.notes.length ? `<h2>ملاحظات الفحص</h2><p>${r.notes.map(esc).join('<br>')}</p>` : ''}
    <div class="ft">أُعد بتطبيق كاشف. القطعة: ${en(r.stn || r.adapter)}. البطارية: ${num(r.volts || '—')} فولت. القراءات تدل على مكان المشكلة، والتأكيد بفحص القطعة نفسها قبل تبديلها.</div>`;
  },
  text(r) { return `تقرير فحص: ${carName(r.car)}\n${when(r.at)}، ${scanName(r)}\n${VER[r.score][0]}\n\n` + sorted(r).map((f, i) => `${i + 1}. ${f.ar}${f.code ? ` (${f.code})` : ''}\n${f.en}\n${f.why ? 'المشكلة: ' + f.why + '\n' : ''}${f.fix ? 'الحل: ' + f.fix + '\n' : ''}`).join('\n'); },
  async pdf(r) { toast('نجهز التقرير مع الصور.'); await new Promise(k => setTimeout(k, 60)); const pics = (r.find || []).slice(0, 14).map((f, i) => { const u = Loc.img(r, i), q = u && partOf(f); return u ? { u, q, w: Loc.where(r, q) } : null; }); $('#paper').innerHTML = R.build(r, pics); await Promise.all([...document.querySelectorAll('#paper img')].map(i => i.decode().catch(() => {}))); const name = `تقرير ${carName(r.car)} ${r.at.slice(0, 10)}`.replace(/[^\p{L}\p{N} -]/gu, ' '); await Promise.all(['400 14px Plex', '600 14px Plex', '600 14px Alex'].map(f => document.fonts.load(f, 'أبج 123'))).catch(() => {}); if (NATIVE) native('pdf', { name }); else window.print(); }
};
