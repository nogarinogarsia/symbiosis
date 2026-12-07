"""웹 빌드(build/web)를 GitHub Pages용 폴더로 정리한다.

    python godot/web/make_pages.py <build/web> <출력 폴더>

출력:
  <출력>/index.html          컴퓨터용 (가로 화면)
  <출력>/mobile/index.html   모바일용 (세로 화면, 컴퓨터에서 열면 휴대폰 크기 틀)
  두 페이지는 같은 index.wasm / index.pck 를 함께 쓴다 (한 번만 내려받음).
"""
import hashlib
import gzip
import json
import os
import shutil
import sys

src, dst = sys.argv[1], sys.argv[2]
os.makedirs(os.path.join(dst, "mobile"), exist_ok=True)
export_names = {"index.html", "index.js", "index.wasm", "index.pck", "index.png", "index.icon.png", "index.apple-touch-icon.png", "index.audio.worklet.js", "index.audio.position.worklet.js"}
for name in sorted(export_names):
    source = os.path.join(src, name)
    if os.path.isfile(source):
        shutil.copy2(source, os.path.join(dst, name))
here = os.path.dirname(os.path.abspath(__file__))
shutil.copy2(os.path.join(here, "..", "assets", "ui", "logo.png"), os.path.join(dst, "logo.png"))

# GitHub Pages 파일 하나 100MB 제한: .pck를 95MB씩 나눔 (shell.html이 받아서 합침)
CHUNK = 95 * 1000 * 1000
pck = os.path.join(dst, "index.pck")
data = open(pck, "rb").read()
digest = hashlib.sha256(data).hexdigest()
parts = []
compressed_parts = []
for stale in os.listdir(dst):
    if stale.startswith("index.pck."):
        os.remove(os.path.join(dst, stale))
for i in range(0, len(data), CHUNK):
    name = "index.pck.%d" % (i // CHUNK)
    open(os.path.join(dst, name), "wb").write(data[i:i + CHUNK])
    parts.append({"url": name + "?v=" + digest[:12], "size": len(data[i:i + CHUNK])})
    compressed = gzip.compress(data[i:i + CHUNK], compresslevel=6, mtime=0)
    open(os.path.join(dst, name + ".gz"), "wb").write(compressed)
    compressed_parts.append({"url": name + ".gz?v=" + digest[:12], "size": len(data[i:i + CHUNK]), "transfer_size": len(compressed)})
os.remove(pck)
wasm_size = os.path.getsize(os.path.join(dst, "index.wasm"))
wasm = open(os.path.join(dst, "index.wasm"), "rb").read()
wasm_gz = gzip.compress(wasm, compresslevel=6, mtime=0)
open(os.path.join(dst, "index.wasm.gz"), "wb").write(wasm_gz)
# Godot's loader expects a Response; keep its streaming WebAssembly compilation.
# Fail explicitly if a future export template changes this integration point.
loader_path = os.path.join(dst, "index.js")
loader = open(loader_path, encoding="utf-8").read()
needle = 'loadPromise = preloader.loadPromise(`${loadPath}.wasm`, size, true);'
assert loader.count(needle) == 1, "Godot WASM loader changed; review compressed loader integration"
loader = loader.replace(needle, '''loadPromise = (typeof DecompressionStream !== 'undefined')
                ? fetch(`${loadPath}.wasm.gz`).then(function (response) {
                    if (!response.ok) throw new Error('WASM download failed: ' + response.status);
                    return new Response(response.body.pipeThrough(new DecompressionStream('gzip')), {headers: {'Content-Type': 'application/wasm'}});
                }).catch(function () { return preloader.loadPromise(`${loadPath}.wasm`, size, true); })
                : preloader.loadPromise(`${loadPath}.wasm`, size, true);''')
open(loader_path, "w", encoding="utf-8").write(loader)
inject = "<script>window.NYANG_PACK_PARTS = %s; window.NYANG_COMPRESSED_PARTS = %s; window.NYANG_WASM_SIZE = %d;</script>\n" % (json.dumps(parts), json.dumps(compressed_parts), wasm_size)

html = open(os.path.join(src, "index.html"), encoding="utf-8").read()
html = html.replace("</head>", inject + "\t</head>", 1)
loader_version = hashlib.sha256(loader.encode("utf-8")).hexdigest()[:12]
html = html.replace('src="index.js"', 'src="index.js?v=' + loader_version + '"')
open(os.path.join(dst, "index.html"), "w", encoding="utf-8").write(html)
mobile = html.replace(
    "<script>\n// 모바일 링크",
    "<script>window.NYANG_MOBILE = true; window.NYANG_BASE = '../';</script>\n\t\t<script>\n// 모바일 링크",
    1,
)
assert mobile != html, "shell.html 표시를 찾지 못했어요"
mobile = mobile.replace('src="index.js?', 'src="../index.js?')
mobile = mobile.replace('href="index.icon.png"', 'href="../index.icon.png"').replace('href="index.apple-touch-icon.png"', 'href="../index.apple-touch-icon.png"')
mobile = mobile.replace("<title>MEOW VILLAGE · 냥냥 빌리지</title>", "<title>MEOW VILLAGE · 냥냥 빌리지 (모바일)</title>")
open(os.path.join(dst, "mobile", "index.html"), "w", encoding="utf-8").write(mobile)
open(os.path.join(dst, ".nojekyll"), "w").close()
with open(os.path.join(dst, "release.json"), "w", encoding="utf-8") as release:
    json.dump({"pack_sha256": digest, "pack_size": len(data), "parts": parts, "compressed_parts": compressed_parts, "compressed_size": sum(p["transfer_size"] for p in compressed_parts), "wasm_size": wasm_size, "wasm_compressed_size": len(wasm_gz)}, release, indent=2)
for root, _, files in os.walk(dst):
    for f in files:
        p = os.path.join(root, f)
        mb = os.path.getsize(p) / 1e6
        if mb > 1:
            print("%7.1f MB  %s" % (mb, os.path.relpath(p, dst)))
