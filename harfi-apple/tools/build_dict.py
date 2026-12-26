#!/usr/bin/env python3
"""يبني قواميس الكيبورد: شجرة حروف + الكلمات التالية. python3 build_dict.py DATA_DIR OUT_DIR
المصادر: wordfreq (CC BY-SA)، قوائم AOSP (Apache 2)، نصوص UD وNLTK وLABR وASTD لعدّ الكلمات المتتالية فقط."""
import sys,re,gzip,struct,math,glob,os,collections
import wordfreq as wf
D,O=sys.argv[1],sys.argv[2]; C=D+'/c/'; T=os.path.dirname(os.path.abspath(__file__))
N=dict(ar=150000,en=70000,fr=70000,es=70000,de=80000,it=60000,pt=60000,tr=60000,ru=80000,fa=30000,ur=22000,hi=25000,id=30000,fil=30000)
AOSP=dict(en='en',fr='fr',es='es',de='de',it='it',pt='pt_BR',tr='tr',ru='ru')
RX=dict(ar=r'[ء-غف-يًٌٍ]+',fa=r'[ء-غف-یپچژکگی‌]+',ur=r'[ء-ۓ]+',hi=r'[ऀ-ॣॱ-ॿ]+')
AR='ar',
def low(s,l):
    if l=='tr': s=s.replace('I','ı').replace('İ','i')
    return s.lower()
def okword(w,l):
    if len(w)>24: return False
    if l in RX: return re.fullmatch(RX[l],w) is not None
    if l=='ru': return re.fullmatch(r"[а-яё]+(-[а-яё]+)*",low(w,l)) is not None
    return re.fullmatch(r"[a-zà-öø-ÿāăąćęğıłńœřśşšźżžß]+(['’-][a-zà-öø-ÿğışœß]+)*'?",low(w,l)) is not None
def words(l):
    d={}; z=wf.get_frequency_dict(l,'best')
    zip_=lambda f:math.log10(f)+9
    if l in AOSP:
        for line in gzip.open(f'{D}/{AOSP[l]}.gz','rt',encoding='utf8'):
            m=re.match(r' word=([^,]+),f=(\d+),flags=([^,]*)',line)
            if not m or 'offensive' in line and l!='en': continue
            w,f=m[1].replace('’',"'"),int(m[2])
            if f<=0 or not okword(w,l): continue
            k=low(w,l); fz=z.get(k)
            v=zip_(fz) if fz else min(3.0,1+f/80)
            if k not in d or f>d[k][2]: d[k]=(w,v,f)
        # كلمات شائعة حديثة ليست في القائمة القديمة
        for k,f in z.items():
            if zip_(f)>=4.0 and k not in d and okword(k,l) and len(k)>1 and l=='en': d[k]=(k,min(zip_(f),4.2),0)
        return {k:(v[0],v[1]) for k,v in d.items()}
    for k,f in z.items():
        if not okword(k,l) or (len(k)==1 and l=='ar' and k!='و'): continue
        if re.search(r'(.)\1\1',k) and not re.fullmatch(r'ه+',k): continue
        d[k]=(k,zip_(f))
    if l=='ar':
        def norm(w):
            w=re.sub('[أإآ]','ا',w); w=re.sub('ى$','ي',w); return re.sub('ة$','ه',w)
        g=collections.defaultdict(list)
        for k in d: g[norm(k)].append(k)
        for ks in g.values():
            if len(ks)<2: continue
            top=max(d[k][1] for k in ks)
            for k in ks:
                if d[k][1]<top-1.15: del d[k]
        for w in open(T+'/ar_boost.txt',encoding='utf8').read().split():
            d[w]=(w,max(4.3,d.get(w,(w,0))[1]))
        for line in open(T+'/ar_fixes.txt',encoding='utf8'):
            a,b=line.strip().split('=')
            if not b.startswith('?'): d.pop(a,None)
            b=b.lstrip('?')
            if ' ' not in b and b!=a:
                base=wf.zipf_frequency(b,'ar')
                d[b]=(b,max(d.get(b,(b,0))[1],min(base,6.5),3.6))
    return d
def texts(l):
    def ud(f):
        for x in open(C+f,encoding='utf8'):
            if x.startswith('# text = '): yield x[9:]
    if l=='ar':
        for x in open(C+'ar1',encoding='utf8',errors='ignore'): yield x.split('\t')[-1]
        for x in open(C+'ar2',encoding='utf8',errors='ignore'): yield x.rsplit('\t',1)[0]
        yield from ud('ar3')
        for _ in range(250): yield from open(T+'/ar_phrases.txt',encoding='utf8')
    elif l=='en':
        yield from ud('en1'); yield from ud('en2')
        for f in glob.glob(C+'en4_/webtext/*.txt')+glob.glob(C+'en6_/movie_reviews/*/*.txt'):
            yield from open(f,encoding='latin1')
        for f in glob.glob(C+'en5_/nps_chat/*.xml'):
            for m in re.findall(r'<Post[^>]*>([^<]+)',open(f,encoding='utf8',errors='ignore').read()): yield m
        for f in glob.glob(C+'en3_/brown/c*'):
            for x in open(f,encoding='latin1'): yield ' '.join(t.rsplit('/',1)[0] for t in x.split())
    else:
        if os.path.exists(C+l): yield from ud(l)
        eu=dict(fr='french',es='spanish',de='german',it='italian',pt='portuguese').get(l)
        if eu:
            for f in glob.glob(C+f'eu_/europarl_raw/{eu}/*'): yield from open(f,encoding='utf8',errors='ignore')
def build(l):
    d=words(l)
    d=dict(sorted(d.items(),key=lambda x:-x[1][1])[:N[l]])
    # أزواج
    big=collections.defaultdict(collections.Counter); uni=collections.Counter()
    for t in texts(l):
        t=t.replace('’',"'").replace(" n't","n't").replace(" 's","'s").replace('ـ','')
        if l=='ar': t=re.sub('[\u064b-\u0652]','',t)
        for s in re.split(r'[.!?؟،,;:()\[\]"«»\n…|#@_*/\\]+',t):
            prev='^'; uni['^']+=1
            for w in s.split():
                k=low(w.strip("'-"),l)
                if k in d:
                    big[prev][k]+=1; uni[k]+=1; prev=k
                else: prev='^x'
    big.pop('^x',None)
    ST=dict(ar='السلام صباح مساء كيف شو أنا إن الحمد ممكن هل متى وين تمام شكراً هلا مرحبا الله ما في وعليكم حياك أبي الحين',en='I The Hi Thanks Hello How What Can Please Yes No We You Good When Where Is Do It This').get(l)
    if ST:
        ks=[k for k in (low(x,l) for x in ST.split()) if k in d]; big['^']=collections.Counter({k:9000-i*300 for i,k in enumerate(ks)}); uni['^']=60000
    # الشجرة
    root={}
    for k,(w,z) in d.items():
        n=root
        for c in k: n=n.setdefault(c,{})
        n['']=(w,z)
    sys.setrecursionlimit(5000)
    def mx(n):
        m=0
        for c,ch in n.items():
            m=max(m, ch[1] if c=='' else mx(ch))
        n['\0m']=m; return m
    def enc(z): return max(1,min(255,round(z*30)))
    mx(root)
    q=collections.deque([(0,root)])
    out=[None]
    while q:
        i,n=q.popleft()
        ks=[c for c in n if c not in('','\0m')]
        ks.sort(key=lambda c:-n[c]['\0m'])
        first=len(out) if ks else 0
        if i==0: out[0]=[0,0,255,0,first]
        else: out[i][4]=first
        for j,c in enumerate(ks):
            ch=n[c]; fr=0; fl=1 if j==len(ks)-1 else 0
            if '' in ch:
                w,z=ch['']; fr=enc(z)
                if w!=low(w,l):
                    if len(w)>1 and w==w.upper(): fl|=4
                    elif w[0]!=low(w[0],l): fl|=2
            out.append([ord(c),fr,enc(ch['\0m']),fl,0]); q.append((len(out)-1,ch))
    return d,big,uni,out

def write(l):
    d,big,uni,nodes=build(l)
    index={}
    # رقم العقدة لكل كلمة
    def find(k):
        i=0
        for c in k:
            j=nodes[i][4]
            while nodes[j][0]!=ord(c): j+=1
            i=j
        return i
    pool=bytearray(); off={}
    def s_(w):
        if w not in off:
            off[w]=len(pool)//2; b=w.encode('utf-16le'); pool.extend(struct.pack('<H',len(b)//2)+b)
        return off[w]
    small=l not in('ar','en'); prevs=[]; nx=[]
    for p,c in big.items():
        tot=uni[p]; L=[(w,n) for w,n in c.most_common(24 if p!='^' else 40) if n>=(2 if small else 3) and n/tot>=0.0015]
        if not L: continue
        prevs.append((0 if p=='^' else find(p),L,tot))
    prevs.sort(key=lambda x:x[0]); pt=[]
    for i,L,tot in prevs:
        pt.append((i,len(nx)))
        for w,n in L: nx.append((s_(d[w][0]),max(1,min(255,round(255+math.log10(n/tot)*85)))))
    pt.append((0xffffffff,len(nx)))
    with open(f'{O}/{l}.bin','wb') as f:
        f.write(b'HRF1'+struct.pack('<IIII',len(nodes),len(pt),len(nx),len(pool)))
        for ch,fr,m,fl,ki in nodes: f.write(struct.pack('<HBBI',ch,fr,m,ki<<8|fl))
        for a in pt: f.write(struct.pack('<II',*a))
        for o,s in nx: f.write(struct.pack('<I',o<<8|s))
        f.write(pool)
    print(l,len(d),'nodes',len(nodes),'pairs',len(nx),os.path.getsize(f'{O}/{l}.bin')//1024,'KB',flush=True)
for l in (sys.argv[3:] or N): write(l)
