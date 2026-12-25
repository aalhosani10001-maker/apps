/* محرك الحسابات — بلا واجهة، يُختبر وحده (tests/core.test.js). كل المبالغ بالفلس (عدد صحيح). */
(function (root) {
  'use strict';
  const AR = '٠١٢٣٤٥٦٧٨٩', FA = '۰۱۲۳۴۵۶۷۸۹';
  const digits = s => String(s == null ? '' : s).replace(/[٠-٩]/g, d => AR.indexOf(d)).replace(/[۰-۹]/g, d => FA.indexOf(d)).replace(/٫/g, '.').replace(/٬/g, ',');
  const toFils = s => { const n = parseFloat(digits(s).replace(/[,\s،]/g, '')); return isFinite(n) && n > 0 ? Math.round(n * 100) : 0; };
  const fmt = f => { const v = Math.abs(f), c = v % 100; return (f < 0 ? '-' : '') + Math.floor(v / 100).toString().replace(/\B(?=(\d{3})+$)/g, ',') + (c ? '.' + String(c).padStart(2, '0') : ''); };
  const uid = () => Date.now().toString(36) + Math.random().toString(36).slice(2, 7);

  const iso = d => d.getUTCFullYear() + '-' + String(d.getUTCMonth() + 1).padStart(2, '0') + '-' + String(d.getUTCDate()).padStart(2, '0');
  const D = s => new Date(s + 'T00:00:00Z');
  const validDate = s => /^\d{4}-\d{2}-\d{2}$/.test(s || '') && !isNaN(D(s)) && iso(D(s)) === s;
  const today = () => { const n = new Date(); return iso(new Date(Date.UTC(n.getFullYear(), n.getMonth(), n.getDate()))); };
  const addDays = (s, n) => { const d = D(s); d.setUTCDate(d.getUTCDate() + n); return iso(d); };
  const diff = (a, b) => Math.round((D(b) - D(a)) / 864e5);
  const addMonths = (s, n) => { const d = D(s), day = d.getUTCDate(); const r = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + n, 1)); const last = new Date(Date.UTC(r.getUTCFullYear(), r.getUTCMonth() + 1, 0)).getUTCDate(); r.setUTCDate(Math.min(day, last)); return iso(r); };
  const STEPS = { w: ['d', 7], '2w': ['d', 14], m: ['m', 1], '2m': ['m', 2], '3m': ['m', 3], '6m': ['m', 6], y: ['m', 12] };
  const addStep = (s, every, k) => { const [u, n] = STEPS[every] || STEPS.m; return u === 'd' ? addDays(s, n * k) : addMonths(s, n * k); };

  /** يقسم المبلغ على دفعات بلا ضياع فلس: الفرق يذهب للدفعة الأخيرة */
  function makeSched(total, n, first, every) {
    n = Math.max(1, Math.min(360, n | 0));
    let base = Math.floor(total / n / 100) * 100;
    if (base < 100) base = Math.floor(total / n);
    return Array.from({ length: n }, (_, i) => ({ due: addStep(first, every, i), amount: i === n - 1 ? total - base * (n - 1) : base }));
  }
  const sum = (a, f) => a.reduce((x, y) => x + f(y), 0);

  /** المتكرر (إيجار، فاتورة): كل ما فات + الموعد القادم فقط */
  function normRepeat(d, now) {
    if (d.plan.type !== 'repeat' || !(d.amount > 0)) return d;
    const paid = sum(d.pays, p => p.amount), tot = () => sum(d.sched, r => r.amount);
    if (!d.sched.length) d.sched.push({ due: d.plan.first, amount: d.amount });
    while (d.sched.length > 1 && d.sched[d.sched.length - 2].due > now && tot() - d.sched[d.sched.length - 1].amount > paid) d.sched.pop();
    let guard = 0;
    if (!d.ended) while ((d.sched[d.sched.length - 1].due <= now || paid >= tot()) && guard++ < 1200) d.sched.push({ due: addStep(d.plan.first, d.plan.every, d.sched.length), amount: d.amount });
    return d;
  }
  function stopRepeat(d, now) {
    const paid = sum(d.pays, p => p.amount); d.ended = true;
    while (d.sched.length && d.sched[d.sched.length - 1].due > now && sum(d.sched, r => r.amount) - d.sched[d.sched.length - 1].amount >= paid) d.sched.pop();
    return d;
  }

  /** الدفعات تُخصم من الأقدم للأحدث */
  function calc(d, now) {
    const total = d.plan.type === 'open' ? d.amount : sum(d.sched, r => r.amount);
    const paid = sum(d.pays, p => p.amount); let pool = paid;
    const rows = (d.plan.type === 'open' ? [] : d.sched).map((r, i) => {
      const p = Math.min(pool, r.amount); pool -= p; const left = r.amount - p, days = diff(now, r.due);
      return { i, due: r.due, amount: r.amount, paid: p, left, days, status: !left ? 'done' : days < 0 ? 'late' : days <= 7 ? 'soon' : 'ok' };
    });
    const left = Math.max(0, total - paid), next = rows.find(r => r.left > 0) || null;
    const late = sum(rows.filter(r => r.status === 'late'), r => r.left);
    const done = left === 0 && (d.plan.type !== 'repeat' || !!d.ended);
    return { total, paid, left, rows, next, late, over: Math.max(0, paid - total), status: done ? 'done' : next ? next.status : 'open', pct: total ? Math.min(100, Math.round(paid / total * 100)) : 0 };
  }

  /* ————— زيادة مبلغ على سجل موجود —————
     d.adds = المبالغ بالترتيب (الأول، الثاني…)، ومجموعها دائماً = d.amount */
  function sortAdds(d) { d.adds = d.adds.map((a, i) => [a, i]).sort((x, y) => x[0].date < y[0].date ? -1 : x[0].date > y[0].date ? 1 : x[1] - y[1]).map(x => x[0]); d.date = d.adds[0].date; d.amount = sum(d.adds, a => a.amount); }
  function refreshPlan(d) { d.sched.sort((a, b) => a.due < b.due ? -1 : a.due > b.due ? 1 : 0); d.plan.type = !d.sched.length ? 'open' : d.sched.length > 1 ? 'inst' : 'once'; if (d.sched.length) d.plan.first = d.sched[0].due; }
  /** how: 'open' بلا موعد | 'new' مواعيد خاصة بالمبلغ الجديد | 'all' إعادة تقسيم كل المتبقي */
  function topUp(d, add, how, n, first, every, now) {
    if (how === 'all') {
      const c = calc(d, now), kept = c.rows.filter(r => r.paid).map(r => ({ due: r.due < first ? r.due : first, amount: r.paid }));
      if (!c.rows.length && c.paid) kept.push({ due: d.date < first ? d.date : first, amount: Math.min(c.paid, c.total) });
      d.sched = kept.concat(makeSched(c.left + add.amount, n, first, every)); d.plan.every = every;
    } else if (how === 'new') { d.sched = d.sched.concat(makeSched(add.amount, n, first, every)); if (n > 1) d.plan.every = every; }
    d.adds.push(add); sortAdds(d); if (how !== 'open') refreshPlan(d); return d;
  }
  /** حذف مبلغ من السجل: يُحذف موعده، وإلا يُخصم من آخر المواعيد */
  function dropAdd(d, id) {
    const a = d.adds.find(x => x.id === id); if (!a || d.adds.length < 2) return d;
    let cut = a.amount; const same = d.sched.map(r => r.amount).lastIndexOf(cut); if (same >= 0 && d.sched.length > 1) { d.sched.splice(same, 1); cut = 0; } // الموعد الخاص بهذا المبلغ إن وُجد
    while (cut > 0 && d.sched.length) { const r = d.sched[d.sched.length - 1], m = Math.min(cut, r.amount); r.amount -= m; cut -= m; if (!r.amount) d.sched.pop(); }
    d.adds = d.adds.filter(x => x !== a); sortAdds(d); if (d.plan.type !== 'open') refreshPlan(d); return d;
  }
  /** «عن غيري»: مبلغ واحد = دينان مرتبطان، عليّ لصاحب المال ولي عند المستفيد. الزيادات تحمل نفس المعرّف في الاثنين */
  function viaPair(via, amount, from, to, date, note, sched, every) {
    const add = uid(), mk = (dir, person) => { const d = { id: uid(), dir, kind: 'debt', person, phone: '', title: '', note, amount, date, adds: [{ id: add, date, amount, note: '' }], plan: { type: 'open', first: date, every }, sched: (sched || []).map(r => ({ ...r })), pays: [], ended: false, via }; if (sched) refreshPlan(d); return d; };
    return [mk('out', from), mk('in', to)];
  }
  /** تغيير مبلغ سجل له زيادة واحدة مع إعادة توزيعه على نفس عدد المواعيد */
  function setAmount(d, amount, date) {
    if (amount !== d.amount && d.sched.length) { const n = d.sched.length, r = makeSched(amount, n, d.sched[0].due, d.plan.every); d.sched = d.sched.map((x, i) => ({ due: x.due, amount: r[i].amount })); }
    d.amount = amount; d.date = date; d.adds[0].amount = amount; d.adds[0].date = date;
  }
  /** زيادة على الطرفين: كل طرف حسب خطته */
  function viaTopUp(o, i, add, how, n, first, every, now) { [o, i].forEach(d => topUp(d, { ...add }, d.plan.type === 'open' && how === 'new' ? 'open' : d.plan.type !== 'open' && how === 'open' ? 'new' : how, n, first, every, now)); }
  /** إقفال المبلغ كامل بتاريخ محدد، fin تميّز دفعة الإقفال حتى يمكن الرجوع عنها */
  function finish(d, id, date, now, note) { const l = calc(d, now).left; if (l > 0) d.pays.push({ id, date, amount: l, note, fin: true }); return d; }
  function reopen(d) { d.pays = d.pays.filter(p => !p.fin); return d; }
  /** تاريخ آخر دفعة = تاريخ السداد أو الاستلام */
  const doneDate = d => d.pays.reduce((m, p) => p.date > m ? p.date : m, '');
  /** سجل الحركة: كل زيادة وكل دفعة مع المتبقي بعدها */
  function history(d) {
    let bal = 0, k = 0;
    return d.adds.map((a, i) => ({ t: 'add', date: a.date, amount: a.amount, note: a.note, id: a.id, o: i })).concat(d.pays.map((p, i) => ({ t: 'pay', date: p.date, amount: p.amount, note: p.note, id: p.id, o: 1e4 + i })))
      .sort((a, b) => a.date < b.date ? -1 : a.date > b.date ? 1 : a.o - b.o).map(e => { bal += e.t === 'add' ? e.amount : -e.amount; return { ...e, n: e.t === 'add' ? ++k : 0, balance: bal }; });
  }

  /** الجمعية: لكل دور مستلم، ومن دفع، وموقفي أنا */
  function circleCalc(c, now) {
    const n = c.turns.length, mine = c.turns.filter(t => t.me), rounds = c.turns.map((who, i) => {
      const payers = c.turns.filter(t => c.exempt ? t.id !== who.id : true);
      const due = addStep(c.start, c.every, i), missing = payers.filter(t => !c.pays[i + ':' + t.id]), myMissing = missing.filter(t => t.me);
      return { i, who, due, days: diff(now, due), payout: c.share * payers.length, payers, missing, myMissing, myDue: c.share * myMissing.length, received: c.got[i] || null, collected: c.share * (payers.length - missing.length) };
    });
    const closed = r => (c.role === 'manager' ? !r.missing.length && !!r.received : !r.myMissing.length && (!r.who.me || !!r.received));
    const focus = rounds.find(r => !closed(r)) || null;
    const myPaid = c.share * sum(rounds, r => r.payers.filter(t => t.me && c.pays[r.i + ':' + t.id]).length);
    const myGot = sum(rounds.filter(r => r.who.me && r.received), r => r.payout);
    const myTotal = c.share * sum(rounds, r => r.payers.filter(t => t.me).length);
    return { n, mine, rounds, focus, closed, myPaid, myGot, myTotal, position: myPaid - myGot, left: myTotal - myPaid, payout: rounds.length ? rounds[0].payout : 0, end: n ? rounds[n - 1].due : c.start, done: !focus && n > 0, myRounds: rounds.filter(r => r.who.me) };
  }

  /** كل المواعيد المالية القادمة والمتأخرة حتى تاريخ معيّن */
  function events(st, now, until) {
    const out = [];
    st.debts.forEach(d => calc(d, now).rows.forEach(r => { if (r.left && r.due <= until) out.push({ date: r.due, dir: d.dir, amount: r.left, days: r.days, person: d.person, title: d.title, type: 'debt', id: d.id, via: d.via || '', row: r.i, of: d.plan.type === 'inst' ? d.sched.length : 0 }); }));
    st.circles.forEach(c => circleCalc(c, now).rounds.forEach(r => {
      if (r.due > until) return;
      if (r.myDue) out.push({ date: r.due, dir: 'out', amount: r.myDue, days: r.days, person: c.name, title: '', type: 'circle', id: c.id, row: r.i, of: c.turns.length });
      if (r.who.me && !r.received) out.push({ date: r.due, dir: 'in', amount: r.payout, days: r.days, person: c.name, title: '', type: 'payout', id: c.id, row: r.i, of: c.turns.length });
    }));
    return out.sort((a, b) => a.date < b.date ? -1 : a.date > b.date ? 1 : b.amount - a.amount);
  }
  function totals(st, now) {
    const t = { in: 0, out: 0, inLate: 0, outLate: 0, circle: 0, viaIn: 0, viaOut: 0 };
    st.debts.forEach(d => { const c = calc(d, now); if (d.via) { t[d.dir === 'in' ? 'viaIn' : 'viaOut'] += c.left; return; } t[d.dir] += c.left; t[d.dir + 'Late'] += c.late; });
    st.circles.forEach(c => { t.circle += circleCalc(c, now).position; });
    return t;
  }
  function cashflow(st, now, months) {
    const m0 = now.slice(0, 8) + '01', list = Array.from({ length: months }, (_, i) => ({ key: addMonths(m0, i).slice(0, 7), in: 0, out: 0 }));
    events(st, now, addDays(addMonths(m0, months), -1)).forEach(e => { const k = e.date.slice(0, 7) < list[0].key ? list[0].key : e.date.slice(0, 7); const m = list.find(x => x.key === k); if (m) m[e.dir] += e.amount; });
    return list;
  }
  const nameKey = s => String(s || '').trim().toLowerCase().replace(/[\u064B-\u0652\u0640]/g, '').replace(/[أإآ]/g, 'ا').replace(/ة/g, 'ه').replace(/ى/g, 'ي').replace(/\s+/g, ' ');
  function people(st, now) {
    const m = new Map();
    st.debts.forEach(d => { const k = nameKey(d.person); if (!k) return; const p = m.get(k) || { key: k, name: d.person, phone: '', in: 0, out: 0, own: { in: 0, out: 0 }, debts: [], late: 0 }; const c = calc(d, now); p[d.dir] += c.left; if (!d.via) p.own[d.dir] += c.left; if (d.dir === 'in') p.late += c.late; if (d.phone) p.phone = d.phone; p.debts.push(d); m.set(k, p); });
    return [...m.values()].map(p => ({ ...p, net: p.in - p.out })).sort((a, b) => Math.abs(b.net) - Math.abs(a.net) || (a.name < b.name ? -1 : 1));
  }
  /** متى أخلص؟ مبلغ شهري ثابت، الأصغر أولاً (كرة الثلج). بلا فوائد. */
  function payoff(list, monthly) {
    if (!(monthly > 0)) return null;
    const q = list.filter(x => x.left > 0).map(x => ({ ...x })).sort((a, b) => a.left - b.left), res = []; let m = 0;
    if (sum(q, x => x.left) / monthly > 1200) return null;
    while (q.length) { m++; let b = monthly; while (b > 0 && q.length) { const p = Math.min(b, q[0].left); q[0].left -= p; b -= p; if (!q[0].left) res.push({ ...q.shift(), month: m }); } }
    return { months: m, order: res };
  }

  /* ————— الإضافة بالكتابة: «سلفت محمد 500 على 3 دفعات من يوم 25» ————— */
  const WORDS = { 'دفعتين': 2, 'قسطين': 2, 'فترتين': 2, 'مرتين': 2, 'ثلاث': 3, 'ثلاثة': 3, 'ثلاثه': 3, 'اربع': 4, 'اربعة': 4, 'اربعه': 4, 'خمس': 5, 'خمسة': 5, 'ست': 6, 'ستة': 6, 'سبع': 7, 'ثمان': 8, 'تسع': 9, 'عشر': 10, 'عشرة': 10 };
  function parseQuick(text, now) {
    // «أخذت من أخوي 5000 وعطيتها خالد» = مبلغ عن غيري
    const two = (' ' + text + ' ').match(/ (?:[أا]خذت|خذت|تسلفت|[أا]ستلفت) (?:من )?(.+?) و ?(?:عطيت|[أا]عطيت|سلفت)(?:ها|ه|هم)? (.+)/);
    if (two) { const a = parseQuick('تسلفت من ' + two[1], now), b = parseQuick('سلفت ' + two[2].replace(/^(?:[إا]لى|حق) |^ل(?=\S{3})/, ''), now); if (a.person && b.person) return { ...a, via: true, dir: 'out', amount: a.amount || b.amount, from: a.person, to: b.person, n: Math.max(a.n, b.n), due: a.due || b.due, every: a.every !== 'm' ? a.every : b.every, repeat: false }; }
    let s = ' ' + digits(text).replace(/[أإآ]/g, 'ا').replace(/[\u064B-\u0652]/g, '').replace(/[،؛!?؟]/g, ' ').replace(/(\d),(?=\d{3})/g, '$1').replace(/\s+/g, ' ') + ' ';
    const r = { dir: null, amount: 0, person: '', n: 1, every: 'm', due: null, repeat: false };
    const take = (re, fn) => { const m = s.match(re); if (m) { fn(m); s = s.replace(m[0], ' '); s = s.replace(/\s+/g, ' '); return true; } return false; };
    const num = w => WORDS[w] || parseInt(w, 10) || 0, NUM = '(\\d+|ثلاثة|ثلاثه|ثلاث|اربعة|اربعه|اربع|خمسة|خمس|ستة|ست|سبع|ثمان|تسع|عشرة|عشر)';
    take(/ (?:علي|ع) (دفعتين|قسطين|فترتين|مرتين) /, m => { r.n = num(m[1]); }) || take(/ على (دفعتين|قسطين|فترتين|مرتين) /, m => { r.n = num(m[1]); }) ||
      take(new RegExp(' (?:على |ع )?' + NUM + ' (?:دفعات|دفعه|دفعة|اقساط|قسط|فترات) '), m => { r.n = num(m[1]); }) ||
      take(new RegExp(' على ' + NUM + ' (?:شهور|اشهر|شهر) '), m => { r.n = num(m[1]); }) || take(/ (?:in|over) (\d+) (?:installments|payments|parts) /i, m => { r.n = +m[1]; }) || take(/ (\d+) (?:installments|payments) /i, m => { r.n = +m[1]; });
    take(/ (?:كل شهر|شهريا|monthly|every month) /i, () => { if (r.n === 1) r.repeat = true; }) || take(/ (?:كل اسبوع|اسبوعيا|weekly|every week) /i, () => { r.every = 'w'; if (r.n === 1) r.repeat = true; });
    const dm = (d, m, y) => { let Y = y ? (+y < 100 ? 2000 + +y : +y) : +now.slice(0, 4); let x = `${Y}-${String(m).padStart(2, '0')}-${String(d).padStart(2, '0')}`; if (!validDate(x)) return null; if (!y && x < now) x = (Y + 1) + x.slice(4); return x; };
    take(/ (?:يوم |من |في |بتاريخ |on )*(\d{1,2})[\/-](\d{1,2})(?:[\/-](\d{2,4}))? /i, m => { r.due = dm(m[1], m[2], m[3]); }) ||
      take(/ (?:بعد بكره|بعد بكرة|بعد باجر|عقب باجر) /, () => { r.due = addDays(now, 2); }) || take(/ (?:بكره|بكرة|باجر|غدا|tomorrow) /i, () => { r.due = addDays(now, 1); }) ||
      take(/ (?:بعد|عقب|in) (\d+) (?:يوم|ايام|days?) /i, m => { r.due = addDays(now, +m[1]); }) || take(/ (?:بعد|عقب|in) (\d+) (?:اسابيع|اسبوع|weeks?) /i, m => { r.due = addDays(now, 7 * m[1]); }) || take(/ (?:بعد|عقب|in) (\d+) (?:شهور|اشهر|شهر|months?) /i, m => { r.due = addMonths(now, +m[1]); }) ||
      take(/ (?:بعد|عقب) (اسبوعين|شهرين|يومين) /, m => { r.due = m[1] === 'اسبوعين' ? addDays(now, 14) : m[1] === 'يومين' ? addDays(now, 2) : addMonths(now, 2); }) ||
      take(/ (?:بعد اسبوع|عقب اسبوع|الاسبوع الجاي|الاسبوع القادم|next week) /i, () => { r.due = addDays(now, 7); }) ||
      take(/ (?:نهاية|نهايه|اخر) الشهر /, () => { r.due = addDays(addMonths(now.slice(0, 8) + '01', 1), -1); }) ||
      take(/ يوم (\d{1,2}) (?:من )?(?:الشهر الجاي|الشهر القادم|شهر الجاي) /, m => { const b = addMonths(now.slice(0, 8) + '01', 1); const x = b.slice(0, 8) + String(m[1]).padStart(2, '0'); if (validDate(x)) r.due = x; }) ||
      take(/ (?:بعد شهر|عقب شهر|الشهر الجاي|الشهر القادم|next month) /i, () => { r.due = addMonths(now, 1); }) ||
      take(/ (?:من )?(?:يوم|on the|on) (\d{1,2})(?:st|nd|rd|th)? /i, m => { let x = now.slice(0, 8) + String(m[1]).padStart(2, '0'); if (!validDate(x) || x < now) { x = addMonths(now.slice(0, 8) + '01', 1).slice(0, 8) + String(m[1]).padStart(2, '0'); } if (validDate(x)) r.due = x; });
    take(/ (\d+(?:\.\d+)?) ?(الاف|الف|k)?(?: (?:درهم|دراهم|د\.ا|aed|dhs?|dirhams?))? /i, m => { r.amount = Math.round(+m[1] * (m[2] ? 1000 : 1) * 100); }) || take(/ (الفين|الف|مية|ميه|ميتين)(?: درهم)? /, m => { r.amount = { 'الفين': 2000, 'الف': 1000, 'مية': 100, 'ميه': 100, 'ميتين': 200 }[m[1]] * 100; });
    const inR = / (سلفت|سلفته|عطيت|اعطيت|اطلب|اطالب|ابي من|لي عند|لي على|لي|عليه|عليها|يدين لي|lent|owes me|owes|gave) /i, outR = / (تسلفت|استلفت|اخذت|خذت|يطلبني|تطلبني|يطالبني|علي|اسدد|ادفع|borrowed|i owe|owe|pay) /i;
    const mo = s.match(outR), mi = s.match(inR);
    if (/ i owe /i.test(s)) r.dir = 'out'; else if (/ owes me /i.test(s)) r.dir = 'in'; else if (/ لي على /.test(s)) r.dir = 'in'; else if (mo && (!mi || mo.index <= mi.index)) r.dir = 'out'; else if (mi) r.dir = 'in';
    const stop = new Set('سلفت سلفته عطيت اعطيت اطلب اطالب ابي لي عند على عليه عليها يدين تسلفت استلفت اخذت خذت يطلبني تطلبني يطالبني علي اسدد ادفع من في الى يوم مبلغ درهم دراهم دين قسط دفعات و ترجع يرجع يرجعها ارجع ارجعها يدفع تدفع lent borrowed owes owe me i from to pay gave aed dhs dirhams dirham on the for and by يبدا تبدا'.split(' '));
    const orig = text.trim().split(/[\s،,]+/), norm = w => digits(w).replace(/[أإآ]/g, 'ا').replace(/[\u064B-\u0652]/g, '');
    const words = s.trim().split(' ').filter(w => w && !stop.has(w.toLowerCase()) && !/^\d/.test(w)).slice(0, 3).map(w => orig.find(o => norm(o) === w) || w);
    if (words.length) { words[0] = words[0].length > 3 ? words[0].replace(/^لل(?=.{3})/, 'ال') : words[0]; if (r.dir === 'out' && /^ل(?=(محمد|احمد|خالد|علي|سالم|عبد|سعيد|ناصر|راشد|حمد|يوسف|فاطم|مريم|بو|ام))/.test(norm(words[0]))) words[0] = words[0].slice(1); }
    r.person = words.join(' ');
    return r;
  }

  /* ————— ملفات خارجة ————— */
  const icsEsc = s => String(s).replace(/([\\;,])/g, '\\$1').replace(/\r?\n/g, '\\n');
  function ics(list) {
    const out = ['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//LiWalay//AR', 'CALSCALE:GREGORIAN'];
    list.forEach(e => out.push('BEGIN:VEVENT', 'UID:' + e.uid + '@liwalay', 'DTSTAMP:' + new Date().toISOString().replace(/[-:]/g, '').slice(0, 15) + 'Z', 'DTSTART;VALUE=DATE:' + e.date.replace(/-/g, ''), 'DTEND;VALUE=DATE:' + addDays(e.date, 1).replace(/-/g, ''), 'SUMMARY:' + icsEsc(e.text), 'BEGIN:VALARM', 'ACTION:DISPLAY', 'DESCRIPTION:' + icsEsc(e.text), 'TRIGGER:PT9H', 'END:VALARM', 'END:VEVENT'));
    return out.concat('END:VCALENDAR').join('\r\n');
  }
  // حماية من تنفيذ المعادلات عند فتح الملف في الجداول
  const cell = v => { let s = String(v == null ? '' : v); if (/^[=+\-@\t]/.test(s) && isNaN(s)) s = "'" + s; return '"' + s.replace(/"/g, '""') + '"'; };
  const csv = rows => '\uFEFF' + rows.map(r => r.map(cell).join(',')).join('\r\n');

  /** ينظّف أي ملف مستورد حتى لا يكسر التطبيق */
  function clean(raw) {
    if (!raw || typeof raw !== 'object' || !Array.isArray(raw.debts) || !Array.isArray(raw.circles)) return null;
    const S = (v, m = 500) => typeof v === 'string' ? v.slice(0, m) : typeof v === 'number' ? String(v) : '', N = v => Number.isFinite(v) && v > 0 ? Math.round(v) : 0, dt = (v, f) => validDate(v) ? v : f, now = today();
    const idOk = v => /^[\w-]{1,40}$/.test(v || '') ? v : uid(), ev = v => STEPS[v] ? v : 'm';
    const debts = raw.debts.filter(d => d && N(d.amount)).map(d => {
      const p = d.plan || {}, type = ['once', 'inst', 'repeat', 'open'].includes(p.type) ? p.type : 'open', first = dt(p.first, now);
      let sched = (Array.isArray(d.sched) ? d.sched : []).filter(r => r && validDate(r.due) && N(r.amount)).map(r => ({ due: r.due, amount: N(r.amount) }));
      if (type !== 'open' && !sched.length) sched = makeSched(N(d.amount), 1, first, 'm');
      const date = dt(d.date, now); let adds = (Array.isArray(d.adds) ? d.adds : []).filter(x => x && N(x.amount)).map(x => ({ id: idOk(x.id), date: dt(x.date, date), amount: N(x.amount), note: S(x.note, 300) }));
      if (!adds.length || (type === 'repeat' && adds.length > 1) || sum(adds, x => x.amount) !== N(d.amount)) adds = [{ id: uid(), date, amount: N(d.amount), note: '' }]; // سجلات النسخة 1.0
      return { adds, id: idOk(d.id), dir: d.dir === 'in' ? 'in' : 'out', kind: d.kind === 'due' ? 'due' : 'debt', person: S(d.person, 80), phone: S(d.phone, 30), title: S(d.title, 120), note: S(d.note, 2000), amount: N(d.amount), date, plan: { type, first, every: ev(p.every) }, sched, ...(/^[\w-]{1,40}$/.test(d.via || '') && type !== 'repeat' ? { via: d.via } : {}), pays: (Array.isArray(d.pays) ? d.pays : []).filter(x => x && N(x.amount)).map(x => ({ id: idOk(x.id), date: dt(x.date, now), amount: N(x.amount), note: S(x.note, 300), ...(x.fin === true ? { fin: true } : {}) })), ended: !!d.ended };
    });
    // الارتباط صحيح فقط إذا كان طرفاً واحداً في كل جهة، وإلا يرجع كل واحد مبلغاً عادياً
    debts.forEach(d => { if (!d.via) return; const g = debts.filter(x => x.via === d.via); if (g.length !== 2 || g[0].dir === g[1].dir) g.forEach(x => { delete x.via; }); });
    const circles = raw.circles.filter(c => c && N(c.share) && Array.isArray(c.turns) && c.turns.length).map(c => {
      const turns = c.turns.slice(0, 120).filter(Boolean).map(t => ({ id: idOk(t.id), name: S(t.name, 80), phone: S(t.phone, 30), me: !!t.me })), ids = new Set(turns.map(t => t.id)), pays = {}, got = {};
      Object.entries(c.pays || {}).forEach(([k, v]) => { const [i, t] = k.split(':'); if (/^\d+$/.test(i) && ids.has(t) && validDate(v)) pays[k] = v; });
      Object.entries(c.got || {}).forEach(([k, v]) => { if (/^\d+$/.test(k) && validDate(v)) got[k] = v; });
      return { id: idOk(c.id), name: S(c.name, 80), share: N(c.share), start: dt(c.start, now), every: ev(c.every), role: c.role === 'manager' ? 'manager' : 'member', exempt: !!c.exempt, note: S(c.note, 2000), turns, pays, got };
    });
    return { v: 1, settings: raw.settings && typeof raw.settings === 'object' ? raw.settings : {}, debts, circles };
  }

  root.Core = { digits, toFils, fmt, uid, today, validDate, addDays, addMonths, addStep, diff, makeSched, normRepeat, stopRepeat, topUp, viaPair, setAmount, viaTopUp, dropAdd, history, finish, reopen, doneDate, calc, circleCalc, events, totals, cashflow, nameKey, people, payoff, parseQuick, ics, csv, clean, sum };
  if (typeof module !== 'undefined') module.exports = root.Core;
})(typeof window !== 'undefined' ? window : globalThis);
