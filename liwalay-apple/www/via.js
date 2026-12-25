'use strict';
/* عن غيري: فلوس أخذتها من شخص وأعطيتها لشخص ثانٍ، وأنا المسؤول عن إرجاعها.
   كل سجل = مبلغان مرتبطان بنفس via: عليّ لصاحب المال (out) ولي عند من استلمه (in) */
const viaOf = id => { const o = S.debts.find(d => d.via === id && d.dir === 'out'), i = S.debts.find(d => d.via === id && d.dir === 'in'); return o && i ? { id, o, i, xo: Core.calc(o, now()), xi: Core.calc(i, now()) } : null; };
const viaAll = () => [...new Set(S.debts.filter(d => d.via).map(d => d.via))].map(viaOf).filter(Boolean);
const viaDone = g => !g.xo.left && !g.xi.left;
const viaDate = g => [Core.doneDate(g.o), Core.doneDate(g.i)].sort().pop();
/** أين المال الآن؟ */
function viaState(g) {
  const h = g.xi.paid - g.xo.paid, A = esc(nameOf(g.o)), B = esc(nameOf(g.i));
  if (viaDone(g)) return ['done', L('رجعت لصاحبها ', 'Returned ') + (viaDate(g) ? date(viaDate(g)) : '')];
  if (h > 0) return ['hold', L(`عندك ${money(h)} من ${B}، سلّمها إلى ${A}`, `You’re holding ${money(h)} from ${B}. Pass it to ${A}`)];
  if (h < 0) return ['pocket', L(`دفعت ${money(-h)} من جيبك، حصّلها من ${B}`, `You covered ${money(-h)} yourself. Collect it from ${B}`)];
  return ['', ''];
}
function viaRow(g) {
  const [k, txt] = viaState(g), n = g.xo.next, done = k === 'done';
  return `<div class="row ${done ? 'old' : ''}"><i class="spine ${done ? '' : 'via'}"></i><button type="button" class="m" data-a="via" data-x="${g.id}"><b>${esc(nameOf(g.i))}</b><span class="sm mute">${L('أخذتها له من ', 'Borrowed from ')}${esc(nameOf(g.o))}</span><br>${done ? `<span class="tag done">${txt}</span>` : `${tag(g.xo.status, n ? n.days : 0)} <span class="xs mute nw">${n ? dateS(n.due) : ''}</span>`}${k === 'hold' || k === 'pocket' ? `<span class="via-say ${k}">${txt}</span>` : ''}${g.o.note ? `<span class="note"><span class="clip">${esc(g.o.note)}</span></span>` : ''}</button><span class="e ${done ? 'mute' : 'via'}">${money(done ? g.xo.total : g.xo.left)}${!done && g.xo.paid ? `<span class="xs mute">${L('من ', 'of ')}${num(Core.fmt(g.xo.total))}</span>` : ''}</span>${done ? '' : `<button type="button" class="check" data-a="viaPay" data-x="${g.id}" aria-label="${L('سجّل حركة', 'Record movement')}">${ic('check')}</button>`}</div>`;
}
/* السلسلة: صاحب المال ← أنا ← المستفيد */
const viaChain = g => `<div class="chain"><button type="button" data-a="debt" data-x="${g.o.id}"><b>${esc(nameOf(g.o))}</b><span>${L('صاحب المال', 'Lender')}</span>${g.xo.left ? `<i>${L('باقي له ', 'Owed ')}${num(Core.fmt(g.xo.left))}</i>` : `<i class="ok">${L('استلم حقه', 'Repaid')}</i>`}</button>${ic('go', 'flip')}<span class="me"><b>${L('أنا', 'Me')}</b><span>${L('المسؤول', 'In charge')}</span></span>${ic('go', 'flip')}<button type="button" data-a="debt" data-x="${g.i.id}"><b>${esc(nameOf(g.i))}</b><span>${L('استلم المال', 'Got the money')}</span>${g.xi.left ? `<i>${L('باقي عليه ', 'Owes ')}${num(Core.fmt(g.xi.left))}</i>` : `<i class="ok">${L('رجّعها', 'Paid back')}</i>`}</button></div>`;

V.vias = () => {
  const l = viaAll(), on = l.filter(g => !viaDone(g)).sort((a, b) => ((a.xo.next || {}).due || '9') < ((b.xo.next || {}).due || '9') ? -1 : 1), off = l.filter(viaDone).sort((a, b) => viaDate(a) < viaDate(b) ? 1 : -1), o = Core.sum(l, g => g.xo.left), i = Core.sum(l, g => g.xi.left);
  return top_(L('عن غيري', 'For others'), { acts: l.length ? ibtn('pdf', L('تصدير', 'Export') + ' PDF', 'pdf', 'vias') : '', body: `<p class="sub">${L('أخذتها لغيرك، وأنت المسؤول عن إرجاعها', 'Borrowed for someone else, but yours to return')}</p>${l.length ? `<div class="trio big"><span>${L('عليّ لأصحابها', 'I must return')}<br>${money(o)}</span><span>${L('لي عند من أخذها', 'Owed back to me')}<br>${money(i)}</span></div>` : ''}` }) +
    (l.length ? `<div class="sec">${on.length ? `<div class="sheet">${on.map(viaRow).join('')}</div>` : empty(L('لا التزام عليك عن غيرك', 'Nothing outstanding'), L('كل المبالغ رجعت لأصحابها.', 'Everything has been returned.'))}${off.length ? `<details class="fin" ${ui.finShut ? '' : 'open'}><summary><span>${L('منتهي، رجعت لأصحابها', 'Finished, returned')}</span><span class="sm mute">${num(off.length)}</span></summary><div class="sheet">${off.map(viaRow).join('')}</div></details>` : ''}</div>`
      : `<div class="sec">${empty(L('لا يوجد شيء هنا', 'Nothing here yet'), L('مثال: أخذت 5,000 من أخوك وأعطيتها لصديقك. تسجلها هنا مرة واحدة، ونتابع لك من رجّع ومن باقي له.', 'Example: you took 5,000 from your brother and gave it to a friend. Record it once and track both sides.'))}</div>`) + `<button type="button" class="fab via" data-a="newVia">${ic('plus')}${L('مبلغ عن غيري', 'Add')}</button>`;
};
V.via = id => {
  const g = viaOf(id); if (!g) return null; const [k, txt] = viaState(g), done = k === 'done';
  const hist = Core.history(g.o).map(e => ({ ...e, leg: 'o' })).concat(Core.history(g.i).filter(e => e.t === 'pay').map(e => ({ ...e, leg: 'i' }))).sort((a, b) => a.date < b.date ? -1 : a.date > b.date ? 1 : a.o - b.o);
  const leg = (d, x, t) => `<button type="button" class="row" data-a="debt" data-x="${d.id}"><i class="spine via"></i><span class="m"><b>${t}</b>${x.next ? `${tag(x.status, x.next.days)} <span class="xs mute nw">${date(x.next.due)}</span>` : tag(x.status, 0)}${x.rows.length > 1 ? `<br><span class="xs mute">${L('مدفوع ', 'Paid ')}${num(x.rows.filter(r => !r.left).length + '/' + x.rows.length)}</span>` : ''}</span><span class="e">${money(x.left)}</span>${ic('go', 'flip')}</button>`;
  return top_(esc(nameOf(g.i)), { acts: ibtn('pdf', L('تصدير', 'Export') + ' PDF', 'pdf', 'via|' + id) + ibtn('editVia', L('تعديل', 'Edit'), 'edit', id), body: `<div class="hero"><span class="sub">${done ? txt : L('باقي أرجّعه إلى ', 'Still to return to ') + esc(nameOf(g.o))}</span><br>${money(done ? g.xo.total : g.xo.left)}</div><div class="bar2 viab"><i style="width:${g.xo.pct}%"></i></div>${viaChain(g)}` }) +
    (k === 'hold' || k === 'pocket' ? `<div class="sec"><div class="tip viat">${ic('flag')}<p>${txt}</p></div></div>` : '') +
    `<div class="sec"><div class="acts">${done ? '' : btn('viaPay', L('سجّل حركة', 'Record movement'), 'via', id, 'check')}${btn('viaTop', L('زاد المبلغ', 'Add to it'), 'q', id, 'plus')}${g.xi.left ? btn('remindWA', L('ذكّر ', 'Remind ') + esc(nameOf(g.i)), 'q', g.i.id, 'chat') : ''}</div></div>` +
    (g.o.note ? `<section class="sec"><div class="h"><h2>${L('ملاحظات', 'Notes')}</h2></div><div class="ledger-note" dir="auto">${esc(g.o.note)}</div></section>` : '') +
    `<section class="sec"><div class="h"><h2>${L('المواعيد', 'Dates')}</h2></div><div class="sheet">${leg(g.o, g.xo, L('أرجّعها إلى ', 'Return to ') + esc(nameOf(g.o)))}${leg(g.i, g.xi, L('أستلمها من ', 'Collect from ') + esc(nameOf(g.i)))}</div></section>
    <section class="sec"><div class="h"><h2>${L('سجل الحركة', 'History')}</h2></div><div class="sheet">${hist.map(e => `<div class="row"><i class="spine ${e.t === 'add' ? 'via' : e.leg === 'i' ? 'in' : 'out'}"></i><span class="m"><b>${e.t === 'add' ? ordAdd(e.n) : e.leg === 'i' ? L('وصلتني من ', 'Received from ') + esc(nameOf(g.i)) : L('سلّمتها إلى ', 'Returned to ') + esc(nameOf(g.o))}</b><span class="xs mute">${date(e.date)}</span>${e.note ? `<span class="note">${esc(e.note)}</span>` : ''}</span><span class="e ${e.t === 'add' ? 'via' : e.leg === 'i' ? 'in' : 'out'}">${num(Core.fmt(e.amount))}</span>${e.t === 'pay' || g.o.adds.length > 1 ? ibtn(e.t === 'add' ? 'delAdd' : 'delPay', L('حذف', 'Delete'), 'trash', (e.leg === 'i' ? g.i.id : g.o.id) + '|' + e.id, 'mute') : ''}</div>`).join('')}</div></section>
    <section class="sec"><div class="sheet menu">${menu('icsVia', 'cal', L('أضف المواعيد إلى التقويم', 'Add dates to calendar'), id)}${menu('viaSplit', 'people', L('افصلهما إلى مبلغين عاديين', 'Split into two normal records'), id)}${menu('delVia', 'trash', L('حذف', 'Delete'), id)}</div></section>`;
};

/* ————— النماذج ————— */
function viaForm(g, pre) {
  const t = now(), p = pre || {}, isNew = !g, st = { n: p.n || 1, every: p.every || 'm', open: false }, names = Core.people(S, t), one = isNew || g.o.adds.length < 2, canPick = NATIVE || (navigator.contacts && navigator.contacts.select);
  const who = (id, label, v) => field(label, `<div class="with"><input id="${id}" maxlength="80" autocomplete="off" value="${esc(v || '')}">${canPick ? `<button type="button" class="btn q" data-pick="${id}" aria-label="${L('من جهات الاتصال', 'From contacts')}">${ic('people')}</button>` : ''}</div>`) + `<div id="${id}-names"></div>`;
  const h = openSheet(isNew ? L('مبلغ عن غيري', 'Borrowed for someone') : L('تعديل', 'Edit'), `<div class="big-in"><input id="amount" inputmode="decimal" autocomplete="off" placeholder="0" value="${fv(g ? g.o.amount : p.amount)}" ${one ? '' : 'readonly style="opacity:.7"'} aria-label="${L('المبلغ', 'Amount')}"><span>${cur()}</span></div>
    ${who('from', L('أخذتها من (ترجّعها له)', 'Borrowed from (you return it to)'), g ? g.o.person : p.from)}${who('to', L('أعطيتها إلى', 'Given to'), g ? g.i.person : p.to)}
    ${isNew ? `<div class="f"><span>${L('متى ترجع؟', 'When is it due back?')}</span><div class="chips" id="plans"></div></div><div id="when"></div>` : `<p class="sm mute" style="margin-top:12px">${L('لتغيير المواعيد افتح «المواعيد» في صفحة المبلغ.', 'To change dates, open Dates on the record page.')}</p>`}
    ${field(L('ملاحظة', 'Note'), `<textarea id="note" maxlength="2000" placeholder="${L('سبب المبلغ أو ما اتفقتم عليه', 'Why, or what was agreed')}">${esc(g ? g.o.note : '')}</textarea>`, 1)}
    <details class="more"><summary>${L('تفاصيل أكثر', 'More details')}</summary>${field(L('هاتف من أعطيتها له', 'Phone of who got it'), `<input id="toph" type="tel" dir="ltr" maxlength="30" value="${esc(g ? g.i.phone : '')}" placeholder="05x xxx xxxx">`, 1)}${one ? field(L('تاريخ المبلغ', 'Date'), `<input id="date" type="date" value="${g ? g.o.date : t}">`) : ''}</details>`, `<button type="button" class="btn via" id="save">${isNew ? L('احفظ المبلغ', 'Save amount') : L('احفظ التعديل', 'Save changes')}</button>`, { focus: isNew && !p.amount ? '#amount' : '' }), q = s => h.querySelector(s);
  let first = p.due || Core.addMonths(t, 1);
  const chips = id => { const k = Core.nameKey(q('#' + id).value), l = names.filter(x => x.key !== k && (!k || x.key.includes(k))).slice(0, 10); q(`#${id}-names`).innerHTML = l.length && !names.some(x => x.key === k) ? `<div class="chips x picks">${l.map(x => `<button type="button" class="chip" data-for="${id}" data-name="${esc(x.name)}" data-ph="${esc(x.phone)}">${esc(x.name)}</button>`).join('')}</div>` : ''; };
  const plans = () => { if (!q('#plans')) return; q('#plans').innerHTML = [[1, L('مرة واحدة', 'Once')], [2, L('دفعتين', '2 payments')], [3, L('3 دفعات', '3')], [4, L('4 دفعات', '4')], [6, L('6 دفعات', '6')], [12, L('12 دفعة', '12')], [0, L('بدون موعد', 'No date')]].map(([v, l]) => `<button type="button" class="chip" data-n="${v}" aria-pressed="${st.open ? !v : v === st.n}">${l}</button>`).join('');
    q('#when').innerHTML = st.open ? '' : `<div class="${st.n > 1 ? 'two' : ''}">${field(st.n > 1 ? L('أول موعد', 'First due') : L('الموعد', 'Due'), `<input id="first" type="date" value="${first}">`)}${st.n > 1 ? field(L('الفترة', 'Every'), `<select id="every">${EVERY().map(([v, l]) => `<option value="${v}" ${v === st.every ? 'selected' : ''}>${l}</option>`).join('')}</select>`) : ''}</div><p class="sm mute" style="margin-top:8px">${L('الموعد للطرفين، وتقدر تغيّر موعد كل طرف بعد الحفظ.', 'Used for both sides; you can change each one after saving.')}</p>`; };
  plans(); if (isNew) { chips('from'); chips('to'); }
  h.addEventListener('click', e => {
    const b = e.target.closest('[data-n],[data-name],[data-pick]'); if (!b) return;
    if (b.dataset.n) { st.open = b.dataset.n === '0'; st.n = +b.dataset.n || 1; return plans(); }
    if (b.dataset.pick) return pickContact((nm, ph) => { q('#' + b.dataset.pick).value = nm; if (b.dataset.pick === 'to' && ph) q('#toph').value = ph; chips(b.dataset.pick); });
    q('#' + b.dataset.for).value = b.dataset.name; if (b.dataset.for === 'to' && b.dataset.ph) q('#toph').value = b.dataset.ph; chips(b.dataset.for);
  });
  h.addEventListener('input', e => { const x = e.target; if (x.id === 'from' || x.id === 'to') chips(x.id); else if (x.id === 'first' && Core.validDate(x.value)) first = x.value; else if (x.id === 'every') st.every = x.value; });
  q('#save').onclick = () => {
    const a = Core.toFils(q('#amount').value), from = q('#from').value.trim(), to = q('#to').value.trim(), note = q('#note').value.trim(), dt = q('#date') && Core.validDate(q('#date').value) ? q('#date').value : g ? g.o.date : t;
    if (!a) return fail(h, '#amount', L('اكتب المبلغ.', 'Enter the amount.'));
    if (!from) return fail(h, '#from', L('اكتب اسم من أخذت منه.', 'Enter who you borrowed from.'));
    if (!to) return fail(h, '#to', L('اكتب اسم من أعطيته.', 'Enter who you gave it to.'));
    if (Core.nameKey(from) === Core.nameKey(to)) return fail(h, '#to', L('لازم يكون شخصاً مختلفاً.', 'This must be a different person.'));
    if (q('#first') && !Core.validDate(q('#first').value)) return fail(h, '#first', L('اختر التاريخ.', 'Choose a date.'));
    closeSheet(true);
    if (isNew) { const id = Core.uid(), pair = Core.viaPair(id, a, from, to, dt, note, st.open ? null : Core.makeSched(a, st.n, first, st.every), st.every); pair[1].phone = q('#toph').value.trim(); if (cur_().v !== 'vias') { nav.length = 0; nav.push({ v: 'vias' }); } return change(() => { S.debts.unshift(...pair); }, L('حُفظ المبلغ', 'Amount saved')); }
    change(() => { const x = viaOf(g.id); x.o.person = from; x.i.person = to; x.i.phone = q('#toph').value.trim(); [x.o, x.i].forEach(d => { d.note = note; if (one) Core.setAmount(d, a, dt); }); }, L('حُفظ التعديل', 'Changes saved'));
  };
}
/* حركة: وصلتني، سلّمتها، أو الاثنين معاً */
function viaPayForm(g) {
  const A = nameOf(g.o), B = nameOf(g.i), held = g.xi.paid - g.xo.paid, st = { side: held > 0 ? 'o' : g.xi.left ? 'i' : 'o' };
  const h = openSheet(L('سجّل حركة', 'Record movement'), `<div class="opts" data-seg="side">${[['i', L('وصلتني من ', 'Received from ') + esc(B), g.xi.left], ['o', L('سلّمتها إلى ', 'Returned to ') + esc(A), g.xo.left], ['b', L('الاثنين: وصلت وسلّمتها', 'Both: received and returned'), Math.min(g.xi.left, g.xo.left)]].filter(x => x[2]).map(([v, l]) => `<button type="button" data-v="${v}" aria-pressed="${v === st.side}">${l}</button>`).join('')}</div><div class="big-in" style="margin-top:14px"><input id="amount" inputmode="decimal" aria-label="${L('المبلغ', 'Amount')}"><span>${cur()}</span></div><p id="left" class="sm mute" style="text-align:center;margin-top:8px"></p>${field(L('التاريخ', 'Date'), `<input id="date" type="date" value="${now()}">`)}${field(L('ملاحظة', 'Note'), `<input id="note" maxlength="300" placeholder="${L('تحويل، نقداً…', 'Transfer, cash…')}">`, 1)}`, `<button type="button" class="btn via" id="save">${L('سجّل', 'Record')}</button>`), q = s => h.querySelector(s);
  const max = () => st.side === 'i' ? g.xi.left : st.side === 'o' ? g.xo.left : Math.min(g.xi.left, g.xo.left), sug = () => { const f = x => x.next ? x.next.left : x.left; return Math.min(max(), st.side === 'i' ? f(g.xi) : st.side === 'o' ? (held > 0 ? held : f(g.xo)) : Math.min(f(g.xi), f(g.xo))); };
  const upd = () => { q('#amount').value = fv(sug()); q('#left').innerHTML = L('المتبقي ', 'Left ') + money(max()); }; upd(); wireSegs(h, st, upd);
  q('#save').onclick = () => {
    const a = Core.toFils(q('#amount').value), dt = Core.validDate(q('#date').value) ? q('#date').value : now(), note = q('#note').value.trim();
    if (!a) return fail(h, '#amount', L('اكتب المبلغ.', 'Enter the amount.')); if (a > max()) return fail(h, '#amount', L('أكبر من المتبقي: ', 'More than what’s left: ') + moneyT(max()));
    closeSheet(); native('haptic'); change(() => { const x = viaOf(g.id); if (st.side !== 'o') x.i.pays.push({ id: Core.uid(), date: dt, amount: a, note }); if (st.side !== 'i') x.o.pays.push({ id: Core.uid(), date: dt, amount: a, note }); }, viaDone(viaOf(g.id)) ? '' : L('سُجّلت ', 'Recorded ') + moneyT(a));
  };
}
/* تحويل مبلغ عادي مسجل إلى «عن غيري» */
function makeViaForm(d) {
  const out = d.dir === 'out', l = S.debts.filter(x => !x.via && x.dir !== d.dir && x.plan.type !== 'repeat' && x.amount === d.amount && x.adds.length === 1 && d.adds.length === 1 && Core.nameKey(x.person) !== Core.nameKey(d.person));
  const h = openSheet(out ? L('لمن أخذتها؟', 'Who was it for?') : L('ممن أخذتها؟', 'Who did you borrow it from?'), `${l.length ? `<p class="mute">${L('مبلغ مسجل عندك بنفس القيمة:', 'Already recorded with the same amount:')}</p><div class="sheet" style="margin-top:8px">${l.map(x => `<button type="button" class="row" data-link="${x.id}"><i class="spine ${x.dir}"></i><span class="m"><b>${esc(nameOf(x))}</b><span class="sm mute">${esc(x.title)}</span></span><span class="e">${money(x.amount)}</span></button>`).join('')}</div><p class="mute" style="margin-top:16px">${L('أو اكتب اسماً جديداً:', 'Or type a new name:')}</p>` : ''}${field(out ? L('أعطيتها إلى', 'Given to') : L('أخذتها من', 'Borrowed from'), `<input id="who" maxlength="80">`)}`, `<button type="button" class="btn via" id="save">${L('انقلها إلى «عن غيري»', 'Move to For others')}</button>`, l.length ? {} : { focus: '#who' });
  const fin = f => { closeSheet(); const id = Core.uid(); nav.length = 0; nav.push({ v: 'vias' }); change(() => f(debt(d.id), id), L('انتقل إلى «عن غيري»', 'Moved to For others')); };
  h.addEventListener('click', e => { const b = e.target.closest('[data-link]'); if (b) fin((a, id) => { const o = debt(b.dataset.link); a.via = o.via = id; o.adds[0].id = a.adds[0].id; }); });
  h.querySelector('#save').onclick = () => { const w = h.querySelector('#who').value.trim(); if (!w) return fail(h, '#who', L('اكتب الاسم.', 'Enter a name.')); if (Core.nameKey(w) === Core.nameKey(d.person)) return fail(h, '#who', L('لازم يكون شخصاً مختلفاً.', 'This must be a different person.')); fin((a, id) => { a.via = id; S.debts.unshift({ ...JSON.parse(JSON.stringify(a)), id: Core.uid(), dir: out ? 'in' : 'out', person: w, phone: '', pays: [] }); }); };
}
