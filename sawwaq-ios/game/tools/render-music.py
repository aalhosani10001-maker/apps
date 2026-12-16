# يولّد ملفات الراديو من src/music.js إلى ../web/music (مرة واحدة، وعند تغيير الموسيقى فقط) — يُشغّل من مجلد game
import subprocess, base64, os
from playwright.sync_api import sync_playwright
open('_m.js', 'w').write("import {track,STATIONS} from './src/music.js';window.ids=STATIONS.map(s=>s.id);window.R=async(s,v)=>{const b=await track(s,v),d=b.getChannelData(0),o=new Int16Array(d.length);for(let i=0;i<d.length;i++)o[i]=d[i]*32000;const u=new Uint8Array(o.buffer);let r='';for(let i=0;i<u.length;i+=32768)r+=String.fromCharCode(...u.subarray(i,i+32768));return btoa(r)}")
js = subprocess.run(['npx', 'esbuild', '_m.js', '--bundle'], capture_output=True, text=True).stdout; os.remove('_m.js')
with sync_playwright() as p:
    b = p.chromium.launch(); g = b.new_page(); g.goto('about:blank'); g.add_script_tag(content=js)
    for s in g.evaluate('ids'):
        for v in range(3):
            if os.path.exists(f'../web/music/{s}{v}.mp3'): continue  # احذف الملف لإعادة توليده
            raw = base64.b64decode(g.evaluate('([s,v])=>R(s,v)', [s, v]))
            subprocess.run(['ffmpeg', '-y', '-v', 'error', '-f', 's16le', '-ar', '44100', '-ac', '1', '-i', '-', '-af', 'volume=1.6,alimiter=limit=0.9:level=0', '-c:a', 'libmp3lame', '-b:a', '96k', f'../web/music/{s}{v}.mp3'], input=raw, check=True)
