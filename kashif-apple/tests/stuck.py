# أعطال صفحة التأكد: قطعة تسكت، تسكت مرة وترجع، إيقاف سابق، صفحة القراءات مشغولة، والسويتش مطفي
import os
from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    b=p.chromium.launch(); errs=[]
    def new(sil):
        pg=b.new_page(viewport={'width':390,'height':844},bypass_csp=True); pg.on('pageerror',lambda e:errs.append(str(e))); pg.goto('file://'+os.path.abspath('www/index.html'))
        # قناة غير تجريبية فوق السيارة الوهمية
        pg.evaluate("""sil=>{window.MUTE=0;window.CONN=0;const mk=()=>{const io=new SimCar({rpm:0});const w=io.write.bind(io);io.write=t=>{if(!window.MUTE)w(t)};return io};
          const old=connect;connect=d=>{if(d.demo)return old(d);CONN++;C.st='go';C.msg='نشبك مع القطعة';C.dev=d;C.demo=false;draw();if(sil==='once')MUTE=0;setTimeout(()=>ready(window.IOX=mk()),50)};connect({id:'x',name:'T'});}""",sil)
        pg.wait_for_function("C.st==='on'",timeout=20000); return pg
    OK="$('#gok')&&!$('#gok').disabled"
    pg=new(''); pg.evaluate("void A.scan('basic')"); pg.wait_for_function(OK,timeout=9000); print('normal ok'); pg.click('#gok'); pg.wait_for_function("S.scans.length===1&&!C.busy",timeout=30000); print('scan ok')
    pg=new(''); pg.evaluate("C.elm.stop=true;void A.scan('basic')"); pg.wait_for_function(OK,timeout=9000); print('after stop ok')
    pg=new(''); pg.evaluate("A.tab('live')"); pg.wait_for_timeout(500); pg.evaluate("MUTE=1;setTimeout(()=>MUTE=0,5500);void A.scan('basic')"); pg.wait_for_function(OK,timeout=25000); print('busy live ok')
    pg=new('once'); pg.evaluate("MUTE=1;void A.scan('basic')"); pg.wait_for_function(OK,timeout=40000); print('auto reconnect ok',pg.evaluate('CONN'))
    pg=new('always'); pg.evaluate("MUTE=1;void A.scan('basic')"); pg.wait_for_function("$('#glive')&&$('#glive').innerText.includes('أعد الاتصال')",timeout=90000); pg.screenshot(path='/tmp/shots/stuck.png'); print('fail shown',pg.evaluate('CONN')); pg.evaluate("MUTE=0"); pg.click('#glive .btn'); pg.wait_for_function(OK,timeout=20000); print('manual reconnect ok')
    pg=new(''); pg.evaluate("IOX.units=[];void A.scan('basic')"); pg.wait_for_function(OK,timeout=9000); pg.screenshot(path='/tmp/shots/noecu.png'); print('no ecu shown'); pg.click('.gh .ib'); pg.wait_for_function("!C.busy"); print('closed')
    print('errors',errs); b.close()
