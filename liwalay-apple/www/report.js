'use strict';
/* تقارير الطباعة وملفات البي دي إف */
const stTag = (s, d) => `<span class="tag ${s}">${s === 'done' ? L('مسدد', 'Paid') : s === 'open' ? L('بدون موعد', 'No date') : s === 'late' || d <= 7 ? when(d) : L('قادم', 'Upcoming')}</span>`;
const R = {
  head(title, sub) { return `<div class="ph"><div><h1>${esc(title)}</h1><div>${esc(sub || '')}</div></div><div>${S.settings.name ? esc(S.settings.name) + '<br>' : ''}${L('تاريخ التقرير', 'Report date')}<br>${date(now())}</div></div>`; },
  foot() { return `<div class="ft">${L('أُعد بتطبيق لي وعليّ. المبالغ بالدرهم الإماراتي.', 'Prepared with the Li w Alay app. Amounts in UAE dirhams (AED).')}</div>`; },
  sums(a) { return `<div class="sums">${a.map(([k, v, c]) => `<div class="${c || ''}">${k}<b>${money(v)}</b></div>`).join('')}</div>`; },
  noteRow(n, c) { return n ? `<tr class="nt"><td colspan="${c}"><span class="note">${esc(n)}</span></td></tr>` : ''; },
  planText(d) { return d.plan.type === 'open' ? L('بدون موعد', 'No date') : d.plan.type === 'repeat' ? everyName(d.plan.every) : parts(d.sched.length); },
  finished(list) {
    if (!list.length) return ''; const l = [...list].sort((a, b) => Core.doneDate(a) < Core.doneDate(b) ? 1 : -1);
    return `<h2>${L('المنتهي', 'Finished')}</h2><table><thead><tr><th>${L('الاسم', 'Name')}</th><th>${L('السبب', 'For')}</th><th>${L('الحالة', 'Status')}</th><th>${L('التاريخ', 'Date')}</th><th class="num">${L('المبلغ', 'Amount')}</th></tr></thead><tbody>${l.map(d => `<tr class="${d.note ? 'has' : ''}"><td><b>${esc(d.person || d.title)}</b></td><td>${esc(d.person ? d.title : '')}</td><td><span class="tag done">${doneWord(d)}</span></td><td>${Core.doneDate(d) ? date(Core.doneDate(d)) : ''}</td><td class="num">${num(Core.fmt(Core.calc(d, now()).total))}</td></tr>${R.noteRow(d.note, 5)}`).join('')}</tbody></table>`;
  },
  debts(list, title) {
    list = list.filter(d => !isDone(d));
    if (!list.length) return '';
    const c = list.map(d => [d, Core.calc(d, now())]);
    return `<h2>${title}</h2><table><thead><tr><th>${L('الاسم', 'Name')}</th><th>${L('السبب', 'For')}</th><th>${L('الدفعات', 'Plan')}</th><th>${L('الموعد القادم', 'Next due')}</th><th class="num">${L('المبلغ', 'Amount')}</th><th class="num">${L('المدفوع', 'Paid')}</th><th class="num">${L('المتبقي', 'Left')}</th></tr></thead><tbody>${c.map(([d, x]) => `<tr class="${d.note ? 'has' : ''}"><td><b>${esc(d.person || d.title)}</b></td><td>${esc(d.person ? d.title : '')}</td><td>${R.planText(d)}</td><td>${x.next ? date(x.next.due) + '<br>' : ''}${stTag(x.status, x.next ? x.next.days : 0)}</td><td class="num">${num(Core.fmt(x.total))}</td><td class="num">${num(Core.fmt(x.paid))}</td><td class="num">${num(Core.fmt(x.left))}</td></tr>${R.noteRow(d.note, 7)}`).join('')}</tbody><tfoot><tr><td colspan="4">${L('المجموع', 'Total')}</td><td class="num">${num(Core.fmt(Core.sum(c, y => y[1].total)))}</td><td class="num">${num(Core.fmt(Core.sum(c, y => y[1].paid)))}</td><td class="num">${num(Core.fmt(Core.sum(c, y => y[1].left)))}</td></tr></tfoot></table>`;
  },
  circles() {
    if (!S.circles.length) return '';
    return `<h2>${L('الجمعيات', 'Savings circles')}</h2><table><thead><tr><th>${L('الجمعية', 'Circle')}</th><th>${L('المدة', 'Period')}</th><th>${L('دوري', 'My turn')}</th><th class="num">${L('القسط', 'Share')}</th><th class="num">${L('دفعت', 'Paid')}</th><th class="num">${L('استلمت', 'Received')}</th><th class="num">${L('باقي عليّ', 'Left to pay')}</th></tr></thead><tbody>${S.circles.map(c => { const x = Core.circleCalc(c, now()); return `<tr class="${c.note ? 'has' : ''}"><td><b>${esc(c.name)}</b></td><td>${date(c.start)}<br>${date(x.end)}</td><td>${x.myRounds.map(r => `${r.i + 1} (${date(r.due)})`).join('<br>') || '—'}</td><td class="num">${num(Core.fmt(c.share))}</td><td class="num">${num(Core.fmt(x.myPaid))}</td><td class="num">${num(Core.fmt(x.myGot))}</td><td class="num">${num(Core.fmt(x.left))}</td></tr>${R.noteRow(c.note, 7)}`; }).join('')}</tbody></table>`;
  },
  upcoming() {
    const ev = Core.events(S, now(), Core.addDays(now(), 60)); if (!ev.length) return '';
    return `<h2>${L('المواعيد المتأخرة وخلال 60 يوماً', 'Overdue and next 60 days')}</h2><table><thead><tr><th>${L('التاريخ', 'Date')}</th><th>${L('البيان', 'Details')}</th><th>${L('الحالة', 'Status')}</th><th class="num">${L('لي', 'In')}</th><th class="num">${L('عليّ', 'Out')}</th></tr></thead><tbody>${ev.map(e => `<tr><td>${date(e.date)}</td><td>${esc(e.person || e.title)}${e.person && e.title ? ' <span class="mute">' + esc(e.title) + '</span>' : ''}${e.of ? ` <span class="mute">(${e.row + 1}/${e.of})</span>` : ''}</td><td>${stTag(e.days < 0 ? 'late' : e.days <= 7 ? 'soon' : 'ok', e.days)}</td><td class="num in">${e.dir === 'in' ? num(Core.fmt(e.amount)) : ''}</td><td class="num out">${e.dir === 'out' ? num(Core.fmt(e.amount)) : ''}</td></tr>`).join('')}</tbody></table>`;
  },
  history(d) {
    if (d.plan.type === 'repeat' || d.adds.length < 2) return '';
    return `<h2>${L('سجل المبالغ', 'Amount history')}${d.title ? '، ' + esc(d.title) : ''}</h2><table><thead><tr><th>${L('التاريخ', 'Date')}</th><th>${L('البيان', 'Details')}</th><th class="num">${L('زيادة', 'Added')}</th><th class="num">${L('مدفوع', 'Paid')}</th><th class="num">${L('المتبقي بعدها', 'Balance')}</th></tr></thead><tbody>${Core.history(d).map(e => `<tr><td>${date(e.date)}</td><td><b>${e.t === 'add' ? ordAdd(e.n) : L('دفعة', 'Payment')}</b> <span class="mute">${esc(e.note)}</span></td><td class="num">${e.t === 'add' ? num(Core.fmt(e.amount)) : ''}</td><td class="num">${e.t === 'pay' ? num(Core.fmt(e.amount)) : ''}</td><td class="num">${num(Core.fmt(e.balance))}</td></tr>`).join('')}</tbody></table>`;
  },
  debtFull(d) {
    const x = Core.calc(d, now());
    return `${R.history(d)}${x.rows.length ? `<h2>${L('جدول الدفعات', 'Schedule')}</h2><table><thead><tr><th>#</th><th>${L('الموعد', 'Due')}</th><th>${L('الحالة', 'Status')}</th><th class="num">${L('المبلغ', 'Amount')}</th><th class="num">${L('المدفوع', 'Paid')}</th><th class="num">${L('المتبقي', 'Left')}</th></tr></thead><tbody>${x.rows.map(r => `<tr><td>${r.i + 1}</td><td>${date(r.due)}</td><td>${stTag(r.status, r.days)}</td><td class="num">${num(Core.fmt(r.amount))}</td><td class="num">${num(Core.fmt(r.paid))}</td><td class="num">${num(Core.fmt(r.left))}</td></tr>`).join('')}</tbody></table>` : ''}${d.pays.length && !R.history(d) ? `<h2>${L('سجل الدفع', 'Payments made')}</h2><table><thead><tr><th>${L('التاريخ', 'Date')}</th><th>${L('ملاحظة', 'Note')}</th><th class="num">${L('المبلغ', 'Amount')}</th></tr></thead><tbody>${[...d.pays].sort((a, b) => a.date < b.date ? -1 : 1).map(p => `<tr><td>${date(p.date)}</td><td>${esc(p.note)}</td><td class="num">${num(Core.fmt(p.amount))}</td></tr>`).join('')}</tbody></table>` : ''}`;
  },
  build(kind, id, withPaid) {
    const t = now(), tot = Core.totals(S, t), act = () => true, fin = dir => withPaid ? R.finished(S.debts.filter(d => isDone(d) && (!dir || d.dir === dir))) : '', inn = S.debts.filter(d => d.dir === 'in' && act(d)), out = S.debts.filter(d => d.dir === 'out' && act(d));
    const byDate = (a, b) => ((Core.calc(a, t).next || {}).due || '9') < ((Core.calc(b, t).next || {}).due || '9') ? -1 : 1; inn.sort(byDate); out.sort(byDate);
    if (kind === 'in') return R.head(L('كشف المبالغ التي لي', 'Money owed to me')) + R.sums([[L('إجمالي ما لي', 'Total owed to me'), tot.in, 'i'], [L('المتأخر منه', 'Overdue'), tot.inLate, 'o']]) + R.debts(inn, L('التفاصيل', 'Details')) + fin('in') + R.foot();
    if (kind === 'out') return R.head(L('كشف المبالغ التي عليّ', 'Money I owe')) + R.sums([[L('إجمالي ما عليّ', 'Total I owe'), tot.out, 'o'], [L('المتأخر منه', 'Overdue'), tot.outLate, 'o']]) + R.debts(out, L('التفاصيل', 'Details')) + fin('out') + R.foot();
    if (kind === 'debt') { const d = S.debts.find(x => x.id === id), x = Core.calc(d, t); return R.head(d.person || d.title, (d.dir === 'in' ? L('مبلغ لي', 'Owed to me') : L('مبلغ عليّ', 'I owe')) + (d.person && d.title ? ' — ' + d.title : '')) + R.sums([[L('المبلغ', 'Amount'), x.total], [L('المدفوع', 'Paid'), x.paid, 'i'], [L('المتبقي', 'Left'), x.left, 'o']]) + (d.note ? `<h2>${L('ملاحظات', 'Notes')}</h2><p class="note">${esc(d.note)}</p>` : '') + R.debtFull(d) + R.foot(); }
    if (kind === 'person') { const p = Core.people(S, t).find(x => x.key === id), a = p.debts.filter(d => d.dir === 'in'), b = p.debts.filter(d => d.dir === 'out'); return R.head(L('كشف حساب ', 'Statement: ') + p.name) + R.sums([[L('لي عنده', 'Owes me'), p.in, 'i'], [L('له عندي', 'I owe'), p.out, 'o'], [p.net >= 0 ? L('الصافي لي', 'Net to me') : L('الصافي عليّ', 'Net I owe'), Math.abs(p.net), 'g']]) + R.debts(a, L('لي عنده', 'Owes me')) + R.debts(b, L('له عندي', 'I owe')) + R.finished(p.debts.filter(isDone)) + p.debts.map(R.history).join('') + R.foot(); }
    if (kind === 'circle') {
      const c = S.circles.find(x => x.id === id), x = Core.circleCalc(c, t), m = c.role === 'manager';
      return R.head(circleName(c.name), `${cnt(x.n, 'دور واحد', 'دورين', 'أدوار', 'دوراً', 'turn', 'turns')}، ${everyName(c.every)}`) + R.sums([[L('القسط', 'Share'), c.share], [L('مبلغ الاستلام', 'Payout'), x.payout, 'i'], [L('دفعت حتى الآن', 'Paid so far'), x.myPaid, 'g']]) + (c.note ? `<h2>${L('ملاحظات', 'Notes')}</h2><p class="note">${esc(c.note)}</p>` : '') +
        `<h2>${L('جدول الأدوار', 'Turns')}</h2><table><thead><tr><th>#</th><th>${L('التاريخ', 'Date')}</th><th>${L('المستلم', 'Receives')}</th><th class="num">${L('المبلغ', 'Amount')}</th><th>${m ? L('الدافعون', 'Paid in') : L('قسطي', 'My share')}</th><th>${L('الاستلام', 'Payout')}</th></tr></thead><tbody>${x.rounds.map(r => `<tr><td>${r.i + 1}</td><td>${date(r.due)}</td><td><b>${esc(r.who.name)}</b>${r.who.me && r.who.name !== L('أنا', 'Me') ? ` <span class="tag soon">${L('أنا', 'Me')}</span>` : ''}</td><td class="num">${num(Core.fmt(r.payout))}</td><td>${m ? num((r.payers.length - r.missing.length) + '/' + r.payers.length) : r.payers.some(q => q.me) ? stTag(r.myMissing.length ? r.days < 0 ? 'late' : 'ok' : 'done', r.days) : '—'}</td><td>${r.received ? date(r.received) : m || r.who.me ? L('لم يُسلّم', 'Pending') : '—'}</td></tr>`).join('')}</tbody></table>` + R.foot();
    }
    return R.head(L('كشف الديون والمستحقات', 'Debts and dues statement')) + R.sums([[L('لي', 'Owed to me'), tot.in, 'i'], [L('عليّ', 'I owe'), tot.out, 'o'], [tot.in >= tot.out ? L('الصافي لي', 'Net to me') : L('الصافي عليّ', 'Net I owe'), Math.abs(tot.in - tot.out), 'g']]) + R.upcoming() + R.debts(inn, L('لي عند الناس', 'Owed to me')) + R.debts(out, L('عليّ للناس', 'I owe')) + R.circles() + fin() + R.foot();
  }
};
async function makePDF(kind, id, withPaid) {
  const p = document.getElementById('paper'); p.innerHTML = R.build(kind, id, withPaid);
  const h = p.querySelector('h1').textContent.replace(/[^\p{L}\p{N} ]/gu, ' ').trim(), name = `${h} ${now()}`;
  await Promise.all(['400 14px Plex', '600 14px Plex', '600 14px Alex'].map(f => document.fonts.load(f, 'أبج 123'))).catch(() => {});
  if (NATIVE) return native('pdf', { name });
  const old = document.title; document.title = name;
  const done = () => { document.title = old; window.removeEventListener('afterprint', done); }; window.addEventListener('afterprint', done);
  window.print();
}
