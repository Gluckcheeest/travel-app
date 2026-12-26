"""Готовит App ID виджетов и «Поделиться»: создаёт недостающие и включает App Groups. Саму группу Apple даёт создать только на сайте."""
import json, sys, urllib.error, urllib.request
import asc

BASE, API = "com.stanislav.travelapp", "https://api.appstoreconnect.apple.com/v1/"

def call(path, body=None):
    q = urllib.request.Request(API + path, data=json.dumps(body).encode() if body else None,
                               headers={"Authorization": "Bearer " + asc.token(), "Content-Type": "application/json"})
    try:
        return json.load(urllib.request.urlopen(q, timeout=30))
    except urllib.error.HTTPError as e:
        t = e.read().decode("utf-8", "ignore")
        try: t = "; ".join(x.get("detail", "") for x in json.loads(t)["errors"])
        except Exception: t = ""
        print(f"::error::Apple ответил {e.code}: {t}"); sys.exit(1)

have = {x["attributes"]["identifier"]: x["id"] for x in call("bundleIds?limit=200")["data"]}
for tail, name, need in (("", "Daleko", ("APP_GROUPS", "WEATHERKIT", "NFC_TAG_READING")), (".widgets", "Daleko Widgets", ("APP_GROUPS",)), (".share", "Daleko Share", ("APP_GROUPS",))):
    i = have.get(BASE + tail)
    if not i:
        i = call("bundleIds", {"data": {"type": "bundleIds", "attributes": {"identifier": BASE + tail, "name": name, "platform": "IOS"}}})["data"]["id"]
        print("создан", BASE + tail)
    on = {x["attributes"]["capabilityType"] for x in call(f"bundleIds/{i}/bundleIdCapabilities")["data"]}
    for c in need:
        if c not in on:
            call("bundleIdCapabilities", {"data": {"type": "bundleIdCapabilities", "attributes": {"capabilityType": c}, "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": i}}}}})
            print("включено", c, "у", BASE + tail)
    print("готов", BASE + tail, sorted(on | set(need)))
