"""يبني www/data من المصادر المفتوحة: OBDb (CC BY-SA 4.0) و OBDIICodes (MIT).
الاستخدام: python3 tools/build_data.py <مجلد signalsets> <codes.json>"""
import sys, json, glob, re, os
sys.path.insert(0, os.path.dirname(__file__)); from ar import tr
sig, codes = sys.argv[1], sys.argv[2]; out = 'www/data'
HX = lambda v: bool(re.fullmatch(r'[0-9A-F]+', v or ''))
files = sorted(os.path.basename(f)[:-5] for f in glob.glob(sig + '/*.json'))
makes = ['Alfa-Romeo', 'Mercedes-Benz', 'Land-Rover'] + sorted({f.split('-')[0] for f in files} - {'Alfa', 'Mercedes', 'Land'})
index, tot, arn, alln = {}, 0, 0, 0
UNIT = {'scalar': '', 'unknown': '', 'offon': '?', 'noyes': '?', 'yesno': '?', 'onoff': '?', 'hex': ''}
for mk in makes:
    pool, ids, models = [], {}, {}
    for f in files:
        if f != mk and not f.startswith(mk + '-'): continue
        d = json.load(open(f'{sig}/{f}.json')); mine = []
        for c in d['commands']:
            (sv, did), = c['cmd'].items()
            if sv not in ('21', '22') or not HX(did) or 'init' in c or 'baud' in c or c.get('proto') == '14230': continue   # قراءة فقط
            if not HX(c['hdr']) or len(c['hdr']) not in (3, 4): continue
            ss = []
            for s in c['signals']:
                m = s['fmt']
                if m['len'] > 32: continue
                a = tr(s['name']); alln += 1; arn += bool(a)
                mp = {k: v.get('description') or v.get('value') for k, v in (m.get('map') or {}).items()} or 0
                e = [s['name'], a or 0, m.get('bix', 0), m['len'], m.get('mul', 1), m.get('div', 1), m.get('add', 0), int(bool(m.get('sign'))), m.get('min', 0), m.get('max', 0), UNIT.get(m.get('unit'), m.get('unit') or ''), mp]
                while e[-1] == 0: e.pop()
                ss.append(e)
            if not ss: continue
            r = [c['hdr'], c.get('rax') or 0, c.get('eax') or 0, c.get('pri') or 0, sv + did, ss]
            k = json.dumps(r)
            if k not in ids: ids[k] = len(pool); pool.append(r)
            mine.append(ids[k])
        if mine: models[f[len(mk) + 1:] or '*'] = mine
    if not pool: continue
    # النماذج تشترك في أغلب الأوامر: نخزن أرقامها كمدى
    def rng(l):
        l = sorted(set(l)); o = []; i = 0
        while i < len(l):
            j = i
            while j + 1 < len(l) and l[j + 1] == l[j] + 1: j += 1
            o.append(l[i] if i == j else [l[i], l[j]]); i = j + 1
        return o
    os.makedirs(out + '/sig', exist_ok=True)
    open(f'{out}/sig/{mk}.js', 'w').write('SIG[%s]=%s;' % (json.dumps(mk), json.dumps({'c': pool, 'm': {k: rng(v) for k, v in models.items()}}, ensure_ascii=False, separators=(',', ':'))))
    index[mk] = sorted(k for k in models if k != '*'); tot += len(pool)
def fix(d):
    d = re.sub(r'([a-z/])([A-L])(?=[A-Z][a-z])', r'\1 \2 ', d.strip()); d = re.sub(r'^([A-L])(?=[A-Z][a-z])', r'\1 ', d)
    return re.sub(r'\s+', ' ', d).strip()
D = {}
for x in json.load(open(codes)):
    c = x['Code'].split('/')[0].strip(','); d = fix(x['Description'])
    if not re.fullmatch('P[0-9A-F]{4}', c) or 'eserved' in d or re.match('P[0-9A-F]{4}', d) or not d or c in D: continue
    a = tr(d, True); D[c] = [d, a] if a else [d]
open(out + '/dtc.js', 'w').write('const DTC=%s;' % json.dumps(D, ensure_ascii=False, separators=(',', ':')))
open(out + '/makes.js', 'w').write('const SIG={},MAKES=%s;' % json.dumps(index, ensure_ascii=False, separators=(',', ':')))
print(len(index), 'شركة', sum(map(len, index.values())), 'موديل', tot, 'طلب', f'أسماء عربية {arn}/{alln}', 'أعطال', len(D), 'منها عربي', sum(len(v) > 1 for v in D.values()))
