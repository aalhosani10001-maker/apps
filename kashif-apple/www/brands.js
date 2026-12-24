'use strict';
/* عناوين الكمبيوترات لكل شركة. المصادر: opendbc (MIT)، OBDb (CC BY-SA)، GMLAN. الباقي يُكتشف بالبحث. */
const R8 = h => (parseInt(h, 16) + 8).toString(16).toUpperCase();
const mods = (s, r) => s.trim().split('\n').map(l => { const [h, n, en, x] = l.trim().split('|'); const [a, e] = h.split('.'); return { h: a, r: x || r(a), e: e || '', n, en }; });
const off = k => h => (parseInt(h, 16) + k).toString(16).toUpperCase().padStart(3, '0');
const BASE = mods(`7E0|المحرك|Engine (ECM)
7E1|الجير|Transmission (TCM)
7E2|كمبيوتر مساعد 2|Module 7E2
7E3|كمبيوتر مساعد 3|Module 7E3
7E4|كمبيوتر مساعد 4|Module 7E4
7E5|كمبيوتر مساعد 5|Module 7E5
7E6|كمبيوتر مساعد 6|Module 7E6
7E7|كمبيوتر مساعد 7|Module 7E7`, off(8));
const x29 = s => mods(s, () => '').map(m => ({ ...m, h: 'DA' + m.h + 'F1', r: '18DAF1' + m.h }));
const TOY = mods(`700|المحرك (جيل جديد)|Engine, new platform
701|الجير أو الهايبرد (جيل جديد)|Transmission / hybrid, new platform
7B0|الفرامل ومانع الانغلاق|ABS / brakes
7A1|الدركسون الكهربائي|Power steering (EPS)
780|الإيرباق|Airbag (SRS)
7C0|الطبلون|Combination meter
7C4|المكيف|Air conditioning
7D0|الشاشة|Multimedia
791|مساعدات القيادة|Driving support (DSU)
7B3|حساس زاوية الدركسون|Steering angle sensor
7D2|الهايبرد (جيل جديد)|Hybrid control, new platform
747|بطارية الهايبرد (جيل جديد)|Hybrid battery, new platform
745|الشحن|Charging control
7A2|المحرك (نسخة سوبارو)|Engine (Subaru based)
7A3|الجير (نسخة سوبارو)|Transmission (Subaru based)
750.40|كمبيوتر البودي|Main body ECU
750.2A|ضغط الإطارات|Tire pressure (TPMS)
750.0F|الرادار الأمامي|Front radar
750.6D|الكاميرا الأمامية|Front camera`, off(8));
const VAG = mods(`710|البوابة|Gateway
70E|البودي والإضاءة|Body control (BCM)
713|الفرامل ومانع الانغلاق|ABS / ESC
715|الإيرباق|Airbag
714|الطبلون|Instrument cluster
712|الدركسون الكهربائي|Power steering
746|المكيف|Climate control
70B|ضغط الإطارات|Tire pressure
70F|الدفع الرباعي|All-wheel drive
752|فرامل الوقوف|Parking brake
757|الرادار|Front radar
74F|الكاميرا|Front camera
773|الشاشة|Infotainment`, off(0x6A));
const HK = mods(`7D1|الفرامل ومانع الانغلاق|ABS / ESC
7D4|الدركسون الكهربائي|Power steering
7D2|الإيرباق|Airbag
7C6|الطبلون|Instrument cluster
7A0|كمبيوتر البودي|Body control (BCM)
770|البودي والإضاءة|Integrated body unit (lights)
7B3|المكيف|Climate control
7D6|ضغط الإطارات|Tire pressure
7D0|الرادار|Front radar
7C4|الكاميرا|Front camera
7A5|المفتاح الذكي|Smart key
740|الدفع الرباعي|All-wheel drive`, off(8));
const NIS = mods(`740|الفرامل ومانع الانغلاق|ABS / VDC
743|الطبلون|Meter
744|المكيف|HVAC
745|كمبيوتر البودي|Body control (BCM)
742|الدركسون الكهربائي|Power steering
752|الإيرباق|Airbag
748|الدفع الرباعي|All-wheel drive
758|ضغط الإطارات|Tire pressure
707|الكاميرا|Front camera`, off(0x20)).concat(mods('797|كمبيوتر السيارة الكهربائية|Vehicle control|79A\n79B|بطارية الهايبرد|High voltage battery|7BB', off(8)));
const FORD = mods(`760|الفرامل ومانع الانغلاق|ABS
726|كمبيوتر البودي|Body control (BCM)
720|الطبلون|Instrument cluster
737|الإيرباق|Airbag (RCM)
730|الدركسون الكهربائي|Power steering
733|المكيف|HVAC
716|البوابة|Gateway
703|الدفع الرباعي|All-wheel drive
764|الرادار|Front radar
706|الكاميرا|Front camera
7D0|الشاشة|Multimedia (APIM)
740|باب السائق|Driver door module
741|باب الراكب|Passenger door module
736|حساسات الوقوف|Parking aid`, off(8));
const GM = mods(`241|كمبيوتر البودي|Body control (BCM)
243|الفرامل ومانع الانغلاق|EBCM (ABS)
242|كمبيوتر الأبواب والحماية|TDM
244|الشاشة|Radio
247|الإيرباق|Airbag (SDM)
24C|الطبلون|Instrument cluster
251|المكيف|HVAC
258|الريموت والمفتاح|Remote function (RFA)`, off(0x400));
const CHR = mods(`742|الطبلون|Instrument cluster
744|الإيرباق|Airbag
747|الفرامل ومانع الانغلاق|ABS
75A|الدركسون الكهربائي|Power steering
753|الرادار|Front radar`, off(-0x280)).concat(x29(`40|كمبيوتر البودي|Body control
60|الطبلون|Instrument cluster
C0|الإيرباق|Airbag
28|الفرامل ومانع الانغلاق|ABS
30|الدركسون الكهربائي|Power steering`));
const HON = x29(`28|الفرامل والثبات|VSA / ABS
30|الدركسون الكهربائي|Power steering
53|الإيرباق|Airbag
60|الطبلون|Gauges
1E|الجير|Transmission
0B|عصا الجير الإلكترونية|Shift by wire
2B|سيرفو الفرامل الكهربائي|Electric brake booster
B0|الرادار|Front radar
B5|الكاميرا|Front camera
EF|البوابة|Gateway`);
const BMWX = [['12', 'المحرك', 'Engine (DME)'], ['18', 'الجير', 'Transmission (EGS)'], ['29', 'الفرامل والثبات', 'DSC'], ['30', 'الدركسون الكهربائي', 'EPS'], ['40', 'كمبيوتر البودي', 'CAS / FEM / BDC'], ['60', 'الطبلون', 'Instrument cluster'], ['63', 'الشاشة', 'Head unit'], ['78', 'المكيف', 'IHKA'], ['01', 'الإيرباق', 'ACSM'], ['10', 'البوابة', 'Gateway'], ['19', 'الدفع الرباعي', 'VTG / xDrive']].map(x => ({ h: '6F1', e: x[0], r: '6' + x[0], n: x[1], en: x[2] }));
const SBR = mods(`7B0|الفرامل والثبات|ABS / VDC
746|الدركسون الكهربائي|Power steering
787|الكاميرا|EyeSight
7A2|المحرك|Engine
7A3|الجير|Transmission`, off(8));
/* sweep: مدى البحث عن كمبيوترات غير معروفة */
const S7 = [0x700, 0x7DE], BR = {
  toyota: { m: TOY, sweep: [S7], kwp13: 1 }, vag: { m: VAG, sweep: [[0x700, 0x77F]] }, hk: { m: HK, sweep: [S7] }, nissan: { m: NIS, sweep: [[0x700, 0x7DE]] }, ford: { m: FORD, sweep: [S7] }, gm: { m: GM, sweep: [[0x240, 0x25F]], gm: 1 }, chr: { m: CHR, sweep: [[0x740, 0x77F]] }, honda: { m: HON, sweep: [] }, bmw: { m: BMWX, sweep: [] }, subaru: { m: SBR, sweep: [S7] },
  mb: { m: [], sweep: [[0x600, 0x6FF], S7] }, any: { m: [], sweep: [S7] }
};
/* نفس العنوان معناه يختلف بين الشركات. الأدق هو الاسم الذي يقوله الكمبيوتر عن نفسه */
const ALT = { toyota: { '7E2': ['كمبيوتر الهايبرد', 'Hybrid control'], '7E3': ['بطارية الهايبرد', 'Hybrid battery'] }, gm: { '7E2': ['الجير', 'Transmission (TCM)'], '7E3': ['كمبيوتر مضخة البترول', 'Fuel pump control (FPCM)'] } };
const ACR = { ECM: ['المحرك', 'Engine (ECM)'], PCM: ['المحرك والجير', 'Powertrain (PCM)'], TCM: ['الجير', 'Transmission (TCM)'], FPCM: ['كمبيوتر مضخة البترول', 'Fuel pump control (FPCM)'], BECM: ['بطارية الهايبرد', 'Hybrid battery (BECM)'], HPCM: ['كمبيوتر الهايبرد', 'Hybrid control (HPCM)'], DMCM: ['موتور الهايبرد', 'Drive motor (DMCM)'], TCCM: ['الدفع الرباعي', 'Transfer case (TCCM)'], ABS: ['الفرامل ومانع الانغلاق', 'ABS / brakes'], GPCM: ['شمعات التسخين', 'Glow plug (GPCM)'], SCR: ['تنقية عادم الديزل', 'SCR'], OBCM: ['الشاحن الداخلي', 'On-board charger'] };
const ecuName = (h, make, self) => { const a = ACR[String(self || '').split(/[- ]/)[0]]; return a || (ALT[FAM[make]] || {})[h] || null; };
const FAM = { Toyota: 'toyota', Lexus: 'toyota', Volkswagen: 'vag', Audi: 'vag', Porsche: 'vag', Skoda: 'vag', Bentley: 'vag', Lamborghini: 'vag', Hyundai: 'hk', Kia: 'hk', Genesis: 'hk', Nissan: 'nissan', Infiniti: 'nissan', Ford: 'ford', Lincoln: 'ford', Mazda: 'ford', 'Land-Rover': 'ford', Jaguar: 'ford', Volvo: 'ford', Chevrolet: 'gm', GMC: 'gm', Cadillac: 'gm', Buick: 'gm', Chrysler: 'chr', Dodge: 'chr', Jeep: 'chr', Ram: 'chr', Fiat: 'chr', 'Alfa-Romeo': 'chr', Honda: 'honda', Acura: 'honda', BMW: 'bmw', Mini: 'bmw', Subaru: 'subaru', 'Mercedes-Benz': 'mb' };
const brandOf = mk => BR[FAM[mk] || 'any'];
/* موديلات نرسم شكلها ونفحصها بالقراءات العامة للشركة */
if (typeof MAKES !== 'undefined') for (const [k, l] of Object.entries({ 'Mercedes-Benz': ['A-Class', 'CLA-Class', 'CLS-Class', 'GLB-Class', 'GLS-Class', 'GL-Class', 'AMG-GT', 'EQC', 'EQE', 'EQS', 'V-Class', 'Vito', 'Sprinter'], Lexus: ['LX', 'LC'] })) if (MAKES[k]) MAKES[k] = [...new Set([...MAKES[k], ...l])].sort();
const MAKEAR = { Toyota: 'تويوتا', Lexus: 'لكزس', 'Mercedes-Benz': 'مرسيدس', Nissan: 'نيسان', Infiniti: 'إنفينيتي', Chevrolet: 'شفروليه', GMC: 'جي إم سي', Cadillac: 'كاديلاك', Buick: 'بيوك', Ford: 'فورد', Lincoln: 'لينكون', Dodge: 'دودج', Jeep: 'جيب', Chrysler: 'كرايسلر', Ram: 'رام', BMW: 'بي إم دبليو', Mini: 'ميني', Audi: 'أودي', Volkswagen: 'فولكس فاجن', Porsche: 'بورش', 'Land-Rover': 'لاند روفر', Jaguar: 'جاكوار', Hyundai: 'هيونداي', Kia: 'كيا', Genesis: 'جينيسيس', Honda: 'هوندا', Acura: 'أكورا', Mazda: 'مازدا', Mitsubishi: 'ميتسوبيشي', Subaru: 'سوبارو', Suzuki: 'سوزوكي', Volvo: 'فولفو', Renault: 'رينو', Peugeot: 'بيجو', MG: 'إم جي', BYD: 'بي واي دي', Haval: 'هافال', Chery: 'شيري', Changan: 'شانجان', GAC: 'جي أي سي', Tesla: 'تسلا', Maserati: 'مازيراتي', Bentley: 'بنتلي', Lamborghini: 'لمبرغيني', Fiat: 'فيات', 'Alfa-Romeo': 'ألفا روميو', Skoda: 'سكودا' };
/* أول 3 خانات من رقم الهيكل ← الشركة */
const WMI = [[/^(JTH|JTJ|2T2|58A)/, 'Lexus'], [/^(JT|2T|4T|5T|MR0|MR1|MR2|6T1|NMT|SB1|AHT|MHF|LTV|VNK|7MU|JF1Z)/, 'Toyota'], [/^(WDB|WDD|WDC|W1K|W1N|W1V|W1W|4JG|55S|WDF|WMX|LE4|MEC)/, 'Mercedes-Benz'], [/^(JN[18KA]|1N[4-6]|3N1|5N1|JN8|SJN|MDH|MNT|VSK|KNM)/, 'Nissan'], [/^(JNK|JNR|5N3)/, 'Infiniti'], [/^(1GC|1G1|2G1|3G1|1GN|2GN|3GN|KL1|KL7|KL8|3GC|2GC|KL3|LSG)/, 'Chevrolet'], [/^(1GT|1GK|2GK|3GK|2GT|3GT)/, 'GMC'], [/^(1G6|1GY|3GY|LRE)/, 'Cadillac'], [/^(1G4|2G4|5GA|KL4|LRB)/, 'Buick'], [/^(5L|1LN|2LM|3LN)/, 'Lincoln'], [/^(1F|2F|3F|WF0|MNB|MPB|NM0|LVS|MAJ|6FP)/, 'Ford'], [/^(1J4|1J8|1C4R|1C4H|1C4P|ZACN|3C4N)/, 'Jeep'], [/^(3C6|1C6|3D7)/, 'Ram'], [/^(2C3C[CD]|1C3CD|2B3|1B3|1D|2D|3D4|1C4S)/, 'Dodge'], [/^(1C3|2C3|2A4|2C4)/, 'Chrysler'], [/^(WBA|WBS|WBY|WBX|5UX|5YM|4US|LBV|WB[0-9])/, 'BMW'], [/^WMW/, 'Mini'], [/^(WAU|WA1|WUA|TRU)/, 'Audi'], [/^(WVW|WVG|WV[123]|1VW|3VW|1V2)/, 'Volkswagen'], [/^WP[01]/, 'Porsche'], [/^SAL/, 'Land-Rover'], [/^SAJ|^SAD/, 'Jaguar'], [/^KMT/, 'Genesis'], [/^(KMH|KM8|5NP|5NM|MAL|TMA|NLH|KMF|KMJ)/, 'Hyundai'], [/^(KNA|KND|5XX|5XY|3KP|U5Y|KNC|LJD)/, 'Kia'], [/^(19U|JH4|5J8|5FR)/, 'Acura'], [/^(1HG|2HG|JHM|JHL|5FN|2HK|3HG|19X|SHH|SHS|MRH|LUC|5J6|MLH)/, 'Honda'], [/^(JM[137]|1YV|3MZ|3MY|7MM|JMZ|MM0|MM6)/, 'Mazda'], [/^(JA[34]|JMB|JMY|4A[34]|MMB|ML3|MMC|MMA|JE3)/, 'Mitsubishi'], [/^(JF|4S[34])/, 'Subaru'], [/^(JS|TSM|MA3|MBH|MBJ)/, 'Suzuki'], [/^(YV|LYV|7JR|LVY)/, 'Volvo'], [/^(VF1|KNM|VF6)/, 'Renault'], [/^VF3/, 'Peugeot'], [/^(LSJ|SAR|MLW)/, 'MG'], [/^(LGX|LC0)/, 'BYD'], [/^LGW/, 'Haval'], [/^(LVV|LVT|LUY)/, 'Chery'], [/^(LS5|LS4)/, 'Changan'], [/^LMG/, 'GAC'], [/^(5YJ|7SA|LRW|XP7)/, 'Tesla'], [/^ZAM/, 'Maserati'], [/^SCB/, 'Bentley'], [/^ZHW|^ZPB/, 'Lamborghini'], [/^(ZFA|3C3)/, 'Fiat'], [/^ZAR/, 'Alfa-Romeo'], [/^TMB/, 'Skoda']];
function vinInfo(v) {
  v = String(v || '').toUpperCase().replace(/[^A-Z0-9]/g, ''); if (v.length !== 17) return { vin: v };
  const make = (WMI.find(x => x[0].test(v)) || [])[1] || '', i = 'ABCDEFGHJKLMNPRSTVWXY123456789'.indexOf(v[9]);
  // سنة الصنع في الخانة العاشرة نظام أمريكي، وغالب شركات العالم تتبعه لكن ليس كلها
  let year = i < 0 ? 0 : 2010 + i; if (year > new Date().getFullYear() + 1) year -= 30;
  return { vin: v, make, year: year || 0, sure: /^[1-5]/.test(v) };
}
if (typeof module !== 'undefined') module.exports = { ecuName, BASE, BR, FAM, brandOf, vinInfo, MAKEAR, R8 };
