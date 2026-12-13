#!/usr/bin/env python3
"""Subset Noto Sans TC (OFL) to the characters used by the game.

Scans every .gd / .tscn / .cfg file for characters and writes two static
instances (medium and black weight) to assets/fonts/. Source font is
downloaded once to tools/.cache/ (not committed).
"""
import os, pathlib, re, sys, urllib.request
from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

ROOT = pathlib.Path(__file__).resolve().parent.parent
CACHE = ROOT / "tools" / ".cache"
SRC = CACHE / "NotoSansTC-VF.ttf"
URL = "https://raw.githubusercontent.com/google/fonts/main/ofl/notosanstc/NotoSansTC%5Bwght%5D.ttf"

def main():
    CACHE.mkdir(parents=True, exist_ok=True)
    if not SRC.exists():
        alt = pathlib.Path("/tmp/fonts/NotoSansTC.ttf")
        if alt.exists():
            SRC.write_bytes(alt.read_bytes())
        else:
            urllib.request.urlretrieve(URL, SRC)
    chars = set(chr(c) for c in range(0x20, 0x7F))
    chars |= set("·…—–、。，！？：；「」『』（）《》〈〉【】％＋－×÷○●◆◇★☆→←↑↓▲▼▶◀♪✓✔✕")
    for p in ROOT.rglob("*"):
        if p.suffix in (".gd", ".tscn", ".cfg", ".md") and ".cache" not in p.parts and ".godot" not in p.parts:
            if p.suffix == ".md" and p.name != "CREDITS.md":
                continue
            chars |= set(p.read_text(encoding="utf-8", errors="ignore"))
    chars = {c for c in chars if ord(c) >= 0x20}
    text = "".join(sorted(chars))
    out_dir = ROOT / "assets" / "fonts"
    out_dir.mkdir(parents=True, exist_ok=True)
    for name, wght in (("ui_medium", 500), ("ui_black", 850)):
        f = TTFont(SRC)
        f = instancer.instantiateVariableFont(f, {"wght": wght})
        opts = subset.Options()
        opts.layout_features = ["*"]
        opts.name_IDs = ["*"]
        opts.notdef_outline = True
        opts.hinting = False
        sub = subset.Subsetter(opts)
        sub.populate(text=text)
        sub.subset(f)
        dst = out_dir / f"{name}.ttf"
        f.save(dst)
        print(dst, os.path.getsize(dst), "bytes,", len(chars), "chars")

if __name__ == "__main__":
    main()
