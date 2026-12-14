#!/usr/bin/env python3
"""Generate the layered anime-style bust portraits (立繪) used by the special-move cut-ins.

Every layer is drawn as SVG in light greys (so the game can tint it with Modulate:
skin tone, hair colour, team colours) and rendered to PNG with resvg (open source).
Run: python3 tools/portrait/make_portraits.py   (pip install resvg-py)
Output: assets/portraits/*.png
"""
import math, os, random, sys
import resvg_py

W, H = 600, 720
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "portraits")
LINE = "#2a2230"
SH = "#b9bccb"      # shadow grey (multiplied by the tint)
SH2 = "#d9dbe5"
HI = "#ffffff"


def svg(body):
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">{body}</svg>'


def render(name, body, scale=1.0):
    png = resvg_py.svg_to_bytes(svg_string=svg(body), width=int(W * scale), height=int(H * scale))
    with open(os.path.join(OUT, name + ".png"), "wb") as f:
        f.write(bytes(png))


def poly(pts):
    return "M " + " L ".join(f"{x:.1f} {y:.1f}" for x, y in pts) + " Z"


# ------------------------------------------------------------------ head ---
HEAD_C = (300, 255)
FACE = "M 212 200 C 206 262, 222 318, 262 360 C 280 380, 296 394, 312 392 C 330 388, 352 362, 372 335 C 392 300, 398 250, 392 196 Z"


def skin_layer():
    b = []
    # neck + shoulders skin (under the jersey)
    b.append(f'<path d="M 262 340 L 258 430 Q 300 456 344 428 L 340 336 Z" fill="{HI}" stroke="{LINE}" stroke-width="4"/>')
    b.append(f'<path d="M 262 352 Q 300 392 340 350 L 341 392 Q 300 414 260 392 Z" fill="{SH}"/>')
    # ears
    b.append(f'<path d="M 214 248 C 196 238, 188 262, 196 282 C 202 298, 214 300, 220 296 Z" fill="{HI}" stroke="{LINE}" stroke-width="4"/>')
    b.append(f'<path d="M 388 244 C 404 234, 412 258, 404 280 C 398 294, 388 296, 382 292 Z" fill="{SH2}" stroke="{LINE}" stroke-width="4"/>')
    # face
    b.append(f'<path d="{FACE}" fill="{HI}" stroke="{LINE}" stroke-width="5" stroke-linejoin="round"/>')
    # cel shadow on the far cheek + under the hair line
    b.append(f'<path d="M 360 210 C 372 260, 370 310, 340 352 C 356 344, 372 332, 380 312 C 394 276, 396 236, 392 200 Z" fill="{SH}"/>')
    b.append(f'<path d="M 214 200 C 260 226, 340 228, 392 198 L 392 232 C 340 250, 262 250, 214 236 Z" fill="{SH2}"/>')
    # blush
    b.append('<ellipse cx="246" cy="318" rx="20" ry="7" fill="#ff8a8a" opacity="0.35"/>')
    b.append('<ellipse cx="352" cy="314" rx="16" ry="6" fill="#ff8a8a" opacity="0.30"/>')
    return "".join(b)


def face_layer():
    b = []
    # brows: angled down towards the middle (fired up)
    b.append(f'<path d="M 222 238 Q 248 222 282 246 L 280 254 Q 250 236 224 248 Z" fill="{LINE}"/>')
    b.append(f'<path d="M 384 232 Q 356 218 322 242 L 324 250 Q 354 232 382 242 Z" fill="{LINE}"/>')
    for (cx, cy, mirror) in [(254, 282, 1), (350, 278, -1)]:
        # upper lid: thick lash line with a flick
        fx = cx - 36 * mirror
        b.append(f'<path d="M {fx} {cy-2} Q {cx-10*mirror} {cy-32} {cx+32*mirror} {cy-12} L {cx+34*mirror} {cy-6} Q {cx-6*mirror} {cy-22} {fx+4*mirror} {cy+4} Z" fill="{LINE}"/>')
        # lower lid hint
        b.append(f'<path d="M {cx-20} {cy+19} Q {cx} {cy+24} {cx+20} {cy+18}" stroke="{LINE}" stroke-width="2.5" fill="none" opacity="0.7"/>')
    # nose + mouth (confident grin)
    b.append(f'<path d="M 306 300 L 300 326 L 310 328" stroke="{LINE}" stroke-width="3" fill="none" stroke-linecap="round"/>')
    b.append(f'<path d="M 270 348 Q 300 366 336 344 Q 330 368 302 372 Q 278 370 270 348 Z" fill="#7a2630" stroke="{LINE}" stroke-width="3.5" stroke-linejoin="round"/>')
    b.append('<path d="M 274 350 Q 300 362 332 347 L 330 354 Q 302 364 278 356 Z" fill="#ffffff"/>')
    return "".join(b)


def eye_white_layer():
    b = []
    for (cx, cy) in [(254, 282), (350, 278)]:
        b.append(f'<path d="M {cx-30} {cy-6} Q {cx} {cy-28} {cx+30} {cy-10} Q {cx+26} {cy+20} {cx} {cy+22} Q {cx-24} {cy+18} {cx-30} {cy-6} Z" fill="#ffffff"/>')
    return "".join(b)


def iris_layer():
    b = []
    for (cx, cy) in [(258, 282), (346, 278)]:
        b.append(f'<ellipse cx="{cx}" cy="{cy}" rx="15" ry="19" fill="#d8d8e8" stroke="{LINE}" stroke-width="2.5"/>')
        b.append(f'<ellipse cx="{cx}" cy="{cy-6}" rx="14" ry="10" fill="#9a9ab0"/>')
        b.append(f'<ellipse cx="{cx}" cy="{cy+2}" rx="7" ry="9" fill="{LINE}"/>')
    return "".join(b)


def eye_shine_layer():
    b = []
    for (cx, cy) in [(258, 282), (346, 278)]:
        b.append(f'<circle cx="{cx-6}" cy="{cy-8}" r="5.5" fill="#ffffff"/>')
        b.append(f'<circle cx="{cx+6}" cy="{cy+8}" r="2.5" fill="#ffffff"/>')
    return "".join(b)


# ------------------------------------------------------------------ hair ---
def spikes(cx, cy, rx, ry, a0, a1, n, length, rnd, jitter=0.25, curl=0.0):
    """Ring of anime hair spikes between angles a0..a1 (degrees, 0 = right, 90 = down)."""
    pts = []
    for i in range(n + 1):
        t = i / n
        a = math.radians(a0 + (a1 - a0) * t)
        base = (cx + math.cos(a) * rx, cy + math.sin(a) * ry)
        pts.append(base)
        if i < n:
            am = math.radians(a0 + (a1 - a0) * (t + 0.5 / n) + curl)
            L = length * (1.0 + rnd.uniform(-jitter, jitter))
            tip = (cx + math.cos(am) * (rx + L), cy + math.sin(am) * (ry + L))
            pts.append(tip)
    return pts


def bangs(xs, top, bottom, rnd, sway=0.0, width=58):
    """Curved, overlapping fringe locks hanging from the crown."""
    out = []
    for i, x in enumerate(xs):
        ln = bottom + rnd.uniform(-18, 16) - (10 if i in (0, len(xs) - 1) else 0)
        tip = x + sway + rnd.uniform(-8, 8)
        mid = (top + ln) / 2
        l, r = x - width / 2, x + width / 2
        out.append(f"M {l:.1f} {top} C {l - 4:.1f} {mid:.1f}, {tip - width * 0.18:.1f} {ln - 34:.1f}, {tip:.1f} {ln:.1f} "
                   f"C {tip + width * 0.12:.1f} {ln - 40:.1f}, {r + 2:.1f} {mid:.1f}, {r:.1f} {top} Z")
    return out


STYLES = {
    0: dict(n=13, length=58, jitter=0.3, curl=8, bang_bottom=262, sway=10),     # spiky ace
    1: dict(n=18, length=26, jitter=0.2, curl=0, bang_bottom=232, sway=0),      # short neat
    2: dict(n=10, length=70, jitter=0.25, curl=24, bang_bottom=250, sway=26),   # swept wild
    3: dict(n=12, length=44, jitter=0.35, curl=-10, bang_bottom=284, sway=-8),  # long fringe
}


def hair_layers(style):
    p = STYLES[style]
    rnd = random.Random(40 + style)
    back = spikes(302, 214, 104, 104, 140, 400, p["n"], p["length"], rnd, p["jitter"], p["curl"])
    back_d = poly(back)
    b = [f'<path d="{back_d}" fill="{SH2}" stroke="{LINE}" stroke-width="5" stroke-linejoin="round"/>']
    b.append(f'<path d="{back_d}" fill="{SH}" transform="translate(10 12) scale(0.97)" opacity="0.55"/>')
    back_svg = "".join(b)
    # front: crown cap + fringe locks
    f = []
    cap = "M 196 236 C 190 150, 250 112, 306 112 C 370 112, 416 156, 406 236 C 380 196, 250 190, 196 236 Z"
    f.append(f'<path d="{cap}" fill="{HI}"/>')
    locks = bangs([224, 262, 300, 338, 376], 170, p["bang_bottom"], rnd, p["sway"])
    for d in locks:
        f.append(f'<path d="{d}" fill="{HI}" stroke="{LINE}" stroke-width="4.5" stroke-linejoin="round"/>')
    # cover the lock seams at the top, then shading and shine
    f.append(f'<path d="M 200 228 C 196 160, 250 124, 306 124 C 366 124, 410 162, 402 228 C 380 200, 250 194, 200 228 Z" fill="{HI}"/>')
    f.append(f'<path d="M 330 130 C 376 140, 404 176, 402 226 C 384 206, 364 200, 344 198 C 356 176, 350 150, 330 130 Z" fill="{SH2}"/>')
    f.append('<path d="M 236 160 Q 280 138 328 150 Q 284 152 244 172 Z" fill="#ffffff" opacity="0.9"/>')
    f.append(f'<path d="M 236 160 Q 280 138 328 150" stroke="{SH}" stroke-width="3" fill="none" opacity="0.6"/>')
    return back_svg, "".join(f)


# ---------------------------------------------------------------- jersey ---
def jersey_layer():
    b = ['<g transform="translate(0 -26)">']
    torso = "M 58 790 C 60 660, 76 572, 128 516 C 168 482, 226 466, 264 446 L 300 486 L 338 444 C 376 466, 432 482, 472 516 C 524 572, 540 660, 542 790 Z"
    b.append(f'<path d="{torso}" fill="{HI}" stroke="{LINE}" stroke-width="5" stroke-linejoin="round"/>')
    # fold shadows
    b.append(f'<path d="M 380 476 C 470 512, 530 600, 536 790 L 452 790 C 450 620, 430 560, 380 476 Z" fill="{SH}"/>')
    b.append(f'<path d="M 120 560 C 150 600, 170 650, 176 790 L 160 790 C 150 660, 136 610, 120 560 Z" fill="{SH2}"/>')
    b.append(f'<path d="M 300 486 L 296 790" stroke="{SH}" stroke-width="5" opacity="0.5"/>')
    # arm creases so the silhouette reads as shoulders + arms
    b.append(f'<path d="M 150 580 C 160 640, 164 700, 160 790" stroke="{LINE}" stroke-width="4" fill="none"/>')
    b.append(f'<path d="M 452 580 C 442 640, 438 700, 442 790" stroke="{LINE}" stroke-width="4" fill="none"/>')
    b.append('</g>')
    return "".join(b)


def trim_layer():
    b = ['<g transform="translate(0 -26)">']
    # V collar
    b.append(f'<path d="M 252 446 L 300 506 L 350 444 L 340 440 L 300 486 L 262 442 Z" fill="{HI}" stroke="{LINE}" stroke-width="3.5" stroke-linejoin="round"/>')
    # shoulder stripes
    b.append(f'<path d="M 120 540 C 150 500, 190 482, 232 470 L 238 484 C 196 496, 160 516, 134 552 Z" fill="{HI}" stroke="{LINE}" stroke-width="3"/>')
    b.append(f'<path d="M 480 540 C 450 500, 410 482, 370 472 L 364 486 C 404 496, 440 516, 466 552 Z" fill="{SH2}" stroke="{LINE}" stroke-width="3"/>')
    b.append('</g>')
    return "".join(b)


def main():
    os.makedirs(OUT, exist_ok=True)
    render("skin", skin_layer())
    render("eyes", eye_white_layer())
    render("face", face_layer())
    render("iris", iris_layer())
    render("shine", eye_shine_layer())
    render("jersey", jersey_layer())
    render("trim", trim_layer())
    for s in STYLES:
        back, front = hair_layers(s)
        render(f"hair_back_{s}", back)
        render(f"hair_front_{s}", front)
    print("portraits written to", os.path.abspath(OUT))


if __name__ == "__main__":
    main()
