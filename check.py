"""The released Spill, used the way a person does, on the macOS this runs on."""
import json, os, plistlib, sqlite3, subprocess, time
from common import *

URL = "https://github.com/realAllenSong/Spill/releases/download/v0.3.0/Spill-0.3.0.zip"
ID = "com.entropinia.spill"; app = install(URL, "Spill"); X = app + "/Contents/MacOS/Spill"
NAMES = ["Aqx", "Bqx", "Cqx", "Dqx"]


def grant():
    """permissions (written straight into the throwaway machine's own database)"""
    say(run("csrutil", "status")[1].strip())
    for service in ("kTCCServiceAccessibility", "kTCCServiceScreenCapture"):
        q = ("INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,indirect_object_identifier,flags) "
             f"VALUES ('{service}','{ID}',0,2,4,1,'UNUSED',0);")
        code, o, e = run("sudo", "sqlite3", "/Library/Application Support/com.apple.TCC/TCC.db", q); say(service, code, e.strip())


def make(name):
    b = f"/tmp/bars/{name}.app/Contents"; os.makedirs(b + "/MacOS", exist_ok=True); run("cp", "/tmp/bar", b + "/MacOS/" + name)
    plistlib.dump(dict(CFBundleName=name, CFBundleExecutable=name, CFBundleIdentifier=f"test.bar.{name.lower()}", CFBundlePackageType="APPL", LSUIElement=True, CFBundleVersion="1"), open(b + "/Info.plist", "wb"))
    run("codesign", "-s", "-", "--force", f"/tmp/bars/{name}.app")


def start(name): run("open", "-g", f"/tmp/bars/{name}.app")


def items():
    code, o, e = run(X, "list", "--json", timeout=30)
    try: return json.loads(o)
    except ValueError: say("list:", code, o[:200], e[:200]); return {"items": []}


def one(name, snap=None):
    return next((i for i in (snap or items())["items"] if name.lower() in f"{i.get('app')} {i.get('name')} {i.get('bundleID')}".lower()), None)


def state(name): return (one(name) or {}).get("state")


def show_all(why):
    s = items(); say(f"   {why}:", "; ".join(f"{i.get('name') or i.get('app')}={i['state']}@{json.dumps(i['frame'])}" for i in s["items"]))


def opened(name):
    try: return open(f"/tmp/bar-{name}.log").read().count("open")
    except OSError: return 0


def probe():
    """the probe, with the same permissions"""
    say(run("swiftc", "-O", "bar.swift", "-o", "/tmp/bar", timeout=300)[2][:300])
    for n in NAMES: make(n); start(n); time.sleep(0.7)
    time.sleep(3); say(run("swiftc", "probe.swift", "-o", "probe", timeout=300)[2][:300]); code, o, e = run("./probe", timeout=120); say(o); say(code, e[-1500:]); picture("end")


steps(probe); finish("probe")
