# ضغطات عشوائية على كل الأزرار مع قطعة تسكت وتنقطع وتتأخر، بوقت افتراضي سريع. القاعدة: لا شيء يبقى معلقاً
import os,sys,json
from playwright.sync_api import sync_playwright
INIT=r"""(()=>{ // وقت افتراضي
 let T=1.7e12,q=[],id=1;const mc=new MessageChannel();window.VT={now:()=>T,jump:x=>{T+=x}};Date.now=()=>T;
 window.setTimeout=(f,ms=0,...a)=>{const o={i:id++,t:T+Math.max(0,ms||0),f:()=>f(...a)};q.push(o);return o.i};window.clearTimeout=i=>{q=q.filter(o=>o.i!==i)};
 window.setInterval=(f,ms)=>{const k=id++;const go=()=>{q.push({i:k,t:T+ms,f:()=>{go();f()}})};go();return k};window.clearInterval=window.clearTimeout;
 VT.run=ms=>new Promise(ok=>{const end=T+ms;let n=0;mc.port1.onmessage=()=>{q.sort((a,b)=>a.t-b.t||a.i-b.i);const o=q[0];if(!o||o.t>end||n++>200000){T=end;return ok(n)}q.shift();T=Math.max(T,o.t);try{o.f()}catch(e){window.FERR.push(String(e.stack||e))}mc.port2.postMessage(0)};mc.port2.postMessage(0)});
 window.FERR=[];window.addEventListener('unhandledrejection',e=>FERR.push('rej '+(e.reason&&e.reason.stack||e.reason)));
 window.webkit={messageHandlers:{app:{postMessage:m=>window.NAT&&NAT(m)}}};})();"""
SETUP=r"""seed=>{let r=seed*7919+13;const R=()=>(r=(r*1103515245+12345)%2147483648)/2147483648;window.RND=R;window.LOGA=[];
 let car=null,sess=0;window.DEV={mute:0,delay:5,sleep:0,car:null};
 window.NAT=m=>{if(m.cmd==='bleScan')setTimeout(()=>fromApp('dev',{id:'x',name:'OBDII',rssi:-40,ok:1}),50);
  else if(m.cmd==='connect'){const s=++sess;car=null;setTimeout(()=>{if(s!==sess)return;if(R()<.1){sess++;return fromApp('closed',{why:'timeout',text:''})}car=DEV.car=new SimCar({delay:0,rpm:R()<.4?700:0});if(DEV.sleep)car.units=[];car.heard=DEV.heard=DEV.heard||new Set();const w=car.write.bind(car);car.onData=t=>{const k=s;setTimeout(()=>{if(k===sess&&car)fromApp('rx',{t})},DEV.delay)};car.go=w;fromApp('open',{})},300)}
  else if(m.cmd==='write'){if(car&&!DEV.mute&&R()>.01)car.go(m.text)}
  else if(m.cmd==='disconnect'){sess++;car=null}};
 window.drv=()=>{sess++;car=null;fromApp('closed',{why:'gone',text:''})};LOC.image=()=>null;LOC.open=()=>({close(){},go(){}});}"""
STEP=r"""async k=>{const st=()=>[C.st,C.busy,Guide.g?Guide.g.n+'/'+Guide.g.L.length+(Guide.g.L[Guide.g.n]||{}).i:'-',tab,stack.length].join(' ');
 const vis=()=>{const top=document.querySelector('.prog')||($('#sheet').innerHTML&&$('#sheet'))||$('#guide');return [...(top||document).querySelectorAll('button')].filter(b=>!b.disabled&&!/حذف|احذف|استيراد|تصدير|نسخة|تقرير|واتساب|كلود|واي فاي|وهمية/.test(b.innerText))};
 for(let i=0;i<k;i++){const x=RND();let a;if(x<.04){DEV.mute^=1;a='mute '+DEV.mute}else if(x<.06){drv();a='closed'}else if(x<.11){DEV.delay=[5,40,900,3500][Math.floor(RND()*4)];a='delay '+DEV.delay}else if(x<.13){VT.jump(6e4);a='suspend'}else if(x<.15){DEV.sleep^=1;if(DEV.car&&DEV.sleep)DEV.car.units=[];a='sleep '+DEV.sleep}else{const b=vis();if(!b.length){a='none'}else{const w=b.map(e=>/aria-pressed/.test(e.outerHTML)?.03:/التالي|اشبك|آخر قطعة|OBDII|أعد الاتصال|تم$/.test(e.innerText)?9:/فحص|ابدأ|السابق|خلصت|شوف|افصل|إيقاف|الحية|جرّب|نعم/.test(e.innerText)||e.getAttribute('aria-label')?(C.st!=='on'&&/السابق|إغلاق/.test(e.innerText+e.getAttribute('aria-label'))?.7:3):1);let z=RND()*w.reduce((x,y)=>x+y,0),yi=0;while((z-=w[yi])>0&&yi<b.length-1)yi++;const y=b[yi];a=y.innerText.trim().split('\n')[0].slice(0,24)||y.getAttribute('aria-label');y.click();if(RND()<.08&&y.isConnected){y.click();a+=' x2'}}}
  LOGA.push(a+' → '+st());if(C.st==='on')window.ONS=(window.ONS||0)+1;await VT.run([30,300,1500,6000,25000][Math.floor(RND()*5)]);
  if(i%25===24){ // تهدئة: القطعة سليمة ولا أحد يضغط
   DEV.mute=0;DEV.delay=5;await VT.run(9e4);const idle=!document.querySelector('.prog')&&!(tab==='live'&&!stack.length)&&!(Guide.g&&Guide.g.L[Guide.g.n].live);
   const bad=[];if(C.busy&&idle)bad.push('busy '+C.busy);if(C.st==='go')bad.push('go forever');if(Guide.g&&Guide.g.L[Guide.g.n].live&&C.st==='on'&&$('#gok')&&$('#gok').disabled&&!/لازم تتعدل|انتبه/.test($('#glive').innerText))bad.push('guide stuck: '+$('#glive').innerText.slice(0,90));
   if(Guide.g&&Guide.g.L[Guide.g.n].link&&C.st==='on')bad.push('link step while on');
   const odd=[...(DEV.heard||[])].filter(h=>{const n=parseInt(h,16);return !(n>=0x600&&n<=0x7EF)&&!GMDIAG.includes(h)});if(odd.length)bad.push('bad address '+odd);if(bad.length)return{bad,st:st(),log:LOGA.slice(-30),L:LOG.slice(-12)}}}
 return {bad:[],log:LOGA,L:LOG.slice(-40),st:[S.scans.length,window.ONS]}}"""
A,B=int(sys.argv[1]),int(sys.argv[2]); from collections import Counter; K=Counter(); shown=0; TOT=[0,0]
with sync_playwright() as p:
    b=p.chromium.launch()
    for sd in range(A,B):
        pg=b.new_page(viewport={'width':390,'height':844},bypass_csp=True); pg.add_init_script(INIT); pg.goto('file://'+os.path.abspath('www/index.html')); pg.evaluate(SETUP,sd)
        o=pg.evaluate(STEP,200); er=pg.evaluate('FERR')
        for x in er[:3]: K['ERR '+x[:160]]+=1
        if os.environ.get('SHOW'): print(sd,json.dumps(o,ensure_ascii=False,indent=0))
        if not o['bad']: TOT=[TOT[0]+o['st'][0],TOT[1]+(o['st'][1] or 0)]
        if o['bad']:
            for x in o['bad']: K[x]+=1
            if shown<int(sys.argv[3] if len(sys.argv)>3 else 2): shown+=1; print(sd,json.dumps(o,ensure_ascii=False,indent=0))
        pg.close()
    b.close()
print(TOT,K.most_common(12))
