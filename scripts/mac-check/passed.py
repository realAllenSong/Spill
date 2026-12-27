#!/usr/bin/env python3
"""Exits 0 when "Every macOS, over and over" was green on exactly these sources (part of the release gate)."""
import json
import subprocess
import sys

WHAT = ["Sources", "Package.swift", "Resources/Info.plist", "scripts/build-app.sh", "scripts/mac-check"]


def git(*a):
    return subprocess.run(["git", *a], capture_output=True, text=True)


def main():
    if git("status", "--porcelain", "--", *WHAT).stdout.strip():
        return "uncommitted changes in what the clean Macs would test"
    r = subprocess.run(["gh", "run", "list", "--workflow", "mac-check.yml", "-L", "20", "--json", "headSha,conclusion,url"], capture_output=True, text=True)
    if r.returncode:
        return "no answer from GitHub about the clean-Mac runs: " + r.stderr.strip()[:160]
    for run in json.loads(r.stdout):
        if git("cat-file", "-e", run["headSha"]).returncode:
            git("fetch", "-q", "origin", run["headSha"])
        if git("diff", "--quiet", run["headSha"], "HEAD", "--", *WHAT).returncode == 0:
            print(run["conclusion"] or "still running", run["url"])
            return None if run["conclusion"] == "success" else "the clean-Mac run on these sources is not green"
    return "these sources have not run on clean Macs yet: gh workflow run mac-check.yml"


if __name__ == "__main__":
    why = main()
    if why: print("FAILED:", why)
    sys.exit(1 if why else 0)
