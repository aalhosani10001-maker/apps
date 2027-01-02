import urllib.request,json,time
B="https://oai.endpoints.kepler.ai.cloud.ovh.net/v1"
def go(u,b,t=60):
    s=time.time()
    try: x=urllib.request.urlopen(urllib.request.Request(u,data=json.dumps(b).encode(),headers={"Content-Type":"application/json","User-Agent":"Aqli/1.4"}),timeout=t); d=x.read().decode(); c=x.status;h=x.headers
    except urllib.error.HTTPError as e: d=e.read().decode("utf8","ignore"); c=e.code;h=e.headers
    except Exception as e: return ("ERR",str(e)[:80],time.time()-s,{})
    return (c,d,time.time()-s,{k:v for k,v in h.items() if "limit" in k.lower() or "retry" in k.lower()})
print(urllib.request.urlopen("https://api.ipify.org").read())
q="رشّح 5 مواقع موسيقى مجانية للمونتاج. كل واحد في سطر: الاسم | الرابط | الوصف"
for m in ["gpt-oss-120b","Qwen3.5-397B-A17B","DeepSeek-V4.1-Flash-1017","Qwen3.8-27B","Qwen3.6-27B","qwen3.6-35b-a3b","gemma-4-26b-a4b","Mistral-Small-3.2-24B-Instruct-2506","Meta-Llama-3_3-70B-Instruct","gpt-oss-20b","nemotron3-nano-30b","Qwen3.5-9B","clef-flash"]:
    for n in range(2):
        c,d,t,h=go(B+"/chat/completions",{"model":m,"messages":[{"role":"system","content":"أجب بالعربية."},{"role":"user","content":q}],"max_tokens":3000})
        if c==200:
            o=json.loads(d); k=o["choices"][0]; print("##",m,c,f"{t:.1f}s",k["finish_reason"],"content",len(k["message"].get("content") or ""),"reason",len(k["message"].get("reasoning") or k["message"].get("reasoning_content") or ""),h,(k["message"].get("content") or "")[:120].replace("\n"," / "))
        else: print("##",m,c,f"{t:.1f}s",d[:200],h)
for i in range(2):
    c,d,t,h=go("https://text.pollinations.ai/openai",{"model":"openai-fast","messages":[{"role":"user","content":q}]}); print("## poll",c,f"{t:.1f}s",d[:700],h); time.sleep(46)
