// 键盘 + 手机触控。read() 回传 { mx, mz, hit, jump }：mx = 往上（往球网）、mz = 往右。
export function createInput(root) {
  const keys = new Set();
  let hitPressed = false, jumpPressed = false, divePressed = false;
  const KEY_HIT = ['KeyJ', 'Space', 'Enter'];
  const KEY_JUMP = ['KeyK', 'ShiftLeft', 'ShiftRight'];
  const KEY_DIVE = ['KeyL'];

  addEventListener('keydown', (e) => {
    if (e.repeat) return;
    keys.add(e.code);
    if (KEY_HIT.includes(e.code)) { hitPressed = true; e.preventDefault(); }
    if (KEY_JUMP.includes(e.code)) { jumpPressed = true; e.preventDefault(); }
    if (KEY_DIVE.includes(e.code)) { divePressed = true; e.preventDefault(); }
    if (e.code.startsWith('Arrow')) e.preventDefault();
  });
  addEventListener('keyup', (e) => keys.delete(e.code));
  addEventListener('blur', () => keys.clear());

  // 触控：左半边任意位置按下就出现摇杆，右边两个按钮
  const touch = root.querySelector('#touch');
  const stickBase = root.querySelector('#stickBase');
  const stickKnob = root.querySelector('#stickKnob');
  const stick = { id: null, x0: 0, y0: 0, dx: 0, dy: 0 };
  const R = 55;

  const isTouch = matchMedia('(pointer: coarse)').matches || 'ontouchstart' in window;
  if (isTouch) touch.classList.add('on');

  const zone = root.querySelector('#stickZone');
  zone.addEventListener('pointerdown', (e) => {
    if (stick.id !== null) return;
    stick.id = e.pointerId; stick.x0 = e.clientX; stick.y0 = e.clientY; stick.dx = stick.dy = 0;
    zone.setPointerCapture(e.pointerId);
    stickBase.style.left = `${e.clientX}px`;
    stickBase.style.top = `${e.clientY}px`;
    stickBase.classList.add('on');
    stickKnob.style.transform = 'translate(-50%,-50%)';
  });
  zone.addEventListener('pointermove', (e) => {
    if (e.pointerId !== stick.id) return;
    let dx = e.clientX - stick.x0, dy = e.clientY - stick.y0;
    const d = Math.hypot(dx, dy);
    if (d > R) { dx *= R / d; dy *= R / d; }
    stick.dx = dx / R; stick.dy = dy / R;
    stickKnob.style.transform = `translate(calc(-50% + ${dx}px), calc(-50% + ${dy}px))`;
  });
  const end = (e) => {
    if (e.pointerId !== stick.id) return;
    stick.id = null; stick.dx = stick.dy = 0;
    stickBase.classList.remove('on');
  };
  zone.addEventListener('pointerup', end);
  zone.addEventListener('pointercancel', end);

  const btn = (sel, fn) => {
    const el = root.querySelector(sel);
    el.addEventListener('pointerdown', (e) => { e.preventDefault(); fn(); el.classList.add('down'); });
    for (const t of ['pointerup', 'pointercancel', 'pointerleave']) el.addEventListener(t, () => el.classList.remove('down'));
  };
  btn('#btnHit', () => { hitPressed = true; });
  btn('#btnJump', () => { jumpPressed = true; });
  btn('#btnDive', () => { divePressed = true; });

  return {
    isTouch,
    read() {
      let mx = 0, mz = 0;
      if (keys.has('KeyW') || keys.has('ArrowUp')) mx += 1;
      if (keys.has('KeyS') || keys.has('ArrowDown')) mx -= 1;
      if (keys.has('KeyD') || keys.has('ArrowRight')) mz += 1;
      if (keys.has('KeyA') || keys.has('ArrowLeft')) mz -= 1;
      if (stick.id !== null) {
        const dead = 0.15;
        if (Math.hypot(stick.dx, stick.dy) > dead) { mx = -stick.dy; mz = stick.dx; }
      }
      const out = { mx, mz, hit: hitPressed, jump: jumpPressed, dive: divePressed };
      hitPressed = jumpPressed = divePressed = false;
      return out;
    },
    clear() { hitPressed = jumpPressed = divePressed = false; keys.clear(); },
  };
}
