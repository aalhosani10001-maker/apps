'use strict';
/* النماذج المنزلقة: مبلغ، دفعة، جمعية، رسائل */
const sheetStack = [];
function openSheet(title, body, foot, o = {}) {
  document.getElementById('toast').innerHTML = '';
  const host = document.createElement('div'); host.className = 'shade';
  host.innerHTML = `<div class="panel" role="dialog" aria-modal="true" aria-label="${esc(title)}"><header><h2>${esc(title)}</h2>${ibtn('close', L('إغلاق', 'Close'), 'x')}</header><div class="body">${body}</div>${foot ? `<footer>${foot}</footer>` : ''}</div>`;
  document.getElementById('sheets').append(host); document.body.style.overflow = 'hidden';
  const s = { host, back: document.activeElement, dirty: false, o }; sheetStack.push(s);
  const calm = () => { host.querySelectorAll('.err').forEach(x => x.remove()); host.querySelectorAll('.bad').forEach(x => x.classList.remove('bad')); };
  host.addEventListener('input', () => { s.dirty = true; calm(); }); host.addEventListener('click', e => { if (e.target.closest('.chip')) calm(); });
  host.addEventListener('mousedown', e => { if (e.target === host && !s.dirty) closeSheet(); });
  if (o.focus) setTimeout(() => { const f = host.querySelector(o.focus); if (f) f.focus(); }, 60); else host.querySelector('.ib').focus({ preventScroll: true });
  return host;
}
function closeSheet(all) { do { const s = sheetStack.pop(); if (!s) break; s.host.remove(); if (s.back && s.back.isConnected) s.back.focus({ preventScroll: true }); } while (all); if (!sheetStack.length) document.body.style.overflow = ''; }
const ask = (title, text, yes, fn, cls) => { const h = openSheet(title, `<p style="padding-bottom:8px">${text}</p>`, `<button type="button" class="btn q" data-a="close">${L('إلغاء', 'Cancel')}</button><button type="button" class="btn ${cls || 'd'}" id="yes">${yes}</button>`); h.querySelector('#yes').onclick = () => { closeSheet(); fn(); }; };
const seg = (name, val, opts) => `<div class="seg" data-seg="${name}">${opts.map(([v, n, c]) => `<button type="button" class="${c || ''}" data-v="${v}" aria-pressed="${v === val}">${n}</button>`).join('')}</div>`;
const field = (label, inner, opt) => `<label class="f"><span>${label}${opt ? ` <span class="opt">${L('(اختياري)', '(optional)')}</span>` : ''}</span>${inner}</label>`;
const fv = f => f ? Core.fmt(f) : '';
function wireSegs(h, st, on) { h.addEventListener('click', e => { const b = e.target.closest('[data-seg] [data-v]'); if (!b) return; const g = b.closest('[data-seg]'); st[g.dataset.seg] = b.dataset.v; g.querySelectorAll('[data-v]').forEach(x => x.setAttribute('aria-pressed', x === b)); on(g.dataset.seg); }); }
function fail(h, sel, msg) { const el = h.querySelector(sel); h.querySelectorAll('.err').forEach(x => x.remove()); h.querySelectorAll('.bad').forEach(x => x.classList.remove('bad')); el.classList.add('bad'); const p = document.createElement('p'); p.className = 'err'; p.setAttribute('role', 'alert'); p.textContent = msg; (el.closest('.big-in,.with') || el).after(p); el.closest('details')?.setAttribute('open', ''); el.scrollIntoView({ block: 'center' }); el.focus({ preventScroll: true }); }

/* ————— مبلغ لي / عليّ ————— */
function debtForm(d, pre) {
  const t = now(), isNew = !d, p = pre || {};
  const st = d ? { dir: d.dir, kind: d.kind, plan: d.plan.type === 'inst' ? String(d.sched.length) : d.plan.type, every: d.plan.every, first: d.plan.first, rows: d.sched.map(r => ({ ...r })) }
    : { dir: p.dir || 'out', kind: p.repeat ? 'due' : 'debt', plan: p.repeat ? 'repeat' : p.n > 1 ? String(p.n) : 'once', every: p.every || 'm', first: p.due || Core.addMonths(t, 1), rows: [] };
  const names = Core.people(S, t), quick = ['once', '2', '3', '4', '6', '12'], q = s => h.querySelector(s);
  const h = openSheet(isNew ? L('مبلغ جديد', 'New amount') : L('تعديل', 'Edit'), `
    ${d && d.via ? `<p class="mute">${L('طرف من سجل «عن غيري»', 'One side of a For others record')}</p>` : seg('dir', st.dir, [['in', L('لي', 'Owed to me'), 'in'], ['out', L('عليّ', 'I owe'), 'out']])}
    <div class="big-in" style="margin-top:14px"><input id="amount" inputmode="decimal" autocomplete="off" placeholder="0" aria-label="${L('المبلغ', 'Amount')}" value="${fv(d ? d.amount : p.amount)}" ${d && (d.via || d.adds.length > 1) ? 'readonly style="opacity:.7"' : ''}><span>${cur()}</span></div>${d && d.adds.length > 1 ? `<p class="sm mute" style="margin-top:8px">${L('مجموع المبالغ المسجلة. لحذف مبلغ منها افتح «سجل المبالغ».', 'Total of the recorded amounts. Remove one from Amount history.')}</p>` : ''}${d && !d.via && d.plan.type !== 'repeat' ? `<button type="button" class="btn q w" id="more" style="margin-top:10px">${ic('plus')}${L('أضف مبلغاً جديداً على هذا', 'Add a new amount to this')}</button>` : ''}
    ${field(L('الشخص أو الجهة', 'Person or company'), `<div class="with"><input id="person" maxlength="80" autocomplete="off" value="${esc(d ? d.person : p.person || '')}">${NATIVE || (navigator.contacts && navigator.contacts.select) ? `<button type="button" class="btn q" id="pick" aria-label="${L('من جهات الاتصال', 'From contacts')}">${ic('people')}</button>` : ''}</div>`)}<div id="picks"></div><div id="known"></div>
    <div class="f" ${d && d.via ? 'hidden' : ''}><span>${L('النوع', 'Type')}</span>${seg('kind', st.kind, [['debt', L('دين', 'Debt')], ['due', L('مستحق أو فاتورة', 'Bill or due')]])}</div>
    <div class="f"><span>${L('كيف يُدفع؟', 'How is it paid?')}</span><div class="chips" id="plans"></div></div>
    <div id="when"></div>
    ${field(L('ملاحظة', 'Note'), `<textarea id="note" maxlength="2000" placeholder="${L('اكتب أي تفاصيل، وتظهر لك تحت المبلغ وفي التقرير', 'Any details. Shown under the amount and in the PDF')}">${esc(d ? d.note : p.note || '')}</textarea>`, 1)}
    <details class="more" ${d && (d.title || d.phone) ? 'open' : ''}><summary>${L('تفاصيل أكثر', 'More details')}</summary>
      ${field(L('السبب', 'What is it for?'), `<input id="title" maxlength="120" value="${esc(d ? d.title : '')}" placeholder="${L('سيارة، سفر، إيجار…', 'Car, travel, rent…')}">`, 1)}
      ${field(L('رقم الهاتف', 'Phone number'), `<input id="phone" type="tel" dir="ltr" maxlength="30" value="${esc(d ? d.phone : p.phone || '')}" placeholder="05x xxx xxxx">`, 1)}
      <div class="two">${isNew ? field(L('مدفوع سابقاً', 'Already paid'), `<input id="prev" inputmode="decimal" placeholder="0">`) : ''}${d && d.adds.length > 1 ? '' : field(L('تاريخ الدين', 'Date made'), `<input id="date" type="date" value="${d ? d.date : t}">`)}</div>
    </details>`, `<button type="button" class="btn" id="save">${isNew ? L('احفظ المبلغ', 'Save amount') : L('احفظ التعديل', 'Save changes')}</button>`, { focus: isNew && !p.amount ? '#amount' : '' });
  let custom = !quick.includes(st.plan) && !isNaN(st.plan);
  const total = () => Core.toFils(q('#amount').value), n = () => isNaN(st.plan) ? 1 : +st.plan;
  const regen = () => { st.rows = total() && !['open', 'repeat'].includes(st.plan) ? Core.makeSched(total(), n(), st.first, st.every) : []; };
  if (isNew) regen();
  const plans = () => { q('#plans').innerHTML = [['once', L('مرة واحدة', 'Once')], ['2', L('دفعتين', '2 payments')], ['3', L('3 دفعات', '3')], ['4', L('4 دفعات', '4')], ['6', L('6 دفعات', '6')], ['12', L('12 دفعة', '12')], ['custom', L('عدد آخر', 'Other')], ...(d && d.via ? [] : [['repeat', L('متكرر', 'Repeating')]]), ['open', L('بدون موعد', 'No date')]].map(([v, l]) => `<button type="button" class="chip" data-plan="${v}" aria-pressed="${custom ? v === 'custom' : v === st.plan}">${l}</button>`).join(''); };
  const sumLine = () => { const s = Core.sum(st.rows, r => r.amount), x = total() - s, el = q('#sum'); if (el) el.innerHTML = x ? `<span class="out">${x > 0 ? L('باقي توزيع ', 'Still to allocate ') : L('زيادة ', 'Over by ')}${money(Math.abs(x))}</span>` : `<span class="in">${L('المجموع مطابق ', 'Total matches ')}${money(s)}</span>`; };
  const whenV = () => {
    const w = q('#when'), many = n() > 1 || custom;
    if (st.plan === 'open') { w.innerHTML = ''; return; }
    w.innerHTML = (custom ? field(L('كم دفعة؟', 'How many payments?'), `<input id="n" inputmode="numeric" value="${n()}">`) : '') + `<div class="${many || st.plan === 'repeat' ? 'two' : ''}">${field(many || st.plan === 'repeat' ? L('أول موعد', 'First due') : L('مستحق الدفع يوم', 'Due on'), `<input id="first" type="date" value="${st.first}">`)}${many || st.plan === 'repeat' ? field(L('الفترة', 'Every'), `<select id="every">${EVERY().map(([v, l]) => `<option value="${v}" ${v === st.every ? 'selected' : ''}>${l}</option>`).join('')}</select>`) : ''}</div>` +
      (many ? `<div class="f"><span>${L('تقدر تغيّر تاريخ أو مبلغ أي دفعة', 'You can change any date or amount')}</span><div id="rows"></div><p id="sum" class="sm" style="margin-top:8px"></p></div>` : st.plan === 'repeat' ? `<p class="sm mute" style="margin-top:8px">${L('يظهر لك الموعد القادم فقط، وبعد دفعه يُضاف الذي يليه.', 'Only the next due date shows; paying it adds the following one.')}</p>` : ''); rowsV();
  };
  const rowsV = () => { const r = q('#rows'); if (!r) return; r.innerHTML = st.rows.map((x, i) => `<div class="inst"><span class="k">${num(i + 1)}</span><input type="date" data-rd="${i}" value="${x.due}" aria-label="${L('تاريخ الدفعة', 'Date')} ${i + 1}"><input class="a" inputmode="decimal" data-ra="${i}" value="${fv(x.amount)}" aria-label="${L('مبلغ الدفعة', 'Amount')} ${i + 1}"></div>`).join(''); sumLine(); };
  /* المسجلون سابقاً: أزرار أسماء تتصفى مع الكتابة، ثم عرض الإضافة على المبلغ الموجود */
  const picks = () => {
    if (!isNew) return; const k = Core.nameKey(q('#person').value), l = names.filter(x => x.key !== k && (!k || x.key.includes(k))).slice(0, 12), hit = names.find(x => x.key === k);
    q('#picks').innerHTML = l.length && !hit ? `<div class="chips x picks">${l.map(x => `<button type="button" class="chip" data-name="${esc(x.key)}">${esc(x.name)}</button>`).join('')}</div>` : '';
    const rec = hit ? hit.debts.filter(x => x.dir === st.dir && !x.via && x.plan.type !== 'repeat').map(x => [x, Core.calc(x, t)]).sort((a, b) => b[1].left - a[1].left).slice(0, 4) : [];
    q('#known').innerHTML = rec.length ? `<div class="known"><p class="sm">${st.dir === 'in' ? L('مسجل عندك أن عليه مبلغاً لك. تضيف على نفس المبلغ؟', 'They already owe you. Add to the same record?') : L('مسجل عندك أن عليك له مبلغاً. تضيف على نفس المبلغ؟', 'You already owe them. Add to the same record?')}</p>${rec.map(([x, c]) => `<button type="button" data-join="${x.id}">${ic('plus')}<span>${esc(x.title || L('أضف على المبلغ السابق', 'Add to earlier amount'))}</span>${c.left ? money(c.left) : L('مسدد', 'Paid')}</button>`).join('')}<p class="xs mute" style="margin-top:8px">${L('أو أكمل النموذج لتسجيله مبلغاً منفصلاً.', 'Or carry on below to record it separately.')}</p></div>` : '';
  };
  plans(); whenV(); picks(); wireSegs(h, st, picks);
  h.addEventListener('click', e => {
    const b = e.target.closest('[data-name],[data-join]'); if (!b) return;
    if (b.dataset.name) { const x = names.find(o => o.key === b.dataset.name); q('#person').value = x.name; if (x.phone && !q('#phone').value) q('#phone').value = x.phone; return picks(); }
    const a = total(), note = q('#note').value.trim(); closeSheet(); topUpForm(S.debts.find(x => x.id === b.dataset.join), { amount: a, note });
  });
  if (q('#more')) q('#more').onclick = () => { if (sheetStack[sheetStack.length - 1].dirty) return toast(L('احفظ التعديل أولاً، ثم أضف المبلغ', 'Save your changes first, then add')); closeSheet(); topUpForm(d); };
  q('#plans').onclick = e => { const b = e.target.closest('[data-plan]'); if (!b) return; const v = b.dataset.plan; custom = v === 'custom'; st.plan = custom ? String(Math.max(2, n() > 1 ? n() : 5)) : v; if (v === 'repeat') { st.kind = 'due'; h.querySelectorAll('[data-seg=kind] [data-v]').forEach(x => x.setAttribute('aria-pressed', x.dataset.v === 'due')); } regen(); plans(); whenV(); };
  h.addEventListener('input', e => {
    const x = e.target;
    if (x.id === 'amount') { regen(); rowsV(); }
    else if (x.id === 'n') { st.plan = String(Math.min(360, Math.max(1, parseInt(Core.digits(x.value), 10) || 1))); regen(); rowsV(); }
    else if (x.id === 'first' && Core.validDate(x.value)) { st.first = x.value; regen(); rowsV(); }
    else if (x.id === 'every') { st.every = x.value; regen(); rowsV(); }
    else if (x.dataset.rd && Core.validDate(x.value)) st.rows[+x.dataset.rd].due = x.value;
    else if (x.dataset.ra) { st.rows[+x.dataset.ra].amount = Core.toFils(x.value); sumLine(); }
    else if (x.id === 'person') { picks(); const k = names.find(o => o.name === x.value); if (k && k.phone && !q('#phone').value) q('#phone').value = k.phone; }
  });
  if (q('#pick')) q('#pick').onclick = () => pickContact((nm, ph) => { q('#person').value = nm; if (ph) q('#phone').value = ph; picks(); });
  q('#save').onclick = () => {
    const a = total(), person = q('#person').value.trim(), title = q('#title').value.trim();
    if (!a) return fail(h, '#amount', L('اكتب المبلغ.', 'Enter the amount.'));
    if (!person && !title) return fail(h, '#person', L('اكتب اسم الشخص أو الجهة.', 'Enter a person or company.'));
    if (q('#first') && !Core.validDate(q('#first').value)) return fail(h, '#first', L('اختر التاريخ.', 'Choose a date.'));
    const type = st.plan === 'open' ? 'open' : st.plan === 'repeat' ? 'repeat' : n() > 1 ? 'inst' : 'once';
    if (type === 'inst') { if (st.rows.some(r => !r.amount)) return fail(h, `[data-ra="${st.rows.findIndex(r => !r.amount)}"]`, L('اكتب مبلغ هذه الدفعة.', 'Enter this payment’s amount.')); if (Core.sum(st.rows, r => r.amount) !== a) return fail(h, '[data-ra="0"]', L('مجموع الدفعات لا يساوي المبلغ.', 'Payments don’t add up to the total.')); }
    const prev = q('#prev') ? Core.toFils(q('#prev').value) : 0;
    if (prev > a && type !== 'repeat') return fail(h, '#prev', L('المدفوع أكبر من المبلغ.', 'Paid is more than the amount.'));
    const o = d ? JSON.parse(JSON.stringify(d)) : { id: Core.uid(), pays: [], sched: [], ended: false };
    Object.assign(o, { dir: st.dir, kind: st.kind, person, title, phone: q('#phone').value.trim(), note: q('#note').value.trim(), date: !q('#date') ? d.date : Core.validDate(q('#date').value) ? q('#date').value : t });
    if (!d || d.adds.length < 2 || type === 'repeat') o.adds = [{ id: d ? d.adds[0].id : Core.uid(), date: o.date, amount: a, note: d ? d.adds[0].note : '' }];
    if (type === 'repeat') {
      const same = d && d.plan.type === 'repeat' && d.plan.first === st.first && d.plan.every === st.every;
      if (same) { const c = Core.calc(d, t); o.sched.forEach((r, i) => { if (!c.rows[i].paid) r.amount = a; }); } else { o.sched = []; o.ended = false; }
    } else o.sched = type === 'open' ? [] : type === 'once' ? [{ due: st.first, amount: a }] : st.rows.map(r => ({ ...r })).sort((x, y) => x.due < y.due ? -1 : 1);
    o.amount = a; o.plan = { type, first: type === 'inst' ? o.sched[0].due : st.first, every: st.every };
    if (prev) o.pays.push({ id: Core.uid(), date: t, amount: prev, note: L('مدفوع سابقاً', 'Paid earlier') });
    Core.normRepeat(o, t); closeSheet(true);
    change(() => { if (d) S.debts[S.debts.findIndex(x => x.id === d.id)] = o; else S.debts.unshift(o); }, isNew ? L('حُفظ المبلغ', 'Amount saved') : L('حُفظ التعديل', 'Changes saved'));
  };
}

/* ————— زيادة مبلغ على شخص مسجل ————— */
function topUpForm(d, pre) {
  const t = now(), p = pre || {}, x = Core.calc(d, t), I = d.dir === 'in', open = d.plan.type === 'open', st = { how: open ? 'open' : 'new', n: 1, first: Core.addMonths(t, 1), every: d.plan.every || 'm' };
  const h = openSheet(I ? L('سلّفت ', 'Lent more to ') + nameOf(d) + L(' زيادة', '') : L('زيادة على ', 'Add to ') + nameOf(d), `<p class="mute">${L('المتبقي الآن ', 'Left now ')}${money(x.left)}</p><div class="big-in" style="margin-top:8px"><input id="amount" inputmode="decimal" autocomplete="off" placeholder="0" value="${fv(p.amount)}" aria-label="${L('المبلغ الجديد', 'New amount')}"><span>${cur()}</span></div><p id="after" class="sm" style="margin-top:8px;text-align:center"></p>
    ${field(L('تاريخ المبلغ', 'Date'), `<input id="date" type="date" value="${t}">`)}
    <div class="f"><span>${L('متى يُدفع؟', 'When is it due?')}</span><div class="chips" id="how">${(open ? [['open', L('بدون موعد', 'No date')], ['all', L('قسّم كل المتبقي', 'Split everything left')]] : [['new', L('موعد للمبلغ الجديد', 'Own due date')], ['all', L('أعد تقسيم كل المتبقي', 'Re-split everything left')]]).map(([v, l]) => `<button type="button" class="chip" data-how="${v}" aria-pressed="${v === st.how}">${l}</button>`).join('')}</div></div><div id="when"></div>
    ${field(L('ملاحظة', 'Note'), `<textarea id="note" maxlength="300" placeholder="${L('سبب المبلغ الجديد', 'What is the new amount for?')}">${esc(p.note || '')}</textarea>`, 1)}`, `<button type="button" class="btn ${d.dir}" id="save">${L('أضف المبلغ', 'Add amount')}</button>`, { focus: p.amount ? '' : '#amount' }), q = s => h.querySelector(s);
  const sumV = () => { const a = Core.toFils(q('#amount').value), all = st.how === 'all' ? x.left + a : a; q('#after').innerHTML = a ? L('يصير المتبقي ', 'New balance ') + `<b class="${d.dir}">${money(x.left + a)}</b>` : ''; if (q('#each')) q('#each').innerHTML = a && st.n > 1 ? L('كل دفعة تقريباً ', 'About ') + money(Core.makeSched(all, st.n, st.first, st.every)[0].amount) + L('', ' each') : ''; };
  const whenV = () => { q('#when').innerHTML = st.how === 'open' ? '' : `<div class="two">${field(L('على كم دفعة؟', 'Payments'), `<input id="n" inputmode="numeric" value="${st.n}">`)}${field(st.n > 1 ? L('أول موعد', 'First due') : L('الموعد', 'Due'), `<input id="first" type="date" value="${st.first}">`)}</div>${field(L('الفترة بين الدفعات', 'Between payments'), `<select id="every">${EVERY().map(([v, l]) => `<option value="${v}" ${v === st.every ? 'selected' : ''}>${l}</option>`).join('')}</select>`)}<p id="each" class="sm mute" style="margin-top:8px"></p>`; sumV(); };
  whenV();
  q('#how').onclick = e => { const b = e.target.closest('[data-how]'); if (!b) return; st.how = b.dataset.how; q('#how').querySelectorAll('button').forEach(y => y.setAttribute('aria-pressed', y === b)); if (st.how === 'all' && st.n < 2) st.n = Math.max(1, x.rows.filter(r => r.left).length); whenV(); };
  h.addEventListener('input', e => { const v = e.target.value; if (e.target.id === 'n') st.n = Math.min(360, Math.max(1, parseInt(Core.digits(v), 10) || 1)); else if (e.target.id === 'first' && Core.validDate(v)) st.first = v; else if (e.target.id === 'every') st.every = v; sumV(); });
  q('#save').onclick = () => {
    const a = Core.toFils(q('#amount').value), dt = q('#date').value; if (!a) return fail(h, '#amount', L('اكتب المبلغ.', 'Enter the amount.'));
    if (q('#first') && !Core.validDate(q('#first').value)) return fail(h, '#first', L('اختر التاريخ.', 'Choose a date.'));
    const note = q('#note').value.trim(); closeSheet(true);
    if (d.via) return change(() => { const g = viaOf(d.via); Core.viaTopUp(g.o, g.i, { id: Core.uid(), date: Core.validDate(dt) ? dt : t, amount: a, note }, st.how, st.n, st.first, st.every, t); }, L('أُضيف ', 'Added ') + moneyT(a));
    if (!(cur_().v === 'debt' && cur_().x === d.id)) go('debt', d.id);
    change(() => { Core.topUp(S.debts.find(y => y.id === d.id), { id: Core.uid(), date: Core.validDate(dt) ? dt : t, amount: a, note }, st.how, st.n, st.first, st.every, t); }, L('أُضيف ', 'Added ') + moneyT(a));
  };
}

/* ————— تسجيل دفعة ————— */
function payForm(d) {
  const x = Core.calc(d, now()), I = d.dir === 'in', opts = [];
  if (x.next && x.next.left < x.left) opts.push([x.next.left, L('الدفعة القادمة', 'Next payment')]);
  if (x.late && x.late !== (x.next || {}).left && x.late < x.left) opts.push([x.late, L('كل المتأخر', 'All overdue')]);
  opts.push([x.left, L('كل المتبقي', 'All that’s left')]);
  const h = openSheet(I ? L('استلمت من ', 'Received from ') + nameOf(d) : L('دفعت إلى ', 'Paid to ') + nameOf(d), `<div class="big-in"><input id="amount" inputmode="decimal" value="${fv(opts[0][0])}" aria-label="${L('المبلغ', 'Amount')}"><span>${cur()}</span></div><div class="chips" style="margin-top:12px">${opts.map(([v, l]) => `<button type="button" class="chip" data-v="${v}">${l}&nbsp;${num(Core.fmt(v))}</button>`).join('')}</div>${field(L('التاريخ', 'Date'), `<input id="date" type="date" value="${now()}">`)}${field(L('ملاحظة', 'Note'), `<input id="note" maxlength="300" placeholder="${L('تحويل، نقداً…', 'Transfer, cash…')}">`, 1)}`, `<button type="button" class="btn ${d.dir}" id="save">${L('سجّل الدفعة', 'Record payment')}</button>`);
  h.addEventListener('click', e => { const b = e.target.closest('.chip'); if (b) h.querySelector('#amount').value = fv(+b.dataset.v); });
  h.querySelector('#save').onclick = () => {
    const a = Core.toFils(h.querySelector('#amount').value), dt = h.querySelector('#date').value;
    if (!a) return fail(h, '#amount', L('اكتب المبلغ.', 'Enter the amount.'));
    if (a > x.left && d.plan.type !== 'repeat') return fail(h, '#amount', L('أكبر من المتبقي: ', 'More than what’s left: ') + moneyT(x.left));
    const note = h.querySelector('#note').value.trim(); closeSheet();
    addPay(d.id, a, Core.validDate(dt) ? dt : now(), note);
  };
}
function addPay(id, amount, dt, note) {
  native('haptic');
  change(() => { const d = S.debts.find(x => x.id === id); d.pays.push({ id: Core.uid(), date: dt, amount, note: note || '' }); Core.normRepeat(d, now()); }, L('سُجّلت ', 'Recorded ') + moneyT(amount) + (Core.calc(S.debts.find(x => x.id === id), now()).left <= amount && S.debts.find(x => x.id === id).plan.type !== 'repeat' ? L('، وانتقل إلى المنتهي', ', moved to Finished') : ''));
}

/* ————— جمعية ————— */
function circleForm(c) {
  const t = now(), isNew = !c, me = () => L('أنا', 'Me'), nt = (name, m, phone) => ({ id: Core.uid(), name: name || '', phone: phone || '', me: !!m });
  const st = c ? { role: c.role, turns: c.turns.map(x => ({ ...x })) } : { role: 'member', turns: Array.from({ length: 10 }, () => nt()) };
  const locked = c && (Object.keys(c.pays).length || Object.keys(c.got).length), q = s => h.querySelector(s);
  const h = openSheet(isNew ? L('جمعية جديدة', 'New circle') : L('تعديل الجمعية', 'Edit circle'), `
    ${field(L('اسم الجمعية', 'Circle name'), `<input id="name" maxlength="80" value="${esc(c ? c.name : '')}" placeholder="${L('جمعية العائلة', 'Family circle')}">`)}
    <div class="f"><span>${L('دورك فيها', 'Your role')}</span>${seg('role', st.role, [['member', L('مشترك', 'Member')], ['manager', L('أنا المسؤول وأجمع المبالغ', 'I run it and collect')]])}</div>
    <div class="two">${field(L('القسط', 'Share') + ' (' + cur() + ')', `<input id="share" inputmode="decimal" value="${fv(c && c.share)}" placeholder="1,000">`)}${field(L('عدد الأدوار', 'Number of turns'), `<input id="count" inputmode="numeric" value="${st.turns.length}">`)}</div>
    <div class="two">${field(L('أول دور', 'First turn'), `<input id="start" type="date" value="${c ? c.start : t}">`)}${field(L('كل', 'Every'), `<select id="every">${EVERY().map(([v, l]) => `<option value="${v}" ${v === (c ? c.every : 'm') ? 'selected' : ''}>${l}</option>`).join('')}</select>`)}</div>
    <p id="info" class="sm" style="margin-top:12px"></p>
    <label class="sw" style="margin-top:6px"><span>${L('المستلم لا يدفع في دوره', 'The receiver doesn’t pay on their turn')}</span><input type="checkbox" id="exempt" ${c && c.exempt ? 'checked' : ''}></label>
    ${isNew ? `<label class="sw" id="pastw"><span>${L('بدأت سابقاً، اعتبر الأدوار الماضية مدفوعة', 'Already started: mark past turns as paid')}</span><input type="checkbox" id="past" checked></label>` : ''}
    <div class="f"><span>${L('ترتيب الأدوار. اضغط النجمة على دورك', 'Order of turns. Tap the star on your turn')}</span><div id="turns"></div></div>
    ${locked ? '' : `<div class="acts" style="margin-top:12px"><button type="button" class="btn q" id="dice">${ic('dice')}${L('قرعة لترتيب الأسماء', 'Draw a random order')}</button></div>`}
    ${field(L('ملاحظة', 'Note'), `<textarea id="note" maxlength="2000">${esc(c ? c.note : '')}</textarea>`, 1)}`, `<button type="button" class="btn" id="save">${isNew ? L('احفظ الجمعية', 'Save circle') : L('احفظ التعديل', 'Save changes')}</button>`, { focus: isNew ? '#name' : '' });
  const draw = () => { q('#turns').innerHTML = st.turns.map((x, i) => `<div class="turn"><span class="k">${num(i + 1)}</span><input data-t="${i}" maxlength="80" value="${esc(x.name)}" placeholder="${x.me ? me() : L('العضو ', 'Member ') + (i + 1)}" aria-label="${L('اسم الدور', 'Name')} ${i + 1}"><button type="button" class="ib ${x.me ? 'me' : ''}" data-me="${i}" aria-pressed="${x.me}" aria-label="${L('هذا دوري', 'My turn')} ${i + 1}">${ic('star')}</button><button type="button" class="ib" data-up="${i}" ${i ? '' : 'disabled style="opacity:.25"'} aria-label="${L('قدّم الدور', 'Move up')} ${i + 1}">${ic('up')}</button><button type="button" class="ib" data-rm="${i}" aria-label="${L('احذف الدور', 'Remove')} ${i + 1}">${ic('x')}</button></div>`).join(''); info(); };
  const info = () => { const s = Core.toFils(q('#share').value), n = st.turns.length, m = st.turns.filter(x => x.me).length, start = q('#start').value; q('#info').innerHTML = s && Core.validDate(start) ? L(`كل دور يستلم ${money(s * (n - (q('#exempt').checked ? 1 : 0)))}، وآخر دور ${date(Core.addStep(start, q('#every').value, n - 1))}.${m > 1 ? ` لك ${m === 2 ? 'دوران' : m + ' أدوار'}، فتدفع ${money(s * m)} كل مرة.` : ''}`, `Each turn receives ${money(s * (n - (q('#exempt').checked ? 1 : 0)))}; last turn ${date(Core.addStep(start, q('#every').value, n - 1))}.${m > 1 ? ` You hold ${m} turns and pay ${money(s * m)} each time.` : ''}`) : ''; if (q('#pastw')) q('#pastw').style.display = start < t ? '' : 'none'; };
  draw(); wireSegs(h, st, () => {});
  h.addEventListener('input', e => {
    const x = e.target;
    if (x.dataset.t) st.turns[+x.dataset.t].name = x.value;
    else if (x.id === 'count') { const n = Math.min(120, parseInt(Core.digits(x.value), 10) || 0); if (n < 2) return; while (st.turns.length < n) st.turns.push(nt()); if (st.turns.length > n) { if (locked) { toast(L('احذف الدور من القائمة حتى لا تضيع دفعات مسجلة', 'Remove turns from the list so no payments are lost')); return; } st.turns.length = n; } draw(); } else info();
  });
  h.addEventListener('click', e => {
    const b = e.target.closest('[data-me],[data-up],[data-rm]'); if (!b) return; const s = b.dataset;
    if (s.me) { const x = st.turns[+s.me]; x.me = !x.me; } else if (s.up) { const i = +s.up; if (locked && (c.got[i] || c.got[i - 1])) return toast(L('هذا الدور استُلم، ولا يمكن تغيير ترتيبه', 'That turn was already paid out')); [st.turns[i - 1], st.turns[i]] = [st.turns[i], st.turns[i - 1]]; }
    else { if (st.turns.length <= 2) return; if (locked) return toast(L('لا يمكن حذف دور بعد بدء الدفع', 'Turns can’t be removed once payments start')); st.turns.splice(+s.rm, 1); q('#count').value = st.turns.length; }
    sheetStack[sheetStack.length - 1].dirty = true; draw();
  });
  if (q('#dice')) q('#dice').onclick = () => { for (let i = st.turns.length - 1; i > 0; i--) { const j = crypto.getRandomValues(new Uint32Array(1))[0] % (i + 1); [st.turns[i], st.turns[j]] = [st.turns[j], st.turns[i]]; } native('haptic'); draw(); toast(L('تمت القرعة', 'Order drawn')); };
  q('#save').onclick = () => {
    const share = Core.toFils(q('#share').value), start = q('#start').value, name = q('#name').value.trim();
    if (!name) return fail(h, '#name', L('اكتب اسم الجمعية.', 'Enter a name.'));
    if (!share) return fail(h, '#share', L('اكتب مبلغ القسط.', 'Enter the share.'));
    if (!Core.validDate(start)) return fail(h, '#start', L('اختر تاريخ أول دور.', 'Choose the first date.'));
    if (st.role === 'member' && !st.turns.some(x => x.me)) return fail(h, '#count', L('اضغط النجمة بجانب دورك في القائمة بالأسفل.', 'Tap the star beside your turn in the list below.'));
    const turns = st.turns.map((x, i) => ({ ...x, name: x.name.trim() || (x.me ? me() : L('العضو ', 'Member ') + (i + 1)) }));
    const o = { id: c ? c.id : Core.uid(), name, share, start, every: q('#every').value, role: st.role, exempt: q('#exempt').checked, note: q('#note').value.trim(), turns, pays: c ? { ...c.pays } : {}, got: c ? { ...c.got } : {} };
    if (isNew && start < t && q('#past').checked) Core.circleCalc(o, t).rounds.filter(r => r.due < t).forEach(r => { r.payers.forEach(p => { o.pays[r.i + ':' + p.id] = r.due; }); o.got[r.i] = r.due; });
    closeSheet(true); ui.round = null;
    change(() => { if (c) S.circles[S.circles.findIndex(x => x.id === c.id)] = o; else S.circles.unshift(o); }, isNew ? L('حُفظت الجمعية', 'Circle saved') : L('حُفظ التعديل', 'Changes saved'));
  };
}

/* ————— رسائل الواتساب ————— */
function messageForm(title, name, phone, variants) {
  let k = 0;
  const h = openSheet(title, `${variants.length > 1 ? `<div class="chips">${variants.map((v, i) => `<button type="button" class="chip" data-k="${i}" aria-pressed="${!i}">${v[0]}</button>`).join('')}</div>` : ''}${field(L('الرسالة', 'Message'), `<textarea id="msg" style="min-height:170px">${esc(variants[0][1])}</textarea>`)}${field(L('رقم الواتساب', 'WhatsApp number'), `<input id="ph" type="tel" dir="ltr" value="${esc(phone || '')}" placeholder="05x xxx xxxx">`, 1)}<p class="xs mute" style="margin-top:6px">${L('بدون رقم، يفتح الواتساب لتختار الشخص أو المجموعة.', 'Without a number, WhatsApp opens for you to choose who gets it.')}</p>`, `<button type="button" class="btn q" id="copy">${L('نسخ', 'Copy')}</button><button type="button" class="btn in" id="send">${L('افتح الواتساب', 'Open WhatsApp')}</button>`);
  h.addEventListener('click', e => { const b = e.target.closest('[data-k]'); if (!b) return; h.querySelectorAll('[data-k]').forEach(x => x.setAttribute('aria-pressed', x === b)); h.querySelector('#msg').value = variants[+b.dataset.k][1]; });
  h.querySelector('#copy').onclick = () => copyText(h.querySelector('#msg').value);
  h.querySelector('#send').onclick = () => { const p = h.querySelector('#ph').value.trim(); if (p && !waNumber(p)) return fail(h, '#ph', L('الرقم غير صحيح.', 'That number isn’t valid.')); const m = h.querySelector('#msg').value; closeSheet(); whatsapp(p, m); };
}
function copyText(t) { if (NATIVE) { native('copy', { text: t }); return toast(L('تم النسخ', 'Copied')); } const ok = () => toast(L('تم النسخ', 'Copied')), old = () => { const a = document.createElement('textarea'); a.value = t; document.body.append(a); a.select(); document.execCommand('copy'); a.remove(); ok(); }; if (navigator.clipboard) navigator.clipboard.writeText(t).then(ok, old); else old(); }
function debtMessages(d) {
  const x = Core.calc(d, now()), n = x.next, amt = moneyT(n ? n.left : x.left), rest = n && n.left < x.left ? L(`\nالمتبقي كاملاً: ${moneyT(x.left)}`, `\nTotal left: ${moneyT(x.left)}`) : '', due = n ? date(n.due) : '', why = d.title ? L(` (${d.title})`, ` (${d.title})`) : '';
  return [[L('ودية', 'Friendly'), L(`السلام عليكم ${d.person}، عساك بخير.\nحبيت أذكرك بمبلغ ${amt}${why}${due ? `، موعده ${due}` : ''}.${rest}\nمتى ما تيسّر لك، وشاكر لك.`, `Hi ${d.person}, hope you’re well.\nA gentle reminder about ${amt}${why}${due ? `, due ${due}` : ''}.${rest}\nThank you!`)],
  [L('رسمية', 'Formal'), L(`السلام عليكم ${d.person}،\nنذكركم بالمبلغ المستحق ${amt}${why}${due ? ` بتاريخ ${due}` : ''}.${rest}\nنرجو السداد أو إفادتنا بالموعد المناسب.`, `Hello ${d.person},\nThis is a reminder that ${amt}${why} ${due ? `was due on ${due}` : 'is outstanding'}.${rest}\nPlease arrange payment or let us know a suitable date.`)]];
}
let contactCb = null;
function pickContact(cb) { if (NATIVE) { contactCb = cb; return native('contact'); } navigator.contacts.select(['name', 'tel']).then(r => { if (r[0]) cb((r[0].name || [''])[0], (r[0].tel || [''])[0]); }).catch(() => {}); }
