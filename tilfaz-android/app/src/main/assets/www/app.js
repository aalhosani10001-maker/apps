// الواجهة: التبويبات والقوائم والتفاصيل والإعدادات
var D = null;            // بيانات الاشتراك المفعّل
var view = { tab: 'live', cat: { live: '*', movies: '*', series: '*' } };
var PAGE = 120;          // عدد العناصر في كل دفعة عرض
var $ = function (id) { return document.getElementById(id); };

function esc(s) { return String(s == null ? '' : s).replace(/[&<>"']/g, function (c) { return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]; }); }
function el(html) { var t = document.createElement('div'); t.innerHTML = html.trim(); return t.firstChild; }
function toast(msg) { var t = $('toast'); t.textContent = msg; t.classList.remove('hidden'); clearTimeout(toast.t); toast.t = setTimeout(function () { t.classList.add('hidden'); }, 2600); }
function busy(on, text) { $('loading').classList.toggle('hidden', !on); $('loadingText').textContent = text || T('loading'); }
function fmtDate(ms) { var d = new Date(ms); return d.getFullYear() + '/' + (d.getMonth() + 1) + '/' + d.getDate(); }
function fmtTime(ms) { var d = new Date(ms); var h = d.getHours(), m = d.getMinutes(); return (h < 10 ? '0' : '') + h + ':' + (m < 10 ? '0' : '') + m; }

var TABS = [
  ['live', '📺'], ['movies', '🎬'], ['series', '🎞'], ['favorites', '★'], ['search', '🔍'], ['settings', '⚙']
];

function renderTabs() {
  var box = $('tabs'); box.innerHTML = '';
  box.setAttribute('data-zone', 'side');
  TABS.forEach(function (t) {
    var e = el('<div class="tab f' + (view.tab === t[0] ? ' on' : '') + '"><span class="ic">' + t[1] + '</span><span>' + T(t[0]) + '</span></div>');
    e.onclick = function () { if (view.tab !== t[0]) { view.tab = t[0]; render(); } focusMain(); };
    e.setAttribute('data-tab', t[0]);
    box.appendChild(e);
  });
  var a = Store.active();
  $('acctName').innerHTML = a ? esc(a.name || Xtream.base(a.server || a.url || '')) +
    (a.info && a.info.exp ? '<br>' + T('expires') + ': <span dir="ltr">' + fmtDate(a.info.exp) + '</span>' : '') : '';
  document.querySelector('.brand .name').textContent = T('appName');
}

function focusMain() {
  var m = $('main');
  var e = m.querySelector('.cat.on.f') || m.querySelector('.f');
  if (e) Nav.focus(e);
}

function render() {
  applyDir();
  renderTabs();
  var m = $('main'); m.innerHTML = '';
  Nav.onMove = null;
  if (!Store.active() && view.tab !== 'settings') return renderEmptyAccount(m);
  if (!D && view.tab !== 'settings') return;
  ({ live: renderLive, movies: renderMovies, series: renderSeries, favorites: renderFavs, search: renderSearch, settings: renderSettings })[view.tab](m);
}

function head(title, sub) { return '<div class="head"><h1>' + esc(title) + '</h1>' + (sub ? '<span class="sub">' + esc(sub) + '</span>' : '') + '</div>'; }

function renderEmptyAccount(m) {
  m.innerHTML = head(T('appName')) + '<div class="empty" style="white-space:pre-line">' + esc(T('noAccount')) +
    '<br><br><button class="btn pri f" id="goSet">' + T('goSettings') + '</button></div>';
  $('goSet').onclick = function () { view.tab = 'settings'; render(); focusMain(); };
}

// ———— قائمة التصنيفات + محتوى ————
function catColumn(kind, cats, items, onPick) {
  var counts = {};
  items.forEach(function (x) { counts[x.cat] = (counts[x.cat] || 0) + 1; });
  var col = el('<div class="cats" data-zone="cats"></div>');
  var list = [{ id: '*', name: T('all'), n: items.length }];
  if (kind !== 'series' || D.type === 'xtream') list.push({ id: '♥', name: T('favorites'), n: Object.keys(Store.favMap(kindKey(kind))).length });
  cats.forEach(function (c) { if (counts[c.id]) list.push({ id: c.id, name: c.name, n: counts[c.id] }); });
  list.forEach(function (c) {
    var e = el('<div class="cat f' + (view.cat[kind] === c.id ? ' on' : '') + '"><span>' + esc(c.name) + '</span><span class="n">' + c.n + '</span></div>');
    e.onclick = function () {
      view.cat[kind] = c.id;
      col.querySelectorAll('.cat').forEach(function (x) { x.classList.remove('on'); });
      e.classList.add('on');
      onPick();
    };
    col.appendChild(e);
  });
  return col;
}
function kindKey(kind) { return kind === 'movies' ? 'movie' : kind === 'series' ? 'series' : 'live'; }
function filtered(kind, items) {
  var c = view.cat[kind];
  if (c === '*') return items;
  if (c === '♥') { var f = Store.favMap(kindKey(kind)); return items.filter(function (x) { return f[x.id]; }); }
  return items.filter(function (x) { return x.cat === c; });
}

// يعرض دفعات ويزيد عند الوصول لآخر المعروض
function paged(sc, box, items, make) {
  var shown = 0;
  function more() {
    var end = Math.min(items.length, shown + PAGE);
    var frag = document.createDocumentFragment();
    for (var i = shown; i < end; i++) { var e = make(items[i], i); e.setAttribute('data-i', i); frag.appendChild(e); }
    box.appendChild(frag);
    shown = end;
  }
  more();
  sc.onscroll = function () {
    if (shown < items.length && sc.scrollTop + sc.clientHeight > sc.scrollHeight - 800) more();
  };
  sc._more = function (i) { if (i >= shown - 14 && shown < items.length) more(); };
  if (!items.length) box.appendChild(el('<div class="empty">' + T('nothing') + '</div>'));
}

// ———— البث المباشر ————
function renderLive(m) {
  m.innerHTML = head(T('live'), countLabel(D.live.length, 'channels'));
  var body = el('<div class="body"></div>');
  var col = catColumn('live', D.liveCats, D.live, function () { fill(); });
  var sc = el('<div class="scroll" data-zone="items"></div>');
  var info = el('<div class="info"><div class="big"></div><h2></h2><div class="epg"></div><div class="hint">' + esc(T('liveHint')) + '</div></div>');
  body.appendChild(col); body.appendChild(sc); body.appendChild(info);
  m.appendChild(body);
  function fill() {
    sc.innerHTML = ''; sc.scrollTop = 0;
    var list = el('<div class="list"></div>'); sc.appendChild(list);
    var items = filtered('live', D.live);
    paged(sc, list, items, function (ch, i) {
      return chRow(ch, function () { playLive(items, i); });
    });
  }
  fill();
  Nav.onMove = function (e) {
    if (e.classList.contains('row') && e._ch) {
      sc._more && sc._more(Number(e.getAttribute('data-i')));
      showChInfo(info, e._ch);
    }
  };
}

function chRow(ch, onPlay) {
  var fav = Store.isFav('live', ch.id);
  var e = el('<div class="row f"><span class="num">' + esc(ch.num || '') + '</span><span class="lg"></span><span class="tt"><b></b><small></small></span>' + (fav ? '<span class="star">★</span>' : '') + '</div>');
  e.querySelector('b').textContent = ch.name;
  if (ch.logo) e.querySelector('.lg').style.backgroundImage = 'url("' + ch.logo.replace(/"/g, '%22') + '")';
  e._ch = ch; e._kind = 'live';
  e.onclick = onPlay;
  return e;
}

var epgCache = {}, epgTimer = 0;
function showChInfo(box, ch) {
  box.querySelector('h2').textContent = ch.name;
  box.querySelector('.big').style.backgroundImage = ch.logo ? 'url("' + ch.logo.replace(/"/g, '%22') + '")' : '';
  var ep = box.querySelector('.epg');
  ep.textContent = '';
  if (D.type !== 'xtream') return;
  clearTimeout(epgTimer);
  var show = function (l) {
    if (!l || !l.length) { ep.textContent = T('noEpg'); return; }
    var now = Date.now(), html = '';
    l.slice(0, 3).forEach(function (x, i) {
      var label = x.start <= now && x.end > now ? T('nowOn') : (i === 0 ? T('nowOn') : T('next'));
      html += '<div><b>' + label + ' <span dir="ltr">' + fmtTime(x.start) + '</span></b> — ' + esc(x.title) + '</div>';
    });
    ep.innerHTML = html;
    ch.now = l[0] ? l[0].title : '';
  };
  if (epgCache[ch.id]) return show(epgCache[ch.id]);
  ep.textContent = T('loading');
  epgTimer = setTimeout(function () {
    Xtream.epg(Store.active(), ch).then(function (l) { epgCache[ch.id] = l; if (box.querySelector('h2').textContent === ch.name) show(l); })
      .catch(function () { if (box.querySelector('h2').textContent === ch.name) ep.textContent = T('noEpg'); });
  }, 350);
}

function playLive(items, i) {
  var ch = items[i];
  Store.addRecent({ kind: 'live', id: ch.id, name: ch.name, logo: ch.logo });
  var list = items.map(function (c) {
    return { title: c.name, url: D.type === 'xtream' ? Xtream.liveUrl(D, c) : c.url, id: c.id, num: String(c.num || ''), now: (epgCache[c.id] && epgCache[c.id][0] ? epgCache[c.id][0].title : '') };
  });
  // قوائم ضخمة: نرسل ما حول القناة فقط
  var start = 0;
  if (list.length > 1500) { start = Math.max(0, i - 750); list = list.slice(start, start + 1500); }
  playNative({ kind: 'live', items: list, index: i - start });
}

function playNative(o) {
  o.agent = (Store.active() || {}).ua || '';
  o.lang = lang();
  o.buffer = Store.state.prefs.buffer;
  if (Net.native()) NativeBridge.play(JSON.stringify(o));
  else { console.log('PLAY', o.items[o.index]); toast('▶ ' + o.items[o.index].title); }
}
window.onPlayerDone = function (s) {
  var r; try { r = JSON.parse(s); } catch (e) { return; }
  if (r.kind === 'movie' || r.kind === 'episode') Store.setResume(r.kind, r.id, r.position, r.duration);
  if (playNative.after) { var f = playNative.after; playNative.after = null; f(r); }
};

// ———— الأفلام ————
function posterCard(it, kind, onOpen) {
  var e = el('<div class="card f"><div class="pic"></div><div class="cap"></div></div>');
  e.querySelector('.cap').textContent = it.name;
  var pic = e.querySelector('.pic');
  if (it.logo) { var img = new Image(); img.loading = 'lazy'; img.onload = function () { pic.style.backgroundImage = 'url("' + it.logo.replace(/"/g, '%22') + '")'; }; img.onerror = function () { pic.classList.add('none'); pic.textContent = '🎬'; }; img.src = it.logo; }
  else { pic.classList.add('none'); pic.textContent = '🎬'; }
  var rt = parseFloat(it.rating);
  if (rt > 0) e.appendChild(el('<span class="rt">★ ' + rt.toFixed(1) + '</span>'));
  if (Store.isFav(kind, it.id)) e.appendChild(el('<span class="fv">♥</span>'));
  var r = kind === 'movie' ? Store.getResume('movie', it.id) : null;
  if (r && r.dur) e.appendChild(el('<span class="bar" style="width:' + Math.min(100, r.pos / r.dur * 100) + '%"></span>'));
  e._item = it; e._kind = kind;
  e.onclick = onOpen;
  return e;
}

function renderGridTab(m, kind, all, cats, title, countKind, open) {
  m.innerHTML = head(title, countLabel(all.length, countKind));
  var body = el('<div class="body"></div>');
  var col = catColumn(kind, cats, all, function () { fill(); });
  var sc = el('<div class="scroll" data-zone="items"></div>');
  body.appendChild(col); body.appendChild(sc); m.appendChild(body);
  function fill() {
    sc.innerHTML = ''; sc.scrollTop = 0;
    var items = filtered(kind, all).slice();
    if (view.cat[kind] === '*') items.sort(function (a, b) { return (b.added || 0) - (a.added || 0); });
    var g = el('<div class="grid"></div>'); sc.appendChild(g);
    paged(sc, g, items, function (it) { return posterCard(it, kindKey(kind), function () { open(it); }); });
  }
  fill();
  Nav.onMove = function (e) { if (e.classList.contains('card') && sc.contains(e)) sc._more(Number(e.getAttribute('data-i'))); };
}

function renderMovies(m) { renderGridTab(m, 'movies', D.movies, D.movieCats, T('movies'), 'moviesN', openMovie); }
function renderSeries(m) { renderGridTab(m, 'series', D.series, D.seriesCats, T('series'), 'seriesN', openSeries); }

// ———— نافذة التفاصيل ————
var overlayBack = null, prevFocus = null;
function openOverlay(node, onClose) {
  prevFocus = Nav.cur;
  var o = $('overlay'); o.innerHTML = ''; o.appendChild(node); o.classList.remove('hidden');
  overlayBack = onClose || null;
  Nav.first('#overlay .f');
}
function closeOverlay() {
  var o = $('overlay'); o.classList.add('hidden'); o.innerHTML = '';
  if (overlayBack) overlayBack();
  overlayBack = null;
  if (prevFocus && document.body.contains(prevFocus)) Nav.focus(prevFocus); else Nav.ensure();
}

function movieUrl(mv) { return D.type === 'xtream' ? Xtream.movieUrl(D, mv) : mv.url; }

function openMovie(mv) {
  var r = Store.getResume('movie', mv.id);
  var node = el('<div class="dlg"><div class="poster"></div><div class="txt"><h2></h2><div class="meta"></div><div class="plot"></div><div class="btns"></div></div></div>');
  node.querySelector('h2').textContent = mv.name;
  if (mv.logo) node.querySelector('.poster').style.backgroundImage = 'url("' + mv.logo.replace(/"/g, '%22') + '")';
  var btns = node.querySelector('.btns');
  function play(start) {
    closeOverlay();
    Store.addRecent({ kind: 'movie', id: mv.id, name: mv.name, logo: mv.logo });
    playNative({ kind: 'movie', items: [{ title: mv.name, url: movieUrl(mv), id: mv.id }], index: 0, start: start || 0 });
    playNative.after = function () { if (view.tab === 'movies' || view.tab === 'favorites') { var keep = Nav.cur && Nav.cur._item; render(); refocus(keep); } };
  }
  if (r) {
    addBtn(btns, '▶ ' + T('resume') + ' <span dir="ltr">' + Math.floor(r.pos / 60000) + ' ' + T('min') + '</span>', true, function () { play(r.pos); });
    addBtn(btns, T('fromStart'), false, function () { play(0); });
  } else addBtn(btns, '▶ ' + T('play'), true, function () { play(0); });
  favBtn(btns, 'movie', mv);
  openOverlay(node);
  if (D.type === 'xtream') {
    Xtream.vodInfo(Store.active(), mv.id).then(function (info) {
      var meta = [];
      if (info.releasedate || info.year) meta.push(T('year') + ': <span dir="ltr">' + esc(String(info.releasedate || info.year).slice(0, 4)) + '</span>');
      if (info.duration) meta.push(T('duration') + ': <span dir="ltr">' + esc(info.duration) + '</span>');
      if (info.rating) meta.push(T('rating') + ': <span dir="ltr">' + esc(info.rating) + '</span>');
      if (info.genre) meta.push(esc(info.genre));
      node.querySelector('.meta').innerHTML = meta.join('');
      node.querySelector('.plot').textContent = info.plot || info.description || '';
      if (!mv.logo && info.movie_image) node.querySelector('.poster').style.backgroundImage = 'url("' + info.movie_image + '")';
    }).catch(function () {});
  }
}

function addBtn(box, html, pri, fn) {
  var b = el('<button class="btn f' + (pri ? ' pri' : '') + '">' + html + '</button>');
  b.onclick = fn; box.appendChild(b); return b;
}
function favBtn(box, kind, item) {
  var b = addBtn(box, '', false, function () {
    var on = Store.toggleFav(kind, { id: item.id, name: item.name, logo: item.logo, kind: kind, cat: item.cat, ext: item.ext, url: item.url, num: item.num, seasons: item.seasons });
    toast(on ? T('addedFav') : T('removedFav')); upd();
  });
  function upd() { b.innerHTML = (Store.isFav(kind, item.id) ? '♥ ' + T('remFav') : '♡ ' + T('addFav')); }
  upd();
}

function refocus(item) {
  if (!item) return focusMain();
  var cards = $('main').querySelectorAll('.card, .row');
  for (var i = 0; i < cards.length; i++) if ((cards[i]._item || cards[i]._ch || {}).id === item.id) { Nav.focus(cards[i]); return; }
  focusMain();
}

// ———— المسلسلات ————
function openSeries(sr) {
  var node = el('<div class="dlg col"><div style="display:flex;gap:1.6rem"><div class="poster" style="width:11rem"></div><div class="txt"><h2></h2><div class="meta"></div><div class="plot"></div><div class="btns"></div></div></div><div class="chips" data-zone="seasons"></div><div class="eps" data-zone="eps"></div></div>');
  node.querySelector('h2').textContent = sr.name;
  if (sr.logo) node.querySelector('.poster').style.backgroundImage = 'url("' + sr.logo.replace(/"/g, '%22') + '")';
  node.querySelector('.plot').textContent = sr.plot || '';
  favBtn(node.querySelector('.btns'), 'series', sr);
  var chips = node.querySelector('.chips'), eps = node.querySelector('.eps');
  openOverlay(node);
  var load = D.type === 'xtream' ? (busy(true), Xtream.seriesInfo(Store.active(), sr.id)) :
    Promise.resolve({ info: {}, seasons: Object.keys(sr.seasons || {}).sort(function (a, b) { return a - b; }).map(function (k) { return { n: k, eps: sr.seasons[k].sort(function (a, b) { return a.num - b.num; }) }; }) });
  load.then(function (res) {
    busy(false);
    if (res.info && res.info.plot) node.querySelector('.plot').textContent = res.info.plot;
    if (!res.seasons.length) { eps.innerHTML = '<div class="empty">' + T('noEpisodes') + '</div>'; return; }
    var pick = 0;
    // أول موسم فيه حلقة غير مكتملة
    res.seasons.forEach(function (s, si) { s.eps.forEach(function (e) { if (Store.getResume('episode', e.id) && !pick) pick = si; }); });
    function showSeason(si) {
      chips.querySelectorAll('.chip').forEach(function (c, i) { c.classList.toggle('on', i === si); });
      eps.innerHTML = '';
      var s = res.seasons[si];
      s.eps.forEach(function (ep, ei) {
        var r = Store.getResume('episode', ep.id);
        var row = el('<div class="row f"><span class="num">' + esc(ep.num) + '</span><span class="tt"><b></b><small></small></span></div>');
        row.querySelector('b').textContent = ep.title || (T('episode') + ' ' + ep.num);
        row.querySelector('small').innerHTML = (r ? '▶ ' + T('resume') + ' <span dir="ltr">' + Math.floor(r.pos / 60000) + ' ' + T('min') + '</span>' : esc(ep.dur || ''));
        row.onclick = function () { playEpisodes(sr, s, ei); };
        eps.appendChild(row);
      });
    }
    res.seasons.forEach(function (s, si) {
      var c = el('<div class="chip f">' + T('season') + ' <span dir="ltr">' + esc(s.n) + '</span></div>');
      c.onclick = function () { showSeason(si); };
      chips.appendChild(c);
    });
    showSeason(pick);
    Nav.focus(chips.children[pick]);
  }).catch(function () { busy(false); eps.innerHTML = '<div class="empty">' + T('errConn') + '</div>'; });
}

function playEpisodes(sr, season, ei) {
  var ep = season.eps[ei];
  var r = Store.getResume('episode', ep.id);
  Store.addRecent({ kind: 'series', id: sr.id, name: sr.name, logo: sr.logo });
  var items = season.eps.map(function (e) {
    return { title: sr.name + ' — ' + T('season') + ' ' + season.n + ' · ' + T('episode') + ' ' + e.num, url: D.type === 'xtream' ? Xtream.epUrl(D, e) : e.url, id: e.id };
  });
  playNative({ kind: 'episode', items: items, index: ei, start: r ? r.pos : 0 });
  playNative.after = function () { closeOverlay(); openSeries(sr); };
}

// ———— المفضلة ————
function renderFavs(m) {
  m.innerHTML = head(T('favorites'));
  var sc = el('<div class="scroll" data-zone="items" style="padding-top:0"></div>'); m.appendChild(sc);
  var any = false;
  function section(title, list, make) {
    if (!list.length) return;
    any = true;
    var s = el('<div class="section"><h3>' + esc(title) + '</h3><div class="hrow"></div></div>');
    list.forEach(function (x) { s.querySelector('.hrow').appendChild(make(x)); });
    sc.appendChild(s);
  }
  var byId = function (arr) { var o = {}; arr.forEach(function (x) { o[x.id] = x; }); return o; };
  var L = byId(D.live), M = byId(D.movies), S = byId(D.series);
  var conts = D.movies.filter(function (x) { return Store.getResume('movie', x.id); });
  section(T('cont'), conts.slice(0, 20), function (x) { return posterCard(x, 'movie', function () { openMovie(x); }); });
  var rec = Store.recentList().map(function (r) { return r.kind === 'live' ? L[r.id] : r.kind === 'movie' ? M[r.id] : S[r.id]; }).filter(Boolean);
  section(T('recent'), rec, function (x) {
    if (x.kind === 'live') { var all = D.live; return chRow(x, function () { playLive(all, all.indexOf(x)); }); }
    return posterCard(x, x.kind === 'movie' ? 'movie' : 'series', function () { x.kind === 'movie' ? openMovie(x) : openSeries(x); });
  });
  var fl = Object.keys(Store.favMap('live')).map(function (id) { return L[id]; }).filter(Boolean);
  section(T('favLive'), fl, function (x) { return chRow(x, function () { playLive(fl, fl.indexOf(x)); }); });
  section(T('favMovies'), Object.keys(Store.favMap('movie')).map(function (id) { return M[id]; }).filter(Boolean), function (x) { return posterCard(x, 'movie', function () { openMovie(x); }); });
  section(T('favSeries'), Object.keys(Store.favMap('series')).map(function (id) { return S[id]; }).filter(Boolean), function (x) { return posterCard(x, 'series', function () { openSeries(x); }); });
  if (!any) sc.appendChild(el('<div class="empty">' + esc(T('noFav')) + '</div>'));
}

// ———— البحث ————
function renderSearch(m) {
  m.innerHTML = head(T('search'));
  var f = el('<div class="field" style="max-width:40rem;margin-bottom:1.2rem" data-zone="q"><input class="f" id="q" type="search" autocomplete="off"></div>');
  m.appendChild(f);
  var q = $('q'); q.placeholder = T('searchHint'); q.style.direction = 'auto'; q.style.textAlign = 'start';
  var sc = el('<div class="scroll" data-zone="items" style="padding-top:0"></div>'); m.appendChild(sc);
  var t = 0;
  function run() {
    var s = clean(q.value).toLowerCase();
    sc.innerHTML = '';
    if (s.length < 2) return;
    function hit(x) { return x.name.toLowerCase().indexOf(s) >= 0; }
    var lv = D.live.filter(hit).slice(0, 40), mv = D.movies.filter(hit).slice(0, 40), sr = D.series.filter(hit).slice(0, 40);
    function section(title, list, make) {
      if (!list.length) return;
      var e = el('<div class="section"><h3>' + esc(title) + '</h3><div class="hrow"></div></div>');
      list.forEach(function (x) { e.querySelector('.hrow').appendChild(make(x)); });
      sc.appendChild(e);
    }
    section(T('live'), lv, function (x) { return chRow(x, function () { playLive(lv, lv.indexOf(x)); }); });
    section(T('movies'), mv, function (x) { return posterCard(x, 'movie', function () { openMovie(x); }); });
    section(T('series'), sr, function (x) { return posterCard(x, 'series', function () { openSeries(x); }); });
    if (!sc.children.length) sc.appendChild(el('<div class="empty">' + T('nothing') + '</div>'));
  }
  q.oninput = function () { clearTimeout(t); t = setTimeout(run, 300); };
  q.onenter = run;
}

// ———— الإعدادات ————
function renderSettings(m) {
  m.innerHTML = head(T('settings'));
  var sc = el('<div class="scroll" data-zone="items" style="padding-top:0"></div>'); m.appendChild(sc);
  var s = Store.state;
  var sec = el('<div class="section"><h3>' + T('accounts') + '</h3></div>'); sc.appendChild(sec);
  s.accounts.forEach(function (a) {
    var on = Store.active() === a;
    var sub = a.type === 'xtream' ? Xtream.base(a.server) : (a.url || '');
    if (a.info && a.info.exp) sub += ' · ' + T('expires') + ' ' + fmtDate(a.info.exp);
    if (a.info && a.info.max) sub += ' · ' + T('conns') + ' ' + (a.info.act || 0) + '/' + a.info.max;
    var e = el('<div class="set f acct' + (on ? ' on' : '') + '"><div><b></b><small dir="ltr" style="text-align:start"></small></div><span class="v">' + (on ? T('active') : '') + '</span></div>');
    e.querySelector('b').textContent = a.name || (a.type === 'xtream' ? clean(a.user) : 'M3U');
    e.querySelector('small').textContent = sub;
    e.onclick = function () { accountMenu(a); };
    sec.appendChild(e);
  });
  var adds = el('<div class="btns" style="margin:.4rem 0 0"></div>'); sec.appendChild(adds);
  addBtn(adds, '+ ' + T('xtream'), !s.accounts.length, function () { addXtream(); });
  addBtn(adds, '+ ' + T('m3u'), false, function () { addM3u(); });

  var gen = el('<div class="section"><h3>' + T('general') + '</h3></div>'); sc.appendChild(gen);
  setRow(gen, T('liveFmt'), T('liveFmtHint'), s.prefs.liveFmt === 'm3u8' ? 'HLS (m3u8)' : 'MPEG-TS (ts)', function () {
    s.prefs.liveFmt = s.prefs.liveFmt === 'm3u8' ? 'ts' : 'm3u8'; Store.save(); rerender();
  });
  setRow(gen, T('buffer'), T('bufferHint'), countLabel(Number(s.prefs.buffer), 'secN'), function () {
    var opts = [2, 4, 8, 15, 30]; var i = opts.indexOf(Number(s.prefs.buffer)); s.prefs.buffer = opts[(i + 1) % opts.length]; Store.save(); rerender();
  });
  setRow(gen, T('language'), '', T('langName'), function () {
    s.prefs.lang = lang() === 'en' ? 'ar' : 'en'; Store.save(); rerender();
  });

  var dg = el('<div class="section"><h3>' + T('diag') + '</h3></div>'); sc.appendChild(dg);
  var ver = Net.native() ? NativeBridge.version() : 'web';
  var crash = Net.native() ? NativeBridge.lastCrash() : '';
  var a = Store.active();
  var txt = T('version') + ': ' + ver + '\nUA: ' + ((a && a.ua) || '-') + '\n' + (a && a.lastError ? 'last: ' + a.lastError + '\n' : '') + (crash || T('noDiag'));
  dg.appendChild(el('<pre class="diag">' + esc(txt) + '</pre>'));
  var db = el('<div class="btns" style="margin-top:.6rem"></div>'); dg.appendChild(db);
  addBtn(db, T('clear'), false, function () { if (Net.native()) NativeBridge.clearCrash(); if (a) delete a.lastError; Store.save(); rerender(); });

  function rerender() { var idx = Nav.all().indexOf(Nav.cur); render(); var l = Nav.all(); Nav.focus(l[Math.min(idx, l.length - 1)]); }
}
function setRow(box, title, hint, val, fn) {
  var e = el('<div class="set f"><div><b></b>' + (hint ? '<small></small>' : '') + '</div><span class="v"></span></div>');
  e.querySelector('b').textContent = title; if (hint) e.querySelector('small').textContent = hint;
  e.querySelector('.v').textContent = val; e.onclick = fn; box.appendChild(e);
}

function accountMenu(a) {
  var node = el('<div class="dlg col" style="max-width:40rem"><h2></h2><div class="btns"></div></div>');
  node.querySelector('h2').textContent = a.name || clean(a.user || '') || 'M3U';
  var b = node.querySelector('.btns');
  if (Store.active() !== a) addBtn(b, T('activate'), true, function () { Store.state.activeId = a.id; Store.save(); closeOverlay(); loadActive(true); });
  addBtn(b, T('refresh'), Store.active() === a, function () { closeOverlay(); Store.state.activeId = a.id; Store.save(); loadActive(true); });
  addBtn(b, T('del'), false, function () {
    var c = el('<div class="dlg col" style="max-width:36rem"><h2>' + T('confirmDel') + '</h2><div class="btns"></div></div>');
    addBtn(c.querySelector('.btns'), T('yes'), true, function () {
      Store.state.accounts = Store.state.accounts.filter(function (x) { return x !== a; });
      if (Store.state.activeId === a.id) { Store.state.activeId = Store.state.accounts[0] ? Store.state.accounts[0].id : null; D = null; }
      Store.save(); closeOverlay(); if (Store.active() && !D) loadActive(); else { render(); focusMain(); }
    }).classList.add('danger');
    addBtn(c.querySelector('.btns'), T('cancel'), false, closeOverlay);
    openOverlay(c);
  }).classList.add('danger');
  addBtn(b, T('cancel'), false, closeOverlay);
  openOverlay(node);
}

function formDlg(title, fields, onSave) {
  var node = el('<div class="dlg col" style="max-width:44rem"><h2></h2><div class="form"></div><div class="btns"></div><div class="err" style="color:var(--red)"></div></div>');
  node.querySelector('h2').textContent = title;
  var form = node.querySelector('.form'), inputs = {};
  fields.forEach(function (f) {
    var w = el('<div class="field"><label></label><input class="f" autocomplete="off" autocapitalize="off" spellcheck="false"></div>');
    w.querySelector('label').textContent = f[1];
    var i = w.querySelector('input'); i.type = f[2] || 'text'; if (f[3]) i.placeholder = f[3];
    if (f[0] === 'name') { i.style.direction = 'auto'; i.style.textAlign = 'start'; }
    inputs[f[0]] = i; form.appendChild(w);
  });
  var btns = node.querySelector('.btns');
  addBtn(btns, T('save'), true, function () {
    var v = {}; Object.keys(inputs).forEach(function (k) { v[k] = clean(inputs[k].value); });
    var err = onSave(v);
    node.querySelector('.err').textContent = err || '';
  });
  addBtn(btns, T('cancel'), false, closeOverlay);
  openOverlay(node);
}

function addXtream() {
  formDlg(T('xtream'), [['server', T('server'), 'url', 'http://example.com:8080'], ['user', T('user')], ['pass', T('pass'), 'text'], ['name', T('accName')]], function (v) {
    var g = Xtream.fromGetLink(v.server);
    if (g) { v.server = g.server; v.user = v.user || g.user; v.pass = v.pass || g.pass; }
    if (!v.server || !v.user || !v.pass) return T('errFields');
    var a = { id: 'a' + Date.now(), type: 'xtream', server: v.server, user: v.user, pass: v.pass, name: v.name };
    tryAdd(a);
  });
}
function addM3u() {
  formDlg(T('m3u'), [['url', T('listUrl'), 'url', 'http://…/get.php?…'], ['name', T('accName')]], function (v) {
    if (!v.url) return T('errFields');
    var g = Xtream.fromGetLink(v.url);
    // روابط السيرفر داخل القائمة: نضيفها كاشتراك سيرفر كامل (أفلام ومسلسلات ودليل برامج)
    var a = g ? { id: 'a' + Date.now(), type: 'xtream', server: g.server, user: g.user, pass: g.pass, name: v.name }
      : { id: 'a' + Date.now(), type: 'm3u', url: v.url, name: v.name };
    tryAdd(a);
  });
}
function tryAdd(a) {
  busy(true, T('loadingAcct'));
  loadAccount(a).then(function (d) {
    Store.state.accounts.push(a); Store.state.activeId = a.id; Store.save();
    D = d; busy(false); closeOverlay(); view.tab = 'live'; render(); focusMain(); toast(T('saved'));
  }).catch(function (e) {
    busy(false);
    var o = document.querySelector('#overlay .err');
    if (o) o.textContent = (e && e.msg) || (T('errConn') + (e && (e.code || e.error) ? ' (' + (e.code || '') + ' ' + (e.error || '') + ')' : ''));
  });
}

function loadAccount(a) { return a.type === 'xtream' ? Xtream.loadAll(a) : M3U.load(a); }

function loadActive(focus) {
  var a = Store.active();
  if (!a) { D = null; render(); focusMain(); return; }
  busy(true, T('loadingAcct'));
  loadAccount(a).then(function (d) {
    D = d; delete a.lastError; Store.save(); busy(false);
    if (view.tab === 'settings' && !focus) view.tab = 'live';
    render(); focusMain();
  }).catch(function (e) {
    busy(false);
    a.lastError = (e && (e.msg || ((e.code || '') + ' ' + (e.error || '')))) || 'error'; Store.save();
    D = D || null; view.tab = 'settings'; render(); focusMain();
    toast(e && e.msg ? e.msg : T('errConn'));
  });
}

// ———— المفضلة بزر القائمة ————
window.tvKey = function (k) {
  if (k !== 'menu') return;
  var e = Nav.cur; if (!e) return;
  var it = e._ch || e._item, kind = e._ch ? 'live' : e._kind;
  if (!it || !kind) return;
  var on = Store.toggleFav(kind, { id: it.id, name: it.name, logo: it.logo, kind: kind });
  toast(on ? T('addedFav') : T('removedFav'));
  if (e._ch) { var st = e.querySelector('.star'); if (on && !st) e.appendChild(el('<span class="star">★</span>')); if (!on && st) st.remove(); }
  else { var fv = e.querySelector('.fv'); if (on && !fv) e.appendChild(el('<span class="fv">♥</span>')); if (!on && fv) fv.remove(); }
};

// ———— زر الرجوع ————
window.tvBack = function () {
  if (!$('loading').classList.contains('hidden')) return true;
  if (!$('overlay').classList.contains('hidden')) { closeOverlay(); return true; }
  var cur = Nav.cur;
  if (cur && !cur.closest('#side')) {
    // من المحتوى إلى التصنيفات، ومن التصنيفات إلى القائمة الجانبية
    if (!cur.closest('.cats')) { var c = $('main').querySelector('.cat.on'); if (c) { Nav.focus(c); return true; } }
    var t = document.querySelector('.tab.on'); if (t) { Nav.focus(t); return true; }
  }
  if (view.tab !== 'live' && Store.active()) { view.tab = 'live'; render(); Nav.focus(document.querySelector('.tab.on')); return true; }
  // تأكيد الخروج
  var node = el('<div class="dlg col" style="max-width:34rem"><h2>' + T('exitQ') + '</h2><div class="btns"></div></div>');
  addBtn(node.querySelector('.btns'), T('stay'), true, closeOverlay);
  addBtn(node.querySelector('.btns'), T('exit'), false, function () { if (Net.native()) NativeBridge.exit(); else closeOverlay(); });
  openOverlay(node);
  return true;
};

// ———— البداية ————
Store.load();
applyDir();
render();
if (Store.active()) loadActive(); else Nav.first('#main .f');
