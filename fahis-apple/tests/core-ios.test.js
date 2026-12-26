const C=require('../www/core.js'),P=globalThis.CoreP,A=require('assert');
const raw=(o={})=>Object.assign({id:'iPhone15,3',at:Date.UTC(2026,11,26)/1000,mem:5.9e9,disk:255.8e9,free:90e9,os:'26.3',up:90000,uid:'U1',w:1290,h:2796,hz:120,thermal:0,cams:[{back:true},{back:true},{back:true},{back:false}],bio:{type:2,ok:true,code:0},sens:{acc:true,gyro:true,mag:true,baro:true}},o);
const J=(o,t,b,p)=>{const R=P.build(raw(o),p||'buy');R.tests=t||{};R.bat=b||null;return C.judge(R)},has=(j,x)=>j.finds.some(f=>f.t.includes(x)),sec=(j,k)=>j.secs.find(s=>s.k===k);
let R=P.build(raw(),'buy');A.equal(R.mac.name,'آيفون 14 برو ماكس');A.equal(R.mac.mem,6);A.equal(R.ssd.nominal,256);A.equal(R.mac.year,2022);
for(const v of Object.values(P.NAMES)){const a=C.ar(v);A.ok(!/[A-Za-z]/.test(a),v+' ← '+a)}
let j=J();A.equal(j.finds.length,0);A.ok(sec(j,'battery').gaps.length);A.equal(j.state,'unk');A.equal(j.tests,19);
// ملف التحليلات: صيغ مختلفة
const f='{"timestamp":"2026-12-25 23:59:59","x":1}\n{"message":{"last_value_AppleRawMaxCapacity":3900,"last_value_CycleCount":612,"last_value_MaximumCapacityPercent":84,"last_value_NominalChargeCapacity":3650}}';
let a=P.analytics(f);A.deepEqual([a.cap,a.cycles,a.max],[84,612,3650]);A.equal(P.analytics('hello'),null);A.equal(P.analytics('\\"last_value_CycleCount\\":77').cycles,77);A.equal(P.analytics('{"MaximumCapacityPercent":101,"CycleCount":3}').cap,100);A.equal(P.analytics('{"MaximumCapacityPercent":-1}'),null);
j=J({},{batt:{r:'ok'}},Object.assign({src:'file'},a));A.ok(has(j,'قريبة من حد التبديل')&&has(j,'612 دورة'));// حد 14 برو ماكس 500
A.ok(!has(J({id:'iPhone16,1'},{},{cap:90,cycles:612}),'دورة'));A.ok(has(J({},{},{cap:74,cycles:300}),'البطارية ضعيفة'));A.ok(has(J({},{},{cap:100,cycles:480}),'لا تناسب'));A.ok(has(J({},{},{cap:100,cycles:12}),'قد تكون مبدلة'));
A.ok(has(J({cams:[{back:true},{back:true},{back:false}]}),'عدسة خلفية'));A.ok(!has(J({id:'iPhone17,5',cams:[{back:true},{back:false}]}),'عدسة'));A.ok(has(J({bio:{code:-6}}),'غير متوفرة'));
j=J({},{about:{r:'bad',m:{parts:'unknown',model:'NG2V4AE/A',owner:'yes',sup:'no',car:'no'}}});A.equal(j.state,'block');A.ok(has(j,'غير معروفة')&&has(j,'بديل من الصيانة'));A.notEqual(J({},{about:{r:'ok',m:{owner:'yes'}}},null,'mine').state,'block');
const all={};P.P.forEach(t=>all[t.k]={r:'ok',m:t.k==='about'?{parts:'none',model:'MG2V4AE/A',owner:'no',sup:'no',car:'no'}:t.k==='disk'?{write:900,read:1500}:t.k==='memory'?{gb:.3,bad:0}:t.k==='heat'?{keep:82,maxT:1,secs:120,why:'time'}:{}});
j=J({},all,{cap:93,cycles:210});A.equal(j.state,'ok',JSON.stringify(j.finds));A.equal(j.left.length,0);A.equal(j.done,j.total);
A.equal(P.build(raw({id:'iPad16,3'}),'mine').dev,'pad');
for(const dev of ['phone','pad','watch','pods']){const q=C.judge({kind:'manual',dev,purpose:'buy',mac:{name:'x'},tests:{},at:1});A.equal(q.done,0,dev);A.ok(q.left.length>6)}
A.equal(C.judge({kind:'manual',dev:'pods',purpose:'buy',mac:{},tests:{about:{r:'bad',m:{owner:'yes',fake:true}}},at:1}).state,'block');
console.log('اختبارات الآيفون نجحت');
