"""Собирает heritage.json (Wikidata, CC0) и guides.json (координаты из Википедии). Запуск: Actions, Data."""
import json, re, sys, time, urllib.parse, urllib.request
UA = {"User-Agent": "TravelAppData/1.0 (https://github.com/Gluckcheeest/travel-app)", "Accept": "application/json"}
def get(u, data=None):
    for k in range(6):
        try:
            return json.load(urllib.request.urlopen(urllib.request.Request(u, data=data, headers=UA), timeout=90))
        except Exception as e:
            print("retry", k, e, file=sys.stderr); time.sleep(8 * (k + 1))
    raise SystemExit("нет ответа " + u[:120])
def sparql(q): return get("https://query.wikidata.org/sparql?format=json", urllib.parse.urlencode({"query": q}).encode())["results"]["bindings"]
def rows(where, order=True):
    q = """SELECT ?s (SAMPLE(?c) AS ?coord) (SAMPLE(?iso) AS ?code) (SAMPLE(?ru) AS ?r) (SAMPLE(?en) AS ?e) (SAMPLE(?w) AS ?id) (SAMPLE(?n) AS ?links) (SAMPLE(?h) AS ?height) WHERE {
 %s ?s wdt:P625 ?c. ?s wikibase:sitelinks ?n. OPTIONAL { ?s wdt:P17 ?k. ?k wdt:P297 ?iso } OPTIONAL { ?s rdfs:label ?ru FILTER(lang(?ru)="ru") } OPTIONAL { ?s rdfs:label ?en FILTER(lang(?en)="en") } OPTIONAL { ?s wdt:P2044 ?h }
} GROUP BY ?s""" % where
    r = []
    for b in sparql(q):
        v = lambda k: b.get(k, {}).get("value")
        m = re.match(r"Point\(([-\d.eE]+) ([-\d.eE]+)\)", v("coord") or "")
        if not m or not (v("r") or v("e")): continue
        ru = v("r") or v("e")
        r.append({"q": v("s").rsplit("/", 1)[1], "n": ru[:1].upper() + ru[1:], "e": v("e") or ru, "c": v("code") or "", "a": round(float(m[2]), 4), "o": round(float(m[1]), 4), "k": int(v("links") or 0), "w": v("id"), "h": v("height")})
    return sorted(r, key=lambda x: -x["k"])
out = {}
u = rows("?s wdt:P1435 wd:Q9259; wdt:P757 ?w.")
seen, keep = set(), []
for x in u:
    m = re.match(r"^(\d+)(?:bis|ter|quater|quinquies|sexies|septies|rev)?$", (x["w"] or "").strip(), re.I)
    if m and m[1] not in seen: seen.add(m[1]); keep.append(x)
out["unesco"] = keep
time.sleep(5)
out["park"] = rows("?s wdt:P31 wd:Q46169.")[:320]
time.sleep(5)
out["peak"] = [x for x in rows("?s wdt:P31 wd:Q8502; wikibase:sitelinks ?m. FILTER(?m > 34)") if x["h"]][:260]
time.sleep(5)
out["air"] = rows("?s wdt:P31/wdt:P279* wd:Q1248784; wdt:P238 ?w; wikibase:sitelinks ?m. FILTER(?m > 34)")[:300]
for k, v in out.items():
    print(k, len(v), "без русского:", sum(x["n"] == x["e"] and not re.search("[а-яА-Я]", x["n"]) for x in v))
    for x in v:
        del x["k"]
        if k == "unesco": x["w"] = re.match(r"\d+", x["w"])[0]
        if k != "peak" or not x["h"]: x.pop("h", None)
        else: x["h"] = round(float(x["h"]))
        if x["w"] is None: del x["w"]
json.dump(out, open("out/heritage.json", "w"), ensure_ascii=False, separators=(",", ":"))

G = json.load(open("Tools/guides.json"))
bad = []
for g in G:
    titles = [s[0] for d in g["days"] for s in d]
    info = {}
    for i in range(0, len(titles), 20):
        cont = {}
        while True:
            j = get("https://en.wikipedia.org/w/api.php?" + urllib.parse.urlencode({"action": "query", "format": "json", "formatversion": "2", "redirects": "1", "titles": "|".join(titles[i:i + 20]), "prop": "coordinates|langlinks", "lllang": "ru", "lllimit": "500", "colimit": "500", **cont}))
            back = {}
            for z in j["query"].get("normalized", []) + j["query"].get("redirects", []): back.setdefault(z["to"], []).append(z["from"])
            for p in j["query"]["pages"]:
                names, todo = [], [p["title"]]
                while todo:
                    t = todo.pop(); names.append(t); todo += [b for b in back.get(t, []) if b not in names]
                for t in names:
                    d = info.setdefault(t, {})
                    if p.get("coordinates"): d["c"] = p["coordinates"][0]
                    if p.get("langlinks"): d["ru"] = p["langlinks"][0]["title"]
            if "continue" not in j: break
            cont = j["continue"]
        time.sleep(1)
    days = []
    for d in g["days"]:
        r = []
        for s in d:
            x = info.get(s[0], {})
            if len(s) > 5: x = {"c": {"lat": s[4], "lon": s[5]}}
            if len(s) > 5: x = {"c": {"lat": s[4], "lon": s[5]}}
            if "c" not in x: bad.append(g["city"] + ": " + s[0]); continue
            ru = s[3] if len(s) > 3 else re.sub(r" \(.*\)$", "", x.get("ru", s[0]))
            r.append({"n": ru, "e": re.sub(r" \(.*\)$", "", s[0]), "k": s[1], "m": s[2], "a": round(x["c"]["lat"], 5), "o": round(x["c"]["lon"], 5)})
        days.append(r)
    g["days"] = days
json.dump(G, open("out/guides.json", "w"), ensure_ascii=False, separators=(",", ":"))
print("нет координат:", bad)
