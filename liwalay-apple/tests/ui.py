# فحص الواجهة: python3 tests/ui.py  → لقطات في /tmp/shots
import json,os,sys,datetime as dt
from playwright.sync_api import sync_playwright
W=os.path.abspath(os.path.join(os.path.dirname(__file__),'..','www')); O='/tmp/shots'; os.makedirs(O,exist_ok=True)
sys.path.insert(0,os.path.join(W,'..','ci')); from demo import SEED,VIAS
errs=[]
with sync_playwright() as pw:
    b=pw.chromium.launch(args=['--no-sandbox'])
    def page(w=390,h=844,seed=SEED,**k):
        c=b.new_context(viewport=dict(width=w,height=h),device_scale_factor=1.5,**k); p=c.new_page()
        p.on('pageerror',lambda e:errs.append(str(e))); p.on('console',lambda m:errs.append(m.text) if m.type=='error' else None)
        p.goto('file://'+W+'/index.html')
        if seed: p.evaluate('s=>localStorage.setItem("liwalay.data",s)',json.dumps(seed)); p.reload()
        p.wait_for_timeout(900); return p
    def shot(p,n,full=True): p.wait_for_timeout(250); p.screenshot(path=f'{O}/{n}.png',full_page=full)
    def over(p,n):
        x=p.evaluate("()=>[document.documentElement.scrollWidth-innerWidth,[...document.querySelectorAll('#view *')].filter(e=>{const r=e.getBoundingClientRect();return r.width&&!e.closest('.chips.x')&&!e.closest('svg')&&(r.left<-1||r.right>innerWidth+1)&&!e.classList.contains('top')}).slice(0,3).map(e=>e.className+':'+e.textContent.slice(0,30))]")
        if x[0]>0 or x[1]: errs.append(f'overflow {n} {x}')
    p=page(seed=None); shot(p,'00-empty')
    # المسار الفعلي: كتابة سريعة ← مراجعة ← حفظ
    p.fill('[name=q]','سلفت محمد 500 على 3 دفعات من يوم 25'); p.click('.quick .btn'); p.wait_for_timeout(400); shot(p,'01-form',False)
    assert p.input_value('#amount')=='500' and p.input_value('#person')=='محمد'
    assert p.locator('[data-ra]').count()==3
    p.fill('[data-ra="0"]','200'); p.click('#save'); assert p.locator('.err').count()==1,'mismatch must fail'
    p.fill('[data-ra="1"]','150'); p.fill('[data-ra="2"]','150'); p.fill('#note','ملاحظة تجربة'); p.click('#save'); p.wait_for_timeout(300)
    s=json.loads(p.evaluate('localStorage.getItem("liwalay.data")')); assert [r['amount'] for r in s['debts'][0]['sched']]==[20000,15000,15000],s
    p.click('.check >> nth=0'); s=json.loads(p.evaluate('localStorage.getItem("liwalay.data")')); assert s['debts'][0]['pays'][0]['amount']==20000
    p.click('#toast button'); s=json.loads(p.evaluate('localStorage.getItem("liwalay.data")')); assert not s['debts'][0]['pays'],'undo'
    p.click('[data-a=tab][data-x=circles]'); p.click('.fab'); p.fill('#name','جمعية'); p.fill('#share','١٠٠٠'); p.fill('#count','6'); p.click('#save'); assert p.locator('.err').count()==1
    p.click('[data-me="2"]'); shot(p,'02-circleform',False); p.click('#save'); p.wait_for_timeout(300); s=json.loads(p.evaluate('localStorage.getItem("liwalay.data")')); assert s['circles'][0]['share']==100000 and s['circles'][0]['turns'][2]['me']
    p=page()
    for n,js in [('10-home',"A.tab('home')"),('11-in',"A.tab('in')"),('12-out',"A.tab('out')"),('13-debt',"A.tab('in');A.debt('a')"),('14-circles',"A.tab('circles')"),('15-circle',"A.circle('j')"),('16-member',"A.tab('circles');A.circle('k')"),('17-people',"A.tab('more');A.go('people')"),('18-person',"A.person(Core.nameKey('محمد سالم'))"),('19-payoff',"A.tab('more');S.settings.monthly=500000;A.go('payoff')"),('20-settings',"A.tab('more');A.go('settings')"),('21-more',"A.tab('more')"),('22-reports',"A.go('reports')")]:
        p.evaluate(js); over(p,n); shot(p,n)
    p.evaluate("A.tab('in');A.remindWA('a')"); shot(p,'23-wa',False); p.evaluate('closeSheet()'); p.evaluate("A.pay('b')"); shot(p,'24-pay',False); p.evaluate('closeSheet()'); p.evaluate("A.editDebt('b')"); shot(p,'25-edit',False); p.evaluate('closeSheet()')
    # مقاصة
    p.evaluate("A.person(Core.nameKey('محمد سالم'));A.offset(Core.nameKey('محمد سالم'))"); p.click('#yes'); assert p.evaluate("Core.people(S,now()).find(x=>x.key===Core.nameKey('محمد سالم')).out")==0
    # تعديل بلا تغيير لا يفسد البيانات
    p=page(); a=p.evaluate("JSON.stringify(S.debts)")
    for i in 'abcefg': p.evaluate(f"A.editDebt('{i}')"); p.click('#save'); p.wait_for_timeout(80)
    b2=p.evaluate("JSON.stringify(S.debts)"); assert a==b2,(a,b2)
    for i in 'jk': p.evaluate(f"A.editCircle('{i}')"); p.click('#save'); p.wait_for_timeout(80)
    assert p.evaluate("Core.circleCalc(S.circles[0],now()).rounds[0].missing.length")==0
    # زيادة مبلغ: من نموذج جديد ← اختيار الاسم ← الإضافة على الموجود
    p=page(); p.evaluate("A.newDebt('in')"); shot(p,'50-picks',False); p.fill('#amount','700'); p.fill('#person','محمد'); p.click('[data-name]'); assert p.input_value('#person')=='محمد سالم'; p.wait_for_timeout(100); shot(p,'51-known',False)
    p.click('[data-join=a]'); assert p.input_value('#amount')=='700'; p.fill('#note','سلفة ثانية للسيارة'); shot(p,'52-topup',False); p.click('#save'); p.wait_for_timeout(200)
    assert p.evaluate("[debt('a').amount,debt('a').adds.length,debt('a').sched.length,Core.calc(debt('a'),now()).left]")==[220000,2,4,220000]
    p.evaluate("addPay('a',50000,now(),'')"); over(p,'hist'); shot(p,'53-history'); p.evaluate("A.tab('in')"); shot(p,'54-list',False)
    p.evaluate("A.editDebt('a')"); shot(p,'55-edit',False); k=p.evaluate("JSON.stringify(debt('a'))"); p.click('#save'); assert k==p.evaluate("JSON.stringify(debt('a'))")
    p.evaluate("A.editDebt('a')"); p.click('#more'); p.fill('#amount','300'); p.click('[data-how=all]'); p.fill('#n','2'); p.click('#save'); assert p.evaluate("[debt('a').amount,Core.calc(debt('a'),now()).left,debt('a').adds.length]")==[250000,200000,3]
    p.evaluate("window.print=()=>{};makePDF('debt','a',true)"); p.wait_for_timeout(300); p.pdf(path=f'{O}/hist.pdf',prefer_css_page_size=True,print_background=True)
    p.evaluate("A.delAdd('a|'+debt('a').adds[2].id)"); assert p.evaluate("debt('a').amount")==220000; p.click('#toast button'); assert p.evaluate("debt('a').amount")==250000
    # تم الاستلام / تم السداد ← قسم المنتهي
    p=page(); p.evaluate("A.tab('in')"); shot(p,'70-list',False); p.click('[data-a=finish][data-x=g]'); assert p.evaluate("[isDone(debt('g')),Core.doneDate(debt('g'))===now()]")==[True,True]
    assert p.locator('details.fin [data-x=g]').count()==1 and p.locator('#list > .sheet [data-x=g]').count()==0
    p.click('#toast button'); assert not p.evaluate("isDone(debt('g'))"); p.click('[data-a=finish][data-x=g]')
    p.click('[data-a=finish][data-x=a]'); shot(p,'71-choice',False); p.click('#all'); assert p.evaluate("isDone(debt('a'))"); p.evaluate("document.querySelector('#toast').innerHTML=''"); over(p,'fin'); shot(p,'72-finished',False)
    p.click('details.fin [data-x=a]'); shot(p,'73-detail',False); p.click('[data-a=finDate]'); p.fill('#date','2026-12-01'); p.click('#save'); assert p.evaluate("Core.doneDate(debt('a'))")=='2026-12-01'
    p.click('[data-a=reopen]'); assert p.evaluate("Core.calc(debt('a'),now()).left")==150000
    p.evaluate("A.tab('in')"); p.click('details.fin summary'); p.wait_for_timeout(100); p.evaluate('render()'); assert not p.evaluate("document.querySelector('details.fin').open"); p.click('details.fin summary'); p.wait_for_timeout(100)
    p.evaluate("A.tab('out')"); p.click('[data-a=finish][data-x=c]'); p.evaluate("document.querySelector('#toast').innerHTML=''"); shot(p,'74-out',False); assert p.locator('[data-a=finish][data-x=e]').count()==0
    p.evaluate("A.person(Core.nameKey('محمد سالم'))"); shot(p,'75-person',False)
    p.evaluate("window.print=()=>{};makePDF('all','',true)"); p.wait_for_timeout(300); p.pdf(path=f'{O}/fin.pdf',prefer_css_page_size=True,print_background=True)
    p.evaluate("circle('k').turns.forEach((t,i)=>{circle('k').got[i]=now();circle('k').turns.forEach(m=>circle('k').pays[i+':'+m.id]=now())});A.tab('circles')"); shot(p,'76-circles',False); assert p.locator('details.fin [data-x=k]').count()==1
    # عن غيري
    X=json.loads(json.dumps(SEED)); p=page(seed=X); t0=p.evaluate("JSON.stringify([Core.totals(S,now()).in,Core.totals(S,now()).out])")
    p.click('[data-a=tab][data-x=vias]'); shot(p,'80-empty',False); p.click('.fab'); p.fill('#amount','5000'); p.fill('#from','أخوي'); p.click('#save'); assert p.locator('.err').count()==1
    p.fill('#to','أخوي'); p.click('#save'); assert p.locator('.err').count()==1; p.fill('#to','خا'); p.click('[data-for=to]'); p.click('[data-n="2"]'); p.fill('#note','تصليح سيارته'); shot(p,'81-form',False); p.click('#save'); p.wait_for_timeout(200)
    assert p.evaluate("[viaAll().length,JSON.stringify([Core.totals(S,now()).in,Core.totals(S,now()).out]),Core.totals(S,now()).viaOut]")==[1,t0,500000]
    p.click('[data-a=viaPay]'); shot(p,'82-pay',False); p.fill('#amount','1000'); p.click('#save'); assert p.evaluate("viaState(viaAll()[0])[0]")=='hold'
    p.click('.sheet [data-a=via]'); over(p,'via'); shot(p,'83-via'); p.click('.btn[data-a=viaPay]'); assert p.input_value('#amount')=='1,000'; p.click('#save'); assert p.evaluate("viaState(viaAll()[0])[0]")==''
    p.click('[data-a=viaTop]'); p.fill('#amount','500'); p.click('#save'); assert p.evaluate("[viaAll()[0].o.amount,viaAll()[0].i.amount]")==[550000,550000]
    p.evaluate("A.delAdd(viaAll()[0].i.id+'|'+viaAll()[0].i.adds[1].id)"); assert p.evaluate("[viaAll()[0].o.amount,viaAll()[0].i.amount]")==[500000,500000]
    p.click('[data-a=editVia]'); p.fill('#amount','6000'); p.click('#save'); assert p.evaluate("[viaAll()[0].xo.total,viaAll()[0].xi.total,viaAll()[0].xi.left]")==[600000,600000,500000]
    p.evaluate("A.debt(viaAll()[0].o.id)"); shot(p,'84-leg',False); p.click('[data-a=editDebt]'); k=p.evaluate("JSON.stringify(S.debts)"); p.click('#save'); assert k==p.evaluate("JSON.stringify(S.debts)")
    p.evaluate("nav.pop();render()"); p.click('.btn[data-a=viaPay]'); p.click('[data-v=b]'); p.fill('#amount','5000'); p.click('#save'); assert p.evaluate("viaDone(viaAll()[0])"); p.evaluate("A.tab('vias')"); assert p.locator('details.fin [data-a=via]').count()==1
    p.evaluate("A.tab('out');A.debt('c')"); p.click('[data-a=makeVia]'); p.fill('#who','سيف'); p.click('#save'); assert p.evaluate("viaAll().length")==2
    p.evaluate("A.viaSplit(debt('c').via)"); assert p.evaluate("[viaAll().length,S.debts.filter(d=>d.person==='سيف'&&!d.via).length]")==[1,1]
    so="(o=>JSON.stringify(o,(k,v)=>v&&typeof v==='object'&&!Array.isArray(v)?Object.fromEntries(Object.entries(v).sort()):v))"
    assert p.evaluate(so+"(readRaw(JSON.stringify(S)))")==p.evaluate(so+"(S)")
    p.evaluate("A.tab('home')"); p.fill('[name=q]','أخذت من أخوي 5000 وعطيتها خالد'); p.click('.quick .btn'); assert [p.input_value('#from'),p.input_value('#to'),p.input_value('#amount')]==['أخوي','خالد','5,000']; p.evaluate('closeSheet()')
    X['debts']+=VIAS; p=page(seed=X); over(p,'home-via'); shot(p,'85-home'); p.evaluate("A.tab('vias')"); over(p,'vias'); shot(p,'86-vias',False); p.evaluate("A.via('v1')"); shot(p,'87-via'); p.evaluate("A.person(Core.nameKey('خالد'))"); shot(p,'88-person',False)
    for k,i in [('all',''),('via','v1')]:
        p.evaluate(f"window.print=()=>{{}};makePDF('{k}','{i}',true)"); p.wait_for_timeout(300); p.pdf(path=f'{O}/v-{k}.pdf',prefer_css_page_size=True,print_background=True)
    X['settings']=dict(lang='en',theme='dark'); p=page(320,640,X); over(p,'en-via'); p.evaluate("A.tab('vias')"); over(p,'en-vias'); shot(p,'89-en',False); p.evaluate("A.via('v1')"); over(p,'en-via1'); shot(p,'90-en',False)
    # مجلد الحفظ (جسر وهمي)
    c=b.new_context(viewport=dict(width=390,height=844),device_scale_factor=1.5); p=c.new_page(); p.on('pageerror',lambda e:errs.append(str(e)))
    p.add_init_script("window.OUT=[];window.webkit={messageHandlers:{app:{postMessage:m=>OUT.push(m)}}}"); p.goto('file://'+W+'/index.html'); p.wait_for_timeout(500); shot(p,'60-first')
    J=json.dumps(SEED); q=c.new_page(); q.on('pageerror',lambda e:errs.append(str(e)))
    q.add_init_script("window.OUT=[];window.webkit={messageHandlers:{app:{postMessage:m=>OUT.push(m)}}};window.__VAULTAT__='2026-12-24 07:00';window.__VAULT__="+json.dumps(J)); q.goto('file://'+W+'/index.html'); q.wait_for_timeout(500); shot(q,'61-found',False)
    q.click('[data-a=close] >> nth=0'); assert q.evaluate("S.debts.length")==0; q.click('[data-a=vaultBack]'); q.click('#yes'); assert q.evaluate("[S.debts.length,S.circles.length,OUT.filter(m=>m.cmd==='save'&&m.data).length>0]")==[6,2,True]
    q.evaluate("fromApp('vault',{at:'2026-12-24 11:00'});A.tab('more')"); shot(q,'62-more'); q.evaluate("j=>fromApp('vaultList',{items:[{id:'main',at:'2026-12-24 11:00',json:j},{id:'prev',at:'2026-12-23 20:10',json:j}]})",J); shot(q,'63-copies',False)
    q.click('[data-v="1"]'); q.click('#yes'); q.evaluate("j=>fromApp('imported',{json:j})",J); assert q.locator('#yes').count()==1; q.click('#yes'); q.evaluate("fromApp('imported',{json:'x'})"); assert q.locator('#yes').count()==0
    q.evaluate("A.wipe()"); q.click('#yes'); assert q.evaluate("OUT.some(m=>m.cmd==='vaultClear')&&!hasData(S)"); q.evaluate("fromApp('vault',{error:'vault -34018'});A.tab('more')"); shot(q,'64-err')
    p=page()
    # نسخة احتياطية ذهاباً وإياباً + ملف خبيث
    assert p.evaluate("JSON.stringify(readRaw(JSON.stringify(S)))===JSON.stringify(S)")
    p.evaluate("S=readRaw(JSON.stringify({debts:[{amount:100,person:'<img src=x onerror=window.hacked=1>',note:'<script>'}],circles:[]}));render();A.tab('out')"); p.wait_for_timeout(200); assert not p.evaluate('window.hacked')
    e=json.loads(json.dumps(SEED)); e['settings']=dict(lang='en',theme='dark'); p=page(320,640,e)
    for n,js in [('30-en-home',"A.tab('home')"),('31-en-out',"A.tab('out')"),('32-en-circle',"A.tab('circles');A.circle('j')"),('33-en-set',"A.tab('more');A.go('settings')"),('34-en-debt',"A.tab('in');A.debt('a')")]: p.evaluate(js); over(p,n); shot(p,n)
    p.evaluate("A.newDebt('out')"); shot(p,'35-en-form',False)
    p=page(1280,820); shot(p,'40-desk',False); p.evaluate("A.tab('circles');A.circle('j')"); shot(p,'41-desk',False)
    for k,i in [('all',''),('circle','j'),('person','محمد سالم'),('debt','a')]:
        p.evaluate(f"window.print=()=>{{}};makePDF('{k}','{i}',true)"); p.wait_for_timeout(300); p.pdf(path=f'{O}/{k}.pdf',prefer_css_page_size=True,print_background=True)
    if '--icon' in sys.argv:
        q=b.new_page(viewport=dict(width=1024,height=1024)); q.goto('file:///tmp/icon.html'); q.screenshot(path='/tmp/icon.png')
    b.close()
print('أخطاء:',errs)
