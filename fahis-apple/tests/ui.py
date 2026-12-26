# واجهة في متصفح ببيانات وهمية: لقطات + أخطاء
import json,subprocess,sys
from pathlib import Path
from playwright.sync_api import sync_playwright
b=Path(__file__).resolve().parent.parent;out=Path('/tmp/shots');out.mkdir(exist_ok=True)
fx=subprocess.check_output(['node','-e',"const f=require('./tests/fixture.js');console.log(JSON.stringify([f(),f({at:f().at,power:{SPPowerDataType:[{sppower_battery_health_info:{sppower_battery_health:'Service',sppower_battery_health_maximum_capacity:'76%'}}]},trueTone:{supported:false},mdm:'MDM enrollment: Yes',shutdowns:null})]))"],cwd=b).decode()
demo="""window.__KIND__='%s';window.FX="""+fx+""";window.Demo=function(o){const self=o.ev==='self';if(o.ev!=='mac'&&!self)return;const r=d=>setTimeout(()=>fromApp('mac',Object.assign({rid:o.rid},d)),20);const f=FX[window.BAD?1:0];
if(self&&o.cmd==='scan')return r({done:true,raw:{id:'iPhone15,3',at:Date.now()/1000,mem:5.9e9,disk:255.8e9,free:90e9,os:'26.3',up:90000,uid:'U1',w:1290,h:2796,hz:120,thermal:0,cams:[{back:true},{back:true},{back:true},{back:false}],bio:{type:2,ok:true,code:0},sens:{acc:true,gyro:true,mag:true,baro:true}}});
if(self&&o.cmd==='live'){for(let i=0;i<60;i++)fromApp('mac',{rid:o.rid,live:{cores:[30+i%20,20,15,10,8,40].map(x=>x+Math.sin(i/5)*8),memUsed:3e9,memTotal:5.9e9,free:9e10,disk:2.56e11,thermal:0,up:90000,low:false,bat:{pct:72,ac:false,chg:false}}});return}
if(self&&o.cmd==='micLevel')return r({mics:['السفلي','الأمامي','الخلفي'],db:-30});if(self&&o.cmd==='motion')return r({x:.3,y:-.4,shake:.5,rot:2,mag:40});if(self&&o.cmd==='buttons')return r({btn:'up'});if(self&&o.cmd==='charge')return r({state:2,pct:72});if(self&&o.cmd==='net')return r({wifi:true,bt:5,near:7,gps:12,radio:'الجيل الخامس'});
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
    m=pg('phone',390,844);s(m,'p1-home');m.evaluate("A.scan('self')");m.wait_for_timeout(200);s(m,'p2-report')
    m.evaluate("go('live')");m.wait_for_timeout(100);s(m,'p3-live');m.evaluate("go('tests')");s(m,'p4-tests')
    for k in ['batt','about','screen','panel','speakers','mic','cams','face','buttons','motion','charge','net','heat','body']:
        m.evaluate(f"openTest('{k}')");m.wait_for_timeout(120)
        if k=='heat': m.evaluate("A.run()");m.wait_for_timeout(60)
        if k=='batt': m.evaluate('fromApp("text",{file:true,text:JSON.stringify({last_value_CycleCount:612,last_value_MaximumCapacityPercent:84})})')
        s(m,'t-'+k,True)
        if k=='batt': m.evaluate("A.battSave()")
        elif k=='about': m.evaluate("A.fs('parts:used');A.fs('owner:no');T.f.model='NG2V4AE/A';A.aboutSave()")
        else: m.evaluate("closeTest()")
    m.evaluate("push('report',cur)");s(m,'p5-after');m.evaluate("A.pdf()");m.pdf(path=str(out/'phone.pdf'),format='A4')
    m.evaluate("push('manual')");s(m,'p6-manual');m.evaluate("A.fd('watch');A.manualGo()");m.wait_for_timeout(80);s(m,'p7-watch',False);m.evaluate("closeTest(true)");s(m,'p8-wrep')
    m.evaluate("A.fd&&(V.form=null);push('manual');A.fd('pods');A.manualGo()");m.wait_for_timeout(60);s(m,'p9-pods',False);m.evaluate("closeTest()")
    m.evaluate("A.tab('home');A.macs()");s(m,'q1-macs');m.evaluate("fromApp('found',{macs:['MacBook Pro']});A.pick('MacBook Pro')");s(m,'q2-code',False);m.evaluate("A.closeSheet();fromApp('link',{st:'on',mac:{name:'MacBook Pro'}})");s(m,'q3-linked');m.evaluate("A.scan('mac')");m.wait_for_timeout(200);s(m,'q4-macrep');m.evaluate("go('live');A.src('mac')");m.wait_for_timeout(100);s(m,'q5-maclive');m.evaluate("go('hist')");s(m,'q6-hist')
    i=pg('phone',820,1180);s(i,'i1-ipad')
    d=pg('mac',1120,760);s(d,'m1-home');d.evaluate("BAD=1;A.scan()");d.wait_for_timeout(200);s(d,'m2-bad');d.evaluate("BAD=0;S.reports[0].at-=9e6;A.scan()");d.wait_for_timeout(200);s(d,'m3-good');d.evaluate("H.phone={on:true,seen:false,code:'482913',ip:'192.168.1.20',port:52011};push('host')");s(d,'m4-host');d.evaluate("go('live')");d.wait_for_timeout(100);s(d,'m5-live');d.evaluate("go('hist')");s(d,'m6-hist')
    k=pg('mac',1120,760,True);k.evaluate("BAD=1;A.scan()");k.wait_for_timeout(200);s(k,'d1-bad')
    d.evaluate("push('report',S.reports[1].id);A.pdf()");d.pdf(path=str(out/'report.pdf'),format='A4');br.close()
print('أخطاء:',errs or 'لا يوجد')
