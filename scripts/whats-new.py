#!/usr/bin/env python3
"""Writes Resources/WhatsNew.json (what the app shows once after an update): the bold sentence of each entry in
CHANGELOG.md and CHANGELOG.zh.md, newest release first. Run by scripts/build-app.sh."""
import json, pathlib, re

root = pathlib.Path(__file__).resolve().parent.parent


def parse(name):
    out, version = {}, None
    for line in (root / name).read_text(encoding="utf-8").splitlines():
        if m := re.match(r"## ([\d.]+)", line):
            version = m[1]
        elif version and (m := re.match(r"- \*\*(.+?)\*\*", line)):
            out.setdefault(version, []).append(m[1])
    return out


en, zh = parse("CHANGELOG.md"), parse("CHANGELOG.zh.md")
entries = [{"version": v, "en": en[v], "zh": zh.get(v, [])} for v in en]
(root / "Resources/WhatsNew.json").write_text(json.dumps(entries, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
