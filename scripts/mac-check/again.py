"""Spill used the way a person does, over and over, in random order, on a throwaway Mac (GitHub's runners).

Never run it on a Mac someone is using: it writes permissions, drags menu bar items, switches the display and puts it to
sleep. It refuses to start outside CI. Each round does one thing and then checks the whole menu bar against what was
asked for, so a step that quietly undoes an earlier one is caught too."""
import json, os, platform, plistlib, random, re, shutil, statistics, sys, time
if not os.environ.get("CI"): sys.exit("only on a throwaway machine (CI)")
from common import *

ID = "com.entropinia.spill"; APP = "/Applications/Spill.app"; X = APP + "/Contents/MacOS/Spill"
MINUTES = float(os.environ.get("MINUTES", 12)); SEED = int(os.environ.get("SEED", 1)); rng = random.Random(SEED)
NAMES = ["Aqx", "Bqx", "Cqx", "Dqx"]; want = {n: "menubar" for n in NAMES}; notch = True
log, slow, samples = [], {}, []
GROWTH = {"memory_mb": 25, "threads": 8, "files": 10}


def make(name):
    b = f"/tmp/bars/{name}.app/Contents"; os.makedirs(b + "/MacOS", exist_ok=True); run("cp", "/tmp/bar", b + "/MacOS/" + name)
    plistlib.dump(dict(CFBundleName=name, CFBundleExecutable=name, CFBundleIdentifier=f"test.bar.{name.lower()}", CFBundlePackageType="APPL", LSUIElement=True, CFBundleVersion="1"), open(b + "/Info.plist", "wb"))
    run("codesign", "-s", "-", "--force", f"/tmp/bars/{name}.app")


def start(name): run("open", "-g", f"/tmp/bars/{name}.app")


def states():
    code, o, e = run(X, "list", "--json", timeout=30)
    try: found = json.loads(o)["items"]
    except (ValueError, KeyError): return {}
    return {n: next((i["state"] for i in found if i.get("bundleID") == f"test.bar.{n.lower()}"), None) for n in NAMES}


def explain():
    """What Spill saw and did, and where everything is, right after something went wrong."""
    try: lines = open("/tmp/spill.log", errors="replace").read().splitlines()
    except OSError: lines = []
    say("   now", time.strftime("%H:%M:%S"), "display", Quartz.CGDisplayBounds(Quartz.CGMainDisplayID()).size.width)
    for l in lines[-28:]: say("   log", re.sub(r"^\S+ (\S{8})\S* \S+", r"\1", l)[:260])
    for l in run(X, "list", timeout=30)[1].splitlines(): say("   item", l)
    # What the user has chosen by now: a choice Spill gave up on must not count against every later round.
    code, o, e = run(X, "list", "--json", timeout=30)
    try: snap = json.loads(o)
    except ValueError: return
    for i in snap["items"]:
        n = next((n for n in NAMES if i.get("bundleID") == f"test.bar.{n.lower()}"), None); p = snap["placements"].get(str(i["windowID"]))
        if n and p and p.lower() != want[n]: say("   Spill has", n, "as", p, "instead of", want[n]); want[n] = p.lower()


def allow_pictures():
    """macOS asks now and then whether an app may go on taking pictures of the screen; answer it like a user would."""
    run(X, "show"); time.sleep(4); key(53)
    code, o, e = script('''tell application "System Events"
        repeat with p in (every process whose name is in {"UserNotificationCenter", "CoreServicesUIAgent", "replayd", "universalAccessAuthWarn", "SystemUIServer", "ScreenCaptureUI"})
            repeat with w in windows of p
                if exists button "Allow" of w then
                    click button "Allow" of w
                    return "allowed in " & name of p
                end if
            end repeat
        end repeat
        return "no question"
    end tell''')
    say("screen pictures:", o.strip() or e.strip()[:200]); time.sleep(2)
    big_ones = [w for w in windows() if w["w"] < 400 and w["h"] > 250 and w["owner"] not in ("Spill", "Dock", "Finder")]
    if big_ones: say("still open:", big_ones[:3])


def misplaced():
    """Items that are not where they were asked to be."""
    s = states(); bad = {}
    for n, w in want.items():
        out = w == "hidden" or (w == "spill" and notch)
        # The stand-in notch of these machines may cover an item that belongs in the bar.
        if s.get(n) is None or (s[n] == "visible") == out and not (not out and s[n] == "behindNotch"): bad[n] = (w, s.get(n))
    return bad


def rest(what, seconds=30):
    """The menu bar comes to rest as asked, and is still so three seconds later."""
    t = time.time()
    while True:
        if not misplaced():
            took = time.time() - t; time.sleep(3)
            if not misplaced(): slow[what] = max(slow.get(what, 0), round(took, 1)); return
        if time.time() - t > seconds: check(False, f"round {len(log)}: after {what} every item is where it was put", f"{misplaced()} notch={notch} last={log[-6:]}"); return explain()


def opened(name):
    try: return open(f"/tmp/bar-{name}.log").read().count("open")
    except OSError: return 0


def place():
    n = rng.choice(NAMES); want[n] = rng.choice([w for w in ("menubar", "spill", "hidden") if w != want[n]]); run(X, "place", n, want[n]); return f"{n} to {want[n]}"


def menu():
    n = rng.choice(NAMES); before = opened(n); t = time.time(); run(X, "click", n)
    check(wait(lambda: opened(n) > before, 15, 0.2), f"round {len(log)}: {n}'s menu opens", f"{want[n]} notch={notch} last={log[-6:]}"); slow["a menu opens"] = max(slow.get("a menu opens", 0), round(time.time() - t, 1))
    key(53); time.sleep(1); return f"menu of {n}"


def panel():
    for hold in rng.sample([0.05, 0.15, 0.25, 0.6, 1.5], 3): run(X, "show"); time.sleep(hold); key(53)
    time.sleep(0.6); run(X, "show"); check(wait(lambda: [w for w in windows("Spill") if w["w"] > 300 and w["h"] > 60], 6), f"round {len(log)}: the panel opens", log[-6:]); key(53); time.sleep(0.6)
    check(not [w for w in windows("Spill") if w["w"] > 300 and w["h"] > 60], f"round {len(log)}: the panel closes", log[-6:]); return "panel"


def settings():
    run(X, "settings"); check(wait(lambda: big("Spill"), 10), f"round {len(log)}: Settings opens")
    script('tell application "System Events" to tell process "Spill" to click (first button of (first window whose subrole is "AXStandardWindow") whose subrole is "AXCloseButton")')
    check(wait(lambda: not big("Spill"), 6), f"round {len(log)}: Settings closes"); return "settings"


def restart_app():
    n = rng.choice(NAMES); run("pkill", "-x", n); time.sleep(rng.choice([0.3, 2, 4])); start(n); time.sleep(3); return f"{n} restarts"


def crowd():
    more = [f"Crowded Item {i:02}" for i in range(14)]
    for n in more: start(n)
    time.sleep(6); run(X, "show"); time.sleep(1); key(53); check(pids("Spill"), "Spill survives a crowd")
    for n in more: run("pkill", "-x", n)
    time.sleep(4); return "a crowd came and went"


def display():
    """An external display comes or goes: the notch is there or not, and the display changes its size."""
    global notch
    notch = not notch; run("defaults", "write", ID, "debugFakeNotch", "-bool", "YES" if notch else "NO"); mode(); return "back on the notch" if notch else "external display"


def mode():
    d = Quartz.CGMainDisplayID(); now = Quartz.CGDisplayModeGetWidth(Quartz.CGDisplayCopyDisplayMode(d))
    modes = [m for m in Quartz.CGDisplayCopyAllDisplayModes(d, None) or [] if 1024 <= Quartz.CGDisplayModeGetWidth(m) <= 2560 and Quartz.CGDisplayModeGetWidth(m) != now]
    if modes:
        e, c = Quartz.CGBeginDisplayConfiguration(None); Quartz.CGConfigureDisplayWithDisplayMode(c, d, rng.choice(modes), None); Quartz.CGCompleteDisplayConfiguration(c, Quartz.kCGConfigureForSession)
    time.sleep(3)


def sleep():
    run("pmset", "displaysleepnow"); time.sleep(rng.choice([2, 6])); run("caffeinate", "-u", "-t", "2"); time.sleep(3); return "the display slept"


def relaunch():
    check(quit_app("Spill"), f"round {len(log)}: Spill quits"); time.sleep(1); launch(); return "Spill restarts"


def launch():
    run("open", "-g", "--stderr", "/tmp/spill.log", APP); check(wait(lambda: pids("Spill"), 15), "Spill starts"); time.sleep(4); samples.append(None)


def measure():
    p = pids("Spill")
    if not p: return check(False, f"round {len(log)}: Spill is running", log[-6:])
    samples.append(dict(memory_mb=int(run("ps", "-o", "rss=", "-p", p[0])[1]) / 1024, threads=len(run("ps", "-M", "-p", p[0])[1].splitlines()) - 1, files=len(run("lsof", "-p", p[0])[1].splitlines())))


def grown(run_):
    """Median of the middle third against median of the last, within one launch."""
    n = len(run_); mid, last = run_[n // 3:2 * n // 3], run_[-(n // 3):]
    return {k: round(statistics.median(s[k] for s in last) - statistics.median(s[k] for s in mid), 1) for k in GROWTH}


say("system", platform.mac_ver()[0], "seed", SEED, "minutes", MINUTES)
shutil.rmtree(APP, ignore_errors=True); run("ditto", "-x", "-k", "Spill.zip", "/Applications")
for service in ("kTCCServiceAccessibility", "kTCCServiceScreenCapture"):
    run("sudo", "sqlite3", "/Library/Application Support/com.apple.TCC/TCC.db", "INSERT OR REPLACE INTO access (service,client,client_type,auth_value,auth_reason,auth_version,indirect_object_identifier,flags) "
        f"VALUES ('{service}','{ID}',0,2,4,1,'UNUSED',0);")
for k, v in (("debugFakeNotch", "YES"), ("welcomeDone", "YES"), ("autoUpdate", "NO")): run("defaults", "write", ID, k, "-bool", v)
run("defaults", "write", ID, "whatsNewSeen", plistlib.load(open(APP + "/Contents/Info.plist", "rb"))["CFBundleShortVersionString"])
say(run("swiftc", "-O", "bar.swift", "-o", "/tmp/bar", timeout=300)[2][:300])
for n in NAMES + [f"Crowded Item {i:02}" for i in range(14)]: make(n)
for n in NAMES: start(n); time.sleep(0.7)
time.sleep(3); launch(); time.sleep(4); allow_pictures(); rest("the start")

# The last third stays in one launch, so that growth over time can be seen.
end = time.time() + MINUTES * 60; ways = [place] * 5 + [menu] * 4 + [panel] * 3 + [settings] * 2 + [restart_app] * 3 + [display] * 2 + [crowd, sleep, mode]
while time.time() < end and len(wrong) < 8:
    act = relaunch if rng.random() < 0.05 and time.time() < end - MINUTES * 40 else rng.choice(ways)
    try: log.append(act() or act.__name__)
    except Exception as e: check(False, f"round {len(log)}: {act.__name__} ran", repr(e)); log.append(act.__name__)
    rest(act.__name__); measure()
    if wrong and len(wrong) == 1: picture("first-failure")

last = samples[len(samples) - 1 - samples[::-1].index(None) + 1:]
say(f"{len(log)} rounds; slowest:", slow); say("last launch:", len(last), "rounds; memory", [round(x["memory_mb"]) for x in last[::4]], "to", last[-1:])
check(len(log) >= 25, "enough rounds ran", len(log))
if len(last) >= 9: g = grown(last); check(all(g[k] <= GROWTH[k] for k in GROWTH), "nothing keeps growing", g)
check(quit_app("Spill"), "it quits at the end"); time.sleep(3)
s = states(); check(all(s[n] in ("visible", "behindNotch") for n in NAMES), "every item is back after quitting", s)
try: say("".join(l.split("] ", 1)[-1] for l in open("/tmp/spill.log", errors="replace") if "Spill: " in l)[-9000:])
except OSError as e: say(e)
finish("spill")
