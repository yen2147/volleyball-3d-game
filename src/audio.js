// 音效全部用 Web Audio 即时合成，不需要音档。
export function createAudio() {
  let ctx = null, master = null, muted = false;
  try { muted = localStorage.getItem('cv_muted') === '1'; } catch { /* ignore */ }

  function ensure() {
    if (!ctx) {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (!AC) return null;
      ctx = new AC();
      master = ctx.createGain();
      master.gain.value = muted ? 0 : 0.6;
      master.connect(ctx.destination);
    }
    if (ctx.state === 'suspended') ctx.resume();
    return ctx;
  }

  function noise(dur, freq, q, vol, t0 = 0) {
    const c = ensure(); if (!c) return;
    const n = Math.floor(c.sampleRate * dur);
    const buf = c.createBuffer(1, n, c.sampleRate);
    const d = buf.getChannelData(0);
    for (let i = 0; i < n; i++) d[i] = (Math.random() * 2 - 1) * (1 - i / n);
    const src = c.createBufferSource();
    src.buffer = buf;
    const f = c.createBiquadFilter();
    f.type = 'bandpass'; f.frequency.value = freq; f.Q.value = q;
    const gn = c.createGain();
    const t = c.currentTime + t0;
    gn.gain.setValueAtTime(vol, t);
    gn.gain.exponentialRampToValueAtTime(0.001, t + dur);
    src.connect(f).connect(gn).connect(master);
    src.start(t);
  }

  function tone(freq, dur, vol, type = 'sine', t0 = 0, slide = 0) {
    const c = ensure(); if (!c) return;
    const o = c.createOscillator();
    o.type = type;
    const t = c.currentTime + t0;
    o.frequency.setValueAtTime(freq, t);
    if (slide) o.frequency.exponentialRampToValueAtTime(freq * slide, t + dur);
    const gn = c.createGain();
    gn.gain.setValueAtTime(vol, t);
    gn.gain.exponentialRampToValueAtTime(0.001, t + dur);
    o.connect(gn).connect(master);
    o.start(t); o.stop(t + dur + 0.02);
  }

  return {
    unlock: ensure,
    hit(kind) {
      if (kind === 'spike') { noise(0.12, 1800, 1.2, 0.9); tone(140, 0.12, 0.6, 'sine', 0, 0.5); }
      else if (kind === 'set') { noise(0.06, 2400, 2, 0.4); tone(320, 0.06, 0.25); }
      else { noise(0.09, 900, 1.5, 0.6); tone(180, 0.1, 0.4, 'sine', 0, 0.7); }
    },
    serve() { noise(0.1, 1500, 1.2, 0.7); tone(200, 0.1, 0.4, 'sine', 0, 0.6); },
    net() { noise(0.25, 500, 0.8, 0.4); },
    bounce() { tone(110, 0.12, 0.5, 'sine', 0, 0.5); noise(0.05, 700, 2, 0.3); },
    whistle() { tone(2200, 0.18, 0.18, 'square'); tone(2350, 0.25, 0.18, 'square', 0.2); },
    cheer() { noise(1.4, 1200, 0.4, 0.35); noise(1.2, 2500, 0.5, 0.2, 0.1); },
    win() { [523, 659, 784, 1047].forEach((f, i) => tone(f, 0.3, 0.25, 'triangle', i * 0.13)); },
    lose() { [392, 330, 262].forEach((f, i) => tone(f, 0.35, 0.25, 'triangle', i * 0.18)); },
    get muted() { return muted; },
    toggleMute() {
      muted = !muted;
      try { localStorage.setItem('cv_muted', muted ? '1' : '0'); } catch { /* ignore */ }
      if (master) master.gain.value = muted ? 0 : 0.6;
      return muted;
    },
  };
}
