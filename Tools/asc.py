"""Пробует войти в App Store Connect до сборки и говорит, какое значение не подходит. Сами значения не печатает."""
import base64, json, os, re, subprocess, sys, time, urllib.error, urllib.request

key, env = sys.argv[1], os.environ
clean = {n: re.sub(r"[\s\u200b\u00a0\ufeff\"'`]", "", env.get(n, "")) for n in ("ASC_KEY_ID", "ASC_ISSUER_ID", "APPLE_TEAM_ID")}
kid, iss, team = clean.values()
UUID, ID = r"[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}", r"[A-Z0-9]{10}"

def fail(t):
    print("::error::" + t); sys.exit(1)

if not re.fullmatch(UUID, iss):
    fail("ASC_ISSUER_ID не похож на Issuer ID" + (", там стоит Key ID" if iss == kid else ""))
if not re.fullmatch(ID, kid):
    fail("ASC_KEY_ID не похож на Key ID" + (", там стоит Issuer ID" if re.fullmatch(UUID, kid) else ""))
if not re.fullmatch(ID, team):
    fail("APPLE_TEAM_ID не похож на Team ID")
if kid == team:
    fail("ASC_KEY_ID и APPLE_TEAM_ID одинаковые, а должны быть разные")

b64 = lambda b: base64.urlsafe_b64encode(b).rstrip(b"=").decode()

def token():
    now = int(time.time())
    head = b64(json.dumps({"alg": "ES256", "kid": kid, "typ": "JWT"}).encode())
    data = b64(json.dumps({"iss": iss, "iat": now - 20, "exp": now + 600, "aud": "appstoreconnect-v1"}).encode())
    msg = head + "." + data
    der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", key], input=msg.encode(), capture_output=True, check=True).stdout
    n = der[3]; r = der[4:4 + n]; s = der[6 + n:]
    return msg + "." + b64(b"".join(int.from_bytes(x, "big").to_bytes(32, "big") for x in (r, s)))

if __name__ == "__main__":
    try:
        q = urllib.request.Request("https://api.appstoreconnect.apple.com/v1/apps?filter[bundleId]=com.stanislav.travelapp&fields[apps]=bundleId", headers={"Authorization": "Bearer " + token()})
        n = len(json.load(urllib.request.urlopen(q, timeout=30))["data"])
    except urllib.error.HTTPError as e:
        if e.code == 401: fail("Apple не принял ключ: по форме все значения верные, но файл .p8 не от этого Key ID, либо в ID опечатка")
        fail(f"App Store Connect ответил {e.code}")
    if not n: fail("Ключ работает, но приложения с нашим Bundle ID в App Store Connect нет")
    q = urllib.request.Request("https://api.appstoreconnect.apple.com/v1/bundleIds?filter[identifier]=com.stanislav.travelapp&fields[bundleIds]=identifier,seedId", headers={"Authorization": "Bearer " + token()})
    seeds = [x["attributes"]["seedId"] for x in json.load(urllib.request.urlopen(q, timeout=30))["data"] if x["attributes"]["identifier"] == "com.stanislav.travelapp"]
    if not seeds: fail("В аккаунте нет App ID com.stanislav.travelapp")
    if team not in seeds: fail("APPLE_TEAM_ID не совпадает с командой этого ключа")
    print("Team ID верный")
    with open(env["GITHUB_ENV"], "a") as f:
        for k, v in clean.items():
            print("::add-mask::" + v); f.write(f"{k}={v}\n")
    print("Вход в App Store Connect работает")
