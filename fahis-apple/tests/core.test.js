const C=require('../www/core.js'),fx=require('./fixture.js'),A=require('assert');
const sec=(j,k)=>j.secs.find(s=>s.k===k),J=(o,p,t)=>{const R=C.build(fx(o),p||'buy');R.tests=t||{};return C.judge(R)},has=(j,x)=>j.finds.some(f=>f.t.includes(x));
// تواريخ البطارية من عينتين حقيقيتين منشورتين
A.equal(C.day(C.batDate(54091727255090)),'2018/6/21');A.equal(C.day(C.batDate(58481083232819)),'2024/10/5');A.equal(C.day(C.batDate(19666)),'2018/6/18');A.equal(C.batDate(99),null);
A.equal(new Date(C.serialDate('C02XL0ABJGH5',2018)*1000).getUTCFullYear(),2018);A.equal(C.serialDate('ABCDE12345',2021),null);
let j=J();A.equal(sec(j,'battery').level,88);A.ok(!j.finds.some(f=>['bad','block','warn'].includes(f.s)),JSON.stringify(j.finds));A.equal(j.state,'unk');A.ok(j.left.length>8);
A.equal(C.build(fx(),'buy').mac.name,'ماك بوك برو (14 بوصة، 2021)');A.equal(C.build(fx(),'buy').mac.chip,'أبل إم 1 برو');
const bat=(x,y)=>({battery:Object.assign({},fx().battery,x),...(y?{power:{SPPowerDataType:[{sppower_battery_health_info:y}]}}:{})});
j=J(bat({},{sppower_battery_health:'Service Recommended',sppower_battery_health_maximum_capacity:'74%'}));A.ok(has(j,'يطلب صيانة'));A.equal(j.state,'bad');A.equal(j.finds.filter(f=>f.sec==='battery').length,1);
// بطارية أصغر عمراً من القرص = مبدلة
j=J(bat({BatteryData:{LifetimeData:{TotalOperatingTime:700}}}));A.ok(has(j,'البطارية مبدلة'));A.ok(!has(J(),'البطارية مبدلة'));
j=J({hw:{SPHardwareDataType:[{...fx().hw.SPHardwareDataType[0],activation_lock_status:'activation_lock_enabled'}],SPSoftwareDataType:[{}]}});A.equal(j.state,'block');A.ok(j.score<=35);
j=J({hw:{SPHardwareDataType:[{...fx().hw.SPHardwareDataType[0],activation_lock_status:'activation_lock_enabled'}],SPSoftwareDataType:[{}]}},'mine');A.notEqual(j.state,'block');
A.equal(J({mdm:'Enrolled via DEP: Yes\nMDM enrollment: Yes (User Approved)\n'}).state,'block');
A.ok(has(J({trueTone:{supported:false,available:false}}),'الشاشة مبدلة'));A.ok(has(J({touch:{type:0,ok:false,code:-6}}),'البصمة لا تعمل'));
j=J({nvme:null,live:{temps:[],fans:[]},shutdowns:null,crash:{readable:false,panics:[],apps:[]}});A.ok(sec(j,'disk').gaps.length&&sec(j,'heat').state==='unk'&&sec(j,'history').gaps.length>=2);
A.ok(has(J({shutdowns:'Previous shutdown cause: -60\nPrevious shutdown cause: -3'}),'انطفأ بنفسه مرتين'));
A.ok(has(J({},'buy',{speakers:{r:'ok',m:{L:[30,32,30,28,25,20],R:[1,2,0,1,0,1]}}}),'اليمنى ما انسمعت'));
const all={};C.TESTS.forEach(t=>all[t.k]={r:'ok',m:t.k==='official'?{pick:'none'}:t.k==='disk'?{write:4000,read:5000}:t.k==='memory'?{gb:4,bad:0}:t.k==='heat'?{keep:96,maxCpu:97,maxFan:4000,secs:120,why:'time'}:{}});
j=J({},'buy',all);A.equal(j.state,'ok',JSON.stringify(j.finds));A.equal(j.left.length,0);
const sm=[];for(let s=1;s<=60;s++)sm.push({s,cpu:s<20?100:60,gpu:-1,tc:60+s/2,tb:33,fan:0});const h=C.heatSum(sm,'time',60);A.equal(h.keep,60);A.equal(h.gpuKeep,null);
// جهاز بلا بطارية ولا بيانات: ما ينهار
C.judge(C.build({at:1,hw:null,sys:null},'mine'));C.judge({kind:'manual',purpose:'buy',mac:{name:'x',laptop:true},tests:{},at:1});
const fs=require('fs');if(fs.existsSync(__dirname+'/raw-ci.json')){const q=C.judge(C.build(JSON.parse(fs.readFileSync(__dirname+'/raw-ci.json')),'mine'));console.log('عينة الخادم:',q.title,q.done+'/'+q.total)}
A.ok(!/[٠-٩]/.test(fs.readFileSync(__dirname+'/../www/core.js','utf8')));console.log('كل اختبارات التحليل نجحت');
