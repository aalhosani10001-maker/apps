import sys,os,json,base64
from playwright.sync_api import sync_playwright
os.makedirs('/tmp/loc',exist_ok=True)
J=json.loads(sys.argv[1])
with sync_playwright() as p:
    b=p.chromium.launch(args=['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']); pg=b.new_page(); pg.on('pageerror',lambda e:print('ERR',e)); pg.goto('about:blank'); pg.add_script_tag(path='www/locate.js')
    for i,(car,q,seen) in enumerate(J):
        r=pg.evaluate("([c,q,s])=>{const t=performance.now();const u=LOC.image(c,q,s);return [u,performance.now()-t]}",[car,q,seen])
        if r[0]: open(f'/tmp/loc/{i:02}.jpg','wb').write(base64.b64decode(r[0].split(',')[1]))
        print(i,q,bool(r[0]),round(r[1]))
    b.close()
