#!/usr/bin/env python3
"""Regenerate releases/apps.json requirements from each app's own quantum-requirements.json.

Usage: scripts/sync-apps-json.py [--check]   (then `make sync` copies it into PortalCore resources)
Sibling repos are found next to QuantumPortal. Without changes nothing is written; with changes `sequence`
is bumped and `generatedAt` refreshed. --check exits 1 when apps.json differs from the apps' files.
"""
import json, sys, datetime, pathlib
root = pathlib.Path(__file__).resolve().parents[1]
suite = root.parent
SOURCES = {"qis": "QuantumImageStudio/src/app/Sources/QISCore", "qu": "QuantumUpscaler/src/app/Sources/QUCore",
           "qmc": "QuantumMusicComposer/src/app/Sources/QMCCore"}
path = root / "releases/apps.json"
cat = json.loads(path.read_bytes())
changed = False
for app in cat["apps"]:
    src = SOURCES.get(app["appId"])
    if not src: continue
    f = suite / src / "Resources/quantum-requirements.json"
    if not f.exists(): print("skip (no sibling repo):", app["appId"]); continue
    models = json.loads(f.read_text())["models"]
    if app["requirements"] != models:
        app["requirements"] = models; changed = True; print("updated", app["appId"])
if "--check" in sys.argv: sys.exit(1 if changed else 0)
if changed:
    cat["sequence"] += 1
    cat["generatedAt"] = datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    path.write_bytes(json.dumps(cat, sort_keys=True, separators=(",", ":"), ensure_ascii=False).encode())
    print("sequence ->", cat["sequence"])
