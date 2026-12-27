#!/usr/bin/env python3
"""python3 make_faces.py NOTO_LOTTIE_DIR LOTTIE_JS OUT_DIR — الإيموجي المتحرك من جوجل (رخصة المشاع الإبداعي نسبة المصنف 4.0) على خلفية ملونة."""
import sys,os,json,io,subprocess
from playwright.sync_api import sync_playwright
N,JS,O=sys.argv[1:4]; H=os.path.dirname(os.path.abspath(__file__)); os.makedirs(O,exist_ok=True)
PICK={ # القسم: ضحك، حب، حزن وزعل، ردود، احتفال وأشياء، حيوانات
0:'1f602 1f923 1f606 1f604 1f601 1f605 1f600 1f60a 1f642 1f609 1f61c 1f92a 1f61d 1f61b 1f638 1f639 1f921 1f92d 1f60e 1f913',
1:'2764_fe0f 1f60d 1f970 1f618 1f929 1f63b 1f495 1f496 1f497 1f493 1f498 1f49e 1f499 1f49a 1f49c 1f5a4 2764_fe0f_200d_1f525 1f339 1f979 1f917 1f48c',
2:'1f62d 1f622 1f97a 1f614 1f494 1f621 1f624 1f92c 1f644 1f612 1f62b 1f629 1f971 1f634 1f912 1f927 1f915 1f631 1f628 1f630',
3:'1f44d 1f44e 1f44f 1f64f 1f64c 1f4aa 1f44b 270c_fe0f 1f91e 261d_fe0f 1fae1 1f914 1f9d0 1f928 1f92f 1f633 1f62e 1f632 1fae3 1f92b 1f910 1f440 1fae0 1f60f 2705 274c 2753 2757 1f4af',
4:'1f389 1f38a 1f973 1f382 1f381 1f388 1f525 2728 1f31f 26a1 1f680 1f4a5 1f4a1 1f4f8 1f514 23f0 2615 26bd 1f3af 1f393 1f4b8 1f31e 1f31b 1f327_fe0f 1f308 1f30a 1f6eb 1f3b6',
5:'1f648 1f649 1f64a 1f40e 1f412 1f422 1f424 1f41d 1f98b 1f984 1f438 1f42c 1f985 1f988 1f40c 1f410 1f996 1f63a 1f63e 1f640'}
BG=['#DCEBFF','#FFE0E6','#DDF5E4','#E9E1FF','#D6F3F5','#FFE6D1']
em={}
for g in json.load(open(H+'/../../Resources/emoji.json',encoding='utf8'))['groups']:
    for i in g['items']: em[i['e'].replace('\ufe0f','')]=i
S=220; FPS=10
html=f"<style>body{{margin:0}}#b{{width:{S}px;height:{S}px;box-sizing:border-box;padding:24px}}#a{{width:100%;height:100%}}</style><div id=b><div id=a></div></div><script>{open(JS,encoding='utf8').read()}</script><script>let A;function load(d,c){{if(A)A.destroy();document.getElementById('b').style.background=c;A=lottie.loadAnimation({{container:document.getElementById('a'),renderer:'svg',loop:false,autoplay:false,animationData:d}});return [A.totalFrames,A.frameRate]}}function at(f){{A.goToAndStop(f,true)}}</script>"
idx=[];tot=0;n=0
with sync_playwright() as p:
    b=p.chromium.launch(); pg=b.new_page(viewport=dict(width=S,height=S)); pg.set_content(html)
    for c,l in PICK.items():
        for code in l.split():
            f=f'{N}/{code}/lottie.json'
            if not os.path.exists(f): print('missing',code); continue
            e=''.join(chr(int(x,16)) for x in code.split('_')); it=em.get(e.replace('\ufe0f',''))
            if not it: print('no name',code); continue
            try: data=json.load(open(f))
            except ValueError: print('broken',code); continue
            T,R=pg.evaluate('([d,c])=>load(d,c)',[data,BG[n%6]]); K=min(32,max(12,round(T/R*FPS)))
            name=f'n{n:03d}'
            ff=subprocess.Popen(['ffmpeg','-y','-loglevel','error','-f','image2pipe','-c:v','mjpeg' if 0 else 'png','-r',str(round(K/(T/R),3)),'-i','-','-filter_complex','[0]split[a][b];[a]palettegen=max_colors=48:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle','-loop','0',f'{O}/{name}.gif'],stdin=subprocess.PIPE)
            for k in range(K): pg.evaluate('f=>at(f)',T*((k/K+.35)%1)); ff.stdin.write(pg.screenshot())
            ff.stdin.close(); ff.wait(); z=os.path.getsize(f'{O}/{name}.gif'); tot+=z
            idx.append(dict(f=name,t=it['a'] or e,k=it['k'],c=10+c,e=e)); n+=1
json.dump(idx,open(O+'/faces.json','w'),ensure_ascii=False,indent=0)
print(n,tot//1024,'KB')
