import json,os
from playwright.sync_api import sync_playwright
b=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));o=b+'/Resources/Assets.xcassets/AppIcon.appiconset/';h=open(b+'/tools/icon.html').read()
im=[{"filename":"ios.png","idiom":"universal","platform":"ios","size":"1024x1024"}]
with sync_playwright() as p:
    br=p.chromium.launch(executable_path='/opt/pw-browsers/chromium') if os.path.isfile('/opt/pw-browsers/chromium') else p.chromium.launch()
    def shot(px,n,mac):
        s=px/1024;pg=br.new_page(viewport={'width':px,'height':px});v=h.replace('width=1024 height=1024 viewBox',f'width={px} height={px} viewBox',1)
        if mac: v=v.replace('viewBox="0 0 1024 1024"','viewBox="-124 -124 1272 1272"').replace('<rect id=bg','<rect rx=230 id=bg')
        pg.set_content(v);pg.screenshot(path=o+n,omit_background=mac);pg.close()
    shot(1024,'ios.png',False)
    for z in (16,32,128,256,512):
        for k in (1,2):
            n=f'mac{z}@{k}x.png';shot(z*k,n,True);im.append({"filename":n,"idiom":"mac","size":f"{z}x{z}","scale":f"{k}x"})
json.dump({"images":im,"info":{"author":"xcode","version":1}},open(o+'Contents.json','w'),indent=1)
