/* التحليل: raw من النظام ← تقرير ← حكم. بلا واجهة، ويُختبر في tests/core.test.js */
(function(root){'use strict';
const num=v=>v==null||v===''||isNaN(+v)?null:+v, r1=v=>Math.round(v*10)/10, arr=v=>Array.isArray(v)?v:[], DAY=86400;
const n0=v=>Math.round(v).toLocaleString('en-US');
function day(t){const d=new Date(t*1000);return d.getFullYear()+'/'+(d.getMonth()+1)+'/'+d.getDate()}
function span(h){const d=h/24;return d<60?n0(d)+' يوم':d<700?n0(d/30.4)+' شهر':r1(d/365)+' سنة'}

const YEARS={'MacBookPro11,1':2014,'MacBookPro11,2':2014,'MacBookPro11,3':2014,'MacBookPro11,4':2015,'MacBookPro11,5':2015,'MacBookPro12,1':2015,'MacBookPro13':2016,'MacBookPro14':2017,'MacBookPro15,1':2018,'MacBookPro15,2':2018,'MacBookPro15,3':2019,'MacBookPro15,4':2019,'MacBookPro16,1':2019,'MacBookPro16,4':2019,'MacBookPro16,2':2020,'MacBookPro16,3':2020,'MacBookPro17,1':2020,'MacBookPro18':2021,'MacBookAir7':2015,'MacBookAir8,1':2018,'MacBookAir8,2':2019,'MacBookAir9,1':2020,'MacBookAir10,1':2020,'MacBook8':2015,'MacBook9':2016,'MacBook10':2017,'Mac14,2':2022,'Mac14,7':2022,'Mac14,5':2023,'Mac14,6':2023,'Mac14,9':2023,'Mac14,10':2023,'Mac14,15':2023,'Mac15,3':2023,'Mac15,6':2023,'Mac15,7':2023,'Mac15,8':2023,'Mac15,9':2023,'Mac15,10':2023,'Mac15,11':2023,'Mac15,12':2024,'Mac15,13':2024,'Mac16,1':2024,'Mac16,5':2024,'Mac16,6':2024,'Mac16,7':2024,'Mac16,8':2024,'Mac16,12':2025,'Mac16,13':2025};
function modelYear(id,desc){const m=/\b(20[12]\d)\b/.exec(desc||'');if(m)return +m[1];return YEARS[id]||YEARS[String(id||'').split(',')[0]]||null}
/* الرقم التسلسلي القديم (12 خانة) يحمل سنة الصنع وأسبوعه. الجديد عشوائي ولا يدل على شيء. */
function serialDate(s,year){
  if(!s||s.length!==12)return null;const Y='CDFGHJKLMNPQRSTVWXYZ',W='123456789CDFGHJKLMNPQRTVWXY',y=Y.indexOf(s[3]),w=W.indexOf(s[4]);if(y<0||w<0)return null;
  let yr=2010+(y>>1);if(year&&yr<year-2)yr+=10;const t=Date.UTC(yr,0,1)/1000+((y&1?26:0)+w)*7*DAY;return year&&Math.abs(yr-year)>4?null:t}
/* تاريخ صنع البطارية: رقم معبأ قديم، أو ستة أرقام نصية معكوسة في الأنظمة الأحدث */
function batDate(v){
  v=num(v);if(!v)return null;let y,m,d;
  if(v<65536){y=1980+(v>>9);m=(v>>5)&15;d=v&31}
  else{let s='',x=BigInt(Math.round(v));while(x>0n){s+=String.fromCharCode(Number(x&255n));x>>=8n}if(!/^\d{6}$/.test(s))return null;y=1992+ +s.slice(0,2);m=+s.slice(2,4);d=+s.slice(4)}
  if(m<1||m>12||d<1||d>31||y<2008||y>new Date().getFullYear()+1)return null;return Date.UTC(y,m-1,d)/1000}
function edidDate(hex){const b=(hex||'').replace('hex:','');if(b.length<36)return null;const w=parseInt(b.substr(32,2),16),y=1990+parseInt(b.substr(34,2),16);return y<2008||y>2040||w>53?null:Date.UTC(y,0,1+w*7)/1000}
const AR=[[/MacBook Pro/g,'ماك بوك برو'],[/MacBook Air/g,'ماك بوك آير'],[/MacBook Neo/g,'ماك بوك نيو'],[/MacBook/g,'ماك بوك'],[/Mac mini/gi,'ماك ميني'],[/Mac Studio/g,'ماك ستوديو'],[/iMac/g,'آي ماك'],[/iPhone XS/g,'آيفون إكس إس'],[/iPhone XR/g,'آيفون إكس آر'],[/iPhone X/g,'آيفون إكس'],[/iPhone 6s/g,'آيفون 6 إس'],[/\(M(\d+)\)/g,'(إم $1)'],[/iPhone/g,'آيفون'],[/iPad/g,'آيباد'],[/ Air/g,' آير'],[/ mini/g,' ميني'],[/ Plus/g,' بلس'],[/ Duo/g,' ديو'],[/ SE/g,' إس إي'],[/(\d)e\b/g,'$1 إي'],[/\(A16\)/g,'(إيه 16)'],[/\(A17 Pro\)/g,'(إيه 17)'],[/(\d+)(st|nd|rd|th)[- ][Gg]en(eration)?/g,'الجيل $1'],[/Mac Pro/g,'ماك برو'],[/Apple Virtual Machine \d*/g,'ماك افتراضي'],[/\((\d+)-inch, /g,'($1 بوصة، '],[/-inch/g,' بوصة'],[/Early |Mid |Late /g,''],[/Apple M(\d+)/g,'أبل إم $1'],[/ Ultra/g,' ألترا'],[/ Pro\b/g,' برو'],[/ Max/g,' ماكس'],[/, M(\d+)/g,'، إم $1'],[/\(Virtual\)/g,'(افتراضي)'],[/Two Thunderbolt \d ports|Four Thunderbolt \d ports|Thunderbolt \d/g,'']];
const ar=s=>AR.reduce((a,[x,y])=>a.replace(x,y),String(s||'')).replace(/[،,]\s*\)/g,')').trim();
const known=s=>s&&!/^unknown$/i.test(s)?s:'';
const cpuName=s=>/Intel|Xeon/.test(s)?'إنتل '+((/i[3579]/.exec(s)||[''])[0].replace('i','آي ')):ar(s);

/* ---------- بناء التقرير ---------- */
function groupTemps(t){const g={};arr(t).forEach(x=>{(g[x.g]=g[x.g]||[]).push(x.v)});const o={};for(const k in g){const a=g[k];o[k]={max:Math.max(...a),avg:r1(a.reduce((x,y)=>x+y,0)/a.length),n:a.length}}return o}
function build(raw,purpose){
  const H=((raw.hw||{}).SPHardwareDataType||[])[0]||{},O=((raw.hw||{}).SPSoftwareDataType||[])[0]||{},Y=raw.sys||{},id=H.machine_model||Y.model||'';
  const name=raw.product&&!/virtual/i.test(raw.product)?raw.product:H.machine_name||'Mac',year=modelYear(id,raw.product);
  const gpu=((raw.disp||{}).SPDisplaysDataType)||[],inner=[].concat(...gpu.map(g=>arr(g.spdisplays_ndrvs))).find(d=>/internal|built/i.test((d.spdisplays_connection_type||'')+(d.spdisplays_display_type||'')));
  const laptop=/MacBook/.test(name+id+(H.machine_name||''));
  const R={v:1,kind:'auto',purpose:purpose||'mine',at:raw.at,tests:{},live:raw.live||{}};
  R.mac={name:ar(name),id,laptop,year,chip:cpuName(known(H.chip_type)||known(H.cpu_type)||Y.cpu||''),arm:!!Y.arm,cores:String(H.number_processors||'').replace('proc ','').split(':')[0]||null,gpuCores:(gpu.find(g=>g.sppci_cores)||{}).sppci_cores||null,
    mem:num(Y.mem)?Math.round(Y.mem/1073741824):null,serial:H.serial_number||'',os:String(O.os_version||'').replace(/macOS /,'').replace(/\s*\(.*/,''),up:Y.up,setup:num(Y.setup)||null,made:serialDate(H.serial_number,year)};
  /* البطارية */
  const b=raw.battery,pw=arr((raw.power||{}).SPPowerDataType).find(x=>x.sppower_battery_health_info)||{},hi=pw.sppower_battery_health_info||{};
  if(b){const D=b.BatteryData||{},L=D.LifetimeData||b.LifetimeData||{},des=num(b.DesignCapacity)||num(D.DesignCapacity),rawMax=num(b.AppleRawMaxCapacity)||(num(b.MaxCapacity)>200?num(b.MaxCapacity):null)||num(b.NominalChargeCapacity),sys=num(String(hi.sppower_battery_health_maximum_capacity||'').replace('%',''));
    const cells=arr(b.CellVoltage||D.CellVoltage).map(Number).filter(x=>x>2000);
    R.bat={cap:sys||(rawMax&&des?Math.min(100,Math.round(rawMax/des*100)):null),capSrc:sys?'system':'calc',real:rawMax&&des?r1(rawMax/des*100):null,design:des,max:rawMax,cycles:num(b.CycleCount),limit:num(b.DesignCycleCount9C)||1000,cond:hi.sppower_battery_health||'',
      temp:num(b.Temperature)?(b.Temperature>2000?r1(b.Temperature/100):r1(b.Temperature/10)):null,cells,hours:num(L.TotalOperatingTime),made:batDate(b.ManufactureDate||D.ManufactureDate),serial:String(b.Serial||b.BatterySerialNumber||D.Serial||''),fail:num(b.PermanentFailureStatus)||0,
      adapter:num((b.AdapterDetails||{}).Watts)}}
  /* القرص */
  const nv=[].concat(...arr((raw.disk||{}).SPNVMeDataType).map(c=>arr(c._items))),sa=[].concat(...arr((raw.disk||{}).SPSerialATADataType).map(c=>arr(c._items))),dk=nv.find(x=>/APPLE/i.test(x._name))||nv[0]||sa[0]||null,vol=arr((raw.disk||{}).SPStorageDataType).find(v=>v.mount_point==='/System/Volumes/Data')||arr((raw.disk||{}).SPStorageDataType).find(v=>v.mount_point==='/');
  R.ssd={model:dk?dk.device_model||dk._name:null,serial:dk?String(dk.device_serial||'').trim():'',smart:dk?dk.smart_status||dk.spnvme_smart_status||'':'',log:raw.nvme||null,size:vol?vol.size_in_bytes:null,free:vol?vol.free_space_in_bytes:null};
  /* الشاشة */
  const wk=inner?num(inner['_spdisplays_display-week']):null,yr=inner?num(inner['_spdisplays_display-year']):null,ed=arr(raw.displays).map(d=>edidDate(d.edid)).find(Boolean);
  R.screen={found:!!inner,px:inner?inner._spdisplays_pixels||inner.spdisplays_pixelresolution||'':'',made:ed||(yr>2010?Date.UTC(yr,0,1+(wk||0)*7)/1000:null),tone:raw.trueTone||null};
  R.touch=raw.touch||{};R.cam=arr((raw.io||{}).SPCameraDataType).map(c=>c._name);
  const au=[].concat(...arr((raw.io||{}).SPAudioDataType).map(a=>arr(a._items))).filter(a=>/builtin/.test(a.coreaudio_device_transport||''));
  R.audio={out:au.some(a=>a.coreaudio_device_output),mic:au.some(a=>a.coreaudio_device_input)};
  R.wifi=raw.wifi||{};const bt=arr((raw.io||{}).SPBluetoothDataType)[0];R.bt=bt?{on:/on/.test((bt.controller_properties||{}).controller_state||'')}:null;
  /* الملكية والحماية */
  const m=raw.mdm||'',al=H.activation_lock_status||'';
  R.lock={find:/enabled/.test(al)?true:/disabled/.test(al)?false:null,mdm:/MDM enrollment: Yes/.test(m)?true:/MDM enrollment: No/.test(m)?false:null,dep:/DEP: Yes/.test(m)?true:/DEP: No/.test(m)?false:null,sip:/disabled/.test(raw.sip||'')?false:/enabled/.test(raw.sip||'')?true:null,vault:/is On/.test(raw.vault||'')?true:/is Off/.test(raw.vault||'')?false:null};
  /* الأعطال */
  const c=raw.crash||{},pan=arr(c.panics).filter(t=>t>0).sort((a,z)=>a-z).filter((t,i,a)=>!i||t-a[i-1]>60),cnt={};arr(c.apps).filter(a=>raw.at-a.t<30*DAY&&!/^ExcUser|^Jetsam|^stacks|^Analytics/.test(a.n)).forEach(a=>cnt[a.n]=(cnt[a.n]||0)+1);
  const sd=typeof raw.shutdowns==='string'?(raw.shutdowns.match(/shutdown cause: ?-?\d+/gi)||[]).map(s=>+/-?\d+$/.exec(s)[0]):null;
  R.hist={readable:!!c.readable,panics:pan,apps:Object.entries(cnt).sort((a,z)=>z[1]-a[1]).slice(0,5),shut:sd};
  R.installs=arr((raw.installs||{}).SPInstallHistoryDataType).filter(x=>/^macOS/.test(x._name)&&x.install_date).map(x=>({n:x.install_version||x._name.replace('macOS ',''),t:Date.parse(x.install_date)/1000})).sort((a,z)=>z.t-a.t).slice(0,8);
  R.temps=groupTemps(R.live.temps);R.fans=arr(R.live.fans);
  const mm=arr((raw.mem||{}).SPMemoryDataType)[0]||{};R.dimm=arr(mm._items).filter(x=>x.dimm_status).map(x=>x.dimm_status);
  delete R.live;return R}

/* ---------- الاختبارات ---------- */
const TESTS=[
 {k:'screen',t:'الشاشة',sec:'screen',mac:1,d:'ألوان كاملة لكشف النقاط الميتة والخطوط والبقع'},
 {k:'speakers',t:'السماعات',sec:'sound',mac:1,d:'صوت لكل جهة، وقياسها بالمايك'},
 {k:'mic',t:'المايك',sec:'sound',mac:1,d:'مستوى الصوت مباشرة، وتسجيل قصير تسمعه'},
 {k:'camera',t:'الكاميرا',sec:'camera',mac:1,d:'صورة حية بملء الشاشة'},
 {k:'keys',t:'لوحة المفاتيح',sec:'input',mac:1,d:'كل زر يتلوّن عند الضغط عليه'},
 {k:'pad',t:'لوحة اللمس',sec:'input',mac:1,lap:1,d:'خريطة تكشف المناطق اللي ما تستجيب'},
 {k:'touch',t:'البصمة',sec:'input',mac:1,d:'تجربة فتح بالبصمة'},
 {k:'ports',t:'المنافذ',sec:'ports',mac:1,d:'وصّل شاحن أو فلاش في كل منفذ وشوفه يظهر'},
 {k:'disk',t:'سرعة القرص',sec:'disk',mac:1,d:'كتابة وقراءة ملف بحجم 2 جيجا'},
 {k:'memory',t:'الذاكرة',sec:'memory',mac:1,d:'كتابة وقراءة أنماط والتأكد منها'},
 {k:'heat',t:'الضغط والحرارة',sec:'heat',mac:1,d:'تشغيل المعالج والرسوميات بأقصى جهد'},
 {k:'official',t:'سجل القطع من أبل',sec:'parts',d:'صفحة في الإعدادات تذكر القطع المبدلة'},
 {k:'body',t:'الهيكل والمفصل',sec:'body',d:'أشياء ما يكشفها إلا النظر واللمس'}];
const testsFor=R=>R.dev&&R.dev!=='mac'?root.CoreP.tests(R):TESTS.filter(t=>(R.kind!=='manual'||true)&&!(t.lap&&R.mac&&R.mac.laptop===false));

/* ---------- الحكم ---------- */
const SECS=[['battery','البطارية'],['parts','القطع المبدلة'],['locks','الملكية والأقفال'],['screen','الشاشة'],['sound','السماعات والمايك'],['camera','الكاميرا'],['input','المفاتيح واللمس والبصمة'],['disk','القرص'],['memory','الذاكرة'],['heat','الحرارة والأداء'],['ports','المنافذ'],['wireless','الواي فاي والبلوتوث'],['history','سجل الأعطال'],['body','الهيكل']];
const RANK={block:4,bad:3,warn:2,ok:1,unk:0};
function judge(R,past){
  if(R.dev&&R.dev!=='mac')return root.CoreP.judge(R,past);
  const M=R.mac||{},buy=R.purpose==='buy',T=R.tests||{},S={},man=R.kind==='manual';
  SECS.forEach(([k,t])=>S[k]={k,t,level:null,facts:[],finds:[],gaps:[],seen:false});
  const F=(k,s,t,d)=>{S[k].seen=true;S[k].finds.push({s,t,d:d||''})},fact=(k,a,v)=>{if(v!=null&&v!==''&&!(typeof v==='number'&&isNaN(v)))S[k].facts.push([a,String(v)])},gap=(k,t)=>S[k].gaps.push(t);
  const tr=k=>T[k]&&T[k].r;
  /* نتيجة اختبار بسيطة: سليم أو فيه مشكلة */
  const plain=(k,sec,bad,dsc,missing)=>{const x=T[k];if(!x||x.r==='skip')return gap(sec,missing);S[sec].seen=true;fact(sec,(TESTS.find(t=>t.k===k)||{}).t,x.r==='ok'?'سليم':'فيه مشكلة');if(x.r==='bad')F(sec,'bad',bad,x.note||dsc)};

  /* البطارية */
  const b=R.bat;
  if(b){S.battery.seen=true;if(b.cap!=null)S.battery.level=b.cap;
    fact('battery','السعة مقارنة بالجديدة',b.cap!=null?b.cap+'%':null);if(b.real&&b.capSrc==='system')fact('battery','السعة حسب شريحة البطارية',b.real+'%');
    fact('battery','دورات الشحن',b.cycles!=null?n0(b.cycles)+' من '+n0(b.limit):null);if(b.max&&b.design)fact('battery','السعة الفعلية',n0(b.max)+' من '+n0(b.design)+' ملّي أمبير');
    if(b.hours)fact('battery','عمر تشغيلها',span(b.hours));if(b.made)fact('battery','تاريخ صنعها (تقديري)',day(b.made));fact('battery','حرارتها وقت الفحص',b.temp!=null?b.temp+'°':null);
    if(b.fail)F('battery','bad','البطارية سجّلت عطلاً دائماً','شريحة البطارية نفسها تقول إنها متعطلة. تحتاج تبديل.');
    const svc=/service|replace|poor|check/i.test(b.cond);
    if(svc)F('battery','bad','النظام يطلب صيانة البطارية','بدّلها قبل الاعتماد على الجهاز بدون شاحن.');
    if(b.cap!=null&&b.cap<80){if(!svc)F('battery','bad','البطارية ضعيفة: '+b.cap+'%','أقل من 80%، وهو الحد اللي تنصح أبل بعده بالتبديل.')}
    else if(b.cap!=null&&b.cap<86)F('battery','warn','البطارية قريبة من حد التبديل: '+b.cap+'%','حد التبديل 80%. احسب تكلفة بطارية جديدة قريباً.');
    if(b.cycles>b.limit)F('battery','warn','تجاوزت عمرها المقدّر: '+n0(b.cycles)+' دورة','أبل تقدّرها بـ '+n0(b.limit)+' دورة.');
    if(b.cells&&b.cells.length>1){const df=Math.max(...b.cells)-Math.min(...b.cells);fact('battery','الفرق بين خلاياها',df+' ملّي فولت');if(df>100)F('battery','warn','خلايا البطارية غير متساوية','الفرق '+df+' ملّي فولت. أعد الفحص والشحن بين 40% و80%، وإن بقي كبيراً فالبطارية تضعف.')}
    if(b.temp>45)F('battery','warn','البطارية ساخنة: '+b.temp+'°','خلّه يبرد وأعد الفحص.');
    if(b.hours>2000&&b.cap>80&&b.cap<97){const mo=(b.cap-80)/(100-b.cap)*b.hours/730;fact('battery','المتوقع قبل حد التبديل (تقديري)',mo>60?'أكثر من 5 سنوات':mo<2?'أقل من شهرين':mo<24?n0(mo)+' شهر':r1(mo/12)+' سنة')}
  }else if(M.laptop&&!man)F('battery','bad','البطارية غير مقروءة','الجهاز ما يتعرف على بطارية. إما مفصولة أو تالفة أو غير متوافقة.');
  else if(!man)S.battery.none='هذا الجهاز بلا بطارية';else gap('battery','اقرأ سعة البطارية من الإعدادات وأدخلها');

  /* القطع */
  const P=[],row=(n,s,why)=>P.push({n,s,why}),noTone=/نيو/.test(M.name||'');
  if(!man){S.parts.seen=true;
    if(!M.serial||/not available|system serial/i.test(M.serial)){row('اللوحة الأم','sus','الجهاز بلا رقم تسلسلي');F('parts','bad','الجهاز بلا رقم تسلسلي','يحصل هذا غالباً لما تتبدل اللوحة الأم عند غير أبل.')}
    else row('اللوحة الأم','unk','ما في طريقة تأكيد من داخل النظام. قارن الرقم التسلسلي بالمحفور أسفل الجهاز.');
    if(b){const L=R.ssd&&R.ssd.log,late=M.made&&b.made?(b.made-M.made)/DAY:null,old=past&&past.bat&&past.bat.serial&&b.serial&&past.bat.serial!==b.serial;
      let w='';if(old)w='رقمها تغيّر عن فحص '+day(past.at);else if(late>200)w='صُنعت بعد الجهاز بحوالي '+span(late*24);else if(b.hours&&L&&L.hours>b.hours+100)w='عمر تشغيلها '+span(b.hours)+' والقرص اشتغل أكثر منها: '+span(L.hours);else if(b.made&&M.year&&new Date(b.made*1000).getFullYear()-M.year>=3)w='صُنعت بعد موديل الجهاز بثلاث سنوات أو أكثر';
      if(w){row('البطارية','sus',w);F('parts','info','البطارية مبدلة على الأغلب',w+'. اسأل: عند أبل أو محل؟')}else row('البطارية','none',b.made||b.hours?'تاريخها وعمرها متوافقان مع الجهاز':'ما توفرت بيانات كافية للمقارنة')}
    if(M.laptop){const t=R.screen||{};let w='';if(t.made&&M.made&&(t.made-M.made)/DAY>200)w='صُنعت بعد الجهاز بحوالي '+span((t.made-M.made)/3600);else if(t.tone&&t.tone.supported===false&&M.year>=2018&&!noTone)w='ميزة تكيّف الألوان غير متوفرة، وهي تختفي عادة بعد تركيب شاشة بلا معايرة';
      if(w){row('الشاشة','sus',w);F('parts','warn','الشاشة مبدلة على الأغلب',w+'.')}else if(t.tone&&t.tone.supported)row('الشاشة','none','ميزة تكيّف الألوان شغالة');else row('الشاشة','unk','موديلها ما يعطي علامة كافية')}
    if(R.ssd&&R.ssd.model){if(!/apple/i.test(R.ssd.model)){row('القرص','sus','ليس قرص أبل');F('parts','info','القرص مبدّل','الموديل الحالي ليس من أبل.')}else{const L=R.ssd.log;if(L&&b&&b.hours>4000&&L.hours<30&&L.writtenTB<1){row('القرص','sus','شبه جديد بينما البطارية قديمة');F('parts','info','القرص أو اللوحة مبدلة على الأغلب','القرص اشتغل '+n0(L.hours)+' ساعة فقط، والبطارية عمرها '+span(b.hours)+'.')}else row('القرص','none','قرص أبل، وعمره متوافق')}}
    const tc=R.touch||{},hasT=M.laptop&&(M.arm&&!noTone||/MacBookPro1[56]|MacBookAir[89]/.test(M.id||''));
    if(hasT){if(tc.code===-6||(tc.type===0&&!tc.ok)){row('زر البصمة','sus','الجهاز ما يتعرف على الحساس');F('parts','warn','البصمة لا تعمل','يحصل إذا تبدّل الزر أو اللوحة عند غير أبل، أو كان الغطاء مغلقاً وقت الفحص.')}else if(tc.type)row('زر البصمة','none','الحساس مرتبط باللوحة')}
  }
  const of=T.official;if(of&&of.r!=='skip'){S.parts.seen=true;const o=of.m&&of.m.pick;
    fact('parts','سجل أبل الرسمي',{none:'لا توجد قطع مبدلة',genuine:'قطع مبدلة أصلية',used:'قطع أصلية مستعملة',unknown:'قطعة غير معروفة',na:'الصفحة غير متوفرة على هذا النظام'}[o]);
    if(o==='unknown')F('parts','bad','أبل تعرض قطعة غير معروفة','إما غير أصلية، أو معدّلة، أو ما اكتملت معايرتها.');if(o==='genuine'||o==='used')F('parts','info',o==='used'?'فيه قطعة أصلية من جهاز آخر':'فيه قطعة مبدلة أصلية',of.note||'مذكورة في سجل أبل على الجهاز.');if(o==='na')gap('parts','سجل أبل للقطع غير متوفر على هذا الجهاز')
  }else gap('parts','راجع صفحة القطع والصيانة في الإعدادات، فهي السجل الرسمي');
  S.parts.rows=P;

  /* الملكية */
  const L=R.lock;
  if(L){S.locks.seen=true;const yn=v=>v==null?'غير معروف':v?'نعم':'لا';
    fact('locks','مقفل بحساب أبل',yn(L.find));fact('locks','يديره مكان عمل أو مدرسة',yn(L.mdm===null&&L.dep===null?null:!!(L.mdm||L.dep)));fact('locks','تشفير القرص',L.vault==null?null:L.vault?'مفعّل':'غير مفعّل');fact('locks','حماية النظام',L.sip==null?null:L.sip?'مفعّلة':'مطفأة');
    if(L.find&&buy)F('locks','block','الجهاز مقفل بحساب مالكه','لا تدفع قبل ما يسجّل المالك خروجه من حسابه ويمسح الجهاز قدامك، وإلا ما تقدر تستخدمه.');
    if(L.find===null)gap('locks','حالة القفل بحساب أبل غير معروفة. تأكد بنفسك من الإعدادات');
    if(L.mdm||L.dep)F('locks',buy?'block':'info','الجهاز تحت إدارة جهة عمل أو مدرسة',buy?'الجهة تقدر تقفله عن بعد، والمسح ما يزيلها.':'طبيعي إذا كان جهاز الدوام.');
    if(L.mdm===null&&L.dep===null)gap('locks','ما قدرنا نعرف إن كان تحت إدارة جهة');
    if(L.sip===false)F('locks','warn','حماية النظام مطفأة','أحد أطفأها يدوياً. أعد تثبيت النظام إن كان الجهاز مستعملاً.');
    if(L.vault===false&&!buy)F('locks','info','تشفير القرص غير مفعّل','إذا ضاع الجهاز يقدر غيرك يقرأ ملفاتك. فعّله من إعدادات الخصوصية.')
  }else gap('locks','تأكد أن المالك سجّل خروجه من حسابه، وأن الجهاز ليس تابعاً لجهة عمل');

  /* الشاشة */
  if(R.screen&&!man){if(R.screen.found){fact('screen','الدقة','\u2066'+String(R.screen.px).replace(/ x /,' × ')+'\u2069');if(R.screen.tone)fact('screen','تكيّف الألوان',R.screen.tone.supported?'متوفر':'غير متوفر')}else if(M.laptop)F('screen','warn','الشاشة الداخلية لم تظهر','يحصل إذا كان الغطاء مغلقاً وموصولاً بشاشة خارجية.')}
  plain('screen','screen','عيب في الشاشة','ظهرت نقطة أو خط أو بقعة أثناء اختبار الألوان.','النقاط الميتة والبقع ما تنكشف إلا باختبار الألوان');
  /* الصوت */
  if(R.audio&&M.laptop){if(!R.audio.out)F('sound','bad','السماعات الداخلية غير مكتشفة','النظام ما يشوف سماعات الجهاز.');if(!R.audio.mic)F('sound','bad','المايك الداخلي غير مكتشف','النظام ما يشوف مايك الجهاز.')}
  const sp=T.speakers;if(sp&&sp.m&&sp.m.L){const a=sp.m.L,z=sp.m.R,av=x=>x.reduce((p,q)=>p+q,0)/x.length,dl=av(a)-av(z);fact('sound','فرق مستوى الجهتين',r1(Math.abs(dl))+' ديسيبل');
    const dead=x=>x.filter(v=>v>10).length<2;if(dead(a)!==dead(z))F('sound','bad','السماعة '+(dead(a)?'اليسرى':'اليمنى')+' ما انسمعت','المايك ما التقط صوتها، والجهة الثانية واضحة.');else if(dead(a)&&dead(z))gap('sound','المايك ما التقط السماعات. احكم بأذنك أو أعد القياس في مكان هادئ');else if(Math.abs(dl)>9)F('sound','warn','جهة '+(dl<0?'اليسار':'اليمين')+' أضعف','الفرق '+r1(Math.abs(dl))+' ديسيبل. موقع المايك يسبب فرقاً بسيطاً، لكن هذا كبير. تأكد بأذنك.')}
  plain('speakers','sound','مشكلة في السماعات','صوت مشوش أو ضعيف أو جهة لا تعمل.','السماعات لم تُجرّب');plain('mic','sound','مشكلة في المايك','التسجيل غير واضح.','المايك لم يُجرّب');
  /* الكاميرا */
  if(R.cam&&M.laptop&&!man&&!R.cam.length)F('camera','bad','الكاميرا غير مكتشفة','النظام ما يشوف كاميرا الجهاز.');
  plain('camera','camera','مشكلة في الكاميرا','الصورة فيها عيب أو ما ظهرت.','صورة الكاميرا لم تُجرّب');
  /* الإدخال */
  const ky=T.keys;if(ky&&ky.r!=='skip'){S.input.seen=true;const d=ky.m&&ky.m.dead||[];fact('input','المفاتيح',ky.r==='ok'?'كلها استجابت':'فيه أزرار لا تعمل');if(ky.r==='bad')F('input','bad','أزرار لا تعمل'+(d.length?': '+d.join('، '):''),ky.note||'')}else gap('input','المفاتيح لم تُجرّب');
  if(M.laptop!==false){const pd=T.pad;if(pd&&pd.m&&pd.m.cover!=null)fact('input','تغطية لوحة اللمس',pd.m.cover+'%');plain('pad','input','مشكلة في لوحة اللمس','فيها منطقة لا تستجيب أو ضغطة لا تعمل.','لوحة اللمس لم تُجرّب')}
  plain('touch','input','البصمة لا تعمل','ما اشتغلت عند التجربة.','البصمة لم تُجرّب');
  /* القرص */
  const s=R.ssd;if(s&&!man){S.disk.seen=!!(s.log||s.smart);const g=s.log;
    if(s.size){fact('disk','السعة',n0(s.size/1e9)+' جيجا');fact('disk','الفارغ',n0(s.free/1e9)+' جيجا');if(s.free/s.size<.08)F('disk','warn','القرص شبه ممتلئ','الفارغ '+n0(s.free/1e9)+' جيجا فقط، وهذا يبطّئ الجهاز.')}
    if(g){S.disk.level=Math.max(0,100-g.used);fact('disk','المستهلك من عمره',g.used+'%');fact('disk','ساعات تشغيله',n0(g.hours));fact('disk','الكتابة الكلية',r1(g.writtenTB)+' تيرا');fact('disk','مرات التشغيل',n0(g.cycles));fact('disk','انقطاعات مفاجئة',n0(g.unsafe));
      if(g.warn)F('disk','bad','القرص يعطي تحذيراً','انسخ ملفاتك فوراً، فهذا التحذير يسبق العطل.');if(g.errors>0)F('disk','bad','أخطاء بيانات في القرص: '+n0(g.errors),'انسخ ملفاتك واعرضه على فني.');if(g.spare<g.spareMin)F('disk','bad','احتياطي القرص نفد','عمره قارب على النهاية.');if(g.used>=90)F('disk','bad','عمر القرص شبه منتهٍ','استُهلك '+g.used+'%.');else if(g.used>=50)F('disk','warn','القرص مستهلك: '+g.used+'%','ما زال يعمل، لكن استخدامه كان ثقيلاً. في أغلب الموديلات ما يتبدل وحده.')}
    else gap('disk','القرص ما سلّم سجل صحته');
    if(s.smart&&!/verified/i.test(s.smart)&&!/not supported/i.test(s.smart))F('disk','bad','حالة القرص غير سليمة','النظام نفسه يقول إن القرص متعطل.')}
  const ds=T.disk;if(ds&&ds.m&&ds.m.write){fact('disk','سرعة الكتابة',n0(ds.m.write)+' ميجا في الثانية');fact('disk','سرعة القراءة',n0(ds.m.read)+' ميجا في الثانية');S.disk.seen=true;if(M.year>=2016&&Math.min(ds.m.write,ds.m.read)<400)F('disk','warn','القرص أبطأ من المتوقع','أغلق البرامج وأعد الاختبار للتأكد.')}else gap('disk','السرعة لم تُقَس');
  /* الذاكرة */
  if(M.mem)fact('memory','الحجم',M.mem+' جيجا');if((R.dimm||[]).some(x=>!/ok|empty/i.test(x)))F('memory','bad','قطعة ذاكرة بحالة غير سليمة','النظام يبلّغ عن خطأ فيها.');
  const mt=T.memory;if(mt&&mt.m&&mt.m.gb){S.memory.seen=true;fact('memory','ما تم اختباره',r1(mt.m.gb)+' جيجا');fact('memory','الأخطاء',n0(mt.m.bad));if(mt.m.bad>0)F('memory','bad','أخطاء في الذاكرة','تسبب توقفاً مفاجئاً وتلف ملفات. تحتاج فني.')}else gap('memory','سلامة الذاكرة لم تُختبر');
  /* الحرارة */
  const te=R.temps||{},hasFan=(R.fans||[]).length>0;
  if(te.cpu){S.heat.seen=true;fact('heat','حرارة المعالج وقت الفحص',te.cpu.max+'°')}else if(!man)gap('heat','حساسات الحرارة ما استجابت على هذا الجهاز');if(hasFan)fact('heat','المراوح',R.fans.every(f=>f.rpm<1)?'واقفة وقت الفحص':R.fans.map(f=>n0(f.rpm)).join(' و ')+' دورة في الدقيقة');else if(te.cpu)fact('heat','المراوح','بلا مروحة');
  const h=T.heat&&T.heat.m;if(h&&h.keep!=null){S.heat.seen=true;S.heat.level=Math.min(100,h.keep);fact('heat','ثبات الأداء تحت الضغط',h.keep+'%');fact('heat','أعلى حرارة للمعالج',h.maxCpu?h.maxCpu+'°':null);fact('heat','أعلى حرارة للبطارية',h.maxBat?h.maxBat+'°':null);fact('heat','مدة الاختبار',n0(h.secs)+' ثانية');
    if(h.why==='battery')F('heat','bad','البطارية سخنت بسرعة','وصلت 50° فأوقفنا الاختبار لحمايتها.');if(h.why==='critical')F('heat','bad','الجهاز وصل حرارة حرجة','النظام نفسه أعلن حالة حرجة فأوقفنا الاختبار. التبريد يحتاج فحص.');
    const lo=hasFan?70:50;if(h.keep<lo-20)F('heat','bad','الأداء ينهار مع الحرارة','نزل إلى '+h.keep+'% من سرعته. على الأغلب غبار أو معجون تبريد ناشف.');else if(h.keep<lo)F('heat','warn','الأداء ينزل مع الحرارة','نزل إلى '+h.keep+'% من سرعته'+(hasFan?'. قد يحتاج تنظيف.':'، والأجهزة بلا مروحة تنزل بطبيعتها.'));
    if(hasFan&&h.maxFan===0&&h.maxCpu>85)F('heat','bad','المروحة لا تدور','الحرارة وصلت '+h.maxCpu+'° والمروحة واقفة.')}else gap('heat','التبريد تحت الضغط لم يُختبر');
  /* المنافذ */
  const po=T.ports;if(po&&po.m&&po.m.total)fact('ports','المنافذ المجرّبة',po.m.good+' من '+po.m.total);plain('ports','ports','منفذ لا يعمل','ما ظهر الجهاز الموصول فيه.','المنافذ لم تُجرّب');
  /* الشبكة */
  if(R.wifi&&!man){S.wireless.seen=true;if(R.wifi.none){if(M.laptop)F('wireless','bad','الواي فاي غير مكتشف','قطعة الشبكة لا تظهر للنظام.')}else{const q=R.wifi.rssi;fact('wireless','الواي فاي',R.wifi.on?q?q>-60?'إشارة قوية':q>-72?'إشارة متوسطة':'إشارة ضعيفة':'شغال، غير متصل':'مطفأ');if(R.wifi.rate)fact('wireless','سرعة الاتصال',n0(R.wifi.rate)+' ميجابت')}
    if(R.bt===null&&M.laptop)F('wireless','bad','البلوتوث غير مكتشف','قطعة البلوتوث لا تظهر للنظام.');else if(R.bt)fact('wireless','البلوتوث',R.bt.on?'شغال':'مطفأ')}else gap('wireless','جرّب الاتصال بالواي فاي والبلوتوث');
  /* السجل */
  const hs=R.hist;if(hs){S.history.seen=true;const rec=hs.panics.filter(t=>R.at-t<30*DAY);
    if(!hs.readable)gap('history','سجل الأعطال محجوب عن هذا الحساب. افتح التطبيق من حساب المدير');else fact('history','توقفات كاملة للنظام',hs.panics.length?n0(hs.panics.length)+'، آخرها '+day(hs.panics[hs.panics.length-1]):'لا يوجد في السجل المتوفر');
    if(rec.length>=3)F('history','bad','النظام انهار '+rec.length+' مرات خلال شهر','تكراره يدل غالباً على عطل في قطعة أو ملحق موصول.');else if(rec.length)F('history','warn','النظام انهار '+(rec.length===1?'مرة':'مرتين')+' خلال شهر','مرة واحدة قد تكون برنامجاً. راقبها.');
    if(hs.shut){const ng=hs.shut.filter(c=>c<0&&c!==-128).length,hard=hs.shut.filter(c=>c===3).length;fact('history','إطفاء غير طبيعي خلال أسبوعين',n0(ng));if(hard)fact('history','إطفاء بالضغط المطوّل',n0(hard));if(ng)F('history',ng>2?'bad':'warn','الجهاز انطفأ بنفسه '+(ng===1?'مرة':ng===2?'مرتين':ng+' مرات'),'السبب المسجل من العتاد: حرارة أو طاقة.')}else gap('history','أسباب الإطفاء السابقة لم تُقرأ');
    if(hs.apps.length)fact('history','برامج تعطلت هذا الشهر',n0(hs.apps.reduce((a,x)=>a+x[1],0)));if(M.setup)fact('history','أول إعداد للنظام الحالي',day(M.setup));if(M.up)fact('history','يعمل منذ آخر تشغيل',M.up<3600?n0(M.up/60)+' دقيقة':span(M.up/3600))}else gap('history','اسأل البائع عن التوقف المفاجئ والصيانة السابقة');
  /* الهيكل */
  const bd=T.body;if(bd&&bd.r!=='skip'){S.body.seen=true;const f=bd.m&&bd.m.flaws||[];fact('body','الفحص بالنظر',f.length?f.length+' ملاحظات':'سليم');f.forEach(x=>F('body',x.s,x.t,x.d))}else gap('body','افحص الهيكل بعينك');

  return wrap(R,S,SECS,P)}
function wrap(R,S,LIST,P){const b=R.bat,buy=R.purpose==='buy',T=R.tests||{};
  const secs=LIST.map(([k])=>S[k]).filter(x=>!x.none);
  secs.forEach(x=>{const top=x.finds.reduce((a,f)=>RANK[f.s]>RANK[a]?f.s:a,'unk');x.state=top!=='unk'?top:x.seen?'ok':'unk';const f=x.finds.slice().sort((a,z)=>(RANK[z.s]||0)-(RANK[a.s]||0))[0];
    x.line=f?f.t:x.k==='battery'&&x.level!=null?'السعة '+x.level+'%'+(b.cycles?' بعد '+n0(b.cycles)+' دورة':''):x.k==='disk'&&x.level!=null?'باقي من عمره '+x.level+'%':x.k==='parts'&&x.seen?'ما ظهرت علامة تبديل':x.state==='ok'?x.gaps.length?'سليم فيما انفحص':'سليم':x.gaps[0]||'لم يُفحص'});
  const finds=[].concat(...secs.map(x=>x.finds.map(f=>Object.assign({sec:x.k,secT:x.t},f)))).sort((a,z)=>(RANK[z.s]||0)-(RANK[a.s]||0));
  const c=k=>finds.filter(f=>f.s===k).length,done=secs.filter(x=>x.state!=='unk').length;
  let score=Math.max(5,100-c('block')*30-c('bad')*18-c('warn')*6);if(b&&b.cap!=null&&b.cap<95)score-=Math.round((95-b.cap)/4);if(c('block'))score=Math.min(score,35);score=Math.max(5,score);
  const list=testsFor(R),left=list.filter(t=>!T[t.k]||T[t.k].r==='skip');
  const V=c('block')?['block',buy?'لا تدفع قبل حل هذا':'يحتاج انتباهك']:c('bad')?['bad',c('bad')===1?'فيه عطل يحتاج حل':'فيه أعطال تحتاج حل']:c('warn')?['warn',left.length>4?'فيه ملاحظات، والفحص ما اكتمل':'سليم مع ملاحظات']:left.length>4?['unk','ما ظهرت مشكلة حتى الآن']:['ok','سليم في كل ما انفحص'];
  return {secs,finds,score,state:V[0],title:V[1],done,total:secs.length,left,tested:list.length-left.length,tests:list.length,parts:P}}

/* ملخص اختبار الضغط */
function heatSum(sm,why,secs){
  const w=sm.filter(x=>x.s>2),avg=(a,k)=>a.reduce((p,x)=>p+x[k],0)/(a.length||1);if(w.length<6)return {keep:null,why,secs};
  const q=Math.max(2,Math.round(w.length*.2)),a=w.slice(0,q),z=w.slice(-q),k1=avg(z,'cpu')/avg(a,'cpu'),gpu=w[0].gpu>0,k2=gpu?avg(z,'gpu')/avg(a,'gpu'):1,mx=k=>{const v=sm.map(x=>x[k]).filter(x=>x!=null);return v.length?r1(Math.max(...v)):null};
  return {keep:Math.min(100,Math.round(Math.min(k1,k2)*100)),cpuKeep:Math.round(k1*100),gpuKeep:gpu?Math.round(k2*100):null,maxCpu:mx('tc'),maxBat:mx('tb'),maxFan:mx('fan'),maxW:mx('w'),maxT:mx('th'),why,secs:Math.round(secs)}}
/* ما الذي تغيّر عن الفحص السابق */
function compare(R,p){const o=[];if(!p)return o;const a=R.bat,b=p.bat;
  if(a&&b){if(a.serial&&b.serial&&a.serial!==b.serial)o.push(['warn','البطارية تبدّلت']);else{if(a.cap!=null&&b.cap!=null&&a.cap!==b.cap)o.push([a.cap<b.cap-2?'warn':'info','سعة البطارية من '+b.cap+'% إلى '+a.cap+'%']);if(a.cycles>b.cycles)o.push(['info','زادت '+n0(a.cycles-b.cycles)+' دورة شحن'])}}
  const s=R.ssd,q=p.ssd;if(s&&q){if(s.serial&&q.serial&&s.serial!==q.serial)o.push(['warn','القرص تبدّل']);else if(s.log&&q.log&&s.log.used!==q.log.used)o.push(['info','استهلاك القرص من '+q.log.used+'% إلى '+s.log.used+'%'])}
  if(R.hist&&p.hist){const n=R.hist.panics.filter(t=>t>p.at).length;if(n)o.push(['warn','انهيارات جديدة للنظام: '+n])}
  if(R.mac.os&&p.mac.os&&R.mac.os!==p.mac.os)o.push(['info','النظام من '+p.mac.os+' إلى '+R.mac.os]);return o}
const Core={build,judge,compare,heatSum,groupTemps,batDate,serialDate,edidDate,modelYear,ar,day,span,n0,r1,TESTS,SECS,testsFor,wrap};
root.Core=Core;if(typeof module!=='undefined'){module.exports=Core;root.CoreP=require('./core-ios.js')(Core)}
})(typeof globalThis!=='undefined'?globalThis:this);
