'use strict';
/* التنقل والأوامر والقفل */
const go = (v, x) => { nav.push({ v, x, y: scrollY }); ui.round = null; try { history.pushState({ n: nav.length }, ''); } catch (e) {} render(); scrollTo(0, 0); };
function pop() { if (nav.length < 2) return; const o = nav.pop(); render(); scrollTo(0, o.y || 0); }
window.addEventListener('popstate', () => { if (sheetStack.length) { closeSheet(); try { history.pushState({ n: nav.length }, ''); } catch (e) {} } else pop(); });
const debt = id => S.debts.find(d => d.id === id), circle = id => S.circles.find(c => c.id === id);
const icsOf = ev => Core.ics(ev.map(e => ({ uid: `${e.type}-${e.id}-${e.row}`, date: e.date, text: eventText(e) })));
function finishDebt(id) { native('haptic'); const d = debt(id); change(() => { Core.finish(d, Core.uid(), now(), now(), ''); }, L(`${doneWord(d)}، انتقل إلى قسم المنتهي`, `${doneWord(d)}, moved to Finished`)); }
const far = () => Core.addMonths(now(), 240);
function sendICS(ev) { if (!ev.length) return toast(L('لا توجد مواعيد قادمة', 'No upcoming dates')); giveFile('liwalay-dates.ics', icsOf(ev), 'text/calendar'); }

const A = {
  tab(x) { nav.length = 0; nav.push({ v: x }); ui.q = ''; ui.round = null; render(); scrollTo(0, 0); },
  back() { if (history.state && history.state.n === nav.length) history.back(); else pop(); }, close() { closeSheet(); }, go(x) { go(x); },
  debt(x) { go('debt', x); }, circle(x) { go('circle', x); }, person(x) { go('person', x); },
  newDebt(x) { debtForm(null, { dir: x === 'in' ? 'in' : 'out' }); }, editDebt(x) { debtForm(debt(x)); }, newCircle() { circleForm(); }, editCircle(x) { circleForm(circle(x)); },
  newFor(k) { const p = Core.people(S, now()).find(q => q.key === k); debtForm(null, { dir: p.net < 0 ? 'out' : 'in', person: p.name, phone: p.phone }); },
  pay(x) { payForm(debt(x)); },
  settle(x) {
    const [ty, id, row] = x.split('|'), i = +row;
    if (ty === 'debt') { const r = Core.calc(debt(id), now()).rows; return addPay(id, r[i].left, now(), ''); }
    native('haptic');
    if (ty === 'payout') return change(() => { circle(id).got[i] = now(); }, L('سُجّل الاستلام', 'Payout recorded'));
    change(() => { const c = circle(id); c.turns.filter(t => t.me).forEach(t => { if (!(c.exempt && c.turns[i].id === t.id)) c.pays[i + ':' + t.id] = c.pays[i + ':' + t.id] || now(); }); }, L('سُجّل القسط', 'Payment recorded'));
  },
  delPay(x) { const [id, p] = x.split('|'); change(() => { const d = debt(id); d.pays = d.pays.filter(q => q.id !== p); Core.normRepeat(d, now()); }, L('حُذفت الدفعة', 'Payment deleted')); },
  finish(x) {
    const d = debt(x), c = Core.calc(d, now()), rest = c.rows.filter(r => r.left);
    if (rest.length < 2) return finishDebt(x);
    const h = openSheet(d.dir === 'in' ? L('ماذا استلمت؟', 'What did you receive?') : L('ماذا سددت؟', 'What did you pay?'), `<p>${L(`باقي ${money(c.left)} على ${parts(rest.length)}.`, `${money(c.left)} left over ${parts(rest.length)}.`)}</p>`, `<button type="button" class="btn q" id="one">${L('الدفعة القادمة فقط', 'Next payment only')}</button><button type="button" class="btn ${d.dir}" id="all">${L('المبلغ كامل', 'The full amount')}</button>`);
    h.querySelector('#one').onclick = () => { closeSheet(); addPay(x, rest[0].left, now(), ''); }; h.querySelector('#all').onclick = () => { closeSheet(); finishDebt(x); };
  },
  reopen(x) { change(() => { Core.reopen(debt(x)); }, L('رجع إلى القائمة', 'Moved back to the list')); },
  finDate(x) {
    const d = debt(x), cur0 = Core.doneDate(d), h = openSheet(d.dir === 'in' ? L('متى استلمته؟', 'When did you receive it?') : L('متى سددته؟', 'When did you pay it?'), field(L('التاريخ', 'Date'), `<input id="date" type="date" value="${cur0}">`), `<button type="button" class="btn" id="save">${L('احفظ التاريخ', 'Save date')}</button>`);
    h.querySelector('#save').onclick = () => { const v = h.querySelector('#date').value; if (!Core.validDate(v)) return fail(h, '#date', L('اختر التاريخ.', 'Choose a date.')); closeSheet(); change(() => { const o = debt(x), p = o.pays.find(q => q.fin) || o.pays.find(q => q.date === cur0); p.date = v; }, L('حُفظ التاريخ', 'Date saved')); };
  },
  topUp(x) { topUpForm(debt(x)); },
  delAdd(x) { const [id, a] = x.split('|'); change(() => { Core.dropAdd(debt(id), a); }, L('حُذف المبلغ من السجل', 'Amount removed')); },
  folder() { native('pickFolder'); },
  delDebt(x) { nav.pop(); change(() => { S.debts = S.debts.filter(d => d.id !== x); }, L('حُذف المبلغ', 'Record deleted')); },
  stopRepeat(x) { change(() => { Core.stopRepeat(debt(x), now()); }, L('توقف التكرار', 'Stopped repeating')); },
  delCircle(x) { nav.pop(); change(() => { S.circles = S.circles.filter(c => c.id !== x); }, L('حُذفت الجمعية', 'Circle deleted')); },
  filter(x) { const [d, f] = x.split('|'); ui.filter[d] = f; const s = document.querySelector('.chips.x').scrollLeft; render(); document.querySelector('.chips.x').scrollLeft = s; },
  round(x) { ui.round = +x; render(); if (scrollY > 500) scrollTo({ top: 0, behavior: 'smooth' }); },
  cpay(x) { const [id, k] = x.split('|'), c = circle(id); ui.round = +k.split(':')[0]; native('haptic'); change(() => { if (c.pays[k]) delete c.pays[k]; else c.pays[k] = now(); }); },
  cpayAll(x) { const [id, i] = x.split('|'); ui.round = +i; change(() => { const c = circle(id); Core.circleCalc(c, now()).rounds[+i].missing.forEach(t => { c.pays[i + ':' + t.id] = now(); }); }, L('سُجّل دفع الجميع', 'Everyone marked as paid')); },
  cgot(x) { const [id, i] = x.split('|'), c = circle(id); ui.round = +i; native('haptic'); change(() => { if (c.got[i]) delete c.got[i]; else c.got[i] = now(); }); },
  payLate(id) { change(() => { const c = circle(id); Core.circleCalc(c, now()).rounds.filter(r => r.days < 0).forEach(r => r.myMissing.forEach(t => { c.pays[r.i + ':' + t.id] = now(); })); }, L('سُجّلت الأقساط المتأخرة', 'Overdue payments recorded')); },
  remindWA(x) { const d = debt(x); messageForm(L('رسالة تذكير', 'Reminder'), d.person, d.phone, debtMessages(d)); },
  circleWA(x) { const [id, i, t] = x.split('|'), c = circle(id), m = c.turns.find(q => q.id === t), r = Core.circleCalc(c, now()).rounds[+i]; messageForm(L('رسالة تذكير', 'Reminder'), m.name, m.phone, [['', L(`السلام عليكم ${m.name}، عساك بخير.\nتذكير بقسط ${c.name}: ${moneyT(c.share)} للدور ${r.i + 1}، موعده ${date(r.due)}.\nشاكر لك.`, `Hi ${m.name}, a reminder of your ${c.name} payment: ${moneyT(c.share)} for turn ${r.i + 1}, due ${date(r.due)}. Thank you!`)]]); },
  shareCircle(x) { const [id, i] = x.split('|'), c = circle(id), r = Core.circleCalc(c, now()).rounds[+i], paid = r.payers.filter(t => !r.missing.includes(t)); messageForm(L('كشف الدور', 'Turn status'), '', '', [['', L(`${c.name} — الدور ${r.i + 1}\nالمستلم: ${r.who.name}\nالموعد: ${date(r.due)}\nالقسط: ${moneyT(c.share)}\n\nدفعوا (${paid.length}): ${paid.map(t => t.name).join('، ') || 'لا أحد بعد'}\nباقي (${r.missing.length}): ${r.missing.map(t => t.name).join('، ')}`, `${c.name} — turn ${r.i + 1}\nReceives: ${r.who.name}\nDue: ${date(r.due)}\nShare: ${moneyT(c.share)}\n\nPaid (${paid.length}): ${paid.map(t => t.name).join(', ') || 'nobody yet'}\nPending (${r.missing.length}): ${r.missing.map(t => t.name).join(', ')}`)]]); },
  statementWA(k) { const p = Core.people(S, now()).find(q => q.key === k), ln = d => { const c = Core.calc(d, now()); return c.left ? `- ${d.title || (d.plan.type === 'repeat' ? everyName(d.plan.every) : L('مبلغ', 'Amount'))}: ${moneyT(c.left)}${c.next ? L('، الموعد ', ', due ') + date(c.next.due) : ''}` : ''; }, i = p.debts.filter(d => d.dir === 'in').map(ln).filter(Boolean), o = p.debts.filter(d => d.dir === 'out').map(ln).filter(Boolean); messageForm(L('كشف حساب', 'Statement'), p.name, p.phone, [['', [L(`كشف الحساب بيننا — ${date(now())}`, `Our account — ${date(now())}`), i.length ? L('لي عندك:', 'You owe me:') + '\n' + i.join('\n') : '', o.length ? L('لك عندي:', 'I owe you:') + '\n' + o.join('\n') : '', (p.net >= 0 ? L('الصافي لي: ', 'Net to me: ') : L('الصافي لك: ', 'Net to you: ')) + moneyT(Math.abs(p.net))].filter(Boolean).join('\n\n')]]); },
  offset(k) {
    const p = Core.people(S, now()).find(q => q.key === k), m = Math.min(p.in, p.out);
    ask(L('مقاصة', 'Offset balances'), L(`يُخصم ${money(m)} من ما لك عند ${esc(p.name)} ومن ما له عندك، ويبقى الصافي فقط.`, `${money(m)} comes off both sides with ${esc(p.name)}, leaving only the net.`), L('خصم', 'Offset'), () => change(() => { ['in', 'out'].forEach(dir => { let b = m; p.debts.filter(d => d.dir === dir).forEach(o => { const d = debt(o.id), l = Math.min(b, Core.calc(d, now()).left); if (l) { d.pays.push({ id: Core.uid(), date: now(), amount: l, note: L('مقاصة', 'Offset') }); b -= l; Core.normRepeat(d, now()); } }); }); }, L('تمت المقاصة', 'Balances offset')), '');
  },
  pdf(x) { const i = x.indexOf('|'); makePDF(i < 0 ? x : x.slice(0, i), i < 0 ? '' : x.slice(i + 1), ui.paidToo); },
  ics(x) { sendICS(Core.events({ debts: [debt(x)], circles: [] }, now(), far())); }, icsCircle(x) { sendICS(Core.events({ debts: [], circles: [circle(x)] }, now(), far())); }, icsAll() { sendICS(Core.events(S, now(), far())); },
  backup() { S.settings.lastBackup = now(); save(); giveFile(`liwalay-backup-${now()}.json`, JSON.stringify({ app: 'liwalay', at: new Date().toISOString(), ...S }), 'application/json'); render(); },
  restore() {
    const f = document.createElement('input'); f.type = 'file'; f.accept = '.json,application/json'; f.style.display = 'none'; document.body.append(f);
    f.onchange = async () => { let c = null; try { c = readRaw(await f.files[0].text()); } catch (e) { log('import: ' + e); } f.remove(); if (!c) return toast(L('هذا الملف ليس نسخة احتياطية من التطبيق', 'That file isn’t a backup from this app'));
      ask(L('استيراد النسخة', 'Import backup'), L(`في الملف ${cnt(c.debts.length, 'مبلغ واحد', 'مبلغين', 'مبالغ', 'مبلغاً', '', '')} و${cnt(c.circles.length, 'جمعية واحدة', 'جمعيتين', 'جمعيات', 'جمعية', '', '')}. ستحل محل البيانات الحالية على هذا الجهاز.`, `The file has ${c.debts.length} records and ${c.circles.length} circles. It will replace what’s on this device.`), L('استيراد', 'Import'), () => { const lock = S.settings.lock, pin = S.settings.pin; loadFailed = false; change(() => { S = c; S.settings.lock = lock; S.settings.pin = pin; }, L('تم الاستيراد', 'Imported')); }, ''); };
    f.click();
  },
  csv() {
    const t = now(), rows = [[L('الجهة', 'Side'), L('النوع', 'Type'), L('الاسم', 'Name'), L('السبب', 'For'), L('المبلغ', 'Amount'), L('المدفوع', 'Paid'), L('المتبقي', 'Left'), L('الموعد القادم', 'Next due'), L('ملاحظة', 'Note')]];
    S.debts.forEach(d => { const c = Core.calc(d, t); rows.push([d.dir === 'in' ? L('لي', 'Owed to me') : L('عليّ', 'I owe'), d.kind === 'due' ? L('مستحق', 'Due') : L('دين', 'Debt'), d.person, d.title, c.total / 100, c.paid / 100, c.left / 100, c.next ? c.next.due : '', d.note]); });
    S.circles.forEach(c => { const x = Core.circleCalc(c, t); rows.push([L('جمعية', 'Circle'), '', c.name, '', x.myTotal / 100, x.myPaid / 100, x.left / 100, x.focus ? x.focus.due : '', c.note]); });
    giveFile(`liwalay-${t}.csv`, Core.csv(rows), 'text/csv');
  },
  set(x) { const [k, v] = x.split('|'); S.settings[k] = v; save(); native('theme', { theme: S.settings.theme }); render(); },
  diag() { const t = `${VERSION} ${NATIVE ? 'app' : 'web'}\n${navigator.userAgent}\n${S.debts.length}/${S.circles.length}\n${(window.__DIAG__ || '')}\n${LOG.join('\n') || 'OK'}`; const h = openSheet(L('سجل التشخيص', 'Diagnostics log'), `<textarea readonly dir="ltr" style="min-height:220px">${esc(t)}</textarea>`, `<button type="button" class="btn" id="c">${L('نسخ', 'Copy')}</button>`); h.querySelector('#c').onclick = () => copyText(t); },
  wipe() { ask(L('حذف كل البيانات', 'Delete all data'), L('تُحذف كل المبالغ والجمعيات من هذا الجهاز. خذ نسخة احتياطية قبلها إن كنت تحتاجها.', 'All records and circles are removed from this device. Back up first if you need them.'), L('احذف الكل', 'Delete all'), () => { nav.length = 0; nav.push({ v: 'home' }); change(() => { const s = S.settings; S = blank(); S.settings = { ...s, lastBackup: '' }; }, L('حُذفت كل البيانات', 'All data deleted')); }); }
};
document.addEventListener('click', e => { const b = e.target.closest('[data-a]'); if (!b || b.disabled || !A[b.dataset.a]) return; A[b.dataset.a](b.dataset.x || ''); });
document.addEventListener('keydown', e => { if (e.key === 'Escape' && sheetStack.length) closeSheet(); if (e.key === 'Tab' && sheetStack.length) { const f = [...sheetStack[sheetStack.length - 1].host.querySelectorAll('button:not(:disabled),input,select,textarea,summary')].filter(x => x.offsetParent), a = document.activeElement; if (e.shiftKey && a === f[0]) { e.preventDefault(); f[f.length - 1].focus(); } else if (!e.shiftKey && a === f[f.length - 1]) { e.preventDefault(); f[0].focus(); } } });
document.addEventListener('toggle', e => { if (e.target.matches && e.target.matches('details.fin')) ui.finShut = !e.target.open; }, true);
document.addEventListener('submit', e => { e.preventDefault(); const f = e.target; if (f.dataset.f !== 'quick') return; const v = f.q.value.trim(); if (!v) return A.newDebt('out'); const r = Core.parseQuick(v, now()); f.q.value = ''; f.q.blur(); debtForm(null, { ...r, dir: r.dir || 'out', note: '' }); });
document.addEventListener('input', e => {
  const k = e.target.dataset.i, v = e.target.value; if (!k) return;
  if (k === 'search' || k === 'monthly') { if (k === 'search') ui.q = v; else { S.settings.monthly = Core.toFils(v); save(); } const box = k === 'search' ? 'list' : 'plan', n = document.createElement('div'); n.innerHTML = V[cur_().v](cur_().x); document.getElementById(box).innerHTML = n.querySelector('#' + box).innerHTML; }
  else if (k === 'name') { S.settings.name = v.trim(); save(); } else { S.settings[k] = +v; save(); }
});
document.addEventListener('change', e => {
  const k = e.target.dataset.c, on = e.target.checked; if (!k) return;
  if (k === 'paidToo') { ui.paidToo = on; return; }
  if (k === 'lock' && on) { if (NATIVE) return native('auth', { reason: L('لتفعيل القفل', 'Turn on the lock'), tag: 'enable' }); return setPin(); }
  if (k === 'remind' && on) return native('askNotify');
  S.settings[k] = on; if (k === 'lock') S.settings.pin = ''; save(); render();
});

/* ————— القفل ————— */
const hash = p => { let a = 0x811c9dc5, b = 5381; for (let r = 0; r < 5000; r++) for (const c of 'lwa' + p) { a = Math.imul(a ^ c.charCodeAt(0), 16777619) >>> 0; b = (Math.imul(b, 33) ^ a) >>> 0; } return a.toString(16) + b.toString(16); };
function setPin() {
  const h = openSheet(L('رمز القفل', 'Lock code'), `<p class="mute">${L('احفظ الرمز جيداً. إذا نسيته لا يمكن فتح التطبيق إلا بحذف بياناته.', 'Keep it safe. If you forget it, the only way in is to delete the data.')}</p>${field(L('4 أرقام', '4 digits'), `<input id="p" inputmode="numeric" type="password" maxlength="4" autocomplete="off" dir="ltr">`)}`, `<button type="button" class="btn" id="s">${L('فعّل القفل', 'Turn on lock')}</button>`, { focus: '#p' });
  render(); h.querySelector('#s').onclick = () => { const p = Core.digits(h.querySelector('#p').value); if (!/^\d{4}$/.test(p)) return fail(h, '#p', L('اكتب 4 أرقام.', 'Enter 4 digits.')); S.settings.lock = true; S.settings.pin = hash(p); save(); closeSheet(); render(); toast(L('القفل مفعّل', 'Lock is on')); };
}
function showLock() {
  const k = document.getElementById('lock'), s = S.settings; if (!s.lock || (!NATIVE && !s.pin) || !k.hidden) return; k.hidden = false;
  k.innerHTML = `<div><h1>${L('لي وعليّ', 'Li w Alay')}</h1>${NATIVE ? `<p style="margin:10px 0 20px">${L('التطبيق مقفل', 'Locked')}</p><button type="button" class="btn" id="un">${L('افتح', 'Unlock')}</button>` : `<input id="pin" inputmode="numeric" type="password" maxlength="4" autocomplete="off" aria-label="${L('رمز القفل', 'Lock code')}"><p id="pe" role="alert">${L('اكتب الرمز', 'Enter your code')}</p>`}</div>`;
  if (NATIVE) { const f = () => native('auth', { reason: L('افتح لي وعليّ', 'Unlock Li w Alay'), tag: 'unlock' }); k.querySelector('#un').onclick = f; if (document.visibilityState === 'visible') f(); }
  else { const i = k.querySelector('#pin'); let bad = 0; i.focus(); i.oninput = () => { const p = Core.digits(i.value); if (p.length < 4) return; if (hash(p) === s.pin) { k.hidden = true; k.innerHTML = ''; } else { i.value = ''; bad++; k.querySelector('#pe').textContent = L('الرمز غير صحيح', 'Wrong code'); i.disabled = true; setTimeout(() => { i.disabled = false; i.focus(); }, Math.min(30, 2 ** Math.max(0, bad - 3)) * 1000); } }; }
}
/* ردود تطبيق الآيفون */
window.fromApp = (cmd, d) => {
  if (cmd === 'auth') { if (d.tag === 'enable') { S.settings.lock = !!d.ok; save(); render(); if (!d.ok) toast(L('لم يُفعّل القفل. تأكد أن للجهاز رمز دخول.', 'Lock not enabled. Check the device has a passcode.')); } else if (d.ok) { const k = document.getElementById('lock'); k.hidden = true; k.innerHTML = ''; } }
  else if (cmd === 'notify') { S.settings.remind = !!d.ok; save(); render(); toast(d.ok ? L('التذكيرات مفعّلة', 'Reminders are on') : L('اسمح بالإشعارات من إعدادات الآيفون أولاً', 'Allow notifications in iPhone Settings first')); }
  else if (cmd === 'contact' && contactCb) { contactCb(d.name || '', d.phone || ''); contactCb = null; }
  else if (cmd === 'folder') { FOLDER = d.name ? d : null; if (d.error) log('folder: ' + d.error); if (d.confirm) toast(d.error ? L('لم ينجح الحفظ في هذا المجلد. جرّب مجلداً آخر.', 'Saving to that folder failed. Try another.') : L('تم. كل تعديل يُحفظ في ', 'Done. Every change is saved in ') + d.name); if (!sheetStack.length && ['more', 'home'].includes(cur_().v)) { const y = scrollY; render(); scrollTo(0, y); } }
  else if (cmd === 'log') log(d.text);
  else if (cmd === 'folderPicked') folderPicked(d);
  else if (cmd === 'error') { log('app: ' + d.text); toast(L('تعذّر إكمال العملية', 'Couldn’t complete that')); }
};
/* اختيار مجلد الحفظ: لا يُكتب فيه شيء قبل أن نعرف ما بداخله، حتى لا يمحو تطبيق جديد فارغ نسخة قديمة */
function folderPicked(d) {
  if (d.own) return toast(L('هذا مجلد التطبيق نفسه ويُحذف معه. اختر مجلداً آخر، مثل آي كلاود.', 'That’s the app’s own folder and is deleted with it. Choose another, such as iCloud Drive.'));
  if (d.failed) { log('folder: ' + d.failed); return ask(L('لم يسمح النظام بهذا المجلد', 'That folder can’t be used'), L('أنشئ مجلداً جديداً داخل آي كلاود، افتحه، ثم اضغط زر الفتح. لا تختر الصفحة الرئيسية نفسها.', 'Create a new folder inside iCloud Drive, go into it, then tap Open. Don’t pick the top level itself.'), L('اختر مجلداً آخر', 'Choose another'), () => native('pickFolder'), ''); }
  if (d.unreadable) return toast(L('النسخة موجودة لكنها لم تنزل من السحابة بعد. تأكد من الإنترنت واختر المجلد مرة ثانية.', 'The backup is there but hasn’t downloaded yet. Check your connection and choose the folder again.'));
  const use = () => native('folderUse', { json: JSON.stringify(S), data: hasData(S) });
  if (!d.json) return use();
  let c = null; try { c = readRaw(d.json); } catch (e) { log('folder read: ' + e); }
  if (!c) return ask(L('الملف الموجود لا يُقرأ', 'The file there can’t be read'), L('في المجلد نسخة تالفة. نحتفظ بها جانباً ونحفظ بياناتك الحالية؟', 'The folder has a damaged backup. Keep it aside and save your current data?'), L('احفظ الحالية', 'Save current'), use, '');
  const info = L(`${cnt(c.debts.length, 'مبلغ واحد', 'مبلغين', 'مبالغ', 'مبلغاً', '', '')} و${cnt(c.circles.length, 'جمعية واحدة', 'جمعيتين', 'جمعيات', 'جمعية', '', '')}`, `${c.debts.length} records and ${c.circles.length} circles`), at = d.at ? L('، آخر حفظ ', ', last saved ') + num(esc(d.at)) : '';
  const back = () => { loadFailed = false; nav.length = 0; nav.push({ v: 'home' }); change(() => { S = c; }, L('رجع كل شيء مثل ما كان', 'Everything is back')); use(); if (S.settings.remind) native('askNotify'); };
  if (!hasData(S)) return ask(L('وجدنا بياناتك', 'Found your data'), info + at + '.', L('استرجع الكل', 'Restore all'), back, 'in');
  const same = JSON.stringify([c.debts, c.circles]) === JSON.stringify([S.debts, S.circles]); if (same) return use();
  const h = openSheet(L('في المجلد نسخة سابقة', 'There’s an earlier backup'), `<p>${info}${at}.</p><p class="mute sm" style="margin-top:8px">${L('أي خيار تختاره، تبقى النسخة القديمة محفوظة جانباً في المجلد.', 'Either way, the old copy is kept aside in the folder.')}</p>`, `<button type="button" class="btn q" id="keep">${L('احفظ بياناتي الحالية', 'Save my current data')}</button><button type="button" class="btn in" id="yes">${L('استرجع النسخة', 'Restore backup')}</button>`);
  h.querySelector('#keep').onclick = () => { closeSheet(); use(); }; h.querySelector('#yes').onclick = () => { closeSheet(); back(); };
}
let hidAt = 0, day = now();
document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') { hidAt = Date.now(); return; } if (hidAt && Date.now() - hidAt > 60000) showLock(); if (now() !== day) { day = now(); refreshRepeats(); if (!sheetStack.length) render(); } });
function refreshRepeats() { const a = JSON.stringify(S.debts); S.debts.forEach(d => Core.normRepeat(d, now())); if (JSON.stringify(S.debts) !== a) save(); else syncReminders(); }
matchMedia('(prefers-color-scheme:dark)').addEventListener('change', () => { if (S.settings.theme === 'auto') render(); });
window.addEventListener('storage', e => { if (e.key === KEY && e.newValue && !NATIVE) { try { S = readRaw(e.newValue); if (!sheetStack.length) render(); } catch (_) {} } });

refreshRepeats(); render(); showLock(); native('theme', { theme: S.settings.theme });
if (!NATIVE && /^https?:$/.test(location.protocol)) { if ('serviceWorker' in navigator) navigator.serviceWorker.register('sw.js').catch(e => log('sw: ' + e)); if (navigator.storage && navigator.storage.persist) navigator.storage.persist(); }
