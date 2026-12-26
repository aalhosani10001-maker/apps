# واجهة في متصفح ببيانات وهمية: لقطات + أخطاء
import json,subprocess,sys
from pathlib import Path
from playwright.sync_api import sync_playwright
b=Path(__file__).resolve().parent.parent;out=Path('/tmp/shots');out.mkdir(exist_ok=True)
fx=subprocess.check_output(['node','-e',"const f=require('./tests/fixture.js');console.log(JSON.stringify([f(),f({at:f().at,power:{SPPowerDataType:[{sppower_battery_health_info:{sppower_battery_health:'Service',sppower_battery_health_maximum_capacity:'76%'}}]},trueTone:{supported:false},mdm:'MDM enrollment: Yes',shutdowns:null})]))"],cwd=b).decode()
demo="""window.__KIND__='%s';window.FX="""+fx+""";window.Demo=function(o){if(o.ev!=='mac')return;const r=d=>setTimeout(()=>fromApp('mac',Object.assign({rid:o.rid},d)),20);const f=FX[window.BAD?1:0];
if(o.cmd==='scan')r({done:true,raw:f});if(o.cmd==='live'){let n=0;const go=()=>{n++;const w=Math.sin(n/9)*12;const l=JSON.parse(JSON.stringify(f.live));l.temps.forEach(t=>t.v=Math.round((t.v+(t.g==='bat'?0:w))*10)/10);Object.assign(l,{cores:[62,48,35,20,71,30,12,9].map(x=>x+w),gpu:22+w,memUsed:9.8e9,memTotal:17179869184,swap:4e8,up:190000,thermal:0,watts:14.2+w/4,bat:{ac:false,chg:false,pct:64,raw:3398,v:11.6,w:-14.2,temp:30.6}});fromApp('mac',{rid:o.rid,live:l})};for(let i=0;i<90;i++)go()}
if(o.cmd==='heat'){for(let i=1;i<=70;i++)fromApp('mac',{rid:o.rid,s:i,total:120,cpu:i<20?100:88,gpu:50,live:{cores:[99],temps:[{g:'cpu',v:Math.min(96,55+i),n:'a'}],fans:[{rpm:i*60}],bat:{temp:33}}})}
if(o.cmd==='measure')r({done:true,L:[30,38,42,45,40,31],R:[28,36,40,44,39,30],out:{builtIn:true}});if(o.cmd==='keys')[53,18,19,12,13,14,0,1,2,49,55].forEach(c=>r({code:c,down:false}));if(o.cmd==='ports')r({ports:{ac:true,adapter:{Watts:67},usb:[{loc:'1',name:'USB Flash'}]}})};"""
with sync_playwright() as p:
    br=p.chromium.launch();errs=[]
    def pg(kind,w,h,dark=False):
        c=br.new_context(viewport={'width':w,'height':h},device_scale_factor=1,color_scheme='dark' if dark else 'light');x=c.new_page();x.on('pageerror',lambda e:errs.append(str(e)));x.on('console',lambda m:errs.append(m.text) if m.type=='error' else None)
        x.add_init_script(demo.replace('%s',kind,1));x.goto(f'file://{b}/www/index.html');x.wait_for_timeout(200);return x
    def s(x,n,full=True): 
        o=x.evaluate("document.documentElement.scrollWidth-innerWidth");
        if o>1: errs.append(f'{n}: overflow {o}')
        x.screenshot(path=str(out/f'{n}.png'),full_page=full)
    m=pg('phone',390,844);s(m,'p1-connect');m.evaluate("fromApp('found',{macs:['MacBook Pro']});A.pick('MacBook Pro')");s(m,'p2-code',False);m.evaluate("A.closeSheet();fromApp('link',{st:'on',mac:{name:'MacBook Pro'}})");s(m,'p3-home')
    m.evaluate("A.scan()");m.wait_for_timeout(200);m.evaluate("A.sec('battery');A.sec('parts')");s(m,'p4-report')
    m.evaluate("go('live')");m.wait_for_timeout(100);s(m,'p5-live');m.evaluate("go('tests')");s(m,'p6-tests')
    for k in ['screen','speakers','keys','ports','heat','official','body','mic']:
        m.evaluate(f"openTest('{k}')");m.wait_for_timeout(80)
        if k=='speakers': m.evaluate("A.measure()")
        if k=='heat': m.evaluate("A.run()")
        m.wait_for_timeout(120);s(m,'t-'+k,False);m.evaluate("closeTest()")
    m.evaluate("push('manual')");s(m,'p7-manual');m.evaluate("V.form.cap='88';V.form.cycles='300';A.manualGo()");m.wait_for_timeout(80);s(m,'p8-mseq',False);m.evaluate("closeTest(true)");s(m,'p9-mrep')
    d=pg('mac',1120,760);s(d,'m1-home');d.evaluate("BAD=1;A.scan()");d.wait_for_timeout(200);s(d,'m2-bad');d.evaluate("BAD=0;S.reports[0].at-=9e6;A.scan()");d.wait_for_timeout(200);s(d,'m3-good');d.evaluate("H.phone={on:true,seen:false,code:'482913',ip:'192.168.1.20',port:52011};push('host')");s(d,'m4-host');d.evaluate("go('live')");d.wait_for_timeout(100);s(d,'m5-live');d.evaluate("go('hist')");s(d,'m6-hist')
    k=pg('mac',1120,760,True);k.evaluate("BAD=1;A.scan()");k.wait_for_timeout(200);s(k,'d1-bad')
    d.evaluate("push('report',S.reports[1].id);A.pdf()");d.pdf(path=str(out/'report.pdf'),format='A4');br.close()
print('أخطاء:',errs or 'لا يوجد')
