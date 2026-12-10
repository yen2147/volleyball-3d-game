// 音效全部用 Web Audio 即时合成，不需要音档。
// 打击音分三层：高频「啪」（手掌）、中频冲击、低频「咚」（力量感）。
export function createAudio() {
  let ctx = null, master = null, comp = null, muted = false;
  try { muted = localStorage.getItem('cv_muted') === '1'; } catch { /* ignore */ }

  function ensure() {
    if (!ctx) {
      const AC = window.AudioContext || window.webkitAudioContext;
      if (!AC) return null;
      ctx = new AC();
      comp = ctx.createDynamicsCompressor();
      comp.threshold.value = -14; comp.ratio.value = 4;
      master = ctx.createGain();
      master.gain.value = muted ? 0 : 0.7;
      master.connect(comp).connect(ctx.destination);
    }
    if (ctx.state === 'suspended') ctx.resume();
    return ctx;
  }

  let noiseBuf = null;
  function getNoise(c) {
    if (!noiseBuf) {
      noiseBuf = c.createBuffer(1, c.sampleRate * 2, c.sampleRate);
      const d = noiseBuf.getChannelData(0);
      for (let i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;
    }
    return noiseBuf;
  }

  function noise(dur, freq, q, vol, { t0 = 0, type = 'bandpass', attack = 0.002 } = {}) {
    const c = ensure(); if (!c) return;
    const src = c.createBufferSource();
    src.buffer = getNoise(c);
    const f = c.createBiquadFilter();
    f.type = type; f.frequency.value = freq; f.Q.value = q;
    const gn = c.createGain();
    const t = c.currentTime + t0;
    gn.gain.setValueAtTime(0.0001, t);
    gn.gain.linearRampToValueAtTime(vol, t + attack);
    gn.gain.exponentialRampToValueAtTime(0.001, t + dur);
    src.connect(f).connect(gn).connect(master);
    src.start(t, Math.random()); src.stop(t + dur + 0.05);
  }

  function tone(freq, dur, vol, { type = 'sine', t0 = 0, slide = 0 } = {}) {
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

  function crowd(dur, vol, swell = false) {
    noise(dur, 900, 0.35, vol, { attack: swell ? 0.25 : 0.05 });
    noise(dur * 0.9, 2200, 0.5, vol * 0.5, { attack: swell ? 0.3 : 0.08, t0: 0.05 });
  }

  return {
    unlock: ensure,
    hit(kind, power = 0) {
      if (kind === 'spike') {
        const p = Math.min(1, power / 23);
        noise(0.05, 4200, 0.8, 1.0, { type: 'highpass' });           // 啪
        noise(0.14, 1300, 1.0, 0.9);                                 // 冲击
        tone(120 + p * 30, 0.22, 0.9, { slide: 0.45 });              // 咚
        tone(60, 0.25, 0.6, { type: 'triangle', slide: 0.6 });
      } else if (kind === 'dig' || kind === 'dive') {
        noise(0.09, 700, 1.2, 0.9);
        tone(150, 0.16, 0.7, { slide: 0.55 });
      } else if (kind === 'set') {
        noise(0.05, 2600, 2, 0.45);
        tone(330, 0.06, 0.25);
      } else if (kind === 'tip') {
        noise(0.04, 3000, 2, 0.35);
      } else {
        noise(0.08, 950, 1.4, 0.75);
        tone(190, 0.12, 0.5, { slide: 0.7 });
      }
    },
    serve() { noise(0.05, 3500, 1, 0.6, { type: 'highpass' }); noise(0.1, 1400, 1.2, 0.7); tone(200, 0.12, 0.5, { slide: 0.6 }); },
    block(result) {
      noise(0.06, 3800, 0.8, 0.9, { type: 'highpass' });
      noise(0.18, 600, 0.9, 1.0);
      tone(90, 0.3, 1.0, { slide: 0.5 });
      if (result === 'kill') tone(55, 0.35, 0.8, { type: 'triangle', slide: 0.7 });
    },
    dive() { noise(0.25, 1800, 0.6, 0.35, { attack: 0.02 }); },
    net() { noise(0.3, 450, 0.8, 0.5); },
    bounce(hard) { tone(hard ? 95 : 120, 0.14, hard ? 0.8 : 0.5, { slide: 0.5 }); noise(0.06, 700, 2, hard ? 0.5 : 0.3); },
    perfect() { tone(1320, 0.12, 0.18, { type: 'triangle' }); tone(1760, 0.18, 0.15, { type: 'triangle', t0: 0.06 }); },
    whistle() { tone(2200, 0.18, 0.16, { type: 'square' }); tone(2350, 0.25, 0.16, { type: 'square', t0: 0.2 }); },
    cheer(big) { crowd(big ? 1.8 : 1.2, big ? 0.45 : 0.3, true); },
    ooh() { crowd(0.9, 0.22, true); tone(220, 0.6, 0.05, { slide: 0.8 }); },
    win() { [523, 659, 784, 1047].forEach((f, i) => tone(f, 0.3, 0.25, { type: 'triangle', t0: i * 0.13 })); },
    lose() { [392, 330, 262].forEach((f, i) => tone(f, 0.35, 0.25, { type: 'triangle', t0: i * 0.18 })); },
    get muted() { return muted; },
    toggleMute() {
      muted = !muted;
      try { localStorage.setItem('cv_muted', muted ? '1' : '0'); } catch { /* ignore */ }
      if (master) master.gain.value = muted ? 0 : 0.7;
      return muted;
    },
  };
}
