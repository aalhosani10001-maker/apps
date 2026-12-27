#!/usr/bin/env python3
"""python3 make.py FONTS_DIR OUT_DIR [sheet] — يرسم المشاهد في متصفح ويصدّرها صوراً متحركة."""
import sys,os,json,base64,subprocess,glob,io
from playwright.sync_api import sync_playwright
F,O=sys.argv[1:3]; H=os.path.dirname(os.path.abspath(__file__)); N,FPS=34,17; os.makedirs(O,exist_ok=True)
G=[0,0,0,0,3,1,2,2,2,1,1,4,4,0,4,4,4,3,2,0,1,4,4,4]  # تحية، شكر، دعاء، تهنئة، ردود
css=''
for fam,p,w in[('Lalezar','lalezar/files/lalezar-arabic-400-normal',400),('Marhey','marhey/files/marhey-arabic-700-normal',700),('Aref Ruqaa','aref-ruqaa/files/aref-ruqaa-arabic-700-normal',700)]:
    css+=f"@font-face{{font-family:'{fam}';font-weight:{w};src:url(data:font/woff2;base64,{base64.b64encode(open(f'{F}/{p}.woff2','rb').read()).decode()})}}"
html=f"<style>{css}body{{margin:0}}</style><svg id=s width=320 height=320 viewBox='0 0 320 320'></svg><script>{open(H+'/scenes.js',encoding='utf8').read()}\nfunction draw(i,t){{document.getElementById('s').innerHTML='<rect width=320 height=320 fill=\"'+S[i][2]+'\"/>'+S[i][3](t)}}</script>"
with sync_playwright() as p:
    b=p.chromium.launch(); pg=b.new_page(viewport=dict(width=320,height=320)); pg.set_content(html)
    n=pg.evaluate("S.length"); idx=[]
    pg.evaluate("Promise.all(['Lalezar','700 20px Marhey','700 20px Aref Ruqaa'].map(f=>document.fonts.load(f.includes('px')?f:'20px '+f,'سلام')))")
    if len(sys.argv)>3:
        from PIL import Image
        sh=Image.new('RGB',(8*200,n//8*200+(200 if n%8 else 0)))
        for i in range(n):
            pg.evaluate(f"draw({i},{sys.argv[3]})"); im=Image.open(io.BytesIO(pg.screenshot())).convert('RGB').resize((200,200)); sh.paste(im,(i%8*200,i//8*200))
        sh.save(O+'/sheet.png'); sys.exit()
    for i in range(n):
        ff=subprocess.Popen(['ffmpeg','-y','-loglevel','error','-f','image2pipe','-c:v','png','-r',str(FPS),'-i','-','-filter_complex','[0]split[a][b];[a]palettegen=max_colors=64:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle','-loop','0',f'{O}/g{i+1:02d}.gif'],stdin=subprocess.PIPE)
        for k in range(N): pg.evaluate(f"draw({i},{(k/N+.5)%1})"); ff.stdin.write(pg.screenshot())
        ff.stdin.close(); ff.wait()
        t,w=pg.evaluate(f"[S[{i}][0],S[{i}][1]]"); idx.append(dict(f=f'g{i+1:02d}',t=t,k=w,c=G[i]))
    json.dump(idx,open(O+'/gifs.json','w'),ensure_ascii=False,indent=0)
    print(n,sum(os.path.getsize(x) for x in glob.glob(O+'/*.gif'))//1024,'KB',max(os.path.getsize(x) for x in glob.glob(O+'/*.gif'))//1024)
