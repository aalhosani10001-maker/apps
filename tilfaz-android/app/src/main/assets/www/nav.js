// تنقل الريموت: الأسهم تنقل التركيز لأقرب عنصر في الاتجاه، وموافق يضغطه
var Nav = {
  cur: null,
  onMove: null,
  all: function () {
    var root = document.getElementById('overlay');
    var scope = root.classList.contains('hidden') ? document.getElementById('app') : root;
    var els = scope.querySelectorAll('.f');
    var out = [];
    for (var i = 0; i < els.length; i++) {
      var r = els[i].getBoundingClientRect();
      if (r.width > 0 && r.height > 0) out.push(els[i]);
    }
    return out;
  },
  focus: function (el, noScroll) {
    if (!el) return;
    if (Nav.cur && Nav.cur !== el) Nav.cur.classList.remove('focus');
    Nav.cur = el;
    el.classList.add('focus');
    if (el.tagName === 'INPUT') { /* لوحة المفاتيح تظهر عند الضغط فقط */ }
    else if (document.activeElement && document.activeElement.tagName === 'INPUT') document.activeElement.blur();
    if (!noScroll) Nav.reveal(el);
    if (Nav.onMove) Nav.onMove(el);
  },
  reveal: function (el) {
    var p = el.parentElement;
    while (p && p !== document.body) {
      var cs = getComputedStyle(p);
      if (/(auto|scroll)/.test(cs.overflowY + cs.overflowX) && (p.scrollHeight > p.clientHeight || p.scrollWidth > p.clientWidth)) break;
      p = p.parentElement;
    }
    if (!p || p === document.body) return;
    var r = el.getBoundingClientRect(), pr = p.getBoundingClientRect(), pad = 24;
    if (r.top < pr.top + pad) p.scrollTop -= (pr.top + pad - r.top);
    else if (r.bottom > pr.bottom - pad) p.scrollTop += (r.bottom - pr.bottom + pad);
    if (r.left < pr.left + pad) p.scrollLeft -= (pr.left + pad - r.left);
    else if (r.right > pr.right - pad) p.scrollLeft += (r.right - pr.right + pad);
  },
  first: function (sel) {
    var scope = document.getElementById('overlay').classList.contains('hidden') ? document : document.getElementById('overlay');
    var el = scope.querySelector(sel || '.f');
    if (el) Nav.focus(el);
    return el;
  },
  ensure: function () {
    if (Nav.cur && document.body.contains(Nav.cur) && Nav.all().indexOf(Nav.cur) >= 0) return;
    var a = Nav.all();
    if (a.length) Nav.focus(a[0]);
  },
  move: function (dir) {
    Nav.ensure();
    var cur = Nav.cur;
    if (!cur) return;
    var c = cur.getBoundingClientRect();
    var cx = c.left + c.width / 2, cy = c.top + c.height / 2;
    var zone = Nav.zone(cur);
    var best = null, bestScore = 1e12, bestZ = null, bestZScore = 1e12;
    var els = Nav.all();
    for (var i = 0; i < els.length; i++) {
      var e = els[i];
      if (e === cur) continue;
      var r = e.getBoundingClientRect();
      var ex = r.left + r.width / 2, ey = r.top + r.height / 2;
      var main, ortho;
      // المسافة الجانبية بين الحدود (صفر إذا متداخلين) مع ميل بسيط للمركز
      var ox = Math.max(r.left, c.left) - Math.min(r.right, c.right), oy = Math.max(r.top, c.top) - Math.min(r.bottom, c.bottom);
      var gx = ox > 0 ? ox + Math.abs(ex - cx) * 0.15 : 0;
      var gy = oy > 0 ? oy + Math.abs(ey - cy) * 0.15 : 0;
      if (dir === 'left') { if (r.right > c.left + 2 && ex >= cx) continue; main = c.left - r.right; ortho = gy; }
      else if (dir === 'right') { if (r.left < c.right - 2 && ex <= cx) continue; main = r.left - c.right; ortho = gy; }
      else if (dir === 'up') { if (r.bottom > c.top + 2 && ey >= cy) continue; main = c.top - r.bottom; ortho = gx; }
      else { if (r.top < c.bottom - 2 && ey <= cy) continue; main = r.top - c.bottom; ortho = gx; }
      if (main < 0) main = 0;
      var score = main + ortho * 3;
      if (Nav.zone(e) === zone) { if (score < bestScore) { bestScore = score; best = e; } }
      else if (score < bestZScore) { bestZScore = score; bestZ = e; }
    }
    var target = best || bestZ;
    if (target) Nav.focus(target);
    return !!target;
  },
  zone: function (el) {
    var z = el.closest('[data-zone]');
    return z ? z.getAttribute('data-zone') : '';
  },
  ok: function () {
    var el = Nav.cur;
    if (!el) return;
    if (el.tagName === 'INPUT') { el.focus(); return; }
    el.click();
  }
};

document.addEventListener('keydown', function (e) {
  var k = e.key, code = e.keyCode;
  var typing = document.activeElement && document.activeElement.tagName === 'INPUT';
  if (typing) {
    if (k === 'Enter' || code === 13) { document.activeElement.blur(); e.preventDefault(); if (Nav.cur && Nav.cur.onenter) Nav.cur.onenter(); return; }
    if (k === 'ArrowUp' || k === 'ArrowDown') { document.activeElement.blur(); }
    else return;
  }
  var dir = { ArrowLeft: 'left', ArrowRight: 'right', ArrowUp: 'up', ArrowDown: 'down' }[k]
    || { 37: 'left', 39: 'right', 38: 'up', 40: 'down' }[code];
  if (dir) { e.preventDefault(); Nav.move(dir); return; }
  if (k === 'Enter' || code === 13 || code === 23) { e.preventDefault(); Nav.ok(); return; }
  if (k === 'Escape' || k === 'Backspace' || code === 8 || code === 27) { e.preventDefault(); if (window.tvBack) tvBack(); return; }
  if (k === 'ContextMenu' || k === 'm' || code === 82) { e.preventDefault(); if (window.tvKey) tvKey('menu'); }
});

// اللمس على الجوال
document.addEventListener('click', function (e) {
  var f = e.target.closest && e.target.closest('.f');
  if (f && f !== Nav.cur) Nav.focus(f, true);
}, true);
