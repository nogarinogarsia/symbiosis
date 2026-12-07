"""Prepare an isolated, localhost-only game build without changing play/.

Usage: python godot/web/make_local_preview.py build/challenge-web output/challenge-preview
"""
import json
import pathlib
import shutil
import sys

source, destination = map(pathlib.Path, sys.argv[1:3])
destination.mkdir(parents=True, exist_ok=True)
(destination / "mobile").mkdir(exist_ok=True)
for name in ["index.html", "index.js", "index.wasm", "index.pck", "index.png",
             "index.icon.png", "index.apple-touch-icon.png", "index.audio.worklet.js",
             "index.audio.position.worklet.js"]:
    if (source / name).is_file():
        shutil.copy2(source / name, destination / name)
shutil.copy2(pathlib.Path(__file__).resolve().parents[1] / "assets/ui/logo.png", destination / "logo.png")
html = (source / "index.html").read_text(encoding="utf-8")
marker = "<script>\n// 모바일 링크"
assert marker in html, "Custom shell marker missing"
mobile = html.replace(marker, "<script>window.NYANG_MOBILE = true; window.NYANG_BASE = '../';</script>\n" + marker, 1)
mobile = mobile.replace('src="index.js"', 'src="../index.js"')
for icon in ["index.icon.png", "index.apple-touch-icon.png"]:
    mobile = mobile.replace(f'href="{icon}"', f'href="../{icon}"')
(destination / "mobile/index.html").write_text(mobile, encoding="utf-8")
(destination / "start-local.ps1").write_text(
    'Set-Location -LiteralPath $PSScriptRoot\npython -m http.server 8794 --bind 127.0.0.1\n', encoding="utf-8")
(destination / "README.txt").write_text(
    "LOCAL PREVIEW ONLY - not published\n"
    "Start: powershell -File start-local.ps1\n"
    "Full game: http://127.0.0.1:8794/\n"
    "Desktop minigame demo: http://127.0.0.1:8794/?ui_review=challenge\n"
    "Mobile minigame demo: http://127.0.0.1:8794/mobile/?ui_review=challenge\n"
    "Demo mode uses temporary in-memory progress. Space or hold the paw button.\n",
    encoding="utf-8")
(destination / "local-release.json").write_text(json.dumps({"scope":"localhost-only", "feature":"breeding-minigame", "published":False},indent=2))
print(destination.resolve())
