// أشكال السيارات وترتيب المحركات. الشكل: S صالون، C كوبيه، H هاتشباك، U جيب، P بيك أب، V فان. الاتجاه: T عرضي، L طولي.
// الأبعاد تقريبية بالمتر حسب الحجم، والمحرك الافتراضي قابل للتغيير من صفحة السيارة.
const D = { S: [4.9, 1.86, 1.45], C: [4.6, 1.86, 1.35], H: [4.2, 1.78, 1.5], U: [4.7, 1.9, 1.72], P: [5.5, 1.95, 1.85], V: [5.2, 1.95, 1.9] };
// كل عنصر: الموديل:الشكل الاتجاه المحرك[@الطول]
const T = `
Toyota|4Runner:UL V6@4.83|Avalon:ST V6@4.98|C-HR:HT I4@4.36|Camry:ST I4@4.88|Corolla:ST I4@4.63|Corolla-Cross:UT I4@4.46|Crown:ST I4@4.98|FJ-Cruiser:UL V6@4.67|Fortuner:UL I4@4.8|GR-Corolla:HT I3@4.41|GR-Yaris:HT I3@4|GR86:CL H4@4.26|Hiace:VL I4@5.3|Highlander:UT V6@4.95|Hilux:PL I4@5.33|Land-Cruiser:UL V8@4.95|Land-Cruiser-Prado:UL V6@4.84|Prius:HT I4@4.57|RAV4:UT I4@4.6|Sequoia:UL V8@5.21|Sienna:VT V6@5.17|Supra:CL I6@4.38|Tacoma:PL V6@5.39|Tundra:PL V8@5.81|Veloz:UT I4@4.47|Venza:UT I4@4.74|Yaris:HT I4@4.1|Yaris-Cross:UT I4@4.2|bZ4X:UT EV@4.69
Lexus|ES:ST V6@4.96|GX:UL V8@4.88|GX-460:UL V8@4.88|IS:SL V6@4.67|LS:SL V8@5.21|LX:UL V8@5.08|LC:CL V8@4.76|NX:UT I4@4.64|RC:CL V6@4.7|RX:UT V6@4.89|UX:UT I4@4.5
Mercedes-Benz|A-Class:HT I4@4.42|B-Class:HT I4@4.42|C-Class:SL I4@4.69|E-Class:SL I4@4.92|S-Class:SL V8@5.26|CLA-Class:ST I4@4.69|CLS-Class:SL I6@4.99|EQA:UT EV@4.46|EQB:UT EV@4.68|EQC:UT EV@4.76|EQE:SL EV@4.95|EQS:SL EV@5.22|G-Class:UL V8@4.82|GLA-Class:UT I4@4.41|GLB-Class:UT I4@4.63|GLC-Class:UL I4@4.66|GLE-Class:UL I6@4.92|GLS-Class:UL I6@5.21|GL-Class:UL V8@5.12|GLK-Class:UL V6@4.53|M-Class:UL V6@4.8|SL-Class:CL V8@4.63|SLK-Class:CL I4@4.13|AMG-GT:CL V8@4.55|V-Class:VL I4@5.14|Vito:VL I4@5.14|Sprinter:VL I4@5.9
Nissan|370Z:CL V6@4.25|Z:CL V6@4.38|Altima:ST I4@4.9|Ariya:UT EV@4.6|Armada:UL V8@5.31|Frontier:PL V6@5.34|Juke:UT I4@4.2|Kicks:UT I4@4.3|Leaf:HT EV@4.48|Maxima:ST V6@4.9|Murano:UT V6@4.89|Navara:PL I4@5.26|Pathfinder:UT V6@5|Patrol:UL V8@5.17|Qashqai:UT I4@4.4|Rogue:UT I4@4.65|Sentra:ST I4@4.64|Titan:PL V8@5.79|Versa:ST I4@4.5|X-Trail:UT I4@4.68|Xterra:UL V6@4.54
Infiniti|G37:SL V6@4.75|Q50:SL V6@4.8|Q60:CL V6@4.69|QX50:UT I4@4.69|QX60:UT V6@5|QX70:UL V6@4.86|QX80:UL V8@5.34
Chevrolet|Aveo:HT I4@4.04|Blazer:UT V6@4.86|Bolt-EV:HT EV@4.15|Camaro:CL V8@4.78|Caprice:SL V8@5.16|Colorado:PL V6@5.4|Corvette:CL V8@4.5|Cruze:ST I4@4.67|Equinox:UT I4@4.65|Impala:ST V6@5.11|Malibu:ST I4@4.92|Silverado:PL V8@5.85|Silverado-1500:PL V8@5.85|Sonic:HT I4@4.04|Spark:HT I4@3.64|Tahoe:UL V8@5.18|TrailBlazer:UT I3@4.41|Traverse:UT V6@5.19|Trax:UT I4@4.25|Volt:HT I4@4.58
GMC|Acadia:UT V6@4.92|Canyon:PL V6@5.4|Sierra-1500:PL V8@5.85|Terrain:UT I4@4.63|Yukon:UL V8@5.18
Cadillac|ATS:SL I4@4.64|CT4:SL I4@4.76|CT5:SL I4@4.92|CTS:SL V6@4.97|Escalade:UL V8@5.18|Lyriq:UL EV@5|SRX:UT V6@4.83|XT5:UT V6@4.81
Buick|Enclave:UT V6@5.19|Encore:UT I4@4.28|Envision:UT I4@4.67|LaCrosse:ST V6@5.02
Ford|Bronco:UL I4@4.81|EcoSport:UT I4@4.1|Edge:UT V6@4.8|Escape:UT I4@4.6|Everest:UL I4@4.9|Expedition:UL V6@5.33|Explorer:UL I4@5.05|F-150:PL V6@5.89|F-250:PL V8@6.35|Fiesta:HT I4@4|Focus:HT I4@4.36|Fusion:ST I4@4.87|Mustang:CL V8@4.79|Mustang-Mach-E:UT EV@4.71|Ranger:PL I4@5.35|Taurus:ST V6@5.15|Territory:UT I4@4.63|Transit:VL V6@5.98
Lincoln|MKC:UT I4@4.55|MKX:UT V6@4.83|MKZ:ST I4@4.93|Nautilus:UT V6@4.83|Navigator:UL V6@5.33
Dodge|Challenger:CL V8@5.02|Charger:SL V8@5.04|Dart:ST I4@4.67|Durango:UL V8@5.11|Grand-Caravan:VT V6@5.15|Journey:UT V6@4.89
Jeep|Cherokee:UT V6@4.62|Compass:UT I4@4.4|Gladiator:PL V6@5.54|Grand-Cherokee:UL V6@4.82|Renegade:UT I4@4.23|Wrangler:UL V6@4.6
Chrysler|200:ST I4@4.88|300:SL V6@5.04|Pacifica:VT V6@5.18
Ram|1500:PL V8@5.82|2500:PL V8@6.03|3500:PL V8@6.03
BMW|1-Series:HL I4@4.32|2-Series:CL I4@4.43|3-Series:SL I4@4.71|4-Series:CL I4@4.77|5-Series:SL I4@4.94|6-Series:CL I6@4.9|7-Series:SL I6@5.12|M3:SL I6@4.79|M4:CL I6@4.79|M5:SL V8@4.98|X1:UT I4@4.45|X2:UT I4@4.36|X3:UL I4@4.71|X4:UL I4@4.75|X5:UL I6@4.92|X6:UL I6@4.94|X7:UL I6@5.15|Z4:CL I4@4.32|i3:HT EV@4|i4:SL EV@4.78|iX:UL EV@4.95|iX3:UL EV@4.73
Mini|Cooper:HT I4@3.85|Countryman:UT I4@4.3
Audi|A3:ST I4@4.46|A4:SL I4@4.76|A5:CL I4@4.73|A6:SL V6@4.94|A7:SL V6@4.97|Q3:UT I4@4.48|Q5:UL I4@4.68|Q7:UL V6@5.06|Q8:UL V6@4.99|TT:CT I4@4.18|e-tron:UL EV@4.9
Volkswagen|Amarok:PL I4@5.25|Atlas:UT V6@5.04|Golf:HT I4@4.26|ID.4:UT EV@4.58|Jetta:ST I4@4.7|Passat:ST I4@4.87|Polo:HT I4@4.05|T-Roc:UT I4@4.23|Tiguan:UT I4@4.5|Touareg:UL V6@4.88
Hyundai|Accent:ST I4@4.44|Azera:ST V6@4.93|Elantra:ST I4@4.62|IONIQ:HT I4@4.47|IONIQ-5:UT EV@4.64|IONIQ-6:ST EV@4.86|Kona:UT I4@4.2|Palisade:UT V6@4.98|Santa-Fe:UT I4@4.78|Sonata:ST I4@4.88|Staria:VT V6@5.25|Tucson:UT I4@4.6|Veloster:HT I4@4.24|Venue:UT I4@4.04
Kia|Cadenza:ST V6@4.97|Carnival:VT V6@5.16|Cerato:ST I4@4.64|EV6:UT EV@4.68|EV9:UT EV@5.01|Forte:ST I4@4.64|K5:ST I4@4.9|Niro:UT I4@4.35|Optima:ST I4@4.85|Picanto:HT I4@3.6|Rio:HT I4@4.07|Seltos:UT I4@4.37|Sorento:UT I4@4.8|Soul:HT I4@4.2|Sportage:UT I4@4.6|Stinger:SL V6@4.83|Telluride:UT V6@5
Genesis|G70:SL I4@4.69|G80:SL V6@5|GV60:UT EV@4.52|GV80:UL I4@4.95
Honda|Accord:ST I4@4.9|CR-V:UT I4@4.6|City:ST I4@4.55|Civic:ST I4@4.65|Fit:HT I4@4.06|HR-V:UT I4@4.35|Jazz:HT I4@4.04|Odyssey:VT V6@5.2|Pilot:UT V6@4.99|Ridgeline:PT V6@5.33
Acura|ILX:ST I4@4.62|MDX:UT V6@4.98|RDX:UT I4@4.74|TLX:ST I4@4.87
Mazda|2:HT I4@4.06|3:ST I4@4.66|6:ST I4@4.87|CX-3:UT I4@4.28|CX-30:UT I4@4.4|CX-5:UT I4@4.55|CX-50:UT I4@4.72|CX-60:UL I6@4.75|CX-9:UT I4@5.07|CX-90:UL I6@5.1|MX-5:CL I4@3.92
Mitsubishi|ASX:UT I4@4.36|Eclipse-Cross:UT I4@4.41|Lancer:ST I4@4.57|Montero-Sport:UL V6@4.79|Outlander:UT I4@4.69
Subaru|Ascent:UL H4@5|BRZ:CL H4@4.26|Crosstrek:UL H4@4.47|Forester:UL H4@4.62|Impreza:HL H4@4.46|Legacy:SL H4@4.84|Outback:UL H4@4.86|WRX:SL H4@4.67
Porsche|718:CL H4@4.38|911:CL H6@4.52|Cayenne:UL V6@4.92|Cayman:CL H4@4.38|Macan:UL I4@4.7|Panamera:SL V6@5.05|Taycan:SL EV@4.96
Land-Rover|Defender:UL I6@5.02|Discovery:UL V6@4.97|Range-Rover:UL V8@5|Range-Rover-Evoque:UT I4@4.37|Range-Rover-Velar:UL I4@4.8
Jaguar|F-Pace:UL I4@4.73|F-Type:CL V6@4.47|I-Pace:UL EV@4.68|XF:SL I4@4.95
Volvo|S60:ST I4@4.76|S90:ST I4@4.96|V60:ST I4@4.76|V90:ST I4@4.94|XC40:UT I4@4.43|XC60:UT I4@4.69|XC90:UT I4@4.95
Suzuki|Baleno:HT I4@4|Jimny:UL I4@3.65|Swift:HT I4@3.84|Vitara:UT I4@4.18
Renault|Captur:UT I4@4.23|Clio:HT I4@4.05|Duster:UT I4@4.34|Megane:HT I4@4.36
Peugeot|2008:UT I3@4.3|208:HT I3@4.06|3008:UT I4@4.45|308:HT I4@4.37|5008:UT I4@4.64|508:ST I4@4.75
MG|HS:UT I4@4.57|MG4:HT EV@4.29|ZS:UT I4@4.32|ZS-EV:UT EV@4.32
BYD|Atto-3:UT EV@4.46
Haval|Jolion:UT I4@4.47
Maserati|Ghibli:SL V6@4.97
Bentley|Bentayga:UL V8@5.13
Fiat|500:HT I4@3.57
Alfa-Romeo|Giulia:SL I4@4.64|Stelvio:UL I4@4.69
Skoda|Octavia:HT I4@4.69`;
export const MODELS = {};
for (const l of T.trim().split('\n')) { const [mk, ...ms] = l.split('|'); for (const m of ms) { const [, n, a, b, e, len] = m.match(/^(.+):(\w)(\w) (\w+)@([\d.]+)$/); MODELS[mk + '/' + n] = { body: a, dir: b, eng: e, len: +len }; } }
export const DIM = D;
/* ترقيم السلندرات للمحركات شكل V: alt = الفردي في الصف 1، seq = بالتسلسل. side = جهة الصف 1 للمحرك الطولي (R يمين السيارة، L يسارها، '' غير مؤكد) */
export const VSTYLE = { Toyota: ['alt', { V6: 'R', V8: '' }], Lexus: ['alt', { V6: 'R', V8: '' }], Nissan: ['alt', { V6: 'R', V8: '' }], Infiniti: ['alt', { V6: 'R', V8: '' }], Chevrolet: ['alt', { V8: 'L', V6: '' }], GMC: ['alt', { V8: 'L', V6: '' }], Cadillac: ['alt', { V8: 'L', V6: '' }], Buick: ['alt', {}], Dodge: ['alt', { V8: 'L', V6: '' }], Jeep: ['alt', { V8: 'L', V6: '' }], Chrysler: ['alt', { V8: 'L', V6: '' }], Ram: ['alt', { V8: 'L', V6: '' }], Hyundai: ['alt', { V6: '' }], Kia: ['alt', { V6: '' }], Genesis: ['alt', { V6: '' }], Ford: ['seq', { V6: 'R', V8: 'R' }], Lincoln: ['seq', { V6: 'R', V8: 'R' }], 'Mercedes-Benz': ['seq', { V6: 'R', V8: 'R' }], BMW: ['seq', { V8: 'R' }], Audi: ['seq', { V6: 'R', V8: 'R' }], Volkswagen: ['seq', { V6: '' }], Porsche: ['seq', { V6: '' }], Honda: ['seq', {}], Acura: ['seq', {}] };
/* سيارات راجعنا أماكنها من مصادر. pos: أماكن تختلف عن المعتاد */
export const CHECKED = [
  { k: 'Mercedes-Benz/GLE-Class', from: 2020, to: 2025, pos: { batt: 'seatL', batt48: 'floorRR', fuse: 'bayL' }, ok: ['cyl', 'batt', 'batt48', 'fuse'], note: 'بطارية 12 فولت تحت أرضية كرسي السائق. بطارية 48 فولت تحت أرضية الصف الثاني يمين (في المحركات اللي فيها 48 فولت). السلندر 1 في الأمام جهة الراديتر.', src: [['منتدى ملاك جي إل إي، أماكن البطاريات', 'https://mbworld.org/forums/gle-class-v167/744676-gle350d-printthread.html'], ['مخطط فيوزات جي إل إي', 'https://mbworld.org/forums/attachments/gle-class-v167/430695d1626651452-fuses-gle-fuse-box.pdf'], ['ترقيم سلندرات محرك 3.0 مرسيدس', 'https://rerev.com/firing-orders/mercedes-benz/3-0l/']] },
  { k: 'Lexus/ES', from: 2007, to: 2025, eng: 'V6', ok: ['cyl', 'o2'], note: 'الصف 1 هو الخلفي جهة المقصورة، وفيه السلندرات 1 و3 و5 من جهة الراكب إلى السائق. الأمامي فيه 2 و4 و6.', src: [['نشرة لكزس الفنية: الصف 1 والصف 2', 'https://www.clublexus.com/forums/attachments/es-5th-gen-2007-2012/408823d1493913126-cat-converter-2007-l-eg015-07engin-bank.pdf'], ['ترقيم سلندرات إي إس 350', 'https://www.go-parts.com/garage/obd-p0301-lexus-es-350-2007-2012-2gr-fe-3']] },
  { k: 'Lexus/ES', from: 2013, to: 2018, hyb: 1, eng: 'I4', pos: { batt: 'trunkR' }, ok: ['batt'], note: 'في الهايبرد، بطارية 12 فولت يمين الشنطة.', src: [['كتيب لكزس إي إس 300 هايبرد', 'https://www.manualslib.com/manual/1341684/Lexus-Es-300h.html?page=461']] },
  { k: 'Chevrolet/Impala', from: 2014, to: 2020, ok: ['eng'], note: 'المحرك 3.6 مركّب بالعرض والدفع أمامي. نوع المحرك مؤكد من نشرة الشركة، وأماكن القطع نفسها تقريبية.', src: [['نشرة جنرال موتورز لإمبالا 2014', 'https://static.nhtsa.gov/odi/tsbs/2013/SB-10071562-5448.pdf']] }
];
