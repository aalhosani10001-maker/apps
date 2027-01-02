import urllib.request,json,time,re
def go(n,u,b=None,h={},show=500):
    s=time.time()
    try: x=urllib.request.urlopen(urllib.request.Request(u,data=json.dumps(b).encode() if b else None,headers={"User-Agent":"Aqli/1.5","Content-Type":"application/json","Accept":"application/json, text/event-stream",**h}),timeout=30); d=x.read().decode("utf8","ignore"); c=x.status; H=x.headers
    except urllib.error.HTTPError as e: d=e.read().decode("utf8","ignore"); c=e.code; H=e.headers
    except Exception as e: print("##",n,"ERR",str(e)[:120]); return
    print("##",n,c,len(d),f"{time.time()-s:.1f}s",{k:v for k,v in H.items() if "limit" in k.lower() or "retry" in k.lower() or "session" in k.lower()}); print(d[:show])
q="مواقع أفلام مجانية قانونية"
for i in range(2): go("tavily","https://api.tavily.com/search",{"query":q,"max_results":10},{"X-Tavily-Access-Mode":"keyless"},900)
def rpc(m,p,i=1): return {"jsonrpc":"2.0","id":i,"method":m,"params":p}
go("exa tools","https://mcp.exa.ai/mcp",rpc("tools/list",{}),{},900)
go("exa","https://mcp.exa.ai/mcp",rpc("tools/call",{"name":"web_search_exa","arguments":{"query":q,"numResults":10}}),{},1800)
go("exa2","https://mcp.exa.ai/mcp",rpc("tools/call",{"name":"web_search_exa","arguments":{"query":"free AI video background remover tool","numResults":10}}),{},1800)
go("parallel tools","https://search.parallel.ai/mcp",rpc("tools/list",{}),{},1200)
go("parallel","https://search.parallel.ai/mcp",rpc("tools/call",{"name":"web_search","arguments":{"objective":q,"search_queries":[q]}}),{},1500)
go("marginalia","https://api2.marginalia-search.com/search?query=free+stock+music&count=5",None,{"API-Key":"public"})
