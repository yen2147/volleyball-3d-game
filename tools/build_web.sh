#!/bin/sh
# Build the Web export into build/web (font subset → import → export).
set -e
cd "$(dirname "$0")/.."
python3 tools/build_font.py
godot --headless --import >/dev/null 2>&1 || true
rm -rf build/web && mkdir -p build/web
godot --headless --export-release "Web" build/web/index.html 2>&1 | grep -iE "error" || true
test -f build/web/index.pck
# cache-bust the game data: browsers / iOS keep index.pck for a while after a redeploy
python3 - <<'PY'
import hashlib, json, os, re
d = "build/web"
pck = open(f"{d}/index.pck", "rb").read()
name = "index-%s.pck" % hashlib.sha1(pck).hexdigest()[:10]
os.rename(f"{d}/index.pck", f"{d}/{name}")
html = open(f"{d}/index.html", encoding="utf-8").read()
m = re.search(r"GODOT_CONFIG = (\{.*?\});", html)
cfg = json.loads(m.group(1))
cfg["mainPack"] = name
cfg["fileSizes"] = {name if k == "index.pck" else k: v for k, v in cfg["fileSizes"].items()}
html = html[:m.start(1)] + json.dumps(cfg, separators=(",", ":"), ensure_ascii=False) + html[m.end(1):]
open(f"{d}/index.html", "w", encoding="utf-8").write(html)
print("main pack:", name)
PY
touch build/web/.nojekyll
ls -la build/web
