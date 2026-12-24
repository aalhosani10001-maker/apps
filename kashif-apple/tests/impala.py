# ملف فحص حقيقي مجهول الهيكل + فحص أقدم: السلندران 1 و5 يطلعون، والمقارنة، والتقرير
import os,json,sys
from playwright.sync_api import sync_playwright
r=json.load(open(sys.argv[1])); old=json.loads(json.dumps(r)); old['id']='old1'; old['at']='2026-12-24T10:25:23.000Z'
for x in old['live']:
    if x['k']=='49': x['v']=18462
for t in old['tests']:
    if 0xA2<=t['m']<=0xA7: t['v']={(1,11):27,(1,12):43,(5,11):23,(5,12):44}.get((t['m']-0xA1,t['t']),1)
st={'v':1,'cars':[r['car']],'car':r['car']['id'],'scans':[r,old]}
with sync_playwright() as p:
    b=p.chromium.launch(args=['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']); pg=b.new_page(viewport={'width':390,'height':844},bypass_csp=True); E=[]; pg.on('pageerror',lambda e:E.append(str(e)))
    u='file://'+os.path.abspath('www/index.html'); pg.goto(u); pg.evaluate("s=>localStorage.setItem('kashif',s)",json.dumps(st)); pg.goto(u)
    print(pg.evaluate("S.cars[0].model+' '+S.scans[0].find.length+' '+S.scans[0].bad")); pg.evaluate("A.push('scan',S.scans[0].id)"); pg.wait_for_function("!document.querySelector('#view img[data-loc]')&&!Loc.busy",timeout=120000); pg.wait_for_timeout(300)
    print('overflow',pg.evaluate('document.documentElement.scrollWidth-innerWidth')); pg.screenshot(path='/tmp/shots/imp.png',full_page=True)
    pg.evaluate("$('#paper').innerHTML=R.build(S.scans[0],S.scans[0].find.map((f,i)=>{const u=Loc.img(S.scans[0],i),q=u&&partOf(f);return u?{u,q,w:Loc.where(S.scans[0],q)}:null}))"); pg.wait_for_timeout(500); pg.pdf(path='/tmp/shots/imp.pdf',prefer_css_page_size=True,print_background=True); print('errors',E); b.close()
