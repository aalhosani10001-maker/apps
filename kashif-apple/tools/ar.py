"""مترجم أسماء القراءات والأعطال من الإنجليزي إلى العربي بقاموس مصطلحات. يرجع None إذا بقيت كلمة غير معروفة."""
import re
N = {}  # اسم: بدون أل، يعرّف إذا كان آخر الأسماء
F = {}  # عبارة ثابتة لا تتغير
A = {}  # صفة/لاحقة تأتي بعد الأسماء
def add(d, s):
    for l in s.strip().splitlines():
        if '=' in l:
            k, v = l.split('=', 1)
            for q in k.split('|'): d[q.strip()] = v.strip()
add(N, '''
engine=محرك
fuel=وقود
air=هواء
oil=زيت
battery=بطارية
voltage|volts=جهد
current|amperage=تيار
temperature|temp|temps=حرارة
pressure=ضغط
sensor=حساس
sensors=حساسات
sensor/switch=حساس
fuel shutoff valve=صمام قطع الوقود
response=استجابة
processor=معالج
slippage=انزلاق
plug sense=إشارة البوجي
metering=معايرة
fuel metering control=تحكم كمية الوقود
contribution/balance=توازن
pulses=نبضات
assist=مساعد
composition=تركيب
injection pump=مضخة الحقن
imbalance=عدم توازن
speed sensor=حساس السرعة
park position sensor=حساس وضع الوقوف
sense=إشارة قراءة
low voltage battery=بطارية 12 فولت
pulleys=بكرات
speed|velocity=سرعة
torque=عزم
position=وضع
valve=صمام
pump=مضخة
fan=مروحة
heater|heating=سخان
motor=موتور
level=مستوى
load=حمل
angle=زاوية
switch|sw=مفتاح
relay=ريليه
circuit=دائرة
control=تحكم
controller|module|computer|ecu=كمبيوتر
injector=بخاخ
injectors=بخاخات
injection=حقن
ignition=إشعال
timing=توقيت
throttle=ثروتل
exhaust=عادم
intake|inlet=دخول
outlet=خروج
manifold=مانيفولد
turbo|turbocharger|boost|turbocharger/supercharger=تيربو
supercharger|charger=شاحن
catalyst|catalytic converter=دبة التلوث
camshaft|cam=كامة
crankshaft|crank=كرنك
transmission|gearbox=جير
gear=غيار
clutch=كلتش
brake|brakes=فرامل
wheel=عجلة
wheels=عجلات
tire|tyre|tires=إطار
steering=دركسون
door=باب
window=زجاج
seat=كرسي
vehicle|car=سيارة
trip=رحلة
distance|mileage=مسافة
time|duration=مدة
count|counter|counts=عداد
number=رقم
signal=إشارة
power=قدرة
energy=طاقة
capacity=سعة
resistance=مقاومة
frequency=تردد
ratio=نسبة
percentage|percent=نسبة
flow=تدفق
mass=كتلة
volume=حجم
quantity|amount=كمية
rate=معدل
mode=وضعية
state|status|condition=حالة
value|reading=قيمة
flag=علامة
request|requests=طلب
command=أمر
gas=غاز
gasoline|petrol=بنزين
diesel=ديزل
filter=فلتر
soot=سناج
ash=رماد
urea|def|reductant=يوريا
regeneration|regen=تنظيف الفلتر
compressor=كمبروسر
refrigerant=فريون
evaporator=ثلاجة المكيف
condenser=كندنسر
radiator=راديتر
water=ماء
cabin|interior|passenger compartment=مقصورة
generator|alternator=دينمو
starter=سلف
actuator=محرك تشغيل
solenoid=صمام كهربائي
turbine=توربين
damper|flap=بوابة
axle=محور
differential=دفرنس
suspension=تعليق
cylinder=سلندر
piston=بستم
block=بلوك
module voltage=جهد الكمبيوتر
inverter=إنفرتر
converter=محوّل
cell=خلية
cells=خلايا
pack=حزمة
terminal=طرف
line=خط
rail=مسطرة
tank=خزان
cap=غطاء
port=منفذ
channel=قناة
group=مجموعة
phase=طور
slip=انزلاق
shift=نقل غيار
lock=قفل
key=مفتاح التشغيل
light|lamp|lights=ليت
mirror=مرآة
horn=هرن
wiper=مساحة
radar=رادار
camera=كاميرا
airbag=إيرباق
seatbelt|seat belt|belt=حزام
buckle=مشبك الحزام
sunroof=فتحة السقف
hood=كبوت
trunk|tailgate=شنطة
coil=كويل
plug=بوجي
knock=طرق
retard=تأخير
advance=تقديم
lift=رفع
stroke=مشوار
height=ارتفاع
force=قوة
acceleration=تسارع
range=مدى
limit=حد
threshold=حد
target|setpoint|set point=هدف
error=خطأ
deviation|difference|offset=فرق
correction|compensation=تصحيح
adaptation|learning|learn=تعلّم
adjustment=ضبط
calibration=معايرة
efficiency=كفاءة
balance=توازن
leak|leakage=تسريب
consumption|usage=استهلاك
economy=توفير
odometer=عداد المسافة
charge=شحن
charging=شحن
discharge=تفريغ
heat=حرارة
health=صحة
life=عمر
age=عمر
service=صيانة
interval=فترة
monitor|monitoring=مراقبة
test=فحص
cycle=دورة
cycles=دورات
event|events=أحداث
idle=سلانسيه
ambient=جو
altitude=ارتفاع عن البحر
humidity=رطوبة
vacuum=فاكيوم
booster=سيرفو
thermostat=ثرموستات
crankcase=كرنك كيس
purge=تنفيس بخار
vent=تهوية
vapor=بخار
pedal=دعسة
selector|shifter|lever=عصا الجير
button=زر
pulse=نبضة
width=عرض
duty=تشغيل
duty cycle|duty ratio=نسبة التشغيل
fluid=زيت
input=دخل
output=خرج
shaft=عمود
chain=جنزير
performance=أداء
operation=عمل
stage=مرحلة
memory=ذاكرة
communication=اتصال
network=شبكة
bus=ناقل
sound|noise=صوت
display=شاشة
meter=عداد
indicator=مؤشر
warning=تحذير
hours=ساعات
minutes=دقائق
days=أيام
week=أسبوع
month=شهر
year=سنة
date=تاريخ
probe=حساس
nozzle=رشاش
washer=رشاش الماء
parking=وقوف
traction=دفع
stability=ثبات
yaw=دوران
yaw rate=معدل الدوران
body=بودي
side=جهة
center|middle=وسط
point=نقطة
bypass=ممر جانبي
wastegate=صمام التيربو
runner=مجرى
start=تشغيل
stop=إيقاف
end=نهاية
trim=تصحيح الوقود
mixture=خليط
combustion=احتراق
pre-ignition=احتراق مبكر
cooler=مبرّد
cooling=تبريد
coupling=وصلة الدفع
source=مصدر
type=نوع
index=مؤشر
factor=معامل
density=كثافة
concentration=تركيز
sum=مجموع
glow=توهج
history=سجل
regulator|regulation=منظم
contactor|disconnector|coupler=كونتاكتور
storage=تخزين
isolation|insulation=عزل
pulley=بكرة
revolutions|revolution=لفات
feedback=إشارة راجعة
detection=كشف
code=رمز
information=معلومات
rotor=روتور
rotation=دوران
electronics=إلكترونيات
quality=جودة
deceleration=تباطؤ
opening=فتح
blower=مروحة المكيف
gate=بوابة
content=محتوى
setting=إعداد
headlight|headlights=ليت أمامي
pattern=نمط
proximity=قرب
steer=دركسون
cut=قطع
protection=حماية
limiter|limitation=تحديد
function=وظيفة
section=قسم
sequence=تسلسل
maintenance=صيانة
replacement=تبديل
diagnosis|diagnostic=تشخيص
deterioration=تراجع
loss=فقد
bank=صف
restart=إعادة تشغيل
starting=تشغيل
burning=احتراق
switching=تبديل
distribution=توزيع
management=إدارة
gauge=عداد
resolution=دقة
id=معرّف
management system=نظام الإدارة
system=نظام
''')
add(F, '''
engine coolant|coolant=سائل التبريد
engine coolant temperature|coolant temperature|ect=حرارة سائل التبريد
engine oil temperature=حرارة زيت المحرك
transmission fluid temperature|atf temperature|automatic transmission fluid temperature|transmission temperature|transmission oil temperature=حرارة زيت الجير
transmission fluid|automatic transmission fluid|transmission oil|atf=زيت الجير
engine speed|engine rpm|rpm=لفات المحرك
engine load|calculated load|calculated engine load=حمل المحرك
mass air flow|mass airflow|maf|mass or volume air flow|mass air flow sensor=تدفق الهواء
airflow|air flow=تدفق الهواء
manifold absolute pressure|map|intake manifold absolute pressure|intake manifold pressure=ضغط المانيفولد
intake air temperature|iat=حرارة هواء الدخول
ambient air temperature|ambient temperature|outside temperature|outside air temperature|outdoor temperature=حرارة الجو
barometric pressure|atmospheric pressure=الضغط الجوي
air conditioning|air conditioner|a/c|ac|climate control|hvac=المكيف
spark plug|spark plugs=البوجي
glow plug|glow plugs=بوجي التسخين
ignition coil=كويل الإشعال
ignition timing|spark advance|spark timing=توقيت الإشعال
fuel rail|fuel rail/system=مسطرة الوقود
fuel tank=خزان الوقود
fuel pump=مضخة البنزين
fuel level|fuel remaining|fuel tank level|fuel level input=مستوى الوقود
fuel trim=تصحيح الوقود
fuel injector=البخاخ
fuel injection=حقن الوقود
short term fuel trim|short fuel trim=تصحيح الوقود اللحظي
long term fuel trim|long fuel trim=تصحيح الوقود الدائم
short term=قصير المدى
long term=طويل المدى
accelerator pedal|accelerator|throttle pedal|throttle/pedal=دعسة البترول
oxygen sensor|o2 sensor|oxygen sensors|ho2s|o2s|heated oxygen sensor|lambda probe=حساس الأكسجين
o2|oxygen=الأكسجين
air-fuel ratio sensor|a/f sensor=حساس خليط الهواء والوقود
air-fuel ratio|air/fuel ratio|a/f ratio|air fuel ratio|a/f|air-fuel|air/fuel|afr=خليط الهواء والوقود
lambda|equivalence ratio=نسبة الخليط (لامدا)
exhaust gas=غاز العادم
exhaust gas recirculation|egr=تدوير العادم
exhaust gas temperature|egt|exhaust temperature=حرارة العادم
gas recirculation=تدوير العادم
evaporative emission|evaporative emissions|evaporative emission system|evaporative emission control system|evap|evaporative emission control|evaporative emission (evap)|evaporative=نظام بخار الوقود
purge valve|evap purge valve|canister purge valve|purge control valve=صمام تنفيس بخار الوقود
diesel particulate filter|particulate filter|dpf|diesel particle filter|particle filter=فلتر الديزل
gasoline particulate filter|gpf=فلتر عادم البنزين
selective catalytic reduction|scr=نظام اليوريا
nox=أكاسيد النيتروجين
torque converter=التورك
torque converter clutch|lock-up clutch|lockup clutch|tcc|torque converter lockup|torque converter lock-up|lock-up|lockup=قفل التورك
all-wheel drive|four-wheel drive|awd|4wd=الدفع الرباعي
transfer case=الدبل
parking brake|park brake|electric parking brake=فرامل الوقوف
brake fluid=زيت الفرامل
brake pedal=دعسة الفرامل
master cylinder=ماستر الفرامل
steering wheel|steering wheel angle|steering angle=زاوية الدركسون
power steering|electric power steering|eps=مساعد الدركسون
wheel speed=سرعة العجلة
wheel speed sensor=حساس سرعة العجلة
vehicle speed|vss=سرعة السيارة
tire pressure|tyre pressure=ضغط الإطار
tire temperature|tyre temperature=حرارة الإطار
start/stop|stop/start|auto stop=نظام الإطفاء التلقائي
cruise control|cruise|adaptive cruise control=مثبت السرعة
variable valve timing|vvt|camshaft adjustment|valve timing=توقيت الصمامات المتغير
camshaft profile=وضع الكامة
high voltage battery|hv battery|traction battery|hybrid battery|high-voltage battery=بطارية الهايبرد
hv|high voltage|high-voltage=الجهد العالي
hybrid=الهايبرد
12v battery|auxiliary battery|starter battery|12v=بطارية 12 فولت
48v battery|48v=بطارية 48 فولت
state of charge|soc=نسبة الشحن
state of health|soh=صحة البطارية
on-board charger|onboard charger|obc=شاحن السيارة الداخلي
dc-dc converter|dc/dc converter|dc-dc|dc/dc|dc to dc converter=محوّل الجهد
electric motor|drive motor|traction motor|electric machine|motor generator=موتور الدفع
motor generator 1|mg1=موتور الهايبرد 1
motor generator 2|mg2=موتور الهايبرد 2
control module|control unit|electronic control unit=الكمبيوتر
engine control module|ecm|ecm/pcm|pcm|pcm/ecm/tcm|powertrain control module=كمبيوتر المحرك
transmission control module|tcm=كمبيوتر الجير
transmission control system=نظام تحكم الجير
check engine|malfunction indicator lamp|mil=لمبة المكينة
instrument cluster|dash|dashboard|combination meter=الطبلون
turbocharger wastegate|wastegate valve=صمام التيربو
charge air|charge air cooler|intercooler=مبرّد هواء التيربو
boost pressure|charge pressure|turbo pressure|boost air pressure=ضغط التيربو
idle air control|idle speed control|idle control system=تحكم السلانسيه
idle speed=لفات السلانسيه
crankcase ventilation=تهوية الكرنك كيس
secondary air injection|secondary air=ضخ الهواء الثانوي
intake manifold runner=بوابات المانيفولد
intake manifold tuning=ضبط المانيفولد
knock sensor=حساس الطرق
knock retard|knock control=تأخير الإشعال بسبب الطرق
misfire|misfires|misfires detected|misfire detected=التقطيع
random/multiple cylinder|random multiple cylinder=أكثر من سلندر
shift solenoid=صمام نقل الجير
pressure control solenoid=صمام ضغط الجير
friction element=كلتش داخلي بالجير
multi-function=متعدد الوظائف
input/turbine speed=سرعة دخل الجير
input speed|input shaft speed|transmission input shaft speed=سرعة دخل الجير
output speed|output shaft speed|transmission output shaft speed=سرعة خرج الجير
turbine speed=سرعة التوربين
primary/secondary=الابتدائي والثانوي
glow plug/heater=بوجي التسخين
road surface=الطريق
mass=كتلة
per stroke|per cylinder=لكل شوط
at idle|idling=في السلانسيه
since engine start|since start=من بداية التشغيل
run time|running time|operating time|engine run time|engine running time|time since engine start=مدة التشغيل
time=الوقت
cold start=التشغيل البارد
left turn signal=الإشارة اليسار
right turn signal=الإشارة اليمين
low beam|low beams=النور الواطي
high beam|high beams=النور العالي
fog lamp|fog light|fog lights=ليت الضباب
brake light|brake lights|stop lamp|stop light=ليت الفرامل
hazard=إشارة الخطر
range remaining|distance to empty|estimated range=المسافة المتبقية
fuel consumption=استهلاك الوقود
fuel rate|engine fuel rate=معدل صرف الوقود
fuel pressure=ضغط الوقود
oil pressure|engine oil pressure=ضغط الزيت
oil level|engine oil level=مستوى الزيت
vin=رقم الهيكل
serial number=الرقم التسلسلي
part number=رقم القطعة
aftertreatment=معالجة العادم
fuel composition=نوعية الوقود
deactivation/intake valve=إيقاف السلندر وصمام الدخول
intermediate shaft=العمود الوسطي بالجير
charge air temperature/intake air temperature=حرارة هواء التيربو مع هواء الدخول
crankshaft position=وضع الكرنك
camshaft position=وضع الكامة
drive motor/generator=موتور الدفع
engine positions system=نظام مواضع المحرك
scr nox pre-catalyst=دبة أكاسيد النيتروجين
fuel volume regulator=منظم كمية الوقود
timing reference=مرجع التوقيت
positive crankcase ventilation=تهوية الكرنك كيس
unit=الوحدة
g-force=قوة التسارع
seat heater|heated seat=تدفئة الكرسي
steering wheel heater|heated steering wheel=تدفئة الدركسون
air suspension=التعليق الهوائي
ride height=ارتفاع السيارة
satellites=الأقمار الصناعية
ac charging=الشحن العادي
dc charging|fast charging=الشحن السريع
a/c compressor=كمبروسر المكيف
immobilizer=نظام الحماية من السرقة
system voltage=جهد النظام
charging system=نظام الشحن
cooling system=نظام التبريد
fuel system=نظام الوقود
supply voltage|sensor reference voltage|reference voltage=جهد التغذية
battery management system|bms=كمبيوتر البطارية
''')
add(A, '''
front=الأمامي
rear=الخلفي
left=اليسار
right=اليمين
front left=الأمامي اليسار
front right=الأمامي اليمين
rear left=الخلفي اليسار
rear right=الخلفي اليمين
driver|driver side|driver's=جهة السائق
passenger|passenger side=جهة الراكب
actual|measured|current value=الفعلي
commanded|desired|requested|specified|demanded|commanded value=المطلوب
estimated|calculated|modeled|modelled=المحسوب
average|mean|avg=المتوسط
maximum|max|highest|peak=الأعلى
minimum|min|lowest=الأدنى
total|accumulated|cumulative|lifetime=الإجمالي
absolute=المطلق
relative=النسبي
internal=الداخلي
external=الخارجي
upper=العلوي
lower=السفلي
high|high side=العالي
low|low side=المنخفض
primary=الابتدائي
secondary=الثانوي
main=الرئيسي
auxiliary|aux=المساعد
electric|electrical|electronic=الكهربائي
mechanical=الميكانيكي
raw|raw count|raw value=خام
filtered=المصفّى
variable=المتغير
direct=المباشر
upstream|before|pre-=قبل
downstream|after|post=بعد
first|1st=الأول
second|2nd=الثاني
third|3rd=الثالث
last=الأخير
normalized=المعدّل
remaining=المتبقي
active|engaged|activated|enabled=شغال
inactive|disabled=مطفأ
open=مفتوح
closed=مغلق
on=شغال
off=مطفأ
reference=المرجعي
individual=المنفصل
automatic|auto=التلقائي
manual=اليدوي
adaptive=التكيفي
available=المتاح
learned=المتعلَّم
inner=الداخلي
outer=الخارجي
in|inbound=الداخل
out=الخارج
heated=المسخّن
diesel=ديزل
unknown=غير معروف
incomplete|incmpl=غير مكتمل
complete=مكتمل
alternate|variant|variation|variants=(صيغة ثانية)
regenerative=المسترجع
dynamic=الديناميكي
linear=الخطي
angular=الزاوي
lateral=الجانبي
hydraulic=الهيدروليكي
thermal=الحراري
nominal=الاسمي
reverse=للخلف
forward=للأمام
neutral=نيوترال
normal=الطبيعي
initial=المبدئي
invalid=غير صالح
detected=مكتشف
adapted=المتعلَّم
locked=مقفول
emergency=الطارئ
final=النهائي
full=الكامل
negative=السالب
positive=الموجب
corrected=المصحّح
basic=الأساسي
selected=المختار
all=الكل
driving=أثناء السير
ajar=غير مسكّر
dual-clutch=مزدوج الكلتش
wide-range=واسع المدى
idle state=في السلانسيه
''')
# لواحق حالة العطل، تُستخرج أولاً (الأطول قبل الأقصر)
COND = [
 ('too many pulses','نبضات أكثر من اللازم'),('too few pulses','نبضات أقل من اللازم'),('performance high','أداء غير طبيعي'),('incorrect ratio','النسبة غير صحيحة'),('exceeded learning limit','تجاوز حد التعلّم'),('over temperature','حرارة زايدة'),('slow response rich to lean','استجابة بطيئة'),('slow response lean to rich','استجابة بطيئة'),('delayed response rich to lean','استجابة متأخرة'),('delayed response lean to rich','استجابة متأخرة'),('leaking','يسرّب'),('restricted','مسدود جزئياً'),('contribution/balance fault','مساهمته أقل من باقي السلندرات'),('imbalance error','عدم توازن'),('processor performance','المعالج الداخلي لا يعمل طبيعي'),('processor','المعالج الداخلي لا يعمل طبيعي'),('flow excessive detected','التدفق زايد'),('flow insufficient detected','التدفق غير كافٍ'),('circuit shorted to heater circuit','قصر مع دائرة السخان'),('time too short','المدة أقصر من الطبيعي'),('time too long','المدة أطول من الطبيعي'),('fault','عطل'),
 ('circuit range/performance','القراءة خارج المدى الطبيعي'),('range/performance problem','القراءة خارج المدى الطبيعي'),('range/performance','القراءة خارج المدى الطبيعي'),
 ('circuit low input','الإشارة منخفضة'),('circuit high input','الإشارة عالية'),('low input','الإشارة منخفضة'),('high input','الإشارة عالية'),
 ('circuit intermittent/erratic','الإشارة متقطعة'),('circuit intermittent','الإشارة متقطعة'),('intermittent/erratic','الإشارة متقطعة'),('intermittent','متقطع'),('circuit low/open','الدائرة مقطوعة أو إشارتها منخفضة'),
 ('circuit/open','الدائرة مقطوعة'),('circuit open','الدائرة مقطوعة'),('circuit shorted','قصر في الدائرة'),('circuit low voltage','الجهد منخفض'),('circuit high voltage','الجهد عالي'),('low voltage','الجهد منخفض'),('high voltage','الجهد عالي'),
 ('circuit low','الإشارة منخفضة'),('circuit high','الإشارة عالية'),('circuit malfunction','عطل في الدائرة'),('circuit electrical','عطل كهربائي'),('circuit slow response','استجابة بطيئة'),('slow response','استجابة بطيئة'),('delayed response','استجابة متأخرة'),
 ('circuit no activity detected','لا توجد إشارة'),('no activity detected','لا توجد إشارة'),('circuit no signal','لا توجد إشارة'),('no signal','لا توجد إشارة'),('circuit performance','أداء غير طبيعي'),
 ('performance/stuck off','أداء غير طبيعي أو معلّق على الإطفاء'),('performance or stuck off','أداء غير طبيعي أو معلّق على الإطفاء'),('stuck on','معلّق على التشغيل'),('stuck off','معلّق على الإطفاء'),('stuck open','معلّق مفتوح'),('stuck closed','معلّق مغلق'),('stuck lean','ثابت على خليط فقير'),('stuck rich','ثابت على خليط غني'),
 ('system too lean','الخليط فقير (هواء زايد أو بترول ناقص)'),('system too rich','الخليط غني (بترول زايد)'),('too lean','الخليط فقير'),('too rich','الخليط غني'),('at max limit','وصل الحد الأقصى'),('at min limit','وصل الحد الأدنى'),
 ('timing over-advanced or system performance','توقيت متقدم زيادة'),('timing over-retarded','توقيت متأخر زيادة'),('over-advanced or system performance','توقيت متقدم زيادة'),('over-retarded','توقيت متأخر زيادة'),('over-advanced','متقدم زيادة'),
 ('efficiency below threshold','الكفاءة أقل من الحد'),('below threshold','أقل من الحد'),('insufficient flow detected','التدفق غير كافٍ'),('insufficient flow','التدفق غير كافٍ'),('excessive flow detected','التدفق زايد'),('incorrect flow detected','تدفق غير صحيح'),('incorrect purge flow','تدفق غير صحيح'),
 ('small leak detected','تسريب صغير'),('small leak','تسريب صغير'),('large leak detected','تسريب كبير'),('gross leak detected','تسريب كبير'),('very small leak','تسريب صغير جداً'),('leak detected','يوجد تسريب'),
 ('correlation','عدم تطابق القراءتين'),('system performance','أداء غير طبيعي'),('performance','أداء غير طبيعي'),('malfunction','عطل'),('condition',''),('too low','أقل من اللازم'),('too high','أعلى من اللازم'),('circuit','عطل في الدائرة'),
]
MANY = sorted([(k, 'N', v) for k, v in N.items()] + [(k, 'F', v) for k, v in F.items()] + [(k, 'A', v) for k, v in A.items()], key=lambda x: -len(x[0].split()))
IDX = {}
for k, t, v in MANY: IDX.setdefault(k.split()[0], []).append((k.split(), t, v))
PREP = {'of': None, 'for': 'لـ', 'at': 'عند', 'in': 'في', 'from': 'من', 'to': 'إلى', 'by': 'حسب', 'with': 'مع', 'and': 'و', 'or': 'أو', 'since': 'منذ', 'per': 'لكل', 'during': 'أثناء', 'after': 'بعد', 'before': 'قبل', 'between': 'بين', '&': 'و'}
AFTER = {'bank': 'الصف', 'cylinder': 'السلندر', 'sensor': 'الحساس', 'cell': 'الخلية', 'module': 'الوحدة', 'group': 'المجموعة', 'block': 'البلوك', 'wheel': 'العجلة', 'gear': 'الغيار', 'tire': 'الإطار', 'stage': 'المرحلة', 'zone': 'المنطقة', 'variant': 'صيغة', 'variation': 'صيغة', 'set': 'مجموعة', 'phase': 'الطور', 'channel': 'القناة', 'slot': 'الخانة', 'point': 'النقطة', 'cyl': 'السلندر', 'battery': 'البطارية', 'unit': 'الوحدة', 'axle': 'المحور', 'probe': 'الحساس'}
aldef = lambda w: w if (' ' in w or w.startswith('ال')) else 'ال' + w

def phrase(tok):
    """يحوّل كلمات عبارة واحدة: الأسماء تنعكس، والصفات بعدها"""
    out, i = [], 0
    while i < len(tok):
        for k, t, v in IDX.get(tok[i], []):
            if tok[i:i + len(k)] == k: out.append((t, v)); i += len(k); break
        else:
            if re.fullmatch(r'#?\d+[a-z]?|[a-l]', tok[i]): out.append(('D', tok[i].strip('#').upper())); i += 1
            else: return None
    nouns = [v for t, v in out if t in 'NF'][::-1]; kinds = [t for t, v in out if t in 'NF'][::-1]
    adj = [v for t, v in out if t == 'A']; dig = [v for t, v in out if t == 'D']
    if not nouns: return ' '.join(adj + dig) or None
    res = [aldef(n) if (j == len(nouns) - 1 and j > 0 and kinds[j] == 'N') else n for j, n in enumerate(nouns)]
    if len(nouns) == 1 and adj and kinds[0] == 'N': res = [aldef(nouns[0])]
    return ' '.join(res + adj + dig)

def tr(s, dtc=False):
    t = s.lower().replace('’', "'").replace('long-term', 'long term').replace('short-term', 'short term').replace('mass-air', 'mass air'); extra, cond = [], ''
    t = re.sub(r'\(([^)]*)\)', r', \1', t)
    t = re.sub(r'\s+-\s+', ', ', t)
    if t in ('state of charge', 'soc'): return 'نسبة الشحن'
    t = t.replace('state of charge', 'soc').replace('state of health', 'soh').replace(' no. ', ' ').replace('number ', '').replace('#', '')
    if dtc:
        def cy(m): extra.append(f'السلندر {m.group(1)}'); return ' '
        t = re.sub(r'\bcylinder (\d+)\b', cy, t)
    else:
        for k in ('module', 'cell', 'cylinder', 'cyl', 'channel', 'block'):
            t = re.sub(r'\b' + k + r' (\d+)\b', lambda m: (extra.append(f"{AFTER[k]} {int(m.group(1))}"), ' ')[1], t)
        t = re.sub(r'\s+', ' ', t).strip(' ,')
    m = re.search(r'\bbank\s*(\d)\b,?\s*\bsensor\s*(\d)\b', t)
    if m: extra.append(f'الصف {m.group(1)}، الحساس {m.group(2)}'); t = t[:m.start()] + ' ' + t[m.end():]
    m = re.search(r'\bbank\s*(\d)\b', t)
    if m: extra.append(f'الصف {m.group(1)}'); t = t[:m.start()] + ' ' + t[m.end():]
    if dtc:
        t = t.replace(',', ' ') if re.search(r'(response|injector) ?,', t) else t
        t = re.sub(r'\s+', ' ', t).strip(' ,-')
        for k, v in COND:
            if re.search(r'(^|[ ,])' + re.escape(k) + r'$', t): cond = v; t = t[:len(t) - len(k)].strip(' ,-'); break
        t = re.sub(r'\b(control )?circuit$', '', t).strip(' ,-')
    parts = []
    for seg in t.split(','):
        seg = seg.strip(' .:-')
        if not seg: continue
        m = re.fullmatch(r'(\w+) #?(\d+[a-z]?|[a-l])', seg)
        if m and m.group(1) in AFTER: parts.append(f'{AFTER[m.group(1)]} {m.group(2).upper()}'); continue
        toks = re.findall(r"[a-z0-9#'][a-z0-9/.'+-]*|&", seg); cur, buf = [], []
        for w in toks:
            w = w.rstrip('.') if w.endswith('.') else w
            if w == 'the' or (w == 'a' and not dtc): continue
            if w in PREP and not (w in ('in', 'after', 'before') and not buf):
                if buf:
                    p = phrase(buf)
                    if p is None: return None
                    cur.append(p); buf = []
                if PREP[w]: cur.append(PREP[w])
            else: buf.append(w)
        if buf:
            p = phrase(buf)
            if p is None: return None
            cur.append(p)
        parts.append(' '.join(cur).replace('لـ ال', 'لل').replace('لـ ', 'لـ').replace(' و ', ' و'))
    if dtc and not parts: parts = ['']
    r = '، '.join(p for p in parts if p)
    if cond: r = f'{r}: {cond}' if r else cond
    if extra: r = f'{r} ({"، ".join(extra)})' if r else '، '.join(extra)
    return r or None
