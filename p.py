import json,urllib.request,urllib.parse
UA={"User-Agent":"TravelApp/0.8 (https://github.com/Gluckcheeest/travel-app)"}
def g(h,**q):
    q.update(format="json",formatversion="2")
    return json.load(urllib.request.urlopen(urllib.request.Request(f"https://{h}/w/api.php?"+urllib.parse.urlencode(q),headers=UA),timeout=30))
Q={"cafe":"Q30022","rest":"Q11707","museum":"Q33506","park":"Q22698","view":"Q6017969","super":"Q180846","pharm":"Q13107184","pharm2":"Q614304","hotel":"Q27686","beach":"Q40080","market":"Q330284","market2":"Q132510","bar":"Q187456","church":"Q16970","bakery":"Q274393","mall":"Q31374404","mall2":"Q11315","playground":"Q11875349","vet":"Q27908246","garden":"Q1107656"}
L=["ru","en","ca","es","fr","it","de","pt","ro","el","tr","ja","th","hu"]
e=g("www.wikidata.org",action="wbgetentities",ids="|".join(Q.values()),props="labels",languages="|".join(L))["entities"]
for k,v in Q.items(): print(k,v,{l:x["value"] for l,x in e.get(v,{}).get("labels",{}).items()})
for s in ["парк","смотровая площадка","саграда фамилия","парк гуэль","готический квартал","аквапарк","канатная дорога","ботанический сад","ветеринар","тапас","касса","парк с фонтаном","храм святого семейства"]:
    r=g("www.wikidata.org",action="wbsearchentities",search=s,language="ru",uselang="ru",limit="7")["search"]
    ids=[x["id"] for x in r]
    print("\n",s,[(x["id"],x.get("label"),x.get("match",{}).get("text")) for x in r])
    if ids:
        e=g("www.wikidata.org",action="wbgetentities",ids="|".join(ids),props="labels|claims",languages="ca|es")["entities"]
        for i in ids:
            c=e[i].get("claims",{}); p=c.get("P625"); print("  ",i,{l:x["value"] for l,x in e[i].get("labels",{}).items()},p and p[0]["mainsnak"].get("datavalue",{}).get("value",{}).get("latitude"),"P18" in c)
for lang,w in [("ca","parc"),("es","parque"),("ca","mirador"),("ca","museu"),("ro","parc"),("ca","platja")]:
    lat,lon=(41.3874,2.1686) if lang!="ro" else (44.43,26.1)
    j=g(lang+".wikipedia.org",action="query",generator="search",gsrsearch=f"intitle:{w} nearcoord:12km,{lat},{lon}",gsrlimit="20",prop="pageimages|coordinates|description",piprop="name|thumbnail",pithumbsize="250",pilimit="20",colimit="20",pilicense="free")
    print("\n",lang,w)
    for p in sorted(j.get("query",{}).get("pages",[]),key=lambda p:p["index"]): print("  ",p["title"],"|",p.get("description"),"|",(p.get("coordinates") or [{}])[0].get("lat"),p.get("pageimage"))
