"""Собирает файл .p8 из секрета, даже если он вставлен без строк BEGIN/END, в одну строку или в base64. Сам ключ не печатает."""
import base64, os, re, subprocess, sys

raw = os.environ.get("ASC_PRIVATE_KEY", "").replace("\\n", "\n").replace("\ufeff", "")
MARK = r"[-\u2010-\u2015]+\s*(BEGIN|END) PRIVATE KEY\s*[-\u2010-\u2015]+"

def body(t):
    return re.sub(r"\s", "", re.sub(MARK, "", t))

def decode(t):
    try:
        return base64.b64decode(t + "=" * (-len(t) % 4), validate=True)
    except Exception:
        return b""

der = decode(body(raw))
if b"PRIVATE KEY" in der:
    der = decode(body(der.decode("utf-8", "ignore")))
text = base64.b64encode(der).decode()
pem = "-----BEGIN PRIVATE KEY-----\n" + "\n".join(re.findall(".{1,64}", text)) + "\n-----END PRIVATE KEY-----\n"
old = os.umask(0o077)
with open(sys.argv[1], "w") as f:
    f.write(pem)
os.umask(old)
if not der or subprocess.run(["openssl", "pkey", "-in", sys.argv[1], "-noout"], capture_output=True).returncode:
    n = len(body(raw))
    why = "слишком короткий, похоже на Key ID или имя файла" if n < 60 else "вставлен не целиком" if n < 180 else "это не текст файла .p8"
    print("::error::ASC_PRIVATE_KEY не подходит: " + why)
    sys.exit(1)
print("Ключ читается")
