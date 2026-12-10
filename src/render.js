// 3D 画面：只读取 sim 的状态来画，不改动比赛。所有贴图都用 canvas 现场画出来，不需要外部素材。
// 打击感：粒子、球的残影、冲击圈、闪光、镜头震动都在这里（main.js 收到事件后呼叫 fx 函数）。
import * as THREE from '../lib/three.module.js';
import { C } from './config.js';
import { side, timeDownTo, ballAt, predictLand, aiTarget, BLOCK_APEX_T } from './sim.js';

const TEAM_COLORS = [
  { shirt: '#ff7a3d', shorts: 0x2b2d42, setter: '#ffd166' }, // 玩家队：橘色（二传黄色）
  { shirt: '#2ec4b6', shorts: 0x1d3557, setter: '#a0e7e5' }, // 电脑队：青色（二传浅青）
];
const SKIN = [0xf1c27d, 0xe0ac69, 0xffdbac, 0xc68642, 0x8d5524, 0xf5d0a9];
const HAIR = [0x2b1d0e, 0x111111, 0x6b4423, 0x3b2a1a, 0x8a5a2b, 0x222222];

function canvasTex(w, h, draw) {
  const c = document.createElement('canvas');
  c.width = w; c.height = h;
  draw(c.getContext('2d'), w, h);
  const t = new THREE.CanvasTexture(c);
  t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 4;
  return t;
}

function box(w, h, d, color) {
  const m = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), new THREE.MeshLambertMaterial({ color }));
  m.castShadow = true;
  return m;
}

function jerseyMats(color, num) {
  const plain = new THREE.MeshLambertMaterial({ color });
  const numTex = canvasTex(128, 128, (ctx, w, h) => {
    ctx.fillStyle = color; ctx.fillRect(0, 0, w, h);
    ctx.fillStyle = '#fff';
    ctx.font = 'bold 84px system-ui, sans-serif';
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle';
    ctx.fillText(String(num), w / 2, h / 2 + 4);
  });
  const withNum = new THREE.MeshLambertMaterial({ map: numTex });
  // BoxGeometry 面的顺序：+x, -x, +y, -y, +z, -z（模型面向 +x）
  return [withNum, withNum, plain, plain, plain, plain];
}

function makePlayer(p) {
  const col = TEAM_COLORS[p.team];
  const skin = SKIN[p.id % SKIN.length];
  const g = new THREE.Group();
  const body = new THREE.Group();
  g.add(body);
  const legs = [];
  for (const sz of [-0.13, 0.13]) {
    const hip = new THREE.Group();
    hip.position.set(0, 0.8, sz);
    const leg = box(0.2, 0.8, 0.2, skin);
    leg.position.y = -0.4;
    const shorts = box(0.24, 0.3, 0.24, col.shorts);
    shorts.position.y = -0.12;
    const shoe = box(0.3, 0.1, 0.22, 0xffffff);
    shoe.position.set(0.04, -0.78, 0);
    hip.add(leg, shorts, shoe);
    body.add(hip);
    legs.push(hip);
  }
  const torso = new THREE.Mesh(new THREE.BoxGeometry(0.36, 0.6, 0.52), jerseyMats(p.setter ? col.setter : col.shirt, p.num));
  torso.castShadow = true;
  torso.position.y = 1.1;
  body.add(torso);
  const head = box(0.42, 0.42, 0.42, skin);
  head.position.y = 1.65;
  const hair = box(0.44, 0.12, 0.44, HAIR[p.id % HAIR.length]);
  hair.position.y = 0.2;
  head.add(hair);
  for (const ez of [-0.1, 0.1]) {
    const eye = new THREE.Mesh(new THREE.BoxGeometry(0.02, 0.07, 0.06), new THREE.MeshBasicMaterial({ color: 0x111111 }));
    eye.position.set(0.215, 0.03, ez);
    head.add(eye);
  }
  body.add(head);
  const arms = [];
  for (const sz of [-0.33, 0.33]) {
    const sh = new THREE.Group();
    sh.position.set(0, 1.35, sz);
    const sleeve = box(0.18, 0.22, 0.18, p.setter ? col.setter : col.shirt);
    sleeve.position.y = -0.08;
    const arm = box(0.14, 0.62, 0.14, skin);
    arm.position.y = -0.35;
    sh.add(sleeve, arm);
    body.add(sh);
    arms.push(sh);
  }
  return { g, body, legs, arms, face: side(p.team) === -1 ? 0 : Math.PI, walk: 0, lean: 0 };
}

export function createRenderer(canvas) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;

  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x9fb8d6);
  scene.fog = new THREE.Fog(0x9fb8d6, 34, 70);
  const camera = new THREE.PerspectiveCamera(50, 1, 0.1, 140);

  scene.add(new THREE.HemisphereLight(0xffffff, 0x8a6a4a, 1.6));
  const sun = new THREE.DirectionalLight(0xffffff, 1.6);
  sun.position.set(-6, 20, 8);
  sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048);
  Object.assign(sun.shadow.camera, { left: -15, right: 15, top: 10, bottom: -10, near: 1, far: 55 });
  scene.add(sun);

  // ---------- 场馆 ----------
  const outer = new THREE.Mesh(new THREE.PlaneGeometry(46, 32), new THREE.MeshLambertMaterial({ color: 0x3f7f8f }));
  outer.rotation.x = -Math.PI / 2;
  outer.receiveShadow = true;
  scene.add(outer);

  const wood = canvasTex(1024, 512, (ctx, w, h) => {
    ctx.fillStyle = '#e0a868';
    ctx.fillRect(0, 0, w, h);
    const rows = 18;
    for (let r = 0; r < rows; r++) {
      const y = (r * h) / rows;
      let x = -((r * 137) % 200);
      while (x < w) {
        const len = 160 + ((r * 31 + x) % 120);
        const shade = 200 + ((r * 53 + x * 7) % 30);
        ctx.fillStyle = `rgb(${shade + 20},${shade - 40},${shade - 100})`;
        ctx.fillRect(x + 1, y + 1, len - 2, h / rows - 2);
        x += len;
      }
    }
  });
  const court = new THREE.Mesh(new THREE.PlaneGeometry(C.HL * 2 + 4, C.HW * 2 + 4), new THREE.MeshLambertMaterial({ map: wood }));
  court.rotation.x = -Math.PI / 2;
  court.position.y = 0.002;
  court.receiveShadow = true;
  scene.add(court);
  // 前区颜色深一点
  for (const s of [-1, 1]) {
    const fz = new THREE.Mesh(new THREE.PlaneGeometry(C.ATTACK_LINE, C.HW * 2), new THREE.MeshLambertMaterial({ color: 0xd08a4a, transparent: true, opacity: 0.45 }));
    fz.rotation.x = -Math.PI / 2;
    fz.position.set((s * C.ATTACK_LINE) / 2, 0.003, 0);
    fz.receiveShadow = true;
    scene.add(fz);
  }

  const lineMat = new THREE.MeshBasicMaterial({ color: 0xffffff });
  const line = (x, z, w, d) => {
    const m = new THREE.Mesh(new THREE.PlaneGeometry(w, d), lineMat);
    m.rotation.x = -Math.PI / 2;
    m.position.set(x, 0.005, z);
    scene.add(m);
  };
  const LW = 0.06;
  line(0, -C.HW, C.HL * 2 + LW, LW);
  line(0, C.HW, C.HL * 2 + LW, LW);
  line(-C.HL, 0, LW, C.HW * 2);
  line(C.HL, 0, LW, C.HW * 2);
  line(0, 0, LW, C.HW * 2);
  line(-C.ATTACK_LINE, 0, LW, C.HW * 2);
  line(C.ATTACK_LINE, 0, LW, C.HW * 2);

  const netTex = canvasTex(512, 64, (ctx, w, h) => {
    ctx.strokeStyle = 'rgba(20,20,20,0.85)';
    ctx.lineWidth = 2;
    for (let x = 0; x <= w; x += 8) { ctx.beginPath(); ctx.moveTo(x, 0); ctx.lineTo(x, h); ctx.stroke(); }
    for (let y = 0; y <= h; y += 8) { ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(w, y); ctx.stroke(); }
  });
  netTex.wrapS = THREE.RepeatWrapping;
  netTex.repeat.set(2, 1);
  const net = new THREE.Mesh(
    new THREE.PlaneGeometry(C.NET_HW * 2, 0.9),
    new THREE.MeshBasicMaterial({ map: netTex, transparent: true, side: THREE.DoubleSide, depthWrite: false }),
  );
  net.rotation.y = Math.PI / 2;
  net.position.set(0, C.NET_H - 0.45, 0);
  scene.add(net);
  const tape = box(0.04, 0.07, C.NET_HW * 2, 0xffffff);
  tape.position.set(0, C.NET_H - 0.035, 0);
  scene.add(tape);
  for (const z of [-C.NET_HW - 0.15, C.NET_HW + 0.15]) {
    const post = new THREE.Mesh(new THREE.CylinderGeometry(0.06, 0.06, C.NET_H + 0.2, 12), new THREE.MeshLambertMaterial({ color: 0xdddddd }));
    post.position.set(0, (C.NET_H + 0.2) / 2, z);
    post.castShadow = true;
    scene.add(post);
  }
  for (const z of [-C.HW, C.HW]) {
    const ant = new THREE.Mesh(new THREE.CylinderGeometry(0.015, 0.015, 1.6, 6), new THREE.MeshBasicMaterial({ color: 0xff3355 }));
    ant.position.set(0, C.NET_H + 0.2, z);
    scene.add(ant);
  }

  const wallMat = new THREE.MeshLambertMaterial({ color: 0xc9d6e3 });
  const backWall = new THREE.Mesh(new THREE.PlaneGeometry(46, 16), wallMat);
  backWall.position.set(0, 8, -16);
  scene.add(backWall);
  const farWall = new THREE.Mesh(new THREE.PlaneGeometry(32, 16), wallMat);
  farWall.position.set(23, 8, 0);
  farWall.rotation.y = -Math.PI / 2;
  scene.add(farWall);
  const steps = 4;
  for (let i = 0; i < steps; i++) {
    const st = box(34, 0.5, 1.2, 0x5c6b7a);
    st.position.set(0, 0.25 + i * 0.5, -10 - i * 1.2);
    st.castShadow = false;
    scene.add(st);
  }
  const fans = new THREE.InstancedMesh(new THREE.BoxGeometry(0.45, 0.6, 0.45), new THREE.MeshLambertMaterial(), steps * 46);
  const tmpColor = new THREE.Color();
  const fanBase = [];
  const mtx = new THREE.Matrix4();
  let fi = 0;
  for (let i = 0; i < steps; i++) {
    for (let k = 0; k < 46; k++) {
      if ((i * 7 + k * 13) % 5 === 0) continue;
      const pos = new THREE.Vector3(-16 + k * 0.72, 0.8 + i * 0.5, -10 - i * 1.2);
      fanBase.push(pos);
      mtx.makeTranslation(pos.x, pos.y, pos.z);
      fans.setMatrixAt(fi, mtx);
      fans.setColorAt(fi, tmpColor.setHSL(((k * 37 + i * 91) % 100) / 100, 0.55, 0.55));
      fi++;
    }
  }
  fans.count = fi;
  scene.add(fans);

  // ---------- 球 ----------
  const ballTex = canvasTex(256, 128, (ctx, w) => {
    const cols = ['#ffd23f', '#3a86ff', '#ffffff'];
    for (let i = 0; i < 6; i++) { ctx.fillStyle = cols[i % 3]; ctx.fillRect((i * w) / 6, 0, w / 6 + 1, 128); }
  });
  const ball = new THREE.Mesh(new THREE.SphereGeometry(C.BALL_R, 24, 16), new THREE.MeshLambertMaterial({ map: ballTex }));
  ball.castShadow = true;
  scene.add(ball);

  const flatMat = (color, opacity) => new THREE.MeshBasicMaterial({ color, transparent: true, opacity, depthWrite: false });
  const blob = new THREE.Mesh(new THREE.CircleGeometry(0.2, 20), flatMat(0x000000, 0.35));
  blob.rotation.x = -Math.PI / 2;
  scene.add(blob);
  const flatRing = (r0, r1, color, op) => {
    const m = new THREE.Mesh(new THREE.RingGeometry(r0, r1, 32), flatMat(color, op));
    m.rotation.x = -Math.PI / 2;
    scene.add(m);
    return m;
  };
  const landRing = flatRing(0.32, 0.42, 0xffffff, 0.8);
  const hitRing = flatRing(0.5, 0.64, 0xffe14d, 0.9);
  const meRing = flatRing(0.42, 0.52, 0xffe14d, 0.75);
  const posRing = flatRing(0.3, 0.38, 0xffffff, 0.35); // 站位提示
  const meArrow = new THREE.Mesh(new THREE.ConeGeometry(0.15, 0.3, 4), new THREE.MeshBasicMaterial({ color: 0xffe14d }));
  meArrow.rotation.x = Math.PI;
  scene.add(meArrow);

  // 球的残影
  const TRAIL = 14;
  const trail = new THREE.InstancedMesh(new THREE.SphereGeometry(C.BALL_R * 0.85, 10, 8), new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.35, depthWrite: false }), TRAIL);
  trail.frustumCulled = false;
  scene.add(trail);
  const trailPts = [];

  // 粒子（小方块）
  const PN = 220;
  const parts = new THREE.InstancedMesh(new THREE.BoxGeometry(0.08, 0.08, 0.08), new THREE.MeshBasicMaterial({ color: 0xffffff }), PN);
  parts.frustumCulled = false;
  scene.add(parts);
  const pool = Array.from({ length: PN }, () => ({ life: 0, max: 1, x: 0, y: 0, z: 0, vx: 0, vy: 0, vz: 0, s: 1 }));
  for (let i = 0; i < PN; i++) { mtx.makeScale(0, 0, 0); parts.setMatrixAt(i, mtx); parts.setColorAt(i, tmpColor.set(0xffffff)); }
  let pIdx = 0;

  // 冲击圈与闪光
  const rings = Array.from({ length: 8 }, () => {
    const m = new THREE.Mesh(new THREE.RingGeometry(0.85, 1, 40), flatMat(0xffffff, 0));
    m.visible = false;
    scene.add(m);
    return { m, t: 0, max: 0.4, size: 1, flat: true };
  });
  const flashes = Array.from({ length: 4 }, () => {
    const m = new THREE.Mesh(new THREE.SphereGeometry(1, 16, 12), new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0, depthWrite: false, blending: THREE.AdditiveBlending }));
    m.visible = false;
    scene.add(m);
    return { m, t: 0, max: 0.18, size: 0.6 };
  });

  let models = [];
  const camPos = new THREE.Vector3(-17, 8, 0);
  const camLook = new THREE.Vector3(0, 1.5, 0);
  let cheer = 0, shake = 0;

  function setGame(g) {
    for (const m of models) scene.remove(m.g);
    models = g.players.map(makePlayer);
    for (const m of models) scene.add(m.g);
    trailPts.length = 0;
  }

  function resize() {
    const w = canvas.clientWidth, h = canvas.clientHeight;
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.fov = w / h < 1 ? 72 : 50;
    camera.updateProjectionMatrix();
  }

  // ---------- 特效 ----------
  function burst(x, y, z, color, n, speed, up = 1.5) {
    tmpColor.set(color);
    for (let i = 0; i < n; i++) {
      const q = pool[pIdx];
      const a = Math.random() * Math.PI * 2, e = Math.random() * 2 - 1;
      const sp = speed * (0.4 + Math.random() * 0.6);
      Object.assign(q, { life: 0.35 + Math.random() * 0.35, x, y, z,
        vx: Math.cos(a) * sp * Math.sqrt(1 - e * e), vy: e * sp + up, vz: Math.sin(a) * sp * Math.sqrt(1 - e * e), s: 0.6 + Math.random() * 0.9 });
      q.max = q.life;
      parts.setColorAt(pIdx, tmpColor);
      pIdx = (pIdx + 1) % PN;
    }
    parts.instanceColor.needsUpdate = true;
  }
  function ring(x, y, z, color, size, flat = true) {
    const r = rings.find((q) => !q.m.visible) || rings[0];
    r.m.visible = true;
    r.m.material.color.set(color);
    r.m.position.set(x, flat ? 0.02 : y, z);
    r.flat = flat;
    r.t = 0; r.size = size; r.max = flat ? 0.45 : 0.25;
  }
  function flash(x, y, z, size = 0.6, color = 0xffffff) {
    const f = flashes.find((q) => !q.m.visible) || flashes[0];
    f.m.visible = true;
    f.m.material.color.set(color);
    f.m.position.set(x, y, z);
    f.t = 0; f.size = size;
  }
  const fx = {
    hit(e) {
      const big = e.kind === 'spike';
      const col = e.team === 0 ? 0xffb38a : 0x9ff3ea;
      if (big) {
        flash(e.x, e.y, e.z, 0.9);
        ring(e.x, e.y, e.z, 0xffffff, 1.6, false);
        burst(e.x, e.y, e.z, 0xfff3b0, 26, 5, 0);
        shake = Math.max(shake, 0.22);
      } else if (e.kind === 'dig' || e.kind === 'dive') {
        flash(e.x, e.y, e.z, 0.5);
        burst(e.x, e.y, e.z, col, 14, 3);
        shake = Math.max(shake, 0.08);
      } else {
        flash(e.x, e.y, e.z, 0.32);
        burst(e.x, e.y, e.z, col, 6, 2);
      }
      if (e.human && e.q > 0.82) ring(e.x, e.y, e.z, 0xffe14d, 1.1, false);
    },
    block(e) {
      flash(e.x, e.y, e.z, 1.0, e.result === 'kill' ? 0xff5566 : 0xffffff);
      ring(e.x, e.y, e.z, 0xffffff, 1.4, false);
      burst(e.x, e.y, e.z, 0xffffff, 22, 4, 0.5);
      shake = Math.max(shake, e.result === 'kill' ? 0.3 : 0.12);
    },
    bounce(e) {
      ring(e.x, 0, e.z, e.hard ? 0xffe14d : 0xffffff, e.hard ? 1.6 : 1.0);
      burst(e.x, 0.05, e.z, 0xe8c9a0, e.hard ? 22 : 10, e.hard ? 3.5 : 2, 2);
      if (e.hard) shake = Math.max(shake, 0.18);
    },
    dive(e) { burst(e.x, 0.05, e.z, 0xe8c9a0, 10, 2, 1.5); },
    net(e) { burst(e.x, e.y, e.z, 0xffffff, 8, 1.5, 0.5); shake = Math.max(shake, 0.06); },
  };

  function updateFx(dt) {
    for (let i = 0; i < PN; i++) {
      const q = pool[i];
      if (q.life <= 0) continue;
      q.life -= dt;
      q.vy -= 9 * dt;
      q.x += q.vx * dt; q.y += q.vy * dt; q.z += q.vz * dt;
      if (q.y < 0.04) { q.y = 0.04; q.vy *= -0.3; q.vx *= 0.7; q.vz *= 0.7; }
      const s = q.life > 0 ? q.s * (q.life / q.max) : 0;
      mtx.makeScale(s, s, s);
      mtx.setPosition(q.x, q.y, q.z);
      parts.setMatrixAt(i, mtx);
    }
    parts.instanceMatrix.needsUpdate = true;
    for (const r of rings) {
      if (!r.m.visible) continue;
      r.t += dt;
      const k = r.t / r.max;
      if (k >= 1) { r.m.visible = false; continue; }
      r.m.scale.setScalar(0.2 + k * r.size);
      r.m.material.opacity = 0.9 * (1 - k);
      if (r.flat) r.m.rotation.set(-Math.PI / 2, 0, 0);
      else r.m.lookAt(camera.position);
    }
    for (const f of flashes) {
      if (!f.m.visible) continue;
      f.t += dt;
      const k = f.t / f.max;
      if (k >= 1) { f.m.visible = false; continue; }
      f.m.scale.setScalar(f.size * (0.4 + k));
      f.m.material.opacity = 0.85 * (1 - k);
    }
  }

  // ---------- 球员动作 ----------
  function animatePlayer(m, p, b, dt, time) {
    m.g.position.set(p.x, p.y, p.z);
    let want = Math.atan2(-(b.p.z - p.z), b.p.x - p.x);
    if (p.dive > 0 || p.down > 0) want = Math.atan2(-p.ddz, p.ddx);
    if (p.anim === 'block') want = side(p.team) === -1 ? 0 : Math.PI;
    let d = want - m.face;
    while (d > Math.PI) d -= 2 * Math.PI;
    while (d < -Math.PI) d += 2 * Math.PI;
    m.face += d * Math.min(1, dt * (p.dive > 0 ? 20 : 8));
    m.g.rotation.y = m.face;

    const moving = p.speed > 0.3 && p.y === 0 && p.dive <= 0 && p.down <= 0;
    m.walk += dt * (moving ? 12 : 0);
    const sw = moving ? Math.sin(m.walk) * 0.6 : 0;
    m.legs[0].rotation.z = sw;
    m.legs[1].rotation.z = -sw;
    if (p.y > 0) { m.legs[0].rotation.z = 0.5; m.legs[1].rotation.z = -0.2; }

    // 扑球：整个人往前倒
    const lying = p.dive > 0 || p.down > 0;
    const leanWant = lying ? -1.35 : p.anim === 'dig' ? -0.35 : 0;
    m.lean += (leanWant - m.lean) * Math.min(1, dt * (lying ? 18 : 8));
    m.body.rotation.z = m.lean;

    // 手臂：rotation.z 正值 = 往前举，π = 举到头上
    let a0 = -sw * 0.6, a1 = sw * 0.6;
    const t = p.animT;
    const k = p.anim ? Math.sin(Math.min(1, t / 0.45) * Math.PI) : 0;
    switch (p.anim) {
      case 'bump': case 'dig': a0 = a1 = 1.2 * k + 0.2; break;
      case 'dive': a0 = a1 = 2.6; break;
      case 'set': a0 = a1 = 2.9 * k; break;
      case 'tip': a0 = 1.0; a1 = 2.9 * k + 0.3; break;
      case 'spike': a0 = 1.2 * k; a1 = t < 0.12 ? 3.6 : Math.max(0.6, 3.6 - (t - 0.12) * 11); break;
      case 'block': a0 = a1 = Math.PI - 0.05; break;
      case 'jump': a0 = 2.2; a1 = 3.7; break; // 起跳准备扣球：手往后拉
      default:
        if (p.y > 0) { a0 = 2.2; a1 = 3.7; }
    }
    if (lying && p.anim !== 'dive') a0 = a1 = 2.6;
    m.arms[0].rotation.z = a0;
    m.arms[1].rotation.z = a1;
    m.body.position.y = moving ? Math.abs(Math.sin(m.walk)) * 0.05 : p.anim === 'dig' ? -0.12 : 0;
  }

  function render(g, dt) {
    const b = g.ball;
    for (let i = 0; i < models.length; i++) animatePlayer(models[i], g.players[i], b, dt, g.time);

    ball.position.set(b.p.x, b.p.y, b.p.z);
    ball.rotation.z -= b.spin * dt;
    ball.rotation.y += b.spin * 0.3 * dt;
    blob.position.set(b.p.x, 0.01, b.p.z);
    blob.scale.setScalar(Math.max(0.4, 1.2 - b.p.y * 0.12));

    // 残影：球越快越明显
    const spd = Math.hypot(b.v.x, b.v.y, b.v.z);
    if (dt > 0) { trailPts.unshift({ x: b.p.x, y: b.p.y, z: b.p.z }); if (trailPts.length > TRAIL) trailPts.pop(); }
    const showTrail = g.state === 'rally' && spd > 7;
    trail.material.opacity = Math.min(0.5, (spd - 7) / 18);
    trail.material.color.set(spd > 14 ? 0xffd166 : 0xffffff);
    for (let i = 0; i < TRAIL; i++) {
      const q = trailPts[i];
      const s = showTrail && q && i > 0 ? 1 - i / TRAIL : 0;
      mtx.makeScale(s, s, s);
      if (q) mtx.setPosition(q.x, q.y, q.z);
      trail.setMatrixAt(i, mtx);
    }
    trail.instanceMatrix.needsUpdate = true;

    const rally = g.state === 'rally' && b.inPlay;
    landRing.visible = rally && g.diff.marker;
    if (landRing.visible) {
      const l = g.landCache || predictLand(b);
      landRing.position.set(l.x, 0.012, l.z);
      landRing.material.color.set(Math.abs(l.x) <= C.HL && Math.abs(l.z) <= C.HW ? 0xffffff : 0xff5566);
      landRing.scale.setScalar(1 + Math.sin(g.time * 10) * 0.08);
    }

    // 玩家操控的人：脚下黄圈、头上箭头；轮到他时显示该站的位置和起跳时机
    const me = g.active;
    hitRing.visible = false;
    meRing.visible = meArrow.visible = !!me;
    let jumpText = '';
    if (me) {
      meRing.position.set(me.x, 0.011, me.z);
      meArrow.position.set(me.x, me.y + 2.3 + Math.sin(g.time * 5) * 0.07, me.z);
      const plan = g.plan[me.team];
      if (rally && plan) {
        if (plan.receiver === me && !g.autoNow) {
          const spikeTime = plan.n === 2;
          const h = spikeTime ? C.CONTACT_H : plan.n === 1 ? 2.1 : 1.0;
          const t = timeDownTo(b, h);
          if (t !== null) {
            const q = ballAt(b, t);
            hitRing.visible = true;
            hitRing.position.set(q.x, 0.013, q.z);
            const now = spikeTime && t < 0.42 && t > 0.2;
            if (now) jumpText = '跳！';
            hitRing.material.color.set(spikeTime ? (now ? 0xff3355 : 0xff9f1c) : 0xffe14d);
          }
        } else if (plan.n === 1 && plan.set && plan.set.attacker === me) {
          hitRing.visible = true;
          hitRing.position.set(plan.set.target.x, 0.013, plan.set.target.z);
          hitRing.material.color.set(0xff9f1c);
        } else if (plan.blockers.includes(me)) {
          hitRing.visible = true;
          hitRing.position.set(side(me.team) * 0.45, 0.013, plan.blockSpot[me.id]);
          const tc = timeDownTo(b, C.CONTACT_H);
          const now = tc !== null && tc < BLOCK_APEX_T * 0.95 && tc > BLOCK_APEX_T * 0.45;
          if (now) jumpText = '拦！';
          hitRing.material.color.set(now ? 0xff3355 : 0x4cc9f0);
        }
      }
      if (hitRing.visible) hitRing.scale.setScalar(1 + Math.sin(g.time * 12) * 0.06);
    }
    // 没有任务时，显示这个位置该站哪里
    posRing.visible = false;
    if (me && g.state === 'rally' && !hitRing.visible && !g.autoNow) {
      const t = aiTarget(g, me);
      if (Math.hypot(t.x - me.x, t.z - me.z) > 0.7) { posRing.visible = true; posRing.position.set(t.x, 0.012, t.z); }
    }

    updateFx(dt);

    cheer = Math.max(0, cheer - dt);
    if (cheer > 0) {
      for (let i = 0; i < fans.count; i++) {
        const p = fanBase[i];
        mtx.makeTranslation(p.x, p.y + Math.abs(Math.sin(g.time * 14 + i)) * 0.25 * Math.min(1, cheer), p.z);
        fans.setMatrixAt(i, mtx);
      }
      fans.instanceMatrix.needsUpdate = true;
    }

    // 镜头：在玩家队后方，稍微跟着球；击球时震动
    const portrait = camera.aspect < 1;
    const back = portrait ? 22 : 17;
    camPos.lerp(new THREE.Vector3(-back + b.p.x * 0.12, portrait ? 11.5 : 8.2, b.p.z * 0.3), Math.min(1, dt * 2.5));
    camLook.lerp(new THREE.Vector3(b.p.x * 0.22, 1.2 + b.p.y * 0.12, b.p.z * 0.4), Math.min(1, dt * 3));
    camera.position.copy(camPos);
    if (shake > 0.002) {
      camera.position.x += (Math.random() - 0.5) * shake;
      camera.position.y += (Math.random() - 0.5) * shake;
      camera.position.z += (Math.random() - 0.5) * shake;
      shake *= Math.pow(0.002, dt);
    }
    camera.lookAt(camLook);

    renderer.render(scene, camera);
    return { jumpText };
  }

  const v3 = new THREE.Vector3();
  function project(x, y, z) {
    v3.set(x, y, z).project(camera);
    return { x: (v3.x * 0.5 + 0.5) * canvas.clientWidth, y: (-v3.y * 0.5 + 0.5) * canvas.clientHeight, behind: v3.z > 1 };
  }

  return { setGame, render, resize, project, fx, cheer: () => { cheer = 2; } };
}
