import json,urllib.request,urllib.parse,time
UA={"User-Agent":"TravelApp/0.8 (https://github.com/Gluckcheeest/travel-app)"}
def j(h,**q):
    q.update(format="json",formatversion="2"); q.setdefault("action","query")
    r=urllib.request.Request(f"https://{h}/w/api.php?"+urllib.parse.urlencode(q),headers=UA); time.sleep(.3)
    return json.load(urllib.request.urlopen(r,timeout=20))
P=[("Дом Бальо",41.3917,2.1650),("Бункеры Кармель",41.4193,2.1617),("Музей искусства Каталонии",41.3684,2.1536),("Парк Гуэль",41.4145,2.1527),("Пляж Барселонета",41.3785,2.1925),("Парк Сьютаделья",41.3881,2.1860),("Дворец каталонской музыки",41.3876,2.1753),("Ужин в Грасии",41.4030,2.1560),("Музей Пикассо",41.3852,2.1809)]
for n,a,o in P:
    print("=====",n)
    for l in ("ca","ru","en"):
        try:
            r=j(l+".wikipedia.org",generator="geosearch",ggscoord=f"{a}|{o}",ggsradius="900",ggslimit="40",prop="pageimages",piprop="name",pilimit="40",pilicense="free")
            pg=r.get("query",{}).get("pages",[]); print(l,len(pg),[ (x["title"],x.get("pageimage")) for x in pg][:14 if l=="ru" else 6], r.get("error"))
        except Exception as e: print(l,"ERR",e)
    try:
        r=j("www.wikidata.org",action="wbsearchentities",search=n,language="ru",uselang="ru",limit="8",type="item"); ids=[x["id"] for x in r["search"]]; print("wd",[(x["id"],x.get("label")) for x in r["search"]])
        if ids:
            e=j("www.wikidata.org",action="wbgetentities",ids="|".join(ids),props="claims",languages="ru")["entities"]
            for i in ids:
                c=e[i].get("claims",{}); print("  ",i,[c.get(p,[{}])[0].get("mainsnak",{}).get("datavalue",{}).get("value") for p in("P625","P18")])
    except Exception as e: print("wd ERR",e)
print("#### commons")
for q in ["Hotel Barcelona facade","Hotel room Barcelona","Turó de la Rovira viewpoint Barcelona","Bunkers del Carmel","Cafè Barcelona coffee cup","cortado coffee Barcelona","tapas Gràcia Barcelona","Barceloneta beach","Casa Batlló façade"]:
    r=j("commons.wikimedia.org",generator="search",gsrsearch=q+" filetype:bitmap",gsrnamespace="6",gsrlimit="12",prop="imageinfo",iiprop="size|extmetadata|mime",iiextmetadatafilter="LicenseShortName")
    print("==",q)
    for x in sorted(r.get("query",{}).get("pages",[]),key=lambda x:x["index"]):
        i=x["imageinfo"][0]; print("  ",x["title"],i["width"],i["height"],i.get("extmetadata",{}).get("LicenseShortName",{}).get("value"))
print("#### met")
for a,o in((41.39,2.17),(7.88,98.39)):
    r=urllib.request.Request(f"https://api.met.no/weatherapi/locationforecast/2.0/complete?lat={a}&lon={o}",headers=UA); d=json.load(urllib.request.urlopen(r,timeout=20))
    t=d["properties"]["timeseries"]; print(len(t)); print(json.dumps(t[0])); print(json.dumps(t[70])); print(t[-1]["time"]); print(t[-2])
