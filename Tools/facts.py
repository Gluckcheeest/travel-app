"""Собирает facts.json (страны) и cities.tsv (города с русскими названиями). GeoNames CC BY 4.0, Wikidata CC0. Запуск: Actions, Facts."""
import csv, io, json, re, urllib.parse, urllib.request, zipfile
UA = {"User-Agent": "DalekoData/1.0 (https://github.com/Gluckcheeest/travel-app)", "Accept": "*/*"}
def raw(u): return urllib.request.urlopen(urllib.request.Request(u, headers=UA), timeout=300).read()
G = "https://download.geonames.org/export/dump/"
info = {}
for l in raw(G + "countryInfo.txt").decode().splitlines():
    if l.startswith("#") or not l: continue
    c = l.split("\t")
    info[c[0]] = {"a": round(float(c[6] or 0)), "p": int(c[7] or 0), "t": c[9], "c": c[10], "f": c[12].replace("+", "").split(" and ")[0], "l": [x.split("-")[0] for x in c[15].split(",") if x][:4], "n": [x for x in c[17].split(",") if x]}
rows = {}
def load(name):
    z = zipfile.ZipFile(io.BytesIO(raw(G + name + ".zip")))
    for l in z.read(name + ".txt").decode().splitlines():
        c = l.split("\t")
        # PPLX: район внутри города, PPLH и PPLQ: заброшенные, PPLW: разрушенные.
        if c[7] in ("PPLX", "PPLH", "PPLQ", "PPLW"): continue
        rows.setdefault(c[0], c)
load("cities5000"); big = set(rows)
load("cities1000")
ru, wiki = {}, set()
z = zipfile.ZipFile(io.BytesIO(raw(G + "alternateNamesV2.zip")))
with z.open("alternateNamesV2.txt") as f:
    for l in io.TextIOWrapper(f, "utf-8"):
        c = l.rstrip("\n").split("\t")
        if c[2] != "ru" or c[1] not in rows: continue
        old, colloquial = len(c) > 7 and c[7] == "1", len(c) > 6 and c[6] == "1"
        if old or colloquial or not re.search("[а-яА-Я]", c[3]): continue
        best = c[4] == "1"
        if c[1] not in ru or (best and not ru[c[1]][1]): ru[c[1]] = (c[3], best)
# Мелкие посёлки берём, только если у них есть русское название: это знак, что туда ездят.
keep = [c for i, c in rows.items() if i in big or i in ru]
keep.sort(key=lambda c: -int(c[14] or 0))
zones = sorted({c[17] for c in keep}); zi = {x: i for i, x in enumerate(zones)}
caps = {}
with open("out/cities.tsv", "w") as f:
    f.write("\t".join(zones) + "\n")
    for c in keep:
        r = ru.get(c[0], ("",))[0]
        cap = c[7] == "PPLC"
        if cap and c[8] not in caps: caps[c[8]] = {"r": r or c[1], "e": c[1], "y": round(float(c[4]), 3), "x": round(float(c[5]), 3), "z": c[17]}
        f.write("\t".join([c[1], r if r != c[1] else "", c[8], "%.3f" % float(c[4]), "%.3f" % float(c[5]), str(round(int(c[14] or 0) / 1000)), str(zi[c[17]])]) + "\n")
q = """SELECT ?iso (GROUP_CONCAT(DISTINCT ?sl;separator="|") AS ?side) (GROUP_CONCAT(DISTINCT ?v;separator="|") AS ?volt) (GROUP_CONCAT(DISTINCT ?pl;separator="|") AS ?plug) WHERE {
 ?k wdt:P297 ?iso. OPTIONAL { ?k wdt:P1622 ?s. ?s rdfs:label ?sl FILTER(lang(?sl)="en") } OPTIONAL { ?k wdt:P2884 ?v } OPTIONAL { ?k wdt:P2853 ?p. ?p rdfs:label ?pl FILTER(lang(?pl)="en") } } GROUP BY ?iso"""
rq = urllib.request.Request("https://query.wikidata.org/sparql?format=json", data=urllib.parse.urlencode({"query": q}).encode(), headers={**UA, "Accept": "application/json"})
odd = set()
for b in json.load(urllib.request.urlopen(rq, timeout=120))["results"]["bindings"]:
    i = b["iso"]["value"]
    if i not in info: continue
    s, v, p = (b.get(k, {}).get("value", "") for k in ("side", "volt", "plug"))
    if s in ("left", "right"): info[i]["d"] = s[0]
    vs = sorted({round(float(x)) for x in v.split("|") if x})
    if vs: info[i]["v"] = vs
    ps = set()
    for x in p.split("|"):
        m = {"Europlug": "C", "Schuko": "F", "BS 1363": "G", "AS/NZS 3112": "I", "NEMA 1-15": "A", "NEMA 5-15": "B", "BS 546": "D", "SEV 1011": "J", "CEE 7/5": "E", "NBR 14136": "N"}.get(x)
        t = re.search(r"[Tt]ype ([A-O])\b", x)
        if m or t: ps.add(m or t[1])
        elif x: odd.add(x)
    if ps: info[i]["g"] = "".join(sorted(ps))
for i, c in caps.items():
    if i in info: info[i]["k"] = c
json.dump(info, open("out/facts.json", "w"), ensure_ascii=False, separators=(",", ":"))
print("стран", len(info), "городов", len(keep), "с русским", sum(c[0] in ru for c in keep), "столиц", len(caps))
print("без вилок", [i for i, x in info.items() if "g" not in x][:60]); print("без стороны", [i for i, x in info.items() if "d" not in x][:60]); print("неизвестные вилки", odd)
print({k: info[k] for k in ("RO", "ES", "GB", "JP", "US", "MD", "CY")})
