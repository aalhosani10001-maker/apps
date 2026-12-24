'use strict';
/* التحليل: يحوّل القراءات إلى «شو المشكلة، وشو الحل». كل حكم له سبب من الأرقام. */
const FTB = { '11': 'قصر مع الأرضي', '12': 'قصر مع الكهرباء', '13': 'سلك مقطوع', '14': 'قصر أو سلك مقطوع', '15': 'قصر أو سلك مقطوع', '16': 'الجهد منخفض', '17': 'الجهد عالي', '18': 'التيار منخفض', '19': 'التيار عالي', '1A': 'المقاومة منخفضة', '1B': 'المقاومة عالية', '1C': 'الجهد خارج المدى', '1F': 'متقطع', '21': 'الإشارة ضعيفة', '22': 'الإشارة عالية', '23': 'الإشارة ثابتة على المنخفض', '24': 'الإشارة ثابتة على العالي', '29': 'الإشارة غير صحيحة', '2F': 'الإشارة غير منتظمة', '31': 'لا توجد إشارة', '41': 'خطأ في الذاكرة', '42': 'خطأ في الذاكرة', '44': 'خطأ في الذاكرة', '46': 'خطأ في المعايرة', '49': 'عطل إلكتروني داخلي', '4A': 'قطعة غير مطابقة', '4B': 'حرارة زايدة', '51': 'غير مبرمج', '54': 'يحتاج معايرة', '55': 'غير معرّف', '56': 'التعريف غير صحيح', '62': 'عدم تطابق الإشارتين', '64': 'إشارة غير منطقية', '71': 'المحرك عالق', '72': 'معلّق مفتوح', '73': 'معلّق مغلق', '77': 'ما يوصل للوضع المطلوب', '78': 'يحتاج ضبط', '81': 'بيانات غير صحيحة', '87': 'انقطع الاتصال', '88': 'انقطع خط البيانات', '92': 'أداء غير صحيح', '96': 'عطل داخلي في القطعة', '98': 'حرارة زايدة' };
const UCODE = { U0001: ['خط بيانات السيارة الرئيسي', 'High speed CAN bus'], U0073: ['خط البيانات متوقف', 'Control module communication bus off'], U0100: ['انقطع الاتصال بكمبيوتر المحرك', 'Lost communication with ECM'], U0101: ['انقطع الاتصال بكمبيوتر الجير', 'Lost communication with TCM'], U0103: ['انقطع الاتصال بعصا الجير', 'Lost communication with gear shift module'], U0121: ['انقطع الاتصال بكمبيوتر الفرامل', 'Lost communication with ABS'], U0122: ['انقطع الاتصال بنظام الثبات', 'Lost communication with stability control'], U0126: ['انقطع الاتصال بحساس زاوية الدركسون', 'Lost communication with steering angle sensor'], U0129: ['انقطع الاتصال بكمبيوتر الفرامل', 'Lost communication with brake system'], U0131: ['انقطع الاتصال بالدركسون الكهربائي', 'Lost communication with power steering'], U0140: ['انقطع الاتصال بكمبيوتر البودي', 'Lost communication with body control'], U0151: ['انقطع الاتصال بالإيرباق', 'Lost communication with airbag'], U0155: ['انقطع الاتصال بالطبلون', 'Lost communication with instrument cluster'], U0164: ['انقطع الاتصال بالمكيف', 'Lost communication with HVAC'], U0293: ['انقطع الاتصال بكمبيوتر الهايبرد', 'Lost communication with hybrid control'], U0401: ['بيانات غير صحيحة من كمبيوتر المحرك', 'Invalid data from ECM'], U0402: ['بيانات غير صحيحة من كمبيوتر الجير', 'Invalid data from TCM'] };
const SYS = { P: ['المحرك أو الجير', 'Powertrain'], C: ['الشاصي (فرامل، دركسون، تعليق)', 'Chassis'], B: ['البودي (إيرباق، أبواب، إضاءة)', 'Body'], U: ['الاتصال بين الكمبيوترات', 'Network'] };
/* [النمط، الخطورة 1-3، الاسم العربي، ليش يصير، شو الحل، القطعة بالإنجليزي] */
const KB = [
  [/^P0300$/, 3, 'التقطيع في أكثر من سلندر', 'الاحتراق ما يكتمل في أكثر من سلندر. الأسباب الأرجح: بواجي منتهية، كويلات ضعيفة، تسريب هواء، أو ضغط وقود ضعيف.', 'ابدأ بالبواجي، ثم الكويلات، ثم فحص تسريب الهواء وضغط الوقود.', 'Spark plugs / Ignition coils'],
  [/^P03(0[1-9]|1[0-2])$/, 3, c => `تقطيع في سلندر ${+c.slice(3)}`, c => `سلندر ${+c.slice(3)} ما يحترق فيه الوقود صح. غالباً الكويل أو البوجي أو البخاخ حقه.`, c => `بدّل مكان كويل سلندر ${+c.slice(3)} مع سلندر ثاني وأعد الفحص. إذا انتقل العطل معه، الكويل خربان. إذا بقي، افحص البوجي ثم البخاخ ثم ضغط السلندر.`, 'Ignition coil / Spark plug / Injector'],
  [/^P035[1-9A-C]$/, 3, c => `دائرة كويل الإشعال رقم ${parseInt(c[4], 16)}`, 'كمبيوتر المحرك ما يشوف إشارة الكويل صح: كويل خربان أو فيش مرتخي أو سلك مقطوع.', 'افحص الفيش والسلك أولاً، ثم جرّب كويل ثاني مكانه.', 'Ignition coil'],
  [/^P020[1-9]$/, 3, c => `دائرة بخاخ سلندر ${c[4]}`, 'البخاخ مفصول كهربائياً أو سلكه مقطوع أو ملفه الداخلي خربان.', 'افحص الفيش، ثم قِس مقاومة البخاخ وقارنها بباقي البخاخات.', 'Fuel injector'],
  [/^P017[14]$/, 2, c => `الخليط فقير، صف ${c === 'P0171' ? 1 : 2}`, 'هواء زايد ما ينحسب أو وقود ناقص: تسريب هواء بعد حساس الهواء، حساس هواء وسخ، أو ضغط وقود ضعيف.', 'فحص دخان لتسريب الهواء، ثم تنظيف حساس الهواء، ثم قياس ضغط الوقود.', 'Vacuum leak / MAF sensor / Fuel pump'],
  [/^P017[25]$/, 2, c => `الخليط غني، صف ${c === 'P0172' ? 1 : 2}`, 'وقود زايد: بخاخ يسرّب، ضغط وقود عالي، صمام بخار الوقود معلّق مفتوح، أو حساس هواء يعطي رقماً زايداً.', 'افحص صمام بخار الوقود وحساس الهواء وفلتر الهواء، ثم البخاخات.', 'Injector / Purge valve / MAF sensor'],
  [/^P04[23]0$/, 2, c => `كفاءة دبة التلوث منخفضة، صف ${c === 'P0420' ? 1 : 2}`, 'الدبة ما تنظف العادم مثل المطلوب، أو الحساس الخلفي يعطي قراءة غلط، أو فيه تسريب عادم.', 'لا تبدّل الدبة مباشرة. افحص تسريب العادم والحساس الخلفي، وصلّح أي تقطيع أولاً لأنه هو اللي يخربها.', 'Catalytic converter / Rear O2 sensor'],
  [/^P010[0-4]$/, 2, 'حساس تدفق الهواء', 'قراءة الهواء غير منطقية: حساس وسخ أو خربان، أو تسريب بعده، أو فلتر هواء غير مركّب صح.', 'نظّف الحساس ببخاخ خاص، وافحص خرطوم الهواء، ثم بدّل الحساس إذا رجع العطل.', 'MAF sensor'],
  [/^P01(1[5-9]|2[5689])$/, 2, 'حرارة سائل التبريد أو الثرموستات', 'الحساس يعطي قراءة غلط، أو الثرموستات معلّق مفتوح والمحرك ما يوصل حرارته.', 'افحص مستوى سائل التبريد، ثم الثرموستات، ثم الحساس.', 'Thermostat / ECT sensor'],
  [/^P0217$/, 3, 'المحرك ارتفعت حرارته', 'حرارة المحرك تعدت الحد الآمن.', 'لا تمشي بالسيارة. افحص السائل والمراوح ومضخة الماء والثرموستات.', 'Cooling system'],
  [/^P0(1[3-6][0-9A-F]|05[0-9])$/, 2, 'حساس الأكسجين', 'الحساس أو سخانه أو أسلاكه. يرفع صرف البترول إذا كان الأمامي.', 'افحص الفيش والأسلاك وتسريب العادم، ثم بدّل الحساس المذكور فقط.', 'Oxygen (O2) sensor'],
  [/^P04(4[0-9]|5[0-9]|9[67])$/, 1, 'نظام بخار الوقود', 'تسريب بخار أو صمام معلّق. غالباً غطاء التانكي أو صمام التنفيس.', 'سكّر غطاء التانكي زين، ثم افحص صمام التنفيس والخراطيم.', 'Fuel cap / Purge valve'],
  [/^P00(1[0-9]|2[0-9])$/, 2, 'توقيت الصمامات (الكامة)', 'زيت ناقص أو وسخ، أو صمام توقيت معلّق، أو جنزير فيه تمدد.', 'افحص مستوى الزيت ونوعه أولاً، ثم صمام التوقيت، ثم الجنزير.', 'VVT solenoid / Timing chain'],
  [/^P03(2[4-9]|3[0-4])$/, 2, 'حساس الطرق', 'الحساس أو سلكه. المحرك يأخر الإشعال احتياطاً ويضعف العزم.', 'افحص الفيش والسلك ثم الحساس.', 'Knock sensor'],
  [/^P03(3[5-9]|4[0-9]|6[5-9]|9[0-4])$/, 3, 'حساس الكرنك أو الكامة', 'إشارة دوران المحرك متقطعة. ممكن تسبب إطفاء مفاجئ أو صعوبة تشغيل.', 'افحص الفيش والسلك، ثم بدّل الحساس المذكور.', 'Crankshaft / Camshaft position sensor'],
  [/^P05(0[5-9])$/, 2, 'السلانسيه غير مضبوط', 'ثروتل وسخ أو تسريب هواء.', 'نظّف الثروتل وافحص تسريب الهواء.', 'Throttle body'],
  [/^P(02[0-9]{2}|21[0-3][0-9])$/, 2, 'الثروتل أو البخاخات أو التيربو', 'عطل في دائرة تحكم بالهواء أو الوقود.', 'افحص الفيش والأسلاك للقطعة المذكورة أولاً.', ''],
  [/^P05(2[0-4])$/, 3, 'ضغط زيت المحرك', 'ضغط الزيت منخفض أو الحساس خربان.', 'طفّ المحرك وافحص مستوى الزيت الحين. قِس الضغط بعداد قبل ما تشغّلها.', 'Oil pressure sensor / Oil pump'],
  [/^P056[0-3]$/, 2, 'جهد الكهرباء في السيارة', 'بطارية ضعيفة أو دينمو ما يشحن صح.', 'افحص البطارية والدينمو والأقطاب.', 'Battery / Alternator'],
  [/^P06(0[0-9]|1[0-9]|3[0-9])$/, 2, 'كمبيوتر المحرك', 'خطأ داخلي أو جهد تغذية غير مستقر.', 'افحص البطارية والأرضي والفيوزات أولاً. لا تبدّل الكمبيوتر قبلها.', 'ECM power / grounds'],
  [/^P07(3[0-9])$/, 3, 'نسبة غيار في الجير غير صحيحة', 'الجير ينزلق: زيت ناقص أو قديم، أو كلتشات داخلية ضعيفة.', 'افحص مستوى زيت الجير ولونه، ثم فحص الجير عند مختص.', 'Transmission'],
  [/^P07(4[0-4])$/, 2, 'قفل التورك', 'التورك ما يقفل صح، فيرفع الصرف وممكن يسوي رجّة خفيفة على السرعة.', 'افحص زيت الجير، ثم الصمام، ثم التورك.', 'Torque converter clutch'],
  [/^P(07|08|27)/, 2, 'الجير', 'عطل في حساس أو صمام أو ضغط داخل الجير.', 'افحص زيت الجير والفيش، ثم اقرأ أعطال كمبيوتر الجير بالفحص العميق.', 'Transmission'],
  [/^P0A/, 3, 'نظام الهايبرد', 'عطل في بطارية الهايبرد أو الإنفرتر أو تبريدهم.', 'نظّف فتحة هواء البطارية، ولا تفتح أسلاك الجهد العالي. يحتاج فني هايبرد.', 'Hybrid system'],
  [/^P2(09|19)/, 2, 'خليط الوقود في وضع معين', 'الخليط يخرج عن المدى في السلانسيه أو على سرعة.', 'افحص تسريب الهواء وحساس الهواء وضغط الوقود.', ''],
  [/^U01/, 3, 'كمبيوتر انقطع اتصاله', 'كمبيوتر ما رد على الباقي: كهرباء أو أرضي أو فيش أو خط بيانات. ممكن يكون عطل قديم بسبب بطارية ضعيفة.', 'افحص البطارية، ثم فيوز وفيش الكمبيوتر المذكور والأرضي. لا تبدّله قبل هالفحص.', 'Module power, ground, CAN wiring'],
  [/^U/, 2, 'الاتصال بين الكمبيوترات', 'رسالة ناقصة أو غير صحيحة بين كمبيوترين.', 'افحص البطارية، ثم أعطال الكمبيوتر الثاني المذكور.', 'CAN network'],
  [/^B0/, 3, 'نظام الإيرباق', 'الإيرباق ممكن ما يشتغل وقت الحادث.', 'لا تفك أي قطعة إيرباق بنفسك. يحتاج فني.', 'Airbag system'],
  [/^C0/, 2, 'الفرامل أو الثبات', 'غالباً حساس سرعة عجلة أو سلكه.', 'افحص حساس العجلة المذكورة والرمان بلي.', 'Wheel speed sensor / ABS']
];
const fv = (x, c) => typeof x === 'function' ? x(c) : x;
function dtcInfo(c, f) {
  const k = KB.find(x => x[0].test(c)), d = (typeof DTC !== 'undefined' && DTC[c]) || null, u = UCODE[c], gen = /^P[02]|^P3[4-9]|^U0|^[BC]0/.test(c);
  const ar = u ? u[0] : (k && /^P(03|02|01|04|35)/.test(c) && fv(k[2], c)) || (d && d[1]) || (k && fv(k[2], c)) || (gen ? 'عطل في ' : 'عطل خاص بالشركة في ') + SYS[c[0]][0];
  return { ar, en: u ? u[1] : d ? d[0] : gen ? SYS[c[0]][1] + ' fault' : 'Manufacturer specific ' + SYS[c[0]][1].toLowerCase() + ' code', det: d && d[1] && d[1] !== ar ? d[1] : '', why: k ? fv(k[3], c) : gen ? '' : 'هذا الرمز معناه يختلف من شركة لشركة. ابحث عنه مع اسم سيارتك بالضبط.', fix: k ? fv(k[4], c) : '', part: k ? k[5] : '', sev: k ? k[1] : 2, ft: f && f !== '00' && c[0] !== 'U' ? FTB[f] || '' : '' };
}
const STAT = { active: ['موجود الحين', 3], stored: ['مسجّل', 2], pending: ['تحت المراقبة', 1], permanent: ['دائم', 1] };

/* القطعة التي نرسمها لكل حكم: {id، n سلندر، bank صف، s رقم الحساس، w عجلة} */
const MODP = [[/المحرك/, 'ecm'], [/الجير/, 'trans'], [/فرامل|ثبات/, 'abs'], [/إيرباق/, 'srs'], [/دركسون/, 'rack'], [/طبلون/, 'cluster'], [/مكيف/, 'hvac'], [/بودي|أبواب|مفتاح|إضاءة/, 'bcm'], [/إطار/, 'tpms'], [/رادار/, 'radar'], [/كاميرا/, 'fcam'], [/شاشة/, 'screen'], [/بوابة/, 'gw'], [/هايبرد|بطارية/, 'hv'], [/رباعي/, 'diff']];
const NETP = { U0100: 'ecm', U0101: 'trans', U0103: 'shift', U0121: 'abs', U0122: 'abs', U0129: 'abs', U0126: 'wheelst', U0131: 'rack', U0140: 'bcm', U0151: 'srs', U0155: 'cluster', U0164: 'hvac', U0293: 'hv', U0401: 'ecm', U0402: 'trans' };
function partOf(f) {
  const c = f.code || '', e = f.en || '', m = (r, s = e) => s.match(r); let x;
  if (c) {
    if (/^P03(0[1-9]|1[0-2])$/.test(c)) return { id: 'coil', n: +c.slice(3) }; if (c === 'P0300') return { id: 'coil' }; if (/^P03[56][0-9A-C]$/.test(c) && (x = m(/coil "?([A-L])"?/i))) return { id: 'coil', n: x[1].toUpperCase().charCodeAt(0) - 64 }; if (/^P035[1-9]$/.test(c)) return { id: 'coil', n: +c[4] };
    if (/^P020[1-9]$/.test(c)) return { id: 'inj', n: +c[4] }; if (/^P02[67]/.test(c) && (x = m(/cylinder (\d+)/i))) return { id: 'inj', n: +x[1] };
    const bank = (x = m(/bank ?(\d)/i)) ? +x[1] : 0, sn = (x = m(/sensor ?(\d)/i)) ? +x[1] : 0;
    if (/^P00[3-6]|^P01[3-6]|^P22[0-9]|^P219/.test(c) && /o2|oxygen|a\/f|ho2s|sensor/i.test(e)) return { id: 'o2', bank: bank || (/^P01[56]/.test(c) ? 2 : 1), s: sn || 1 };
    if (/^P04[23]/.test(c)) return { id: 'cat', bank: bank || (c[3] === '3' ? 2 : 1) }; if (/^P017[0-5]$/.test(c)) return { id: 'maf' }; if (/^P010[0-4]$/.test(c)) return { id: 'maf' }; if (/^P010[5-9]$/.test(c)) return { id: 'map' }; if (/^P011[0-4]$/.test(c)) return { id: 'maf' };
    if (/^P0(11[5-9]|217)$/.test(c)) return { id: 'ect' }; if (/^P012[5689]$/.test(c)) return { id: 'therm' }; if (/^P012[0-4]|^P02[2][0-9]|^P050[5-9]|^P21[0-3]/.test(c)) return { id: /pedal/i.test(e) ? 'pedal' : 'thr' };
    if (/^P00[12]/.test(c) && !/coolant/i.test(e)) return { id: 'vvt', bank }; if (/^P03(2[4-9]|3[0-4])/.test(c)) return { id: 'knock' }; if (/^P03(3[5-9]|8)/.test(c)) return { id: 'crank' }; if (/^P03(4|6[5-9]|9)/.test(c)) return { id: 'cam', bank }; if (/^P04(4[3-5]|58|59|9[67])$/.test(c)) return { id: 'purge' }; if (/^P04(5[5-7])$|^P0442$/.test(c)) return { id: 'cap' }; if (/^P04[4-9]/.test(c)) return { id: 'canister' }; if (/^P048/.test(c)) return { id: 'fan' };
    if (/^P052/.test(c)) return { id: 'oilp' }; if (/^P056/.test(c)) return { id: 'batt' }; if (/^P06(2)/.test(c)) return { id: 'alt' }; if (/^P061[5-7]/.test(c)) return { id: 'starter' }; if (/^P06/.test(c)) return { id: 'ecm' }; if (/^P0(23[0-3]|08[7-9]|19)|^P062[7-9]/.test(c)) return { id: 'pump' }; if (/^P0(23|24|04[5-9]|29)/.test(c)) return { id: 'turbo' }; if (/^P(07|08|09|17|18|27|28)/.test(c)) return { id: 'trans' }; if (/^P0(A|B|C|D|E)|^P1A/.test(c)) return { id: 'hv' };
    if (NETP[c]) return { id: NETP[c] }; if (/^C00(3[5-7])$|^C0(200|205|210|215)$/.test(c)) return { id: 'wss' }; const u = (f.ecus || []).join(' '); if (c[0] === 'P') return { id: /الجير/.test(u) && !/المحرك/.test(u) ? 'trans' : 'engine' }; x = MODP.find(q => q[0].test(u)); return x ? { id: x[1] } : null;
  }
  if ((x = m(/Misfire counts, cylinder (\d+)/))) return { id: 'coil', n: +x[1] }; if (/^(Lean|Rich) correction/.test(e)) return { id: e[0] === 'R' ? 'purge' : 'maf' }; if (/running cold/.test(e)) return { id: 'therm' }; if (/overheating/.test(e)) return { id: 'rad' }; if (/oil too hot/.test(e)) return { id: 'oil' }; if (/charging|Overcharg/i.test(e)) return { id: 'alt' }; if (/battery/i.test(e)) return { id: 'batt' };
  if ((x = m(/O2 (?:sensor|heater) B(\d)S(\d)/))) return { id: 'o2', bank: +x[1], s: +x[2] }; if ((x = m(/Catalyst bank (\d)/))) return { id: 'cat', bank: +x[1] }; if (/purge/i.test(e)) return { id: 'purge' }; if (/EVAP/.test(e)) return { id: 'cap' }; if ((x = m(/VVT bank (\d)/))) return { id: 'vvt', bank: +x[1] }; if ((x = (f.ar || '').match(/حساس الأكسجين صف (\d) رقم (\d)/))) return { id: 'o2', bank: +x[1], s: +x[2] }; return null;
}
const PNAME = { coil: 'الكويل', plug: 'البوجي', inj: 'البخاخ', maf: 'حساس الهواء', o2: 'حساس الأكسجين', cat: 'دبة التلوث', purge: 'صمام بخار الوقود', batt: 'البطارية', alt: 'الدينمو', therm: 'الثرموستات', ect: 'حساس الحرارة', thr: 'الثروتل', pedal: 'دعسة البترول', vvt: 'صمام توقيت الكامة', knock: 'حساس الطرق', crank: 'حساس الكرنك', cam: 'حساس الكامة', cap: 'غطاء التانكي', canister: 'علبة بخار الوقود', oilp: 'حساس ضغط الزيت', oil: 'زيت المحرك', starter: 'السلف', ecm: 'كمبيوتر المحرك', pump: 'مضخة البنزين', turbo: 'التيربو', trans: 'الجير', hv: 'بطارية الجهد العالي', abs: 'كمبيوتر الفرامل', srs: 'كمبيوتر الإيرباق', rack: 'الدركسون', cluster: 'الطبلون', hvac: 'المكيف', bcm: 'كمبيوتر البودي', tpms: 'حساسات الإطارات', radar: 'الرادار', fcam: 'الكاميرا الأمامية', screen: 'الشاشة', gw: 'البوابة', wss: 'حساسات سرعة العجلات', shift: 'عصا الجير', wheelst: 'حساس زاوية الدركسون', map: 'حساس ضغط المانيفولد', fan: 'مراوح الراديتر', rad: 'الراديتر', engine: 'المحرك', diff: 'الدفرنس', fuse: 'الفيوزات', obd: 'فتحة الفحص', mount: 'كراسي المكينة', batt48: 'بطارية 48 فولت' };
const partName = q => PNAME[q.id] + (q.n ? ` رقم ${q.n}` : q.id === 'o2' && q.bank ? ` صف ${q.bank} رقم ${q.s || 1}` : q.bank ? ` صف ${q.bank}` : '');
/** عدد السلندرات من عداد التقطيع: يصحح شكل المحرك المرسوم */
const seenEng = r => { const k = Object.keys(r.cyl || {}).map(Number); const n = Math.max(0, ...k); return n >= 3 && [3, 4, 5, 6, 8, 10, 12].includes(n) && k.length === n ? { n } : null; };

/** ننظف النتيجة: أسماء الكمبيوترات، وقراءات ما لها معنى في هذه السيارة */
function tidy(r) {
  const off8 = h => (parseInt(h, 16) + 8).toString(16).toUpperCase(), std = r.std || r.engines || [], old = {};
  for (const u of r.ecus) { const c = (r.cal || []).find(x => x.id === off8(u.h)), y = ecuName(u.h, r.car.make, c && c.n); if (y && y[0] !== u.n) { old[u.n] = y[0]; [u.n, u.en] = y; }
    if (!u.read && std.includes(off8(u.h))) { u.read = u.std = true; u.codes = new Set(r.dtc.filter(x => x.ecu === u.n || old[x.ecu] === u.n).map(x => x.c)).size; delete u.why; } }
  for (const x of r.dtc) if (old[x.ecu]) x.ecu = old[x.ecu];
  const cyls = r.tests.filter(t => t.m >= 0xA2 && t.m <= 0xAD).map(t => t.m - 0xA1), N = cyls.length ? Math.max(...cyls) : 0, amb = (r.live.find(x => x.k === '70') || {}).v;
  r.live = r.live.filter(x => !(x.k === '66' && x.v < 5)); // كمبيوتر شغال لا يكون جهده صفراً
  r.tests = r.tests.filter(t => !(t.lo === t.hi && t.v === t.lo)); // ثوابت، مو نتيجة فحص
  r.mfr = r.mfr.filter(x => { const e = x.en || '', v = x.v, n = e.match(/cylinder (\d+)/i), num = typeof v === 'number';
    return !((n && N && +n[1] > N) || /^2200/.test(x.q || '') || (num && ((v === -40 && x.u === '°C') || (v === 0 && x.u === 'V' && /ignition|module voltage|set point/i.test(e)) || (v < -5 && x.u === 'psi') || (!x.u && Math.abs(v) > 9999) || (/ambient/i.test(e) && x.u === '°C' && amb !== undefined && Math.abs(v - amb) > 20)))); });
}
/** السلندرات التي عدادها أعلى بوضوح من باقي السلندرات، حتى لو الأرقام صغيرة */
function oddCyl(cyl) {
  const k = Object.keys(cyl || {}), s = k.map(c => Math.max(cyl[c].avg || 0, cyl[c].last || 0)); if (k.length < 3) return [];
  const o = [...s].sort((a, b) => a - b), base = o[Math.floor((o.length - 1) / 2)]; return k.filter((c, i) => s[i] >= 4 && s[i] >= 4 * Math.max(1, base) && s[i] >= Math.max(...s) * .3).map(Number);
}
const wiped = r => { const g = k => ((r.live || []).find(x => x.k === k) || {}).v; return g('49') !== undefined && g('49') < 500 ? g('49') : null; };
/** كمبيوترات مهمة سألناها وما ردت */
function silent(r) {
  if (!/^(deep|max)$/.test(r.level)) return []; const all = brandOf(r.car.make).m || [], has = x => r.ecus.some(u => x.test(u.n + ' ' + u.en));
  return [['الفرامل', /فرامل|ABS|brake/i], ['الإيرباق', /إيرباق|airbag|SRS|SDM/i], ['البودي', /بودي|body/i]].filter(([, x]) => !has(x) && (all.some(m => x.test(m.n + ' ' + m.en)) || !all.length)).map(x => x[0]);
}

/** كل الأحكام على الفحص. ترتيبها: الأخطر أولاً */
const AV = 2;
function analyze(r) {
  tidy(r); r.av = AV;
  const F = [], L = Object.fromEntries((r.live || []).map(x => [x.k, x.v])), T = r.tests || [], add = (sev, ar, en, why, fix, part) => F.push({ sev, ar, en, why, fix, part: part || '' });
  // أعطال مسجلة: عطل واحد لكل رمز
  const seen = {}; for (const x of r.dtc || []) { const o = seen[x.c] = seen[x.c] || { ...x, st: [], ecus: [] }; if (!o.st.includes(x.s)) o.st.push(x.s); if (!o.ecus.includes(x.ecu)) o.ecus.push(x.ecu); if (x.f) o.f = x.f; }
  for (const o of Object.values(seen)) { const i = dtcInfo(o.c, o.f), only = o.st.length === 1 && (o.st[0] === 'permanent' || o.st[0] === 'pending'); F.push({ code: o.c, sev: only ? Math.min(i.sev, 2) - (o.st[0] === 'permanent' ? 1 : 0) || 1 : i.sev, ar: i.ar + (i.ft ? `: ${i.ft}` : ''), en: i.en, why: i.why, fix: o.st.length === 1 && o.st[0] === 'permanent' ? 'عطل قديم صار وانحل، ويختفي بروحه بعد ما تكتمل فحوصات السيارة في السواقة.' : i.fix, part: i.part, st: o.st, ecus: o.ecus, det: i.det }); }
  // التقطيع لكل سلندر
  const mis = T.filter(t => t.m >= 0xA2 && t.m <= 0xAD); r.cyl = {}; for (const t of [...mis].sort((x, y) => x.t - y.t)) if (t.t === 0x0B || t.t === 0x0C) (r.cyl[t.m - 0xA1] = r.cyl[t.m - 0xA1] || {})[t.t === 0x0C ? 'last' : 'avg'] = t.v;
  const odd = oddCyl(r.cyl), nc = Object.keys(r.cyl).length, w = wiped(r), top = c => Math.max(r.cyl[c].avg || 0, r.cyl[c].last || 0), big = Object.keys(r.cyl).map(Number).filter(c => top(c) >= 15 || mis.some(t => t.m - 0xA1 === c && !t.ok));
  r.bad = [...new Set([...odd, ...big])].sort((x, y) => x - y); const fresh = r.bad.filter(c => !seen['P03' + String(c).padStart(2, '0')]);
  // الصف الواحد: أرقام فردية وزوجية عند هذه الشركات في محركات 6 على شكل في
  const v6 = nc === 6 && /^(Chevrolet|GMC|Cadillac|Buick|Toyota|Lexus)$/.test(r.car.make) && !/^I/.test(r.car.eng || ''), bk = c => c % 2 ? 1 : 2, rich = b => (L[b === 1 ? 7 : 9] || 0) <= -10, leak = v6 && r.bad.length > 1 && r.bad.every(c => bk(c) === bk(r.bad[0])) && rich(bk(r.bad[0]));
  if (fresh.length > 3) add(3, `تقطيع في عدة سلندرات: ${fresh.join(' و')}`, 'Misfire counts, several cylinders', 'التقطيع في أكثر من نص المحرك، فالسبب غالباً مشترك مو كويل واحد.', 'افحص ضغط الوقود وتسريب الهواء وحساس الهواء قبل الكويلات.', 'Fuel pressure / Vacuum leak / MAF sensor');
  else for (const c of fresh) { const o = fresh.filter(x => x !== c), g = Object.keys(r.cyl).map(Number).find(x => !r.bad.includes(x)), v = r.cyl[c];
    add(top(c) > 100 ? 3 : top(c) >= 15 || w !== null ? 2 : 1, `تقطيع في سلندر ${c}`, `Misfire counts, cylinder ${c}`, `آخر رحلة ${v.last ?? '—'}، ومتوسط الرحلات ${v.avg ?? '—'}. باقي السلندرات قريبة من الصفر.${w !== null ? ` العداد انمسح قبل ${w} كيلو، فالرقم الصغير لا يعني أن المشكلة راحت.` : ''}${o.length ? ` معه سلندر ${o.join(' و')}.` : ''}`, `1. بدّل كويل سلندر ${c}${g ? ` مع سلندر ${g}` : ' مع سلندر سليم'} وأعد الفحص بعد سواقة. إذا انتقل الرقم، الكويل خربان. 2. إذا بقي، افحص البوجي بنفس الطريقة. 3. بعدها البخاخ.${leak ? ' في هذه الجهة بترول زايد، فممكن بخاخ يهرّب.' : ''}`, 'Ignition coil / Spark plug / Injector'); }
  // خليط الوقود
  for (const b of [1, 2]) { const s = L[b === 1 ? 6 : 8], l = L[b === 1 ? 7 : 9]; if (l === undefined) continue; const sum = (r.running && s !== undefined ? s : 0) + l, use = r.running ? sum : l;
    if (use >= 10 && !seen['P017' + (b === 1 ? 1 : 4)]) add(use >= 20 ? 3 : 2, `المحرك يزيد البترول ${Math.round(use)}% في صف ${b}`, `Lean correction, bank ${b}`, 'الكمبيوتر يعوّض نقص وقود أو هواء زايد. الطبيعي بين -8 و +8.', 'فحص تسريب الهواء، تنظيف حساس الهواء، ثم ضغط الوقود.', 'Vacuum leak / MAF sensor');
    if (use <= -10 && !seen['P017' + (b === 1 ? 2 : 5)]) add(use <= -20 ? 3 : 2, `المحرك يقلل البترول ${Math.abs(Math.round(use))}% في صف ${b}`, `Rich correction, bank ${b}`, 'فيه وقود زايد يدخل المحرك. الطبيعي بين -8 و +8.', '1. صمام بخار الوقود: ينفحص بسرعة. 2. نظف حساس الهواء وشوف الفلتر. 3. تهريب البخاخات وضغط الوقود.' + (leak && b === bk(r.bad[0]) ? ` سلندر ${r.bad.join(' و')} في نفس الجهة، فلا تهمل البخاخات.` : ''), 'Purge valve / MAF sensor / Injectors'); }
  if (L[5] > 112) add(3, `حرارة المحرك مرتفعة: ${L[5]} درجة`, 'Engine overheating', 'فوق الحد الآمن.', 'طفّ المحرك وخله يبرد. لا تفتح غطاء الماء وهو حار.', 'Cooling system'); else if (L[5] >= 110) add(1, `حرارة المحرك ${L[5]} درجة`, 'Coolant temperature on the high side', r.running ? 'قريبة من الحد العالي.' : 'المحرك مطفي، والحرارة ترتفع شوي بعد الوقوف، فممكن تكون طبيعية.', 'راقب عداد الحرارة وأنت تمشي. إذا طلع تحذير، وقّف وطفّ المحرك.', ''); else if (r.running && L[31] > 900 && L[5] < 70) add(2, `المحرك بارد: ${L[5]} درجة بعد ربع ساعة`, 'Engine running cold', 'الثرموستات غالباً معلّق مفتوح، فيزيد الصرف.', 'افحص الثرموستات.', 'Thermostat');
  if (L[92] > 135) add(3, `حرارة زيت المحرك ${L[92]} درجة`, 'Engine oil too hot', 'الزيت يفقد حمايته.', 'خفف السرعة، وافحص المستوى والتبريد.', 'Engine oil');
  const V = Math.max(r.volts || 0, 0); if (V) { if (r.running && V < 13) add(V < 12.4 ? 3 : 2, `الشحن ضعيف: ${V} فولت والمحرك شغال`, 'Low charging voltage', 'الطبيعي 13.5 إلى 14.8. بعض السيارات الجديدة تنزل الشحن لتوفير البترول، فتأكد والأنوار شغالة.', 'قِس الشحن بجهاز على البطارية، ثم افحص الدينمو والسير.', 'Alternator / Belt'); else if (r.running && V > 15.2) add(3, `الشحن عالي: ${V} فولت`, 'Overcharging', 'ممكن يخرب الكمبيوترات.', 'افحص منظم الدينمو فوراً.', 'Alternator regulator'); else if (!r.running && V < 12.1) add(2, `البطارية ضعيفة: ${V} فولت`, 'Weak battery', 'أقل من نصف الشحن. البطارية الضعيفة تطلع أعطال وهمية في الكمبيوترات.', 'اشحنها وافحصها قبل ما تبدل أي قطعة ثانية.', 'Battery'); }
  // فحوصات المصنع التي فشلت، والتي نجحت قريباً من الحد
  const fail = T.filter(t => !t.ok && !(t.m >= 0xA1 && t.m <= 0xAD)); for (const t of fail.slice(0, 8)) add(2, `فشل فحص المصنع: ${t.ar}`, 'On-board test failed: ' + t.en, `النتيجة ${t.v} ${t.u} والمسموح من ${t.lo} إلى ${t.hi}.`, 'افحص هذه القطعة وأسلاكها.', t.en);
  const near = T.filter(t => t.ok && t.m <= 0x24 && t.hi > t.lo && t.hi < 60000 && t.lo > 0 && t.v - t.lo < (t.hi - t.lo) * .04 && t.v !== t.lo); if (near.length) add(1, 'قريب من حد الرسوب: ' + [...new Set(near.map(t => t.ar))].slice(0, 3).join('، '), 'Test passed close to its limit', 'نجح بفارق بسيط، فممكن يطلع عطل لاحقاً.', 'راقبه في الفحص الجاي.', '');
  if (r.mon && r.mon.list.some(x => !x.done) && L[49] !== undefined && L[49] < 100) add(1, `الأعطال انمسحت قبل ${L[49]} كيلو`, 'Codes were cleared recently', 'فحوصات السيارة ما اكتملت، فممكن فيه عطل ما طلع للحين.', 'امش بها يومين ثلاثة وأعد الفحص. انتبه إذا كنت تشتري السيارة.', '');
  const sl = silent(r); if (sl.length) add(1, `كمبيوترات ما ردت: ${sl.join('، ')}`, 'Modules without an answer', 'سألناها وما ردت على هذه القطعة، فما نقدر نقول إنها سليمة.', 'تنفحص بجهاز الشركة أو بقطعة فحص أقوى.', '');
  if (r.mil && !Object.keys(seen).length) add(2, 'لمبة المكينة مطلوبة والرمز ما انقرأ', 'MIL on, no code read', 'كمبيوتر المحرك يقول فيه عطل.', 'أعد الفحص.', '');
  F.sort((a, b) => b.sev - a.sev); r.find = F; r.score = F.some(x => x.sev === 3) ? 'bad' : F.some(x => x.sev === 2) ? 'warn' : 'ok'; return F;
}
/** مقارنة فحصين لنفس السيارة */
function compare(a, b) { const s = r => new Set((r.dtc || []).map(x => x.c)), A = s(a), B = s(b); return { fixed: [...A].filter(x => !B.has(x)), fresh: [...B].filter(x => !A.has(x)), same: [...B].filter(x => A.has(x)), ...trend(a, b) }; }
/** أرقام الفحصين جنب بعض، وهل انمسحت العدادات بينهم */
function trend(a, b) {
  const g = (r, k) => ((r.live || []).find(x => x.k === k) || {}).v, da = g(a, '49'), db = g(b, '49'), reset = da !== undefined && db !== undefined && db < da, rows = [];
  for (const [k, n] of [['7', 'تصحيح الوقود الدائم، صف 1'], ['9', 'تصحيح الوقود الدائم، صف 2']]) if (g(a, k) !== undefined && g(b, k) !== undefined) rows.push([n, Math.round(g(a, k)) + '%', Math.round(g(b, k)) + '%']);
  const A = a.cyl || {}, B = b.cyl || {}, ba = a.bad || oddCyl(A), bb = b.bad || oddCyl(B), t = (c, k) => c[k] ? Math.max(c[k].avg || 0, c[k].last || 0) : '—';
  for (const c of [...new Set([...ba, ...bb])].sort((x, y) => x - y)) if (A[c] && B[c]) rows.push([`التقطيع، سلندر ${c}`, t(A, c), t(B, c)]);
  return { reset, rows, back: ba.filter(c => bb.includes(c)) };
}
if (typeof module !== 'undefined') module.exports = { AV, oddCyl, tidy, silent, partOf, partName, seenEng, analyze, dtcInfo, compare, KB, FTB };
