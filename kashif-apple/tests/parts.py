# كل قطعة في التحليل لها رسم، ولكل موديل شكل
import json
from playwright.sync_api import sync_playwright
with sync_playwright() as p:
    b=p.chromium.launch(args=['--use-gl=angle','--use-angle=swiftshader','--enable-unsafe-swiftshader']); pg=b.new_page(bypass_csp=True); pg.on('pageerror',lambda e:print('ERR',e)); import os; pg.goto('file://'+os.path.abspath('www/index.html'))
    print(json.dumps(pg.evaluate("""()=>{const o={noshape:[],nopart:{},map:{}};for(const[k,l]of Object.entries(MAKES))for(const m of l)if(!LOC.models[k+'/'+m])o.noshape.push(k+'/'+m);
    const car={make:'Lexus',model:'ES',year:2016};let n=0,z=0;for(const c of[...Object.keys(DTC),...Object.keys(UCODE)]){const i=dtcInfo(c),q=partOf({code:c,en:i.en,ecus:['المحرك']});n++;if(!q){z++;continue}o.map[q.id]=(o.map[q.id]||0)+1;if(!PNAME[q.id])o.nopart['name '+q.id]=c;if(!(o['s'+q.id+q.n+q.bank+q.s]??=LOC.has(car,q,null)))o.nopart[JSON.stringify(q)]=c}
    for(const k in o)if(/^s[a-z]/.test(k)&&o[k]===true)delete o[k];o.n=n;o.z=z;
    o.w=[[car,{id:'coil',n:5}],[{make:'Mercedes-Benz',model:'GLE-Class',year:2020},{id:'coil',n:1},{n:6}],[{make:'Mercedes-Benz',model:'GLE-Class',year:2020},{id:'batt'}],[{make:'Chevrolet',model:'Impala',year:2018},{id:'coil',n:5}],[{make:'Toyota',model:'Land-Cruiser',year:2016},{id:'coil',n:3}],[{make:'Ford',model:'F-150',year:2016},{id:'coil',n:5}],[{make:'Porsche',model:'911'},{id:'coil',n:5}],[{make:'Lexus',model:'ES',year:2015,hyb:true,eng:'I4'},{id:'batt'}]].map(x=>{const w=LOC.where(...x);return[w.text,w.sure,w.eng,w.src.length]});
    const P='C0200 B1244 C1201'.split(' ').map(c=>partOf({code:c,en:'',ecus:['الفرامل ومانع الانغلاق']}));o.P=P;return o}"""),ensure_ascii=False,indent=0)); b.close()
