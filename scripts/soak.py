#!/usr/bin/env python3
"""Uses the built Spill over and over, about a minute, and fails on what only repetition shows.

    python3 scripts/soak.py                 the packaged version in dist/, else build/Spill.app
    python3 scripts/soak.py --app X.app     that one (also a .zip or .dmg)

Part of the release gate (`stability:` in .ship.yaml). Safe to run on a Mac in use: no window on any display, nothing in
the menu bar moves, no setting is written, the running Spill is left alone. What does move the menu bar (tucking, menus,
displays, sleep) runs on clean machines: scripts/mac-check/."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import plistlib
import statistics
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REPORTS = [Path.home() / "Library/Logs/DiagnosticReports", Path("/Library/Logs/DiagnosticReports")]
GROWTH = {"memoryMB": 15, "threads": 6, "files": 6, "ports": 60}      # from a third of the way in to the end
SLOWEST = {"slowestOpenS": 1.0, "slowestReadS": 8.0, "slowestQuitS": 4.0}
COUNTS = {"notShown": "the panel did not open", "notClosed": "the panel did not close", "wrongHeight": "the panel kept the wrong height",
          "closeCalls": "a window did not report its closing exactly once", "emptyReads": "the menu bar was read as empty",
          "launchFailures": "a copy did not start and quit cleanly", "windowsLeft": "closed windows were never released"}


def growth(samples: list[dict]) -> dict:
    """How much each number rose, median of the middle third against median of the last: one spike is not a leak."""
    n = len(samples)
    middle, last = samples[n // 3:max(n // 3 + 1, 2 * n // 3)], samples[-max(1, n // 3):]
    return {k: round(statistics.median(s[k] for s in last) - statistics.median(s[k] for s in middle), 1) for k in GROWTH}


def verdict(r: dict) -> list[str]:
    """What is wrong with one finished run of `spill soak`; empty when it is fine."""
    if r.get("stuck"):
        return [f"it hung ({r['stuck']})"]
    if "panels" not in r:
        return ["it gave no result"]
    bad = [f"only {r[k]} {k} ran" for k, least in {"panels": 20, "settings": 9, "guides": 3, "news": 3, "reads": 3, "launches": 3}.items() if r[k] < least]
    bad += [f"{what} ({r[k]} times)" for k, what in COUNTS.items() if r[k]]
    bad += [f"{k} was {r[k]:.1f} s" for k, most in SLOWEST.items() if r[k] > most]
    if len(r["samples"]) < 6:
        bad.append("too few measurements")
    else:
        bad += [f"{k} grew by {v}" for k, v in growth(r["samples"]).items() if v > GROWTH[k]]
    return bad


def crashes(since: float) -> list[str]:
    """New crash and hang reports. The user's own running Spill counts as well: a crash is a crash."""
    return [f.name for d in REPORTS if d.is_dir() for f in d.glob("[Ss]pill*") if f.stat().st_mtime >= since]


def unpack(source: Path, into: Path) -> Path:
    """A copy of the app out of what ships."""
    app = into / "Spill.app"
    if source.suffix == ".zip":
        subprocess.run(["ditto", "-x", "-k", source, into], check=True)
    elif source.suffix == ".dmg":
        point = into / "image"
        subprocess.run(["hdiutil", "attach", "-quiet", "-nobrowse", "-noautoopen", "-readonly", "-mountpoint", point, source], check=True)
        try:
            subprocess.run(["ditto", point / "Spill.app", app], check=True)
        finally:
            subprocess.run(["hdiutil", "detach", "-quiet", point])
    else:
        subprocess.run(["ditto", source, app], check=True)
    subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
    return app


def newest() -> Path:
    version = plistlib.loads((ROOT / "Resources/Info.plist").read_bytes())["CFBundleShortVersionString"]
    dmg = ROOT / f"dist/Spill-{version}.dmg"
    return dmg if dmg.exists() else ROOT / "build/Spill.app"


def commands(exe: Path, env: dict, work: Path, rounds: int = 12) -> list[str]:
    """The command line, two at a time, with a caller that leaves in the middle and with bad arguments."""
    bad: list[str] = []

    def call(*args, timeout=20):
        try:
            return subprocess.run([exe, *args], capture_output=True, env=env, timeout=timeout)
        except subprocess.TimeoutExpired:
            bad.append(f"`spill {args[0]}` did not answer in {timeout} s")

    def listing(_):
        r = call("list", "--json")
        try:
            if r and (r.returncode or not json.loads(r.stdout)["items"]):
                bad.append("`spill list` found nothing")
        except (ValueError, KeyError):
            bad.append("`spill list --json` is not JSON")

    with ThreadPoolExecutor(2) as pool:
        list(pool.map(listing, range(rounds)))
    p = subprocess.Popen([exe, "list", "--json"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env=env)
    p.stdout.close()
    try:
        p.wait(20)
    except subprocess.TimeoutExpired:
        p.kill(); bad.append("`spill list` hangs when its reader leaves")
    for args in (["nonsense"], ["place"], ["place", "no such item at all", "spill"], ["click"], ["render"]):
        r = call(*args)
        if r and r.returncode not in (1, 2):
            bad.append(f"`spill {' '.join(args)}` ended with {r.returncode}")
    for page in (["--panel"], ["--settings", "--page", "items"], ["--welcome", "--step", "1"]):
        seen = set()
        for i in range(3):
            out = work / f"{page[0][2:]}{i}.png"
            r = call("render", str(out), "--demo", "--light", *page)
            seen.add(hashlib.sha256(out.read_bytes()).hexdigest() if r and r.returncode == 0 and out.exists() else f"failed {i}")
        if len(seen) != 1:
            bad.append(f"drawing {page[0][2:]} three times gave {len(seen)} different pictures")
    return bad


def soak(exe: Path, env: dict, seconds: int, seed: int) -> dict:
    try:
        r = subprocess.run([exe, "soak", "--seconds", str(seconds), "--seed", str(seed)], capture_output=True, text=True, env=env, timeout=seconds * 2 + 60)
    except subprocess.TimeoutExpired:
        return {"stuck": "no answer at all"}
    try:
        return json.loads(r.stdout)
    except ValueError:
        return {"error": f"exit {r.returncode}: {(r.stderr or '')[-300:]}"}


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    p.add_argument("--app", type=Path)
    p.add_argument("--seconds", type=int, default=40)
    p.add_argument("--seed", type=int, default=int(time.time()) % 100_000)
    a = p.parse_args()
    source, started = a.app or newest(), time.time()
    print(f"using {source} over and over, seed {a.seed}", flush=True)
    with tempfile.TemporaryDirectory(prefix="spill-soak-") as tmp:
        work = Path(tmp).resolve()
        (work / "home").mkdir()
        exe = unpack(source, work) / "Contents/MacOS/Spill"
        env = {**os.environ, "CFFIXED_USER_HOME": str(work / "home"), "SPILL_LANG": "en"}
        if b"unknown command" in subprocess.run([exe, "soak", "--seconds", "0", "--check"], capture_output=True, env=env).stderr:
            print("FAILED: this build has no `spill soak` (0.4.0 and older); package the current version first")
            return 1
        with ThreadPoolExecutor(2) as pool:
            run, cli = pool.submit(soak, exe, env, a.seconds, a.seed), pool.submit(commands, exe, env, work)
            r, bad = run.result(), cli.result()
    bad = verdict(r) + bad
    time.sleep(3)       # a crash report takes a moment to be written
    bad += [f"crash report: {f}" for f in crashes(started)]
    samples = r.pop("samples", [])
    print(json.dumps(r, sort_keys=True))
    if len(samples) >= 6:
        print("growth", growth(samples), "| at the end", samples[-1])
    print("FAILED: " + "; ".join(bad) if bad else "stability: fine")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
