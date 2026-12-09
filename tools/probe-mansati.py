# فحص حي لمصادر منصّاتي من خوادم البناء: يطبع شكل الردود المهمة ويتأكد أن الحقول التي يقرأها الكود موجودة
import json, re, urllib.request, urllib.parse, gzip, io, sys, time
KEY = re.search(r'define TMDB_KEY @"([0-9a-f]+)"', open('mansati-ios/TMDB.m').read()).group(1)
out = []
def log(*a): out.append(' '.join(str(x) for x in a))
def tm(path, **p):
    p['api_key'] = KEY
    u = 'https://api.themoviedb.org/3' + path + '?' + urllib.parse.urlencode(p)
    t = time.time()
    with urllib.request.urlopen(u, timeout=20) as r: j = json.load(r)
    log(f'  [{time.time()-t:.2f}s] {path}')
    return j
def check(name, cond): log(('OK   ' if cond else 'FAIL ') + name)
try:
    pv = tm('/watch/providers/tv', watch_region='AE', language='en-US')
    names = {str(p['provider_id']): p['provider_name'] for p in pv['results']}
    check('providers AE count=%d' % len(names), len(names) > 10)
    log('  providers:', json.dumps(sorted(names.items(), key=lambda x: pv['results'][[str(p['provider_id']) for p in pv['results']].index(x[0])].get('display_priorities', {}).get('AE', 999))[:25], ensure_ascii=False))
    nf = [k for k, v in names.items() if v.lower().startswith('netflix')][:1]
    d = tm('/discover/tv', watch_region='AE', with_watch_providers='|'.join(nf), with_watch_monetization_types='flatrate|free|ads', sort_by='popularity.desc', language='en-US', page=1, include_adult='false')
    check('discover tv netflix results=%d pages=%s' % (len(d['results']), d.get('total_pages')), len(d['results']) > 5)
    r0 = d['results'][0]
    check('list item fields', all(k in r0 for k in ['id', 'name', 'first_air_date', 'genre_ids', 'popularity', 'vote_average', 'poster_path']))
    log('  first:', r0['name'], r0.get('first_air_date'), r0.get('genre_ids'), r0.get('origin_country'))
    dm = tm('/discover/movie', watch_region='AE', with_watch_providers='|'.join(nf), with_watch_monetization_types='flatrate|free|ads', sort_by='vote_average.desc', **{'vote_count.gte': 300}, with_genres='28|12', with_origin_country='US|GB', **{'primary_release_date.gte': '2015-01-01'}, language='en-US', page=1)
    check('discover movie filters results=%d' % len(dm['results']), len(dm['results']) > 0)
    sid = r0['id']
    e = tm(f'/tv/{sid}', language='en-US', append_to_response='external_ids,watch/providers,content_ratings')
    check('enrich tv external_ids.imdb_id=%s' % e.get('external_ids', {}).get('imdb_id'), bool(e.get('external_ids', {}).get('imdb_id')))
    ae = e.get('watch/providers', {}).get('results', {}).get('AE', {})
    check('enrich tv watch/providers AE keys=%s' % list(ae.keys()), 'flatrate' in ae)
    log('  AE flatrate:', [(p['provider_id'], p['provider_name']) for p in ae.get('flatrate', [])])
    check('content_ratings=%s' % [(x['iso_3166_1'], x['rating']) for x in e.get('content_ratings', {}).get('results', [])][:6], True)
    check('seasons=%s number_of_seasons=%s episode_run_time=%s' % ([(s['season_number'], s['episode_count']) for s in e.get('seasons', [])], e.get('number_of_seasons'), e.get('episode_run_time')), bool(e.get('seasons')))
    nums = [s['season_number'] for s in e['seasons'] if s['season_number'] > 0]
    s = tm(f'/tv/{sid}', language='en-US', append_to_response=','.join('season/%d' % n for n in nums[:20]))
    k = 'season/%d' % nums[0]
    eps = s.get(k, {}).get('episodes', [])
    check('append seasons key %s episodes=%d' % (k, len(eps)), len(eps) > 0)
    if eps: log('  ep0:', {x: eps[0].get(x) for x in ['id', 'name', 'air_date', 'episode_number', 'season_number', 'runtime']})
    ar = tm(f'/tv/{sid}/season/{nums[0]}', language='ar')
    check('arabic season overview sample=%r' % (ar.get('episodes', [{}])[0].get('overview', '')[:60]), True)
    mid = dm['results'][0]['id'] if dm['results'] else 550
    f = tm(f'/movie/{mid}', language='en-US', include_video_language='en,ar,null', append_to_response='external_ids,watch/providers,release_dates,translations,videos,credits')
    check('movie full imdb_id=%s runtime=%s' % (f.get('imdb_id'), f.get('runtime')), bool(f.get('imdb_id')))
    certs = [(r['iso_3166_1'], [x['certification'] for x in r['release_dates'] if x['certification']]) for r in f['release_dates']['results'] if r['iso_3166_1'] in ('AE', 'US', 'GB')]
    check('movie certs=%s' % certs, True)
    tr = [t for t in f['translations']['translations'] if t['iso_639_1'] == 'ar']
    check('arabic translation overview=%r' % (tr[0]['data'].get('overview', '')[:60] if tr else None), True)
    check('videos=%s' % [(v['site'], v['type']) for v in f['videos']['results']][:5], True)
    check('credits cast=%d first=%s' % (len(f['credits']['cast']), f['credits']['cast'][0]['name'] if f['credits']['cast'] else None), len(f['credits']['cast']) > 0)
    fi = tm('/find/tt0903747', external_source='imdb_id', language='en-US')
    check('find Breaking Bad tv_results=%s' % [(x['id'], x['name']) for x in fi.get('tv_results', [])], bool(fi.get('tv_results')))
    sm = tm('/search/multi', query='صراع العروش', page=1, include_adult='false', language='en-US')
    check('arabic search results=%s' % [(x.get('media_type'), x.get('name') or x.get('title')) for x in sm['results'][:5]], len(sm['results']) > 0)
    sm2 = tm('/search/multi', query='breaking bad', page=1, include_adult='false', language='en-US')
    check('english search=%s' % [(x.get('media_type'), x.get('name') or x.get('title')) for x in sm2['results'][:3]], len(sm2['results']) > 0)
    pc = tm(f"/person/{f['credits']['cast'][0]['id']}/combined_credits", language='en-US')
    check('person credits cast=%d media_types=%s' % (len(pc['cast']), sorted(set(x.get('media_type') for x in pc['cast']))), len(pc['cast']) > 0)
except Exception as ex:
    log('FAIL tmdb exception:', repr(ex))
# ملف تقييمات آي إم دي بي
try:
    t = time.time()
    raw = urllib.request.urlopen('https://datasets.imdbws.com/title.ratings.tsv.gz', timeout=60).read()
    lines = gzip.decompress(raw).decode().splitlines()
    rows = {l.split('\t')[0]: l.split('\t')[1:] for l in lines[1:]}
    kept = sum(1 for v in rows.values() if int(v[1]) >= 5)
    check('imdb ratings size=%.1fMB rows=%d kept(>=5 votes)=%d header=%r (%.1fs)' % (len(raw) / 1e6, len(rows), kept, lines[0], time.time() - t), len(rows) > 100000)
    check('Breaking Bad rating=%s' % rows.get('tt0903747'), 'tt0903747' in rows)
except Exception as ex:
    log('FAIL imdb exception:', repr(ex))
# الرابط المباشر من المصدر القديم
try:
    q = 'query S($country: Country!, $lang: Language!, $filter: TitleFilter) { popularTitles(country: $country, first: 6, filter: $filter) { edges { node { id objectType content(country: $country, language: $lang) { title originalReleaseYear externalIds { imdbId } } offers(country: $country, platform: WEB) { monetizationType standardWebURL availableTo subtitleLanguages audioLanguages package { shortName clearName } } } } } }'
    body = json.dumps({'query': q, 'variables': {'country': 'AE', 'lang': 'en', 'filter': {'searchQuery': 'Breaking Bad', 'objectTypes': ['SHOW'], 'includeTitlesWithoutUrl': True}}}).encode()
    req = urllib.request.Request('https://apis.justwatch.com/graphql', data=body, headers={'Content-Type': 'application/json', 'User-Agent': 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X)', 'Origin': 'https://www.justwatch.com', 'Referer': 'https://www.justwatch.com/'})
    j = json.load(urllib.request.urlopen(req, timeout=20))
    if 'errors' in j: log('FAIL jw errors', json.dumps(j['errors'])[:400])
    n = j['data']['popularTitles']['edges'][0]['node']
    check('jw match imdb=%s offers=%s' % (n['content']['externalIds']['imdbId'], [(o['package']['clearName'], o['monetizationType'], (o['standardWebURL'] or '')[:50]) for o in n['offers']][:5]), bool(n['offers']))
    pq = json.dumps({'query': 'query P($country: Country!) { packages(country: $country, platform: WEB, includeAddons: true) { shortName clearName technicalName } }', 'variables': {'country': 'AE'}}).encode()
    pj = json.load(urllib.request.urlopen(urllib.request.Request('https://apis.justwatch.com/graphql', data=pq, headers=dict(req.headers)), timeout=20))
    check('jw packages=%d sample=%s' % (len(pj['data']['packages']), [p['clearName'] for p in pj['data']['packages'][:12]]), True)
except Exception as ex:
    log('FAIL jw exception:', repr(ex))
open(sys.argv[1], 'w').write('\n'.join(out) + '\n')
print('\n'.join(out))
