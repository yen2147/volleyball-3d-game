#!/usr/bin/env python3
"""Procedurally synthesises every sound effect and music loop used by the game.
Output: assets/audio/*.ogg (via ffmpeg/libvorbis). All audio is original."""
import numpy as np, subprocess, pathlib, tempfile, wave

SR = 44100
OUT = pathlib.Path(__file__).resolve().parent.parent / "assets" / "audio"
OUT.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(7)

def t(d): return np.arange(int(SR * d)) / SR
def env(n, a=0.002, d=0.1):
    x = np.arange(n) / SR
    return np.minimum(1, x / max(a, 1e-4)) * np.exp(-x / d)
def noise(d): return rng.uniform(-1, 1, int(SR * d))
def lp(x, cut):
    a = np.exp(-2 * np.pi * cut / SR); y = np.zeros_like(x); s = 0.0
    for i, v in enumerate(x):
        s = (1 - a) * v + a * s; y[i] = s
    return y
def lp_fast(x, cut):
    # vectorised one-pole via scipy-free cumulative trick (approximate with FFT filter)
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    X *= 1 / np.sqrt(1 + (f / cut) ** 2); return np.fft.irfft(X, len(x))
def hp_fast(x, cut):
    X = np.fft.rfft(x); f = np.fft.rfftfreq(len(x), 1 / SR)
    X *= (f / cut) / np.sqrt(1 + (f / cut) ** 2); return np.fft.irfft(X, len(x))
def bp_fast(x, lo, hi): return hp_fast(lp_fast(x, hi), lo)
def norm(x, peak=0.9):
    m = np.max(np.abs(x)) or 1; return x / m * peak
def save(name, x, stereo=False, q=4):
    x = np.clip(x, -1, 1)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as f:
        path = f.name
    data = (x * 32767).astype(np.int16)
    ch = 1
    if stereo:
        ch = 2; data = data.reshape(-1)
    with wave.open(path, "wb") as w:
        w.setnchannels(ch); w.setsampwidth(2); w.setframerate(SR); w.writeframes(data.tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", path, "-c:a", "libvorbis", "-q:a", str(q), str(OUT / f"{name}.ogg")], check=True)
    pathlib.Path(path).unlink()

def thump(freq=120, d=0.25, decay=0.07, sweep=1.8):
    x = t(d); f = freq * (1 + sweep * np.exp(-x / 0.02))
    ph = 2 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * env(len(x), 0.001, decay)

def slap(d=0.25, lo=600, hi=5000, decay=0.03):
    n = noise(d); return bp_fast(n, lo, hi) * env(len(n), 0.0005, decay)

# --- effects -------------------------------------------------------------
save("bump", norm(thump(150, 0.3, 0.06, 1.2) * 0.9 + slap(0.3, 300, 2500, 0.018) * 0.7, 0.8))
save("set_touch", norm(thump(260, 0.2, 0.035, 0.8) * 0.6 + slap(0.2, 800, 4000, 0.012) * 0.6, 0.6))
save("hit_soft", norm(thump(180, 0.3, 0.05, 1.5) * 0.7 + slap(0.3, 500, 6000, 0.03), 0.8))
sp = thump(90, 0.6, 0.12, 2.5) * 1.0 + slap(0.6, 400, 7000, 0.045) * 1.4 + slap(0.6, 2000, 9000, 0.01) * 0.6
save("spike", norm(sp, 0.98))
save("serve_jump", norm(thump(100, 0.5, 0.1, 2.2) + slap(0.5, 500, 7000, 0.04) * 1.3, 0.95))
save("tip", norm(thump(320, 0.15, 0.03, 0.5) * 0.4 + slap(0.15, 1500, 5000, 0.008) * 0.5, 0.45))
b = thump(110, 0.5, 0.08, 2.0) + slap(0.5, 400, 5000, 0.04)
b2 = np.concatenate([np.zeros(int(SR * 0.03)), b])[: len(b)]
save("block", norm(b + b2 * 0.7, 0.95))
nx = noise(0.7); am = 0.5 + 0.5 * np.sin(2 * np.pi * 38 * t(0.7))
save("net", norm(bp_fast(nx, 300, 2500) * env(len(nx), 0.003, 0.2) * am, 0.7))
fl = thump(70, 0.5, 0.09, 1.0) + slap(0.5, 200, 2000, 0.02) * 0.5
save("floor", norm(fl, 0.85))
def whistle(d):
    x = t(d); f = 2650 + 90 * np.sin(2 * np.pi * 32 * x) + rng.normal(0, 20, len(x))
    ph = 2 * np.pi * np.cumsum(f) / SR
    e = np.minimum(1, x / 0.02) * np.minimum(1, (d - x) / 0.05)
    return (np.sin(ph) * 0.7 + np.sin(2 * ph) * 0.15 + bp_fast(noise(d), 2000, 4000) * 0.15) * e
save("whistle", norm(whistle(0.38), 0.55))
save("whistle_long", norm(np.concatenate([whistle(0.25), np.zeros(int(SR * 0.08)), whistle(0.9)]), 0.55))
x = t(0.12); f = 1700 + 1400 * x / 0.12
save("jump", norm(np.sin(2 * np.pi * np.cumsum(f) / SR) * env(len(x), 0.004, 0.05) * 0.5, 0.35))
n = noise(0.35); save("toss", norm(bp_fast(n, 600, 3000) * np.sin(np.pi * t(0.35) / 0.35) ** 2, 0.25))
def tone(freq, d, shape="sine", decay=0.25):
    x = t(d); ph = 2 * np.pi * freq * x
    w = np.sin(ph) + 0.3 * np.sin(2 * ph) + 0.12 * np.sin(3 * ph)
    return w * env(len(x), 0.005, decay)
ch = np.zeros(int(SR * 1.0))
for i, fr in enumerate([523.25, 659.25, 783.99, 1046.5]):
    s = int(SR * 0.08 * i); tt = tone(fr, 0.7, decay=0.3); ch[s:s + len(tt)] += tt
save("achieve", norm(ch, 0.6))
save("click", norm(tone(880, 0.08, decay=0.02) * 0.6 + slap(0.08, 2000, 6000, 0.004) * 0.3, 0.4))
cnt = np.zeros(int(SR * 0.6))
for i, fr in enumerate([392, 523.25]):
    s = int(SR * 0.1 * i); tt = tone(fr, 0.4, decay=0.15); cnt[s:s + len(tt)] += tt
save("levelup", norm(cnt, 0.55))

# --- crowd ---------------------------------------------------------------
def crowd(d, excite=0.0):
    n = noise(d)
    base = bp_fast(n, 250, 2200)
    # babble: many slow amplitude modulations
    x = t(d); m = np.ones_like(x) * 0.6
    for k in range(14):
        m += 0.12 * np.sin(2 * np.pi * rng.uniform(0.3, 2.5) * x + rng.uniform(0, 6.28))
    voice = np.zeros_like(x)
    for k in range(40):
        f0 = rng.uniform(140, 420); st = rng.uniform(0, d - 0.6); ln = rng.uniform(0.15, 0.5)
        idx = (x >= st) & (x < st + ln)
        xx = x[idx] - st
        voice[idx] += np.sin(2 * np.pi * f0 * xx + 3 * np.sin(2 * np.pi * 5 * xx)) * np.sin(np.pi * xx / ln) * 0.08
    return base * m + lp_fast(voice, 1500)
loop = crowd(8.0)
fade = int(SR * 0.5)
loop[:fade] *= np.linspace(0, 1, fade) ** 0.5
loop[-fade:] *= np.linspace(1, 0, fade) ** 0.5
loop = loop + np.roll(loop, int(SR * 4.0)) * 0.6
save("crowd_loop", norm(loop, 0.5), q=2)
d = 3.0; ch = crowd(d) * 2.2
x = t(d); swell = np.minimum(1, x / 0.15) * np.exp(-np.maximum(0, x - 0.4) / 0.9)
claps = np.zeros_like(x)
for k in range(260):
    st = int(rng.uniform(0.05, 2.6) * SR); c = slap(0.03, 1000, 6000, 0.006) * rng.uniform(0.2, 0.6)
    claps[st:st + len(c)] += c[: len(claps) - st]
save("cheer", norm(ch * swell + claps * swell, 0.8), q=3)
d = 1.6; x = t(d); ah = bp_fast(noise(d), 200, 1200) * np.sin(np.pi * np.minimum(1, x / d)) ** 1.5
save("groan", norm(ah, 0.5), q=2)

# --- music ---------------------------------------------------------------
def note_freq(n): return 440.0 * 2 ** ((n - 69) / 12)
def synth(freq, d, kind="saw", cut=2500, a=0.01, dec=0.3, sus=0.5, rel=0.1):
    x = t(d + rel); ph = 2 * np.pi * freq * x
    if kind == "saw":
        w = sum(np.sin(k * ph) / k for k in range(1, 9))
    elif kind == "square":
        w = sum(np.sin(k * ph) / k for k in range(1, 12, 2))
    elif kind == "pluck":
        w = sum(np.sin(k * ph) / k ** 1.3 for k in range(1, 7))
    else:
        w = np.sin(ph)
    e = np.where(x < a, x / a, sus + (1 - sus) * np.exp(-(x - a) / dec))
    e = e * np.where(x > d, np.exp(-(x - d) / max(rel, 1e-3) * 3), 1)
    return lp_fast(w * e, cut)
def kick():
    x = t(0.35); f = 50 + 120 * np.exp(-x / 0.03)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * env(len(x), 0.001, 0.12)
def snare():
    n = noise(0.25); return bp_fast(n, 1200, 7000) * env(len(n), 0.001, 0.06) * 0.7 + thump(200, 0.25, 0.05, 0.3) * 0.3
def hat(open_=False):
    n = noise(0.2); return hp_fast(n, 7000) * env(len(n), 0.0005, 0.06 if open_ else 0.015) * 0.35

def song(bpm, bars, prog, melody_fn, out, energy=1.0, cut=2600):
    beat = 60 / bpm; bar = beat * 4
    total = int(SR * bar * bars) + SR
    mix = np.zeros(total); mixL = np.zeros(total); mixR = np.zeros(total)
    def put(sig, at, gain, pan=0.0):
        s = int(at * SR); e = min(total, s + len(sig)); sig = sig[: e - s] * gain
        mixL[s:e] += sig * (1 - pan) ; mixR[s:e] += sig * (1 + pan)
    for b in range(bars):
        root, quality = prog[b % len(prog)]
        chord = [root, root + (3 if quality == "m" else 4), root + 7]
        t0 = b * bar
        # pad chord
        for i, n in enumerate(chord):
            put(synth(note_freq(n + 12), bar * 0.95, "saw", cut * 0.5, 0.08, 1.2, 0.6, 0.3), t0, 0.06, (i - 1) * 0.4)
        # bass
        for k in range(8):
            n = root - 12 if k % 2 == 0 else root
            put(synth(note_freq(n), beat * 0.45, "square", 900, 0.005, 0.12, 0.3, 0.05), t0 + k * beat / 2, 0.16)
        # arp
        for k in range(8):
            n = chord[k % 3] + 24
            put(synth(note_freq(n), beat * 0.3, "pluck", 3500, 0.002, 0.08, 0.1, 0.05), t0 + k * beat / 2, 0.05 * energy, 0.5 if k % 2 else -0.5)
        # drums
        for k in range(4):
            put(kick(), t0 + k * beat, 0.5 * energy)
            if k % 2 == 1:
                put(snare(), t0 + k * beat, 0.3 * energy)
            put(hat(), t0 + k * beat + beat / 2, 0.5 * energy, 0.3)
            if energy > 1.0:
                put(hat(), t0 + k * beat + beat / 4, 0.3, -0.3)
                put(hat(), t0 + k * beat + 3 * beat / 4, 0.3, -0.3)
        # melody
        for (off, n, ln) in melody_fn(b, chord):
            put(synth(note_freq(n), ln * beat, "square", 2600, 0.01, 0.25, 0.5, 0.08), t0 + off * beat, 0.07, 0.1)
    n = int(SR * bar * bars)
    L = mixL[:n] + mixL[n:n + SR * 0][:0].sum() if False else mixL[:n]
    R = mixR[:n]
    # wrap tail into the start for a seamless loop
    tail = total - n
    L[:tail] += mixL[n:]; R[:tail] += mixR[n:]
    st = np.stack([L, R], axis=1)
    st = st / (np.max(np.abs(st)) or 1) * 0.85
    save(out, st, stereo=True, q=3)

C, D, E, F, G, A = 48, 50, 52, 53, 55, 57
def mel_menu(b, chord):
    phr = [[(0, 72, 1), (1, 74, 0.5), (1.5, 76, 1.5), (3, 79, 1)], [(0, 77, 1.5), (1.5, 76, 0.5), (2, 74, 2)],
           [(0, 76, 1), (1, 72, 1), (2, 74, 1), (3, 71, 1)], [(0, 72, 3)]]
    return phr[b % 4] if b % 8 >= 4 else []
song(108, 16, [(C, ""), (G - 12, ""), (A - 12, "m"), (F - 12, "")], mel_menu, "music_menu", 0.8, 2200)
def mel_match(b, chord):
    r = chord[0] + 24
    pat = [(0, r, 0.5), (0.5, r + 3, 0.5), (1, r + 7, 1), (2.5, r + 5, 0.5), (3, r + 3, 1)]
    return pat if b % 4 in (1, 3) else []
song(126, 16, [(A - 12, "m"), (F - 12, ""), (C, ""), (G - 12, "")], mel_match, "music_match", 1.2, 2800)
def mel_win(b, chord):
    return [(0, chord[0] + 24, 1), (1, chord[1] + 24, 1), (2, chord[2] + 24, 2)]
song(120, 4, [(C, ""), (F - 12, ""), (G - 12, ""), (C, "")], mel_win, "music_win", 1.0, 3000)
print("ok", sorted(p.name for p in OUT.iterdir()))
