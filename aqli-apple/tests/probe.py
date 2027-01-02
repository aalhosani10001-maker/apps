# يجرب محركات بحث وذكاءات بلا مفتاح من خادم خارجي
import urllib.request,urllib.parse,json,re,time
UA="Mozilla/5.0 (iPhone; CPU iPhone OS 18_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.5 Mobile/15E148 Safari/604.1"
def go(n,u,body=None,h={},pat=None,show=5):
    t=time.time()
    try:
        r=urllib.request.Request(u,data=json.dumps(body).encode() if body else None,headers={"User-Agent":UA,"Accept-Language":"en,ar;q=0.8",**({"Content-Type":"application/json"} if body else {}),**h})
        x=urllib.request.urlopen(r,timeout=45); d=x.read().decode("utf8","ignore"); c=x.status
    except urllib.error.HTTPError as e: d=e.read().decode("utf8","ignore"); c=e.code
    except Exception as e: print("##",n,"ERR",e); return
    print("##",n,c,len(d),f"{time.time()-t:.1f}s"); 
    print("   ", [re.sub("<[^>]+>","",str(m))[:90] for m in re.findall(pat,d,re.S)[:show]] if pat else d[:350].replace("\n"," "))
q=urllib.parse.quote("free AI video background remover"); qa=urllib.parse.quote("مواقع موسيقى مجانية للمونتاج")
for s,z in (("en",q),("ar",qa)):
    go("brave "+s,"https://search.brave.com/search?q="+z,pat=r'<a href="(https?://[^"]+)"[^>]*class="[^"]*(?:l1|heading)')
    go("mojeek "+s,"https://www.mojeek.com/search?q="+z,pat=r'<a class="title"[^>]*href="([^"]+)"')
    go("ddg lite "+s,"https://lite.duckduckgo.com/lite/?q="+z,pat=r'class=.result-link.[^>]*>(.*?)</a>')
    go("ddg html "+s,"https://html.duckduckgo.com/html/?q="+z,pat=r'class="result__a"[^>]*>(.*?)</a>')
    go("yahoo "+s,"https://search.yahoo.com/search?p="+z,pat=r'<h3[^>]*>(.*?)</h3>')
    go("startpage "+s,"https://www.startpage.com/sp/search?query="+z,pat=r'class="[^"]*result-title[^"]*"[^>]*>(.*?)</a>')
    go("bing rss "+s,"https://www.bing.com/search?format=rss&q="+z,pat=r'<title>(.*?)</title>',show=7)
    go("bing html "+s,"https://www.bing.com/search?q="+z,pat=r'<h2[^>]*>(.*?)</h2>',show=7)
    go("ecosia "+s,"https://www.ecosia.org/search?q="+z,pat=r'result-title[^>]*>(.*?)</')
go("github","https://api.github.com/search/repositories?sort=stars&per_page=5&q=video+background+removal",pat=r'"full_name":\s?"([^"]+)"')
go("itunes","https://itunes.apple.com/search?entity=software&country=ae&limit=5&term="+urllib.parse.quote("video background remover"),pat=r'"trackName":"([^"]+)"')
m=[{"role":"user","content":"ما عاصمة الإمارات؟ أجب بكلمة واحدة."}]
go("pollinations","https://text.pollinations.ai/openai",{"model":"openai-fast","messages":m})
go("pollinations get","https://text.pollinations.ai/"+urllib.parse.quote("ما عاصمة الإمارات؟ كلمة واحدة"))
go("llm7 models","https://api.llm7.io/v1/models",pat=r'"id":\s?"([^"]+)"',show=12)
go("llm7","https://api.llm7.io/v1/chat/completions",{"model":"default","messages":m},{"Authorization":"Bearer unused"})
for b in ("https://oai.endpoints.kepler.ai.cloud.ovh.net/v1",):
    go("ovh models",b+"/models",pat=r'"id":\s?"([^"]+)"',show=30)
    for x in ("gpt-oss-120b","Meta-Llama-3_3-70B-Instruct","Qwen3-32B"): go("ovh "+x,b+"/chat/completions",{"model":x,"messages":m})
