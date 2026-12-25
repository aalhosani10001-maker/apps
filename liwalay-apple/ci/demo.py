# بيانات تجريبية وهمية للفحص
import json,datetime as dt
T=dt.date.today(); d=lambda n:(T+dt.timedelta(n)).isoformat()
def debt(i,dir,p,t,a,sched,pays=(),note='',kind='debt',type='inst',phone=''):
    return dict(id=i,dir=dir,kind=kind,person=p,phone=phone,title=t,note=note,amount=a,date=d(-40),plan=dict(type=type,first=sched[0][0] if sched else d(0),every='m'),sched=[dict(due=x,amount=y) for x,y in sched],pays=[dict(id='p%s%d'%(i,k),date=x,amount=y,note='') for k,(x,y) in enumerate(pays)],ended=False)
names=['أم خالد','سالم','أنا','نورة','حمد','بو راشد','مريم','سعيد','عائشة','ناصر']
turns=[dict(id='t%d'%i,name=n,phone='',me=i==2) for i,n in enumerate(names)]
def circ(i,n,role,pays,got,st): return dict(id=i,name=n,share=100000,start=st,every='m',role=role,exempt=False,note='التسليم أول كل شهر تحويل بنكي',turns=turns,pays=pays,got=got)
p1={f'{r}:t{k}':d(-60) for r in range(2) for k in range(10)}; p1.update({f'2:t{k}':d(-1) for k in (0,1,2,4)})
SEED=dict(v=1,settings=dict(lang='ar',theme='light'),debts=[
 debt('a','in','محمد سالم','سلفة سفر',150000,[(d(-5),50000),(d(25),50000),(d(55),50000)],note='تحويل على حساب البنك، واتفقنا كل راتب.\nالشاهد خالد.',phone='0501234567'),
 debt('b','out','بنك الإمارات','قسط سيارة',4800000,[(d(-34+30*k),200000) for k in range(24)],[(d(-34),200000)]),
 debt('c','out','محمد سالم','عشاء',35000,[(d(3),35000)],type='once'),
 debt('e','out','إيجار المكتب','',250000,[(d(6),250000)],kind='due',type='repeat',note='يشمل الكهرباء والماء'),
 debt('f','in','خالد','',90000,[],type='open'),
 debt('g','in','شركة الأفق','تصوير فعالية',620050,[(d(12),620050)],kind='due',type='once')],
 circles=[circ('j','جمعية العائلة','manager',p1,{'0':d(-60),'1':d(-30)},d(-62)),circ('k','جمعية الدوام','member',{},{},d(4))])
def via(v,f,t,a,note='',ip=(),op=()):
    r=[]
    for dr,p,ps in (('out',f,op),('in',t,ip)):
        x=debt(v+dr,dr,p,'',a,[(d(20),a//2),(d(50),a-a//2)],ps,note); x['via']=v; x['adds']=[dict(id=v+'a',date=d(-40),amount=a,note='')]; r.append(x)
    return r
VIAS=via('v1','أخوي أحمد','خالد',500000,'أخذتها له لتصليح السيارة',[(d(-3),100000)])+via('v2','سالم','بو راشد',200000,'',[],[(d(-2),50000)])
if __name__=='__main__': SEED['debts']+=VIAS; print(json.dumps(SEED))
