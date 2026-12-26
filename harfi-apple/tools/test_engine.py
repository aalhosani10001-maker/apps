#!/usr/bin/env python3
"""اختبار المحرك: gcc -O2 -shared -fPIC -o /tmp/libharfi.so ../Engine/harfi.c -lm && python3 test_engine.py"""
import ctypes as C,json,os,random,math,time,sys
T=os.path.dirname(os.path.abspath(__file__)); L=C.CDLL('/tmp/libharfi.so')
class R(C.Structure): _fields_=[('text',C.c_uint16*48),('len',C.c_int32),('score',C.c_float),('cost',C.c_float),('zipf',C.c_float),('completion',C.c_int32),('user',C.c_int32)]
L.hf_open.restype=C.c_void_p; L.hf_zipf.restype=C.c_float
U=lambda s:(C.c_uint16*max(1,len(s)))(*map(ord,s)); F=lambda a:(C.c_float*len(a))(*a)
LAY={l['id']:l for l in json.load(open(T+'/../Resources/layouts.json'))}
class E:
    def __init__(s,l):
        s.d=C.c_void_p(L.hf_open(f'{T}/../Resources/dict/{l}.bin'.encode())); s.k={}
        for rows in ([LAY[l]['rows'],LAY[l].get('shift')] ):
            if not rows: continue
            w=max(map(len,LAY[l]['rows']))
            for y,r in enumerate(rows):
                for x,c in enumerate(r): s.k.setdefault(c,((w-len(r))/2+x+.5,y*1.35+.5))
        ks=list(s.k); L.hf_keys(s.d,U(''.join(ks)),F([s.k[c][0] for c in ks]),F([s.k[c][1] for c in ks]),len(ks))
        s.o=(R*12)()
    def res(s,n): return [(''.join(map(chr,s.o[i].text[:s.o[i].len])),round(s.o[i].score,2),round(s.o[i].cost,2),s.o[i].completion) for i in range(n)]
    def sug(s,t,prev=None,pts=None,ac=2):
        n=L.hf_suggest(s.d,U(t),len(t),F([p[0] for p in pts]) if pts else None,F([p[1] for p in pts]) if pts else None,U(prev or ''),len(prev or ''),s.o,8)
        a=L.hf_autocorrect(s.d,U(t),len(t),s.o,n,ac); r=s.res(n)
        return r,(r[a][0] if a>=0 else None)
    def next(s,p): return [x[0] for x in s.res(L.hf_next(s.d,U(p),len(p),s.o,8))]
    def glide(s,pts,prev=''): return [x[0] for x in s.res(L.hf_glide(s.d,F([p[0] for p in pts]),F([p[1] for p in pts]),len(pts),U(prev),len(prev),s.o,5))]
    def path(s,w,no=.22):
        ks=[s.k[c] for c in w if c in s.k]; ks=[(x+random.gauss(0,no),y+random.gauss(0,no)) for x,y in ks]; out=[]
        for a,b in zip(ks,ks[1:]):
            m=max(2,int(math.dist(a,b)*6)); out+=[(a[0]+(b[0]-a[0])*i/m,a[1]+(b[1]-a[1])*i/m) for i in range(m)]
        out.append(ks[-1])
        return [tuple(sum(out[max(0,min(len(out)-1,i+k))][j] for k in(-1,0,1))/3 for j in(0,1)) for i in range(len(out))]
if __name__=='__main__':
    random.seed(4); import wordfreq as wf
    e=E('ar')
    for t in 'السلا مشك الشارق تصمي لاكن الامارا مدرسه شلون وايج اجتامع التصميمم فيالبيت هخا مب عبدالعز انشاءالله ممكم'.split(): r,a=e.sug(t); print(t,'→',a,[x[:3] for x in r[:4]])
    for p in ['','السلام','إن','كيف','شو','صباح','ذوي']: print(p or '^',e.next(p)[:6])
    e2=E('en')
    for t in 'teh helo wat definatly tommorow becuase dont keybord iphon thnks hte fromthe london lov'.split(): r,a=e2.sug(t); print(t,'→',a,[x[:3] for x in r[:4]])
    print(e2.next('how'),e2.next(''))
    for l in LAY:
        e=E(l); W=[w for w in wf.top_n_list(l,3000) if len(w)>=3 and all(c in e.k for c in w)]; S=random.sample(W,min(250,len(W)))
        ok=top3=keep=g1=g3=0; tm=[];tg=[]
        for w in S:
            _,a=e.sug(w,'x'); keep+=a is None or a.lower()==w
            pts=[(e.k[c][0]+random.gauss(0,.33),e.k[c][1]+random.gauss(0,.33)) for c in w]
            t=''.join(min(e.k,key=lambda c:math.dist(e.k[c],p)) for p in pts)
            i=random.randrange(len(w))
            if t==w: t=w[:i]+random.choice('' if len(w)>4 else [c for c in e.k if math.dist(e.k[c],e.k[w[i]])<1.2 and c!=w[i]] or ['']) +w[i+1:] if len(w)<=4 else w[:i]+w[i+1:]; pts=None
            if pts and len(t)!=len(pts): pts=None
            t0=time.time(); r,a=e.sug(t,'x',pts); tm.append(time.time()-t0)
            ok+=(a or t).lower()==w; top3+=w in [x[0].lower() for x in r[:3]]
            if len(set(w))>2:
                P=e.path(w); t0=time.time(); g=[x.lower() for x in e.glide(P)]; tg.append(time.time()-t0); g1+=g[:1]==[w]; g3+=w in g[:3]
        n=len(S); print(f'{l}: صحيحة تُترك {keep/n:.0%} | خطأ يُصحح {ok/n:.0%} | ضمن 3 {top3/n:.0%} | سحب {g1/len(tg):.0%}/{g3/len(tg):.0%} | {1000*sum(tm)/n:.1f}ms max {1000*max(tm):.0f} | سحب {1000*max(tg):.0f}ms')
