#!/usr/bin/env python3
"""يولّد Resources/layouts.json — ترتيب الحروف لكل لغة وحروف الضغطة الطويلة."""
import json,os
Q=["qwertyuiop","asdfghjkl","zxcvbnm"]
def alts(s): return {p[0]:p[2:].split() if ' ' in p[2:] else list(p[2:]) for p in s.split('|') if p}
latin="a=àáâäãåā|c=çć|e=éèêëēę|i=íìîïī|n=ñń|o=óòôöõøō|s=ßśš|u=úùûüū|y=ýÿ|z=žźż|l=ł"
L=[
 dict(id="ar",name="العربية",short="ع",space="العربية",rtl=True,rows=["ضصثقفغعهخحج","شسيبلاتنمكط","ذءؤرىةوزظد"],
      alts=alts("ا=أإآٱ|ي=ئى|و=ؤ|ه=ةۀ|ل=لا لأ لإ لآ|ك=گ|ج=چ|ب=پ|ف=ڤ|ء=ئأإؤ|ى=ئي|ز=ژ|ت=ةـ|ة=ه|د=ذ|س=ش|ص=ض|ط=ظ")),
 dict(id="en",name="English",short="EN",space="English",rows=Q,alts=alts(latin)),
 dict(id="fr",name="Français",short="FR",space="Français",rows=["azertyuiop","qsdfghjklm","wxcvbn'"],alts=alts("a=àâæáä|e=éèêë|i=îïí|o=ôœóö|u=ùûüú|c=ç|y=ÿ|n=ñ")),
 dict(id="es",name="Español",short="ES",space="Español",rows=["qwertyuiop","asdfghjklñ","zxcvbnm"],alts=alts("a=áàäâ|e=éèëê|i=íìïî|o=óòöô|u=úüùû|n=ñ|c=ç")),
 dict(id="de",name="Deutsch",short="DE",space="Deutsch",rows=["qwertzuiopü","asdfghjklöä","yxcvbnm"],alts=alts("a=äàáâ|e=éèêë|o=öóòô|u=üúùû|s=ß|i=íìîï|c=ç")),
 dict(id="it",name="Italiano",short="IT",space="Italiano",rows=Q,alts=alts("a=àáâ|e=èéê|i=ìíî|o=òóô|u=ùúû")),
 dict(id="pt",name="Português",short="PT",space="Português",rows=Q,alts=alts("a=ãáàâä|e=éêè|i=íì|o=õóôò|u=úü|c=ç|n=ñ")),
 dict(id="tr",name="Türkçe",short="TR",space="Türkçe",rows=["qwertyuıopğü","asdfghjklşi","zxcvbnmöç"],alts=alts("a=â|i=ıî|ı=iî|u=üû|o=ö|s=ş|c=ç|g=ğ")),
 dict(id="ru",name="Русский",short="RU",space="Русский",rows=["йцукенгшщзх","фывапролджэ","ячсмитьбю"],alts=alts("е=ё|ь=ъ|и=й")),
 dict(id="fa",name="فارسی",short="فا",space="فارسی",rtl=True,rows=["ضصثقفغعهخحج","شسیبلاتنمکگ","ظطزرذدپوچ"],alts=alts("ا=آأإء|ی=ئي|و=ؤ|ه=هٔة|ک=ك|ز=ژ")),
 dict(id="ur",name="اردو",short="ار",space="اردو",rtl=True,rows=["قوعرتےءیہپ","اسدفگھجکل","زشچطبنم"],
      shift=["ْؤٰڑٹۓئيۃُ","آصڈِغحضخَ","ذژثظّںٔ"],alts=alts("ا=آأ|ی=ئ|و=ؤ|ر=ڑ|ت=ٹ|د=ڈ|س=ص|ہ=ۃھ|ز=ذژ|ن=ں|ج=ض|ک=خ|ش=ژ|ط=ظ|چ=ث|ے=ۓ|گ=غ|ھ=ح")),
 dict(id="hi",name="हिन्दी",short="हि",space="हिन्दी",rows=["ौैाीूबहगदजड","ोे्िुपरकतचट","ॆंमनवलसय़"],
      shift=["औऐआईऊभङघधझढ","ओएअइउफऱखथछठ","ँणऩऴळशषञृ"],alts=alts("ा=आ|ी=ई|ू=ऊ|ो=ओ|े=ए|ि=इ|ु=उ|ब=भ|ग=घ|द=ध|ज=झ|ड=ढड़|प=फ|क=ख|त=थ|च=छ|ट=ठ|न=ण|स=श ष|ं=ँः|र=ऋ ृ|ै=ऐ|ौ=औ|्=अ")),
 dict(id="id",name="Indonesia",short="ID",space="Indonesia",rows=Q,alts=alts("e=é")),
 dict(id="fil",name="Filipino",short="FIL",space="Filipino",rows=Q,alts=alts("n=ñ|a=á|i=í|o=ó")),
]
for l in L: l.setdefault("rtl",False)
json.dump(L,open(os.path.dirname(os.path.abspath(__file__))+"/../Resources/layouts.json","w"),ensure_ascii=False,indent=0)
print(len(L),[ [len(r) for r in l["rows"]] for l in L])
