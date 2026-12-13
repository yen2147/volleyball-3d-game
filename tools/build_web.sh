#!/bin/sh
# Build the Web export into build/web (font subset → import → export).
set -e
cd "$(dirname "$0")/.."
python3 tools/build_font.py
godot --headless --import >/dev/null 2>&1 || true
rm -rf build/web && mkdir -p build/web
godot --headless --export-release "Web" build/web/index.html 2>&1 | grep -iE "error" || true
test -f build/web/index.pck
touch build/web/.nojekyll
ls -la build/web
