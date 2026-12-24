import sys, os, json
from playwright.sync_api import sync_playwright
O='/tmp/shots'; os.makedirs(O,exist_ok=True); errs=[]
with sync_playwright() as p:
    b=p.chromium.launch(args=['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']); pg=b.new_page(viewport={'width':390,'height':844},device_scale_factor=1,bypass_csp=True); pg.on('pageerror',lambda e:errs.append(str(e))); pg.on('console',lambda m:errs.append(m.text) if m.type=='error' else None)
    pg.goto('file://'+os.path.abspath('www/index.html')); W=lambda:pg.evaluate('document.documentElement.scrollWidth-innerWidth')
    def shot(n,full=False): pg.wait_for_timeout(150); o=W(); print(n,'overflow' if o>0 else 'ok',o); pg.screenshot(path=f'{O}/{n}.jpg',type='jpeg',quality=70,full_page=full)
    shot('0-home'); pg.evaluate('A.link()'); shot('1-link'); pg.evaluate('A.close();A.car()'); pg.select_option('#mk','Lexus'); pg.fill('#yr','2019'); pg.select_option('#mo','ES'); shot('2-car'); pg.click('#sv')
    pg.evaluate('A.demo()'); pg.wait_for_function("C.st==='on'",timeout=20000); shot('3-on')
    pg.evaluate("void A.scan('max')"); pg.wait_for_function("$('#gok')&&!$('#gok').disabled",timeout=20000); shot('g-live'); pg.click('#gok'); pg.wait_for_timeout(1500); shot('4-prog'); pg.wait_for_function("!C.busy",timeout=120000); pg.wait_for_function("!document.querySelector('#view img[data-loc]')&&!Loc.busy",timeout=120000); print('done sheet',pg.evaluate("!!$('#sheet').innerHTML")); shot('g-done'); pg.evaluate('A.close()'); pg.wait_for_function("!document.querySelector('#view img[data-loc]')&&!Loc.busy",timeout=120000); shot('5-result',True); pg.evaluate("Loc.open(S.scans[0].id,0)"); pg.wait_for_timeout(1500); print('v3',pg.evaluate("!!Loc.v")); open(O+'/v3.txt','w').write(pg.evaluate("$('#sheet').innerText")); shot('5b-place'); pg.evaluate('A.close()')
    pg.evaluate("document.querySelectorAll('details').forEach((d,i)=>d.open=i<3)"); shot('6-open',True)
    pg.evaluate("A.tab('live')"); pg.wait_for_timeout(2500); shot('7-live'); pg.evaluate("Live.rec()"); pg.wait_for_timeout(500)
    pg.evaluate("A.push('prog')"); pg.wait_for_timeout(300); shot('8-prog',True)
    pg.evaluate("A.tab('more')"); shot('9-more',True); pg.evaluate("A.push('cloud')"); shot('9b-cloud',True); pg.evaluate("S.cloud={on:true};const r=S.scans[0];r.demo=0;r.reply={title:'رد كلود',text:'السلندر 1 هو الأوضح.',items:[{ar:'كويل 1',why:'43 مرة',fix:'بدّل'}]};A.tab('home');A.push('scan',r.id)"); shot('9c-reply'); print('clean',pg.evaluate("Cloud.clean(S.scans[0]).vin+' '+/4000000/.test(JSON.stringify(Cloud.clean(S.scans[0])))+' '+Cloud.path(S.scans[0])")); pg.evaluate("S.scans[0].demo=true;S.cloud={on:false};A.tab('more');A.push('adapter')"); shot('10-adapter'); pg.evaluate("A.tab('home');A.push('parts')"); shot('11-parts',True); pg.evaluate("A.tab('log')"); shot('12-log')
    pg.evaluate("S.theme='dark';applyTheme();A.push('scan',S.scans[0].id)"); shot('13-dark')
    pg.evaluate("$('#paper').innerHTML=R.build(S.scans[0],S.scans[0].find.map((f,i)=>{const u=Loc.img(S.scans[0],i),q=u&&partOf(f);return u?{u,q,w:Loc.where(S.scans[0],q)}:null}))"); pg.pdf(path=O+'/r.pdf',prefer_css_page_size=True,print_background=True)
    pg.evaluate("A.tab('home');void A.scan('part','trans')"); pg.wait_for_function("$('#gok')&&$('#gok').innerText.includes('التالي')"); shot('g-run'); pg.click('#gok'); pg.wait_for_function("$('#gok')&&!$('#gok').disabled",timeout=20000); pg.click('#gok'); pg.wait_for_function("!C.busy&&S.scans.length>1",timeout=60000); print(pg.evaluate("JSON.stringify([S.scans[0].part,S.scans[0].dtc.length,S.scans[0].mfr.length])"))
    pg.evaluate("A.close();S.scans[0].demo=0;void Guide.after(S.scans[0].id)"); pg.wait_for_function("C.st==='off'",timeout=15000)
    for i in range(3): pg.click('#gok')
    shot('g-ask'); pg.click('text=لا، فيه مشكلة'); shot('g-bad'); print('after',pg.evaluate('S.scans[0].after')); pg.evaluate('A.close()')
    pg.evaluate("void A.scan('full')"); T=[]
    for i in range(3): T.append(pg.inner_text('#guide h1')); shot(f'g{i}'); pg.wait_for_timeout(1200 if i==2 else 50); shot(f'g{i}'); pg.click('#gok')
    T.append(pg.inner_text('#guide h1')); shot('g3'); pg.click('#gok'); T.append(pg.inner_text('#guide h1')); shot('g4'); pg.click('text=اشبك >> nth=-1'); pg.wait_for_timeout(200); shot('g4b'); pg.click('text=جرّب بسيارة وهمية'); pg.wait_for_function("$('#guide h1').innerText==='شغّل المحرك'",timeout=20000); pg.click('#gok'); pg.wait_for_function("$('#gok')&&!$('#gok').disabled",timeout=20000); pg.click('#gok'); pg.wait_for_function("!C.busy&&S.scans[0].level==='full'",timeout=60000); print(T,pg.evaluate("S.scans[0].running"))
    pg.reload(); print('reload',pg.evaluate('S.scans.length'),pg.evaluate('LOG.join(" | ")')); b.close()
print('errors',errs)
