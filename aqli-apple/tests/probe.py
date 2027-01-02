import urllib.request,urllib.parse,re
UA="Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1"
for q in ["سعر الذهب اليوم في الإمارات","ريال مدريد آخر مباراة"]:
  e=urllib.parse.quote(q)
  for n,u in {"bingrss":"https://www.bing.com/search?format=rss&q="+e,"bingnews":"https://www.bing.com/news/search?format=rss&q="+e,"binghtml":"https://www.bing.com/search?q="+e,"gnews":"https://news.google.com/rss/search?hl=ar&gl=AE&ceid=AE:ar&q="+e,"ddglite":"https://lite.duckduckgo.com/lite/?q="+e,"mojeek":"https://www.mojeek.com/search?q="+e,"brave":"https://search.brave.com/search?q="+e,"yahoo":"https://search.yahoo.com/search?p="+e}.items():
    try:
      r=urllib.request.urlopen(urllib.request.Request(u,headers={"User-Agent":UA,"Accept-Language":"ar,en;q=0.7"}),timeout=15);b=r.read().decode("utf8","ignore")
      print("##",n,r.status,len(b),"items",b.count("<item>"),"algo",b.count("b_algo"),"|",re.sub(r"\s+"," ",re.sub(r"(?s)<(script|style).*?</\1>","",b))[:(900 if n in("bingrss","gnews","bingnews") else 200)])
      if n=="binghtml":
        i=b.find("b_algo");print("   >>",b[i-20:i+900].replace("\n"," "))
      if n=="gnews": print("   >>",re.findall(r"(?s)<item>.*?</item>",b)[:1])
    except Exception as x: print("##",n,x)
