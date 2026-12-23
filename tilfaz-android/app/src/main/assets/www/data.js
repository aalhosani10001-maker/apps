// الحفظ والشبكة وقراءة الاشتراكات (سيرفر بحساب، أو رابط قائمة تشغيل)
var Store = {
  key: 'tilfaz.v1',
  state: null,
  load: function () {
    var s = null;
    try { s = JSON.parse(localStorage.getItem(Store.key) || 'null'); } catch (e) {}
    s = s || {};
    s.accounts = s.accounts || [];
    s.prefs = s.prefs || {};
    if (!s.prefs.liveFmt) s.prefs.liveFmt = 'ts';
    if (!s.prefs.buffer) s.prefs.buffer = 4;
    s.favs = s.favs || {};
    ['live', 'movie', 'series'].forEach(function (k) { s.favs[k] = s.favs[k] || {}; });
    s.recents = s.recents || {};
    s.resume = s.resume || {};
    Store.state = s;
  },
  save: function () { try { localStorage.setItem(Store.key, JSON.stringify(Store.state)); } catch (e) {} },
  active: function () {
    var s = Store.state;
    for (var i = 0; i < s.accounts.length; i++) if (s.accounts[i].id === s.activeId) return s.accounts[i];
    return s.accounts[0] || null;
  },
  // المفضلة والمشاهدة لكل اشتراك على حدة
  favMap: function (kind) {
    var a = Store.active(); if (!a) return {};
    var m = Store.state.favs[kind]; m[a.id] = m[a.id] || {}; return m[a.id];
  },
  isFav: function (kind, id) { return !!Store.favMap(kind)[id]; },
  toggleFav: function (kind, item) {
    var m = Store.favMap(kind);
    if (m[item.id]) delete m[item.id]; else m[item.id] = item;
    Store.save();
    return !!m[item.id];
  },
  recentList: function () { var a = Store.active(); if (!a) return []; return Store.state.recents[a.id] || []; },
  addRecent: function (item) {
    var a = Store.active(); if (!a) return;
    var l = (Store.state.recents[a.id] || []).filter(function (x) { return !(x.kind === item.kind && x.id === item.id); });
    l.unshift(item);
    Store.state.recents[a.id] = l.slice(0, 30);
    Store.save();
  },
  resumeKey: function (kind, id) { var a = Store.active(); return (a ? a.id : '') + ':' + kind + ':' + id; },
  getResume: function (kind, id) { return Store.state.resume[Store.resumeKey(kind, id)]; },
  setResume: function (kind, id, pos, dur) {
    var k = Store.resumeKey(kind, id);
    if (!pos || pos < 30000 || (dur && dur - pos < 120000)) delete Store.state.resume[k];
    else Store.state.resume[k] = { pos: pos, dur: dur, t: Date.now() };
    Store.save();
  }
};

// ———— الشبكة ————
var Net = {
  seq: 0, waiting: {},
  native: function () { return typeof NativeBridge !== 'undefined'; },
  get: function (url, agent) {
    return new Promise(function (resolve, reject) {
      if (!Net.native()) {
        // للتجربة في المتصفح
        fetch(url).then(function (r) { return r.text().then(function (t) { resolve({ code: r.status, body: t }); }); })
          .catch(function (e) { reject({ code: 0, error: String(e) }); });
        return;
      }
      var id = 'r' + (++Net.seq);
      Net.waiting[id] = function (info) {
        var body = NativeBridge.take(id);
        info.body = body;
        if (info.code > 0 && info.code < 400 && body) resolve(info); else reject(info);
      };
      NativeBridge.get(id, url, agent || '');
    });
  },
  json: function (url, agent) {
    return Net.get(url, agent).then(function (r) {
      var t = (r.body || '').replace(/^\uFEFF/, '').trim();
      var j;
      try { j = JSON.parse(t); } catch (e) { throw { code: r.code, error: 'json', agent: r.agent }; }
      Net.lastAgent = r.agent;
      return stripNulls(j);
    });
  }
};
window.__netDone = function (id, info) { var f = Net.waiting[id]; delete Net.waiting[id]; if (f) f(info); };

function stripNulls(o) {
  if (Array.isArray(o)) { for (var i = 0; i < o.length; i++) o[i] = stripNulls(o[i]); return o.filter(function (x) { return x !== null; }); }
  if (o && typeof o === 'object') { for (var k in o) { if (o[k] === null) delete o[k]; else o[k] = stripNulls(o[k]); } }
  return o;
}

// تنظيف النصوص المنسوخة: علامات الاتجاه المخفية والأرقام العربية والمسافات
function clean(s) {
  s = String(s || '');
  s = s.replace(/[\u200B-\u200F\u202A-\u202E\u2066-\u2069\u061C\uFEFF]/g, '');
  s = s.replace(/[\u0660-\u0669]/g, function (d) { return String(d.charCodeAt(0) - 0x660); });
  s = s.replace(/[\u06F0-\u06F9]/g, function (d) { return String(d.charCodeAt(0) - 0x6F0); });
  return s.trim();
}

function b64(s) {
  if (!s) return '';
  try { return decodeURIComponent(escape(atob(s))); } catch (e) { return s; }
}

// ———— سيرفرات الحساب ————
var Xtream = {
  base: function (server) {
    var s = clean(server);
    if (!/^https?:\/\//i.test(s)) s = 'http://' + s.replace(/^[a-z]+:\/\//i, '');
    var m = s.match(/^(https?:\/\/[^\/?#]+)([^?#]*)/i);
    if (!m) return s;
    var path = m[2] || '';
    var ends = ['/player_api.php', '/get.php', '/xmltv.php', '/panel_api.php', '/live/', '/movie/', '/series/', '/c/', '/portal.php', '/stalker_portal'];
    for (var i = 0; i < ends.length; i++) {
      var p = path.toLowerCase().indexOf(ends[i]);
      if (p >= 0) { path = path.substring(0, p); break; }
    }
    return (m[1] + path).replace(/\/+$/, '');
  },
  // رابط قائمة من نوع get.php فيه الاسم وكلمة السر: نحوله لاشتراك سيرفر
  fromGetLink: function (url) {
    var u = clean(url);
    var m = u.match(/^(https?:\/\/[^\/]+).*?[?&]username=([^&]+).*?[&?]password=([^&]+)/i);
    if (m && /get\.php|player_api\.php/i.test(u)) return { server: m[1], user: decodeURIComponent(m[2]), pass: decodeURIComponent(m[3]) };
    return null;
  },
  api: function (a, action, extra) {
    return Xtream.base(a.server) + '/player_api.php?username=' + encodeURIComponent(clean(a.user)) + '&password=' + encodeURIComponent(clean(a.pass))
      + (action ? '&action=' + action : '') + (extra || '');
  },
  login: function (a) {
    return Net.json(Xtream.api(a), a.ua).then(function (j) {
      if (!j || !j.user_info) throw { msg: T('errConn') };
      if (String(j.user_info.auth) === '0') throw { msg: T('errLogin') };
      if (j.user_info.status && /expired|disabled|banned/i.test(j.user_info.status)) throw { msg: T('errExpired') };
      a.ua = Net.lastAgent || a.ua;
      a.info = {
        exp: j.user_info.exp_date ? Number(j.user_info.exp_date) * 1000 : 0,
        max: j.user_info.max_connections || '', act: j.user_info.active_cons || ''
      };
      return j;
    });
  },
  loadAll: function (a) {
    var jobs = [
      ['get_live_categories'], ['get_live_streams'], ['get_vod_categories'], ['get_vod_streams'], ['get_series_categories'], ['get_series']
    ].map(function (x) { return Net.json(Xtream.api(a, x[0]), a.ua).catch(function () { return []; }); });
    return Xtream.login(a).then(function () { return Promise.all(jobs); }).then(function (r) {
      function cats(list) { return (Array.isArray(list) ? list : []).map(function (c) { return { id: String(c.category_id), name: c.category_name || '' }; }); }
      function arr(x) { return Array.isArray(x) ? x : (x && typeof x === 'object' ? Object.keys(x).map(function (k) { return x[k]; }) : []); }
      var base = Xtream.base(a.server), u = encodeURIComponent(clean(a.user)), p = encodeURIComponent(clean(a.pass));
      var live = arr(r[1]).map(function (s, i) {
        return { kind: 'live', id: String(s.stream_id), sid: s.stream_id, name: s.name || '', logo: s.stream_icon || '', cat: String(s.category_id), num: s.num || (i + 1), epg: s.epg_channel_id || '' };
      });
      var movies = arr(r[3]).map(function (s) {
        return { kind: 'movie', id: String(s.stream_id), name: s.name || '', logo: s.stream_icon || '', cat: String(s.category_id), ext: s.container_extension || 'mp4', rating: s.rating || '', added: Number(s.added || 0) };
      });
      var series = arr(r[5]).map(function (s) {
        return { kind: 'series', id: String(s.series_id), name: s.name || '', logo: s.cover || '', cat: String(s.category_id), rating: s.rating || '', plot: s.plot || '', year: s.releaseDate || s.release_date || '', added: Number(s.last_modified || 0) };
      });
      return {
        type: 'xtream', base: base, u: u, p: p,
        liveCats: cats(r[0]), movieCats: cats(r[2]), seriesCats: cats(r[4]),
        live: live, movies: movies, series: series
      };
    });
  },
  liveUrl: function (d, ch) { return d.base + '/live/' + d.u + '/' + d.p + '/' + ch.id + '.' + (Store.state.prefs.liveFmt === 'm3u8' ? 'm3u8' : 'ts'); },
  movieUrl: function (d, m) { return d.base + '/movie/' + d.u + '/' + d.p + '/' + m.id + '.' + (m.ext || 'mp4'); },
  epUrl: function (d, ep) { return d.base + '/series/' + d.u + '/' + d.p + '/' + ep.id + '.' + (ep.ext || 'mp4'); },
  epg: function (a, ch) {
    return Net.json(Xtream.api(a, 'get_short_epg', '&stream_id=' + ch.id + '&limit=3'), a.ua).then(function (j) {
      return (j.epg_listings || []).map(function (e) {
        return { title: b64(e.title), desc: b64(e.description), start: Number(e.start_timestamp || 0) * 1000, end: Number(e.stop_timestamp || 0) * 1000 };
      });
    });
  },
  vodInfo: function (a, id) {
    return Net.json(Xtream.api(a, 'get_vod_info', '&vod_id=' + id), a.ua).then(function (j) { return j.info || {}; });
  },
  seriesInfo: function (a, id) {
    return Net.json(Xtream.api(a, 'get_series_info', '&series_id=' + id), a.ua).then(function (j) {
      var eps = j.episodes || {}, seasons = [];
      var keys = Object.keys(eps).sort(function (x, y) { return Number(x) - Number(y); });
      keys.forEach(function (k) {
        var list = Array.isArray(eps[k]) ? eps[k] : Object.keys(eps[k]).map(function (z) { return eps[k][z]; });
        seasons.push({
          n: k, eps: list.map(function (e) {
            var info = e.info || {};
            return { id: String(e.id), num: e.episode_num, title: e.title || '', ext: e.container_extension || 'mp4', plot: info.plot || '', img: info.movie_image || '', dur: info.duration || '' };
          }).sort(function (x, y) { return Number(x.num) - Number(y.num); })
        });
      });
      return { info: j.info || {}, seasons: seasons };
    });
  }
};

// ———— قوائم التشغيل ————
var M3U = {
  load: function (a) {
    return Net.get(clean(a.url), a.ua).then(function (r) {
      var d = M3U.parse(r.body || '');
      if (!d.live.length && !d.movies.length && !d.series.length) throw { msg: T('errM3u') };
      return d;
    }, function () { throw { msg: T('errConn') }; });
  },
  parse: function (text) {
    var lines = text.split(/\r?\n/), cur = null;
    var live = [], movies = [], series = [], catsL = {}, catsM = {}, catsS = {};
    var n = 0;
    for (var i = 0; i < lines.length; i++) {
      var l = lines[i].trim();
      if (!l) continue;
      if (l.indexOf('#EXTINF') === 0) {
        var comma = l.lastIndexOf('",');
        var name = comma >= 0 ? l.substring(comma + 2) : l.substring(l.indexOf(',') + 1);
        var attr = function (k) { var m = l.match(new RegExp(k + '="([^"]*)"', 'i')); return m ? m[1] : ''; };
        cur = { name: (attr('tvg-name') && !name ? attr('tvg-name') : name).trim(), logo: attr('tvg-logo'), group: attr('group-title') || '—' };
      } else if (l.charAt(0) !== '#' && cur) {
        var low = l.toLowerCase(), id = 'm' + (++n);
        var isMovie = /\/movie\//.test(low) || /\.(mp4|mkv|avi|mov)(\?|$)/.test(low) && !/\/series\//.test(low);
        var isSeries = /\/series\//.test(low);
        var item = { id: id, name: cur.name, logo: cur.logo, url: l, cat: cur.group };
        if (isSeries) { item.kind = 'episode'; series.push(item); catsS[cur.group] = 1; }
        else if (isMovie) { item.kind = 'movie'; movies.push(item); catsM[cur.group] = 1; }
        else { item.kind = 'live'; item.num = live.length + 1; live.push(item); catsL[cur.group] = 1; }
        cur = null;
      }
    }
    // حلقات المسلسلات في القوائم: نجمعها حسب اسم المسلسل
    var groups = {}, seriesList = [];
    series.forEach(function (e) {
      var m = e.name.match(/^(.*?)[\s._-]*S(\d+)\s*E(\d+)/i);
      var title = m ? m[1].trim() : e.name, s = m ? Number(m[2]) : 1, ep = m ? Number(m[3]) : 0;
      var key = e.cat + '|' + title;
      if (!groups[key]) { groups[key] = { kind: 'series', id: 'g' + seriesList.length, name: title, logo: e.logo, cat: e.cat, seasons: {} }; seriesList.push(groups[key]); }
      var g = groups[key];
      (g.seasons[s] = g.seasons[s] || []).push({ id: e.id, num: ep || g.seasons[s].length + 1, title: e.name, url: e.url, img: e.logo });
    });
    function cats(o) { return Object.keys(o).map(function (k) { return { id: k, name: k }; }); }
    return { type: 'm3u', liveCats: cats(catsL), movieCats: cats(catsM), seriesCats: cats(catsS), live: live, movies: movies, series: seriesList };
  }
};
