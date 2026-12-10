// 3D 画面：只读取 sim 的状态来画，不改动比赛。所有贴图都用 canvas 现场画出来，不需要外部素材。
import * as THREE from 'three';
import { C } from './config.js';
import { side, timeDownTo, ballAt, predictLand, humanPlayer } from './sim.js';

const TEAM_COLORS = [
  { shirt: 0xff7a3d, shorts: 0x2b2d42 }, // 玩家队：橘色
  { shirt: 0x2ec4b6, shorts: 0x1d3557 }, // 电脑队：青色
];
const SKIN = [0xf1c27d, 0xe0ac69, 0xffdbac, 0xc68642];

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

function makePlayer(p) {
  const col = TEAM_COLORS[p.team];
  const g = new THREE.Group();
  const body = new THREE.Group();
  g.add(body);
  const legs = [];
  for (const sz of [-0.13, 0.13]) {
    const hip = new THREE.Group();
    hip.position.set(0, 0.8, sz);
    const leg = box(0.2, 0.8, 0.2, SKIN[p.id % SKIN.length]);
    leg.position.y = -0.4;
    const shorts = box(0.24, 0.3, 0.24, col.shorts);
    shorts.position.y = -0.12;
    const shoe = box(0.3, 0.1, 0.22, 0xffffff);
    shoe.position.set(0.04, -0.78, 0);
    hip.add(leg, shorts, shoe);
    body.add(hip);
    legs.push(hip);
  }
  const torso = box(0.36, 0.6, 0.52, col.shirt);
  torso.position.y = 1.1;
  body.add(torso);
  const head = box(0.42, 0.42, 0.42, SKIN[p.id % SKIN.length]);
  head.position.y = 1.65;
  const hair = box(0.44, 0.12, 0.44, [0x2b1d0e, 0x111111, 0x6b4423, 0x3b2a1a][p.id % 4]);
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
    const sleeve = box(0.18, 0.22, 0.18, col.shirt);
    sleeve.position.y = -0.08;
    const arm = box(0.14, 0.62, 0.14, SKIN[p.id % SKIN.length]);
    arm.position.y = -0.35;
    sh.add(sleeve, arm);
    body.add(sh);
    arms.push(sh);
  }
  // 玩家头上的箭头
  let marker = null;
  if (p.human) {
    marker = new THREE.Mesh(new THREE.ConeGeometry(0.14, 0.28, 4), new THREE.MeshBasicMaterial({ color: 0xffe14d }));
    marker.rotation.x = Math.PI;
    marker.position.y = 2.25;
    g.add(marker);
  }
  return { g, body, legs, arms, marker, face: side(p.team) === -1 ? 0 : Math.PI, walk: 0 };
}

export function createRenderer(canvas) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFShadowMap;

  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x9fb8d6);
  scene.fog = new THREE.Fog(0x9fb8d6, 30, 60);

  const camera = new THREE.PerspectiveCamera(50, 1, 0.1, 120);

  scene.add(new THREE.HemisphereLight(0xffffff, 0x8a6a4a, 1.6));
  const sun = new THREE.DirectionalLight(0xffffff, 1.6);
  sun.position.set(-6, 18, 8);
  sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048);
  Object.assign(sun.shadow.camera, { left: -14, right: 14, top: 10, bottom: -10, near: 1, far: 50 });
  scene.add(sun);

  // 场馆地板（场外）
  const outer = new THREE.Mesh(new THREE.PlaneGeometry(40, 28), new THREE.MeshLambertMaterial({ color: 0x3f7f8f }));
  outer.rotation.x = -Math.PI / 2;
  outer.receiveShadow = true;
  scene.add(outer);

  // 球场木地板
  const wood = canvasTex(1024, 512, (ctx, w, h) => {
    ctx.fillStyle = '#e0a868';
    ctx.fillRect(0, 0, w, h);
    const rows = 16;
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

  // 白线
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
  line(-2.7, 0, LW, C.HW * 2);
  line(2.7, 0, LW, C.HW * 2);

  // 球网
  const netTex = canvasTex(512, 64, (ctx, w, h) => {
    ctx.clearRect(0, 0, w, h);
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

  // 墙和观众席（方块观众）
  const wallMat = new THREE.MeshLambertMaterial({ color: 0xc9d6e3 });
  const backWall = new THREE.Mesh(new THREE.PlaneGeometry(40, 14), wallMat);
  backWall.position.set(0, 7, -14);
  scene.add(backWall);
  const farWall = new THREE.Mesh(new THREE.PlaneGeometry(28, 14), wallMat);
  farWall.position.set(20, 7, 0);
  farWall.rotation.y = -Math.PI / 2;
  scene.add(farWall);
  const steps = 4;
  for (let i = 0; i < steps; i++) {
    const st = box(30, 0.5, 1.2, 0x5c6b7a);
    st.position.set(0, 0.25 + i * 0.5, -9 - i * 1.2);
    st.castShadow = false;
    scene.add(st);
  }
  const fanGeo = new THREE.BoxGeometry(0.45, 0.6, 0.45);
  const fans = new THREE.InstancedMesh(fanGeo, new THREE.MeshLambertMaterial(), 4 * 40);
  const fanColor = new THREE.Color();
  const fanBase = [];
  let fi = 0;
  const mtx = new THREE.Matrix4();
  for (let i = 0; i < steps; i++) {
    for (let k = 0; k < 40; k++) {
      if ((i * 7 + k * 13) % 5 === 0) continue;
      const pos = new THREE.Vector3(-14 + k * 0.72, 0.8 + i * 0.5, -9 - i * 1.2);
      fanBase.push(pos);
      mtx.setPosition(pos);
      fans.setMatrixAt(fi, mtx);
      fans.setColorAt(fi, fanColor.setHSL(((k * 37 + i * 91) % 100) / 100, 0.55, 0.55));
      fi++;
    }
  }
  fans.count = fi;
  scene.add(fans);

  // 球
  const ballTex = canvasTex(256, 128, (ctx, w, h) => {
    const cols = ['#ffd23f', '#3a86ff', '#ffffff'];
    for (let i = 0; i < 6; i++) { ctx.fillStyle = cols[i % 3]; ctx.fillRect((i * w) / 6, 0, w / 6 + 1, h); }
  });
  const ball = new THREE.Mesh(new THREE.SphereGeometry(C.BALL_R, 24, 16), new THREE.MeshLambertMaterial({ map: ballTex }));
  ball.castShadow = true;
  scene.add(ball);

  const blob = new THREE.Mesh(new THREE.CircleGeometry(0.2, 20), new THREE.MeshBasicMaterial({ color: 0x000000, transparent: true, opacity: 0.35, depthWrite: false }));
  blob.rotation.x = -Math.PI / 2;
  scene.add(blob);

  const ringGeo = new THREE.RingGeometry(0.32, 0.42, 32);
  const landRing = new THREE.Mesh(ringGeo, new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.8, depthWrite: false }));
  landRing.rotation.x = -Math.PI / 2;
  scene.add(landRing);
  const hitRing = new THREE.Mesh(new THREE.RingGeometry(0.5, 0.64, 32), new THREE.MeshBasicMaterial({ color: 0xffe14d, transparent: true, opacity: 0.9, depthWrite: false }));
  hitRing.rotation.x = -Math.PI / 2;
  scene.add(hitRing);
  const meRing = new THREE.Mesh(new THREE.RingGeometry(0.42, 0.5, 32), new THREE.MeshBasicMaterial({ color: 0xffe14d, transparent: true, opacity: 0.6, depthWrite: false }));
  meRing.rotation.x = -Math.PI / 2;
  scene.add(meRing);

  let models = [];
  const camPos = new THREE.Vector3(-15, 7, 0);
  const camLook = new THREE.Vector3(0, 1.5, 0);
  let cheer = 0;

  function setGame(g) {
    for (const m of models) scene.remove(m.g);
    models = g.players.map(makePlayer);
    for (const m of models) scene.add(m.g);
  }

  function resize() {
    const w = canvas.clientWidth, h = canvas.clientHeight;
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.fov = w / h < 1 ? 70 : 50;
    camera.updateProjectionMatrix();
  }

  function animatePlayer(m, p, b, dt, time) {
    m.g.position.set(p.x, p.y, p.z);
    // 面向球（水平方向）
    const want = Math.atan2(-(b.p.z - p.z), b.p.x - p.x);
    let d = want - m.face;
    while (d > Math.PI) d -= 2 * Math.PI;
    while (d < -Math.PI) d += 2 * Math.PI;
    m.face += d * Math.min(1, dt * 8);
    m.g.rotation.y = m.face;

    const moving = p.speed > 0.3 && p.y === 0;
    m.walk += dt * (moving ? 12 : 0);
    const sw = moving ? Math.sin(m.walk) * 0.6 : 0;
    m.legs[0].rotation.z = sw;
    m.legs[1].rotation.z = -sw;
    if (p.y > 0) { m.legs[0].rotation.z = 0.5; m.legs[1].rotation.z = -0.2; }

    // 手臂：rotation.z 正值 = 往前举
    let a0 = -sw * 0.6, a1 = sw * 0.6;
    const t = p.animT;
    const k = p.anim ? Math.sin(Math.min(1, t / 0.45) * Math.PI) : 0;
    if (p.anim === 'bump') { a0 = a1 = 1.2 * k + 0.2; }
    else if (p.anim === 'set') { a0 = a1 = 2.9 * k; }
    else if (p.anim === 'spike') { a0 = 1.2 * k; a1 = t < 0.15 ? 3.4 : 3.4 - (t - 0.15) * 10; }
    else if (p.anim === 'jump') { a0 = a1 = 2.4 * k; }
    else if (p.y > 0) { a0 = 0.8; a1 = 2.6; }
    m.arms[0].rotation.z = a0;
    m.arms[1].rotation.z = a1;
    m.body.position.y = moving ? Math.abs(Math.sin(m.walk)) * 0.05 : 0;
    if (m.marker) m.marker.position.y = 2.25 + Math.sin(time * 4) * 0.06;
  }

  function render(g, dt) {
    const b = g.ball;
    for (let i = 0; i < models.length; i++) animatePlayer(models[i], g.players[i], b, dt, g.time);

    ball.position.set(b.p.x, b.p.y, b.p.z);
    ball.rotation.z -= b.spin * dt;
    ball.rotation.y += b.spin * 0.3 * dt;
    blob.position.set(b.p.x, 0.01, b.p.z);
    blob.scale.setScalar(Math.max(0.4, 1.2 - b.p.y * 0.12));

    const rally = g.state === 'rally' && b.inPlay;
    landRing.visible = rally && g.diff.marker;
    if (landRing.visible) {
      const l = predictLand(b);
      landRing.position.set(l.x, 0.012, l.z);
      landRing.material.color.set(Math.abs(l.x) <= C.HL && Math.abs(l.z) <= C.HW ? 0xffffff : 0xff5566);
      landRing.scale.setScalar(1 + Math.sin(g.time * 10) * 0.08);
    }

    // 轮到玩家击球时，显示该站的位置（要扣球时显示「跳」的时机）
    const me = humanPlayer(g);
    hitRing.visible = false;
    let jumpNow = false;
    if (me) {
      meRing.position.set(me.x, 0.011, me.z);
      const plan = g.plan[me.team];
      if (rally && plan && plan.receiver === me) {
        const spikeTime = plan.n === 2 && b.v.y > -6;
        const h = spikeTime ? C.REACH_TOP + 0.6 : plan.n === 1 ? 1.9 : 1.1;
        const t = timeDownTo(b, h);
        if (t !== null) {
          const q = ballAt(b, t);
          hitRing.visible = true;
          hitRing.position.set(q.x, 0.013, q.z);
          jumpNow = spikeTime && t < 0.42 && t > 0.2;
          hitRing.material.color.set(spikeTime ? (jumpNow ? 0xff3355 : 0xff9f1c) : 0xffe14d);
        }
      }
    }

    // 观众欢呼
    cheer = Math.max(0, cheer - dt);
    if (cheer > 0) {
      for (let i = 0; i < fans.count; i++) {
        const p = fanBase[i];
        mtx.setPosition(p.x, p.y + Math.abs(Math.sin(g.time * 14 + i)) * 0.25 * Math.min(1, cheer), p.z);
        fans.setMatrixAt(i, mtx);
      }
      fans.instanceMatrix.needsUpdate = true;
    }

    // 镜头：在玩家队后方，稍微跟着球
    const aspect = camera.aspect;
    const back = aspect < 1 ? 20 : 15;
    camPos.lerp(new THREE.Vector3(-back + b.p.x * 0.12, aspect < 1 ? 10 : 7.2, b.p.z * 0.3), Math.min(1, dt * 2.5));
    camLook.lerp(new THREE.Vector3(b.p.x * 0.25, 1.2 + b.p.y * 0.15, b.p.z * 0.4), Math.min(1, dt * 3));
    camera.position.copy(camPos);
    camera.lookAt(camLook);

    renderer.render(scene, camera);
    return { jumpNow };
  }

  return { setGame, render, resize, cheer: () => { cheer = 2; } };
}
