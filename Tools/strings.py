"""Находит русские строки в коде. С ключом --wrap оборачивает их в L(...), с --list печатает ключи словаря."""
import glob, json, re, sys
CYR = re.compile("[а-яёА-ЯЁ]")
# Здесь русские слова нужны как данные, а не как текст интерфейса.
SKIP = {"Emergency.swift", "PhotoMatch.swift", "Sample.swift", "Lang.swift"}
def scan(src):
    """Строковые литералы: (начало, конец, части). Часть: ('t', текст) или ('e', начало, конец) для вставки."""
    out = []; i = 0; n = len(src)
    def string(i):
        raw = 0
        while src[i] == "#": raw += 1; i += 1
        start = i - raw; triple = src.startswith('"""', i); i += 3 if triple else 1
        end = ('"""' if triple else '"') + "#" * raw
        parts = []; buf = ""
        while True:
            if src.startswith(end, i): parts.append(("t", buf)); return start, i + len(end), parts, raw or triple
            if src[i] == "\\" and not raw:
                if src[i + 1] == "(":
                    parts.append(("t", buf)); buf = ""; j = code(i + 2, ")"); parts.append(("e", i + 2, j)); i = j + 1; continue
                buf += src[i:i + 2]
                if src[i + 1] == "u": k = src.index("}", i); buf += src[i + 2:k + 1]; i = k + 1; continue
                i += 2; continue
            buf += src[i]; i += 1
    def code(i, stop=None):
        depth = 0
        while i < n:
            c = src[i]
            if src.startswith("//", i): i = src.find("\n", i); i = n if i < 0 else i; continue
            if c == '"' or (c == "#" and re.match(r'#+"', src[i:i + 4])):
                k = len(out); out.append(None); s = string(i); out[k] = s; i = s[1]; continue
            if stop:
                if c == "(": depth += 1
                elif c == ")":
                    if depth == 0: return i
                    depth -= 1
            i += 1
        return n
    code(0)
    return out
def key(parts): return "".join(p[1] if p[0] == "t" else "%@" for p in parts)
def unescape(s): return re.sub(r"\\u\{([0-9A-Fa-f]+)\}", lambda m: chr(int(m[1], 16)), s).replace("\\n", "\n").replace('\\"', '"').replace("\\\\", "\\")
files = [f for f in sorted(glob.glob("Sources/**/*.swift", recursive=True)) if f.rsplit("/", 1)[1] not in SKIP]
keys = {}
for f in files:
    src = open(f).read(); edits = []
    for s, e, parts, raw in scan(src):
        if raw or not any(p[0] == "t" and CYR.search(p[1]) for p in parts): continue
        before = src[max(0, s - 60):s]; line = src.count("\n", 0, s) + 1
        keys.setdefault(unescape(key(parts)), []).append("%s:%d" % (f.rsplit("/", 1)[1], line))
        edits.append((s, e, before))
    if "--wrap" in sys.argv:
        en = json.load(open("Sources/Shared/en.json")); put = []
        for s, e, before in edits:
            line = src[src.rfind("\n", 0, s) + 1:s]
            if before.endswith("L(") or re.match(r"\s*case .*= $", line) or re.match(r"\s*case ($|\")", line): continue
            part = next(x for x in scan(src) if x[0] == s)
            if unescape(key(part[2])) in en: put += [(s, "L("), (e, ")")]
        for at, x in sorted(put, key=lambda z: -z[0]): src = src[:at] + x + src[at:]
        open(f, "w").write(src)
if "--check" in sys.argv:
    en = json.load(open("Sources/Shared/en.json"))
    for k, v in keys.items():
        if k not in en: print(v[0], k)
if "--list" in sys.argv:
    json.dump(keys, open("/tmp/keys.json", "w"), ensure_ascii=False, indent=0)
    print(len(keys), sum(len(k) for k in keys))
