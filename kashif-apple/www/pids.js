'use strict';
/* القراءات القياسية (تشتغل على كل السيارات) + جدول فحوصات المصنع الداخلية */
const w = (d, i = 0) => d[i] * 256 + d[i + 1], sg = (v, b) => v >= 2 ** (b - 1) ? v - 2 ** b : v, pc = v => v * 100 / 255, tr = v => (v - 128) * 100 / 128;
const o2 = n => [n, d => [[n + '، الجهد', d[0] / 200, 'V'], ...(d[1] !== 255 ? [[n + '، التصحيح', tr(d[1]), '%']] : [])]];
const wide = n => [n, d => [[n + '، الخليط', w(d) / 32768, 'λ'], [n + '، الجهد', w(d, 2) / 8192, 'V']]];
const widc = n => [n, d => [[n + '، الخليط', w(d) / 32768, 'λ'], [n + '، التيار', w(d, 2) / 256 - 128, 'mA']]];
const S1 = i => { const x = [[1, 1], [1, 2], [1, 3], [1, 4], [2, 1], [2, 2], [2, 3], [2, 4]][i]; return `حساس الأكسجين صف ${x[0]} رقم ${x[1]}`; };
const T = d => d[0] - 40;
/* رقم: [الاسم العربي، الوحدة، الحساب، الاسم الإنجليزي] أو [اسم، دالة ترجع عدة قيم] */
const PIDS = {
  4: ['حمل المحرك', '%', d => pc(d[0]), 'Engine load'], 5: ['حرارة سائل التبريد', '°C', T, 'Coolant temperature'],
  6: ['تصحيح الوقود اللحظي، صف 1', '%', d => tr(d[0]), 'Short term fuel trim B1'], 7: ['تصحيح الوقود الدائم، صف 1', '%', d => tr(d[0]), 'Long term fuel trim B1'],
  8: ['تصحيح الوقود اللحظي، صف 2', '%', d => tr(d[0]), 'Short term fuel trim B2'], 9: ['تصحيح الوقود الدائم، صف 2', '%', d => tr(d[0]), 'Long term fuel trim B2'],
  10: ['ضغط الوقود', 'kPa', d => d[0] * 3, 'Fuel pressure'], 11: ['ضغط المانيفولد', 'kPa', d => d[0], 'Intake manifold pressure (MAP)'], 12: ['لفات المحرك', 'rpm', d => w(d) / 4, 'Engine RPM'], 13: ['سرعة السيارة', 'km/h', d => d[0], 'Vehicle speed'],
  14: ['تقديم الإشعال', '°', d => d[0] / 2 - 64, 'Timing advance'], 15: ['حرارة هواء الدخول', '°C', T, 'Intake air temperature'], 16: ['تدفق الهواء', 'g/s', d => w(d) / 100, 'Mass air flow (MAF)'], 17: ['فتحة الثروتل', '%', d => pc(d[0]), 'Throttle position'],
  20: o2(S1(0)), 21: o2(S1(1)), 22: o2(S1(2)), 23: o2(S1(3)), 24: o2(S1(4)), 25: o2(S1(5)), 26: o2(S1(6)), 27: o2(S1(7)),
  31: ['مدة التشغيل', 's', d => w(d), 'Run time'], 33: ['المسافة ولمبة المكينة شغالة', 'km', d => w(d), 'Distance with MIL on'], 34: ['ضغط مسطرة الوقود (نسبي)', 'kPa', d => w(d) * .079, 'Fuel rail pressure'], 35: ['ضغط مسطرة الوقود', 'kPa', d => w(d) * 10, 'Fuel rail gauge pressure'],
  36: wide(S1(0)), 37: wide(S1(1)), 38: wide(S1(2)), 39: wide(S1(3)), 40: wide(S1(4)), 41: wide(S1(5)), 42: wide(S1(6)), 43: wide(S1(7)),
  44: ['تدوير العادم المطلوب', '%', d => pc(d[0]), 'Commanded EGR'], 45: ['خطأ تدوير العادم', '%', d => tr(d[0]), 'EGR error'], 46: ['صمام بخار الوقود', '%', d => pc(d[0]), 'Commanded EVAP purge'], 47: ['مستوى الوقود', '%', d => pc(d[0]), 'Fuel level'],
  48: ['مرات التسخين منذ مسح الأعطال', '', d => d[0], 'Warm-ups since cleared'], 49: ['المسافة منذ مسح الأعطال', 'km', d => w(d), 'Distance since cleared'], 50: ['ضغط بخار الوقود', 'Pa', d => sg(w(d), 16) / 4, 'EVAP vapor pressure'], 51: ['الضغط الجوي', 'kPa', d => d[0], 'Barometric pressure'],
  52: widc(S1(0)), 53: widc(S1(1)), 54: widc(S1(2)), 55: widc(S1(3)), 56: widc(S1(4)), 57: widc(S1(5)), 58: widc(S1(6)), 59: widc(S1(7)),
  60: ['حرارة دبة التلوث، صف 1 أمامي', '°C', d => w(d) / 10 - 40, 'Catalyst temp B1S1'], 61: ['حرارة دبة التلوث، صف 2 أمامي', '°C', d => w(d) / 10 - 40, 'Catalyst temp B2S1'], 62: ['حرارة دبة التلوث، صف 1 خلفي', '°C', d => w(d) / 10 - 40, 'Catalyst temp B1S2'], 63: ['حرارة دبة التلوث، صف 2 خلفي', '°C', d => w(d) / 10 - 40, 'Catalyst temp B2S2'],
  66: ['جهد كمبيوتر المحرك', 'V', d => w(d) / 1000, 'Control module voltage'], 67: ['الحمل المطلق', '%', d => w(d) * 100 / 255, 'Absolute load'], 68: ['الخليط المطلوب', 'λ', d => w(d) / 32768, 'Commanded lambda'], 69: ['فتحة الثروتل النسبية', '%', d => pc(d[0]), 'Relative throttle'], 70: ['حرارة الجو', '°C', T, 'Ambient temperature'],
  71: ['وضع الثروتل B', '%', d => pc(d[0]), 'Throttle position B'], 72: ['وضع الثروتل C', '%', d => pc(d[0]), 'Throttle position C'], 73: ['دعسة البترول D', '%', d => pc(d[0]), 'Accelerator pedal D'], 74: ['دعسة البترول E', '%', d => pc(d[0]), 'Accelerator pedal E'], 75: ['دعسة البترول F', '%', d => pc(d[0]), 'Accelerator pedal F'], 76: ['الثروتل المطلوب', '%', d => pc(d[0]), 'Commanded throttle'],
  77: ['المدة ولمبة المكينة شغالة', 'min', d => w(d), 'Time with MIL on'], 78: ['المدة منذ مسح الأعطال', 'min', d => w(d), 'Time since cleared'], 82: ['نسبة الإيثانول', '%', d => pc(d[0]), 'Ethanol'], 83: ['ضغط بخار الوقود المطلق', 'kPa', d => w(d) / 200, 'Absolute EVAP pressure'], 84: ['ضغط بخار الوقود', 'Pa', d => sg(w(d), 16), 'EVAP pressure'],
  85: ['تصحيح لحظي للحساس الخلفي، صف 1', '%', d => tr(d[0]), 'STFT secondary B1'], 86: ['تصحيح دائم للحساس الخلفي، صف 1', '%', d => tr(d[0]), 'LTFT secondary B1'], 87: ['تصحيح لحظي للحساس الخلفي، صف 2', '%', d => tr(d[0]), 'STFT secondary B2'], 88: ['تصحيح دائم للحساس الخلفي، صف 2', '%', d => tr(d[0]), 'LTFT secondary B2'],
  89: ['ضغط مسطرة الوقود المطلق', 'kPa', d => w(d) * 10, 'Fuel rail absolute pressure'], 90: ['دعسة البترول النسبية', '%', d => pc(d[0]), 'Relative pedal'], 91: ['عمر بطارية الهايبرد', '%', d => pc(d[0]), 'Hybrid battery life'], 92: ['حرارة زيت المحرك', '°C', T, 'Engine oil temperature'], 93: ['توقيت حقن الوقود', '°', d => w(d) / 128 - 210, 'Injection timing'], 94: ['صرف الوقود', 'L/h', d => w(d) / 20, 'Fuel rate'],
  97: ['العزم المطلوب', '%', d => d[0] - 125, 'Demanded torque'], 98: ['العزم الفعلي', '%', d => d[0] - 125, 'Actual torque'], 99: ['العزم المرجعي', 'Nm', d => w(d), 'Reference torque'],
  102: ['تدفق الهواء (حساسين)', d => [d[0] & 1 && ['تدفق الهواء A', w(d, 1) / 32, 'g/s'], d[0] & 2 && ['تدفق الهواء B', w(d, 3) / 32, 'g/s']].filter(Boolean)],
  103: ['حرارة التبريد (حساسين)', d => [d[0] & 1 && ['حرارة التبريد 1', d[1] - 40, '°C'], d[0] & 2 && ['حرارة التبريد 2', d[2] - 40, '°C']].filter(Boolean)],
  111: ['ضغط دخول التيربو', d => [d[0] & 1 && ['ضغط دخول التيربو A', d[1], 'kPa'], d[0] & 2 && ['ضغط دخول التيربو B', d[2], 'kPa']].filter(Boolean)],
  112: ['ضغط التيربو', d => [d[0] & 1 && ['ضغط التيربو المطلوب', w(d, 1) / 32, 'kPa'], d[0] & 2 && ['ضغط التيربو الفعلي', w(d, 3) / 32, 'kPa']].filter(Boolean)],
  120: ['حرارة العادم، صف 1', d => [1, 2, 3, 4].map(i => d[0] >> (i - 1) & 1 && [`حرارة العادم صف 1 رقم ${i}`, w(d, i * 2 - 1) / 10 - 40, '°C']).filter(Boolean)], 121: ['حرارة العادم، صف 2', d => [1, 2, 3, 4].map(i => d[0] >> (i - 1) & 1 && [`حرارة العادم صف 2 رقم ${i}`, w(d, i * 2 - 1) / 10 - 40, '°C']).filter(Boolean)],
  132: ['حرارة المانيفولد', '°C', T, 'Manifold surface temp'], 142: ['عزم الاحتكاك', '%', d => d[0] - 125, 'Friction torque'], 157: ['صرف الوقود', d => [['صرف الوقود (المحرك)', w(d) / 50, 'g/s'], ['صرف الوقود (السيارة)', w(d, 2) / 50, 'g/s']]],
  164: ['نسبة الحركة الفعلية في الجير', ':1', d => w(d, 2) / 1000, 'Transmission actual gear ratio'], 166: ['عداد المسافة', 'km', d => (d[0] * 2 ** 24 + d[1] * 65536 + w(d, 2)) / 10, 'Odometer']
};
const PIDLEN = { 1: 4, 164: 4, 166: 4 };
function pidRead(p, d) {
  const x = PIDS[p]; if (!x || !d || !d.length) return [];
  let r; try { r = typeof x[1] === 'function' ? x[1](d) : [[x[0], x[2](d), x[1], x[3]]]; } catch (e) { return []; }
  return r.filter(y => isFinite(y[1])).map((y, i) => ({ k: p + (i ? '.' + i : ''), ar: y[0], v: Math.round(y[1] * 1000) / 1000, u: y[2], en: y[3] || '' }));
}
/* القسم الذي تنتمي له القراءة: يخدم الفحص بالاختيار */
const SECTIONS = {
  ign: { ar: 'الكويلات والبواجي والتقطيع', en: 'Ignition and misfire', pids: [4, 6, 7, 8, 9, 12, 14, 67], mid: m => m >= 0xA1 && m <= 0xB2, dtc: /^P(03[0-9A-F]{2}|23[0-9A-F]{2})/, sig: /misfire|ignition|spark|knock|retard|coil/i },
  inj: { ar: 'البخاخات والوقود', en: 'Injectors and fuel', pids: [6, 7, 8, 9, 10, 34, 35, 47, 68, 89, 93, 94, 157], mid: m => m >= 0x81 && m <= 0x84, dtc: /^P(00[0-1][0-9]|008[7-9]|01[7-9][0-9]|02[0-9A-F]{2}|06[2]|21[7-9])/, sig: /inject|fuel (rail|pump|pressure|trim)|fuel system|a\/f|lambda/i },
  air: { ar: 'الهواء والثروتل والتيربو', en: 'Air intake, throttle and turbo', pids: [11, 15, 16, 17, 51, 69, 71, 73, 74, 76, 102, 111, 112], mid: m => (m >= 0x31 && m <= 0x38) || (m >= 0x85 && m <= 0x86), dtc: /^P(01[01][0-9]|012[0-4]|02[2-6]|05[01]|10|21[0-3]|22[36])/, sig: /air flow|airflow|intake|throttle|turbo|boost|wastegate|manifold|egr/i },
  o2: { ar: 'حساسات الأكسجين ودبة التلوث', en: 'Oxygen sensors and catalyst', pids: [20, 21, 22, 23, 24, 25, 26, 27, 36, 37, 38, 39, 40, 41, 42, 43, 52, 53, 54, 55, 56, 57, 58, 59, 60, 61, 62, 63, 85, 86], mid: m => m <= 0x28, dtc: /^P(01[3-6]|04[23]|22[0-9]|00[3-6])/, sig: /oxygen|o2|lambda|catalyst|a\/f/i },
  evap: { ar: 'نظام بخار الوقود', en: 'EVAP system', pids: [46, 47, 50, 83, 84], mid: m => m >= 0x39 && m <= 0x3D, dtc: /^P04[4-9]/, sig: /evap|purge|canister|vapor/i },
  cool: { ar: 'التبريد والزيت والحرارة', en: 'Cooling and oil', pids: [5, 15, 31, 70, 92, 103], mid: () => false, dtc: /^P(011[5-9]|012[5-8]|021[7]|048|05[2]|21[8])/, sig: /coolant|radiator|thermostat|fan|oil (temp|pressure|level)|water/i },
  cam: { ar: 'توقيت الصمامات والجنزير', en: 'Valve timing and chain', pids: [12, 14], mid: m => m >= 0x35 && m <= 0x38, dtc: /^P(00[0-2]|03[3-9]|20[8-9])/, sig: /camshaft|vvt|valve timing|crankshaft|chain/i },
  trans: { ar: 'الجير ونسبة الحركة', en: 'Transmission', pids: [12, 13, 164], mid: () => false, dtc: /^P(07|08|09|27|28|17|18)/, sig: /transmission|gear|clutch|torque converter|turbine|shift|lock-?up|input shaft|output/i, ecu: /جير/ },
  batt: { ar: 'السلف والبطارية والدينمو', en: 'Starter, battery and charging', pids: [66, 12], mid: () => false, dtc: /^P(056|061[5-7]|062|A)/, sig: /battery|alternator|generator|starter|voltage|charging system/i },
  abs: { ar: 'الفرامل ومانع الانغلاق', en: 'Brakes and ABS', pids: [13], mid: () => false, dtc: /^C/, sig: /brake|wheel speed|abs|yaw|traction/i, ecu: /فرامل|ثبات/ },
  srs: { ar: 'الإيرباق', en: 'Airbag (SRS)', pids: [], mid: () => false, dtc: /^B0/, sig: /airbag|seat ?belt|buckle|occupant|crash/i, ecu: /إيرباق/ },
  tire: { ar: 'ضغط الإطارات', en: 'Tire pressure', pids: [], mid: () => false, dtc: /^C(07|21)/, sig: /tire|tyre/i, ecu: /إطار|بودي|أبواب/ },
  steer: { ar: 'الدركسون والتعليق', en: 'Steering and suspension', pids: [], mid: () => false, dtc: /^C(04|05|15|17)/, sig: /steering|suspension|ride height|damper/i, ecu: /دركسون|تعليق/ },
  body: { ar: 'الأبواب والإضاءة والكهرباء', en: 'Body, lights and electrics', pids: [66], mid: () => false, dtc: /^(B|U)/, sig: /door|window|light|lamp|beam|mirror|seat|horn|wiper|lock|turn signal/i, ecu: /بودي|أبواب|طبلون|إضاءة|مفتاح/ },
  ac: { ar: 'المكيف', en: 'Air conditioning', pids: [70], mid: () => false, dtc: /^(P05[3]|B1)/, sig: /a\/c|air condition|evaporator|refrigerant|blower|cabin|climate|compressor/i, ecu: /مكيف/ },
  hyb: { ar: 'الهايبرد والكهرباء', en: 'Hybrid and EV', pids: [91], mid: () => false, dtc: /^P(0A|0B|0C|0D|0E|1A|3)/, sig: /hv|hybrid|motor generator|mg[12]|inverter|cell|state of charge|high voltage|traction battery/i, ecu: /هايبرد|بطارية/ }
};
/* فحوصات المصنع الداخلية: وحدات القياس حسب المعيار [المعامل، الإزاحة، الوحدة، سالب] */
const UAS = { 1: [1, 0, ''], 2: [.1, 0, ''], 3: [.01, 0, ''], 4: [.001, 0, ''], 5: [.0000305, 0, ''], 6: [.000305, 0, ''], 7: [.25, 0, 'rpm'], 8: [.01, 0, 'km/h'], 9: [1, 0, 'km/h'], 10: [.122, 0, 'mV'], 11: [.001, 0, 'V'], 12: [.01, 0, 'V'], 13: [.00390625, 0, 'mA'], 14: [.001, 0, 'A'], 15: [.01, 0, 'A'], 16: [1, 0, 'ms'], 17: [100, 0, 'ms'], 18: [1, 0, 's'], 19: [1, 0, 'mΩ'], 20: [1, 0, 'Ω'], 21: [1, 0, 'kΩ'], 22: [.1, -40, '°C'], 23: [.01, 0, 'kPa'], 24: [.0117, 0, 'kPa'], 25: [.079, 0, 'kPa'], 26: [1, 0, 'kPa'], 27: [10, 0, 'kPa'], 28: [.01, 0, '°'], 29: [.5, 0, '°'], 30: [.0000305, 0, 'λ'], 31: [.05, 0, 'A/F'], 32: [.00390625, 0, ''], 33: [1, 0, 'mHz'], 34: [1, 0, 'Hz'], 35: [1, 0, 'kHz'], 36: [1, 0, 'مرة'], 37: [1, 0, 'km'], 38: [.1, 0, 'mV/ms'], 39: [.01, 0, 'g/s'], 40: [1, 0, 'g/s'], 41: [.25, 0, 'Pa/s'], 42: [.001, 0, 'kg/h'], 43: [1, 0, ''], 44: [.01, 0, 'g'], 45: [.01, 0, 'mg'], 47: [.01, 0, '%'], 48: [.001526, 0, '%'], 49: [.001, 0, 'L'], 52: [1, 0, 'min'], 53: [10, 0, 'ms'], 54: [.01, 0, 'g'], 57: [.01, -327.68, '%'],
  129: [1, 0, '', 1], 130: [.1, 0, '', 1], 131: [.01, 0, '', 1], 132: [.001, 0, '', 1], 133: [.0000305, 0, '', 1], 134: [.000305, 0, '', 1], 138: [.122, 0, 'mV', 1], 139: [.001, 0, 'V', 1], 140: [.01, 0, 'V', 1], 141: [.00390625, 0, 'mA', 1], 142: [.001, 0, 'A', 1], 144: [1, 0, 'ms', 1], 150: [.1, 0, '°C', 1], 156: [.01, 0, '°', 1], 157: [.5, 0, '°', 1], 168: [1, 0, 'g/s', 1], 169: [.25, 0, 'Pa/s', 1], 173: [.01, 0, 'mg', 1], 175: [.01, 0, '%', 1], 176: [.003052, 0, '%', 1], 177: [2, 0, 'mV/s', 1], 253: [.001, 0, 'kPa', 1], 254: [.25, 0, 'Pa', 1] };
function midName(m) {
  const b = (x, y) => `${x} ${y}`;
  if (m >= 1 && m <= 0x10) return [`حساس الأكسجين صف ${((m - 1) >> 2) + 1} رقم ${(m - 1) % 4 + 1}`, `O2 sensor B${((m - 1) >> 2) + 1}S${(m - 1) % 4 + 1}`];
  if (m >= 0x21 && m <= 0x24) return [b('دبة التلوث صف', m - 0x20), `Catalyst bank ${m - 0x20}`]; if (m >= 0x31 && m <= 0x34) return [b('تدوير العادم صف', m - 0x30), `EGR bank ${m - 0x30}`]; if (m >= 0x35 && m <= 0x38) return [b('توقيت الصمامات صف', m - 0x34), `VVT bank ${m - 0x34}`];
  if (m === 0x39) return ['تسريب بخار الوقود (الغطاء)', 'EVAP cap off']; if (m === 0x3A) return ['تسريب بخار الوقود 1.0 مم', 'EVAP 0.040"']; if (m === 0x3B) return ['تسريب بخار الوقود 0.5 مم', 'EVAP 0.020"']; if (m === 0x3C) return ['تسريب بخار الوقود الصغير', 'EVAP small leak']; if (m === 0x3D) return ['صمام تنفيس البخار', 'EVAP purge flow'];
  if (m >= 0x41 && m <= 0x50) return [`سخان حساس الأكسجين صف ${((m - 0x41) >> 2) + 1} رقم ${(m - 0x41) % 4 + 1}`, `O2 heater B${((m - 0x41) >> 2) + 1}S${(m - 0x41) % 4 + 1}`]; if (m >= 0x61 && m <= 0x64) return [b('الدبة المسخنة صف', m - 0x60), `Heated catalyst ${m - 0x60}`]; if (m >= 0x71 && m <= 0x74) return [b('ضخ الهواء الثانوي', m - 0x70), `Secondary air ${m - 0x70}`];
  if (m >= 0x81 && m <= 0x84) return [b('نظام الوقود صف', m - 0x80), `Fuel system bank ${m - 0x80}`]; if (m === 0x85 || m === 0x86) return [b('ضغط التيربو صف', m - 0x84), `Boost bank ${m - 0x84}`]; if (m >= 0x90 && m <= 0x99) return ['معالجة العادم', 'NOx / aftertreatment'];
  if (m === 0xA1) return ['التقطيع العام', 'Misfire general']; if (m >= 0xA2 && m <= 0xAD) return [b('تقطيع سلندر', m - 0xA1), `Misfire cylinder ${m - 0xA1}`]; if (m === 0xB2 || m === 0xB3) return ['فلتر العادم', 'Particulate filter'];
  return ['فحص خاص بالشركة ' + m.toString(16).toUpperCase(), 'Manufacturer test ' + m.toString(16).toUpperCase()];
}
/** رد الفحوصات الداخلية على شبكة كان: مجموعات من 9 بايتات */
function parse06(d) {
  const o = []; for (let i = 0; i + 9 <= d.length; i += 9) {
    const x = d.slice(i, i + 9), [m, t, u] = x, s = UAS[u] || [1, 0, ''], c = k => { let v = w(x, k); if (s[3]) v = sg(v, 16); return Math.round((v * s[0] + s[1]) * 1000) / 1000; };
    const v = c(3), lo = c(5), hi = c(7), n = midName(m); const mis = m >= 0xA1 && m <= 0xAD;
    o.push({ m, t, ar: n[0] + (mis ? t === 0x0B ? '، متوسط آخر 10 رحلات' : t === 0x0C ? '، آخر رحلة' : '' : ''), en: n[1], v, lo, hi, u: s[2], ok: v >= lo && v <= hi, run: !(v === 0 && lo === 0 && hi === 0) });
  } return o;
}
/** حالة فحوصات السيارة الذاتية */
function monitors(d) {
  const o = { mil: !!(d[0] & 128), n: d[0] & 127, list: [] }, add = (ar, en, s, i) => s && o.list.push({ ar, en, done: !i });
  add('التقطيع', 'Misfire', d[1] & 1, d[1] & 16); add('نظام الوقود', 'Fuel system', d[1] & 2, d[1] & 32); add('المكونات', 'Components', d[1] & 4, d[1] & 64);
  const g = d[1] & 8 ? [['الهيدروكربون', 'NMHC catalyst'], ['أكاسيد النيتروجين', 'NOx'], 0, ['ضغط التيربو', 'Boost'], 0, ['حساس العادم', 'Exhaust sensor'], ['فلتر الديزل', 'DPF'], ['تدوير العادم', 'EGR/VVT']] : [['دبة التلوث', 'Catalyst'], ['الدبة المسخنة', 'Heated catalyst'], ['بخار الوقود', 'EVAP'], ['الهواء الثانوي', 'Secondary air'], ['فلتر العادم', 'GPF'], ['حساس الأكسجين', 'O2 sensor'], ['سخان الحساس', 'O2 heater'], ['تدوير العادم وتوقيت الصمامات', 'EGR/VVT']];
  g.forEach((x, i) => x && add(x[0], x[1], d[2] >> i & 1, d[3] >> i & 1)); return o;
}
if (typeof module !== 'undefined') module.exports = { PIDS, pidRead, SECTIONS, UAS, parse06, monitors, midName, w, sg };
