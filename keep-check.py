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


def first():
    """first launch: the guide"""
    run("defaults", "write", ID, "debugFakeNotch", "-bool", "YES"); run("open", app)
    check(wait(lambda: big("Spill"), 25), "the guide opens"); time.sleep(3); picture("1-guide"); check(quit_app("Spill"), "it quits")
    run("defaults", "write", ID, "welcomeDone", "-bool", "YES"); run("defaults", "write", ID, "autoUpdate", "-bool", "NO")


def bar():
    """four other apps with menu bar items, then Spill"""
    say(run("swiftc", "-O", "bar.swift", "-o", "/tmp/bar", timeout=300)[2][:300])
    for n in NAMES: make(n); start(n); time.sleep(0.7)
    time.sleep(3); show_all("before Spill"); say(run(X, "doctor")[1])
    say("   an item's own window number:", {n: open(f"/tmp/win-{n}.log").read() for n in NAMES if os.path.exists(f"/tmp/win-{n}.log")})
    bar_rows = [w for w in windows(seen=False) if w["y"] < 5 and w["h"] < 45 and w["w"] < 400]; say("   menu bar windows:", [(w["owner"], w["name"], w["layer"], w["x"], w["w"], w["on"]) for w in bar_rows][:24])
    check(all(state(n) for n in NAMES), "every item is found by name", {n: state(n) for n in NAMES})
    run("open", "-g", app); time.sleep(8); picture("2-running"); show_all("with Spill")
    if big("Spill"): say("   window at launch:", big("Spill")); key(53); time.sleep(1)
    check(all(state(n) == "visible" for n in NAMES), "nothing is hidden before it is asked for", {n: state(n) for n in NAMES})


def tuck():
    """tuck one, hide one"""
    say(run(X, "place", "Bqx", "spill")[1].strip()); time.sleep(6); say(run(X, "place", "Cqx", "hidden")[1].strip()); time.sleep(6)
    show_all("after"); picture("3-tucked")
    check(state("Bqx") not in (None, "visible"), "Bqx is tucked", state("Bqx")); check(state("Cqx") not in (None, "visible"), "Cqx is hidden", state("Cqx"))
    check(state("Aqx") == "visible" and state("Dqx") == "visible", "the others stay", (state("Aqx"), state("Dqx")))


def menu():
    """open the menu of the tucked one"""
    n = opened("Bqx"); say(run(X, "click", "Bqx")[1].strip()); ok = wait(lambda: opened("Bqx") > n, 12, 0.2); picture("4-menu")
    check(ok, "its menu opens"); key(53); check(wait(lambda: state("Bqx") not in (None, "visible"), 15, 1), "it goes back afterwards", state("Bqx"))
    n = opened("Aqx"); run(X, "click", "Aqx"); check(wait(lambda: opened("Aqx") > n, 12, 0.2), "a visible item's menu opens too"); key(53); time.sleep(1)


def panel():
    """the panel and Settings"""
    before = {w["id"] for w in windows("Spill")}; run(X, "show"); time.sleep(3); picture("5-panel")
    new = [w for w in windows("Spill") if w["id"] not in before or (w["w"] > 120 and w["h"] > 60)]; check(new, "the panel opens", new[:3]); key(53); time.sleep(2)
    run(X, "settings"); check(wait(lambda: big("Spill"), 10), "Settings opens"); time.sleep(3); picture("6-settings"); say("   windows:", script('tell application "System Events" to tell process "Spill" to get {name, subrole} of every window')[1:]); say("   close:", close_window("Spill")); time.sleep(3)
    check(not big("Spill"), "Settings closes"); check(pids("Spill"), "Spill keeps running")


def restart():
    """an app restarts, items come back"""
    run("pkill", "-x", "Bqx"); time.sleep(2); start("Bqx"); time.sleep(3)
    check(wait(lambda: state("Bqx") not in (None, "visible"), 20, 1), "a restarted app's item is tucked again", state("Bqx"))
    run(X, "place", "Bqx", "menubar"); check(wait(lambda: state("Bqx") == "visible", 15, 1), "Bqx goes back to the menu bar", state("Bqx")); show_all("after")


def idle():
    """leaving it alone"""
    p = pids("Spill")
    if not p: return check(False, "Spill is running")
    def cpu(): m, s = run("ps", "-o", "time=", "-p", p[0])[1].strip().rsplit(":", 1); return int(m.split(":")[-1]) * 60 + float(s)
    a = cpu(); layout = {i["windowID"]: i["frame"] for i in items()["items"]}; time.sleep(40); b = cpu()
    check(b - a < 3, "it is quiet when nothing happens", f"{b - a:.2f} s of processor in 40 s")
    after = {i["windowID"]: i["frame"] for i in items()["items"]}; moved = [k for k in layout if k in after and after[k] != layout[k]]; check(not moved, "nothing moves by itself", moved)


def crowd():
    """a menu bar with far too many items"""
    more = [f"Crowded Item {i:02}" for i in range(24)]
    for n in more: make(n); start(n)
    time.sleep(12); picture("7-crowd"); show_all("crowded"); s = items()
    found = [n for n in more if one(n, s)]; check(len(found) == len(more), "every item is still listed", f"{len(found)} of {len(more)}")
    run(X, "show"); time.sleep(3); picture("8-crowd-panel"); key(53); time.sleep(1)
    n = opened(more[0]); run(X, "click", more[0]); check(wait(lambda: opened(more[0]) > n, 12, 0.2), "an item without room still opens its menu"); picture("9-crowd-menu"); key(53)
    check(pids("Spill"), "Spill survives it")
    for n in more: run("pkill", "-x", n)
    time.sleep(5)


def leave():
    """quit: everything comes back"""
    check(quit_app("Spill"), "it quits"); time.sleep(3); picture("10-after"); show_all("after quitting")
    check(all(state(n) == "visible" for n in NAMES), "every item is back", {n: state(n) for n in NAMES})


steps(grant, first, bar, tuck, menu, panel, restart, idle, crowd, leave); finish("spill")
