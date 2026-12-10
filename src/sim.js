// 比赛模拟：不依赖画面，可以在 Node 里跑测试（见 test/sim.test.mjs）。
// main.js 每个固定步长呼叫 stepGame(g, input)，再读 g 的状态来画画面，读 g.events 来播音效和提示。
import { C, DIFF } from './config.js';

export const side = (team) => (team === 0 ? -1 : 1);
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const APEX_T = C.JUMP_V / C.PG; // 起跳到最高点的时间

let rng = Math.random;
export function setRng(fn) { rng = fn; }
function gauss() {
  let u = 0;
  while (!u) u = rng();
  return Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * rng());
}

// ---------- 弹道工具 ----------
// 吊球：从 p 飞到 t，最高点高度 apex
function lob(p, t, apex) {
  apex = Math.max(apex, p.y + 0.2, t.y + 0.2);
  const vy = Math.sqrt(2 * C.G * (apex - p.y));
  const T = vy / C.G + Math.sqrt((2 * (apex - t.y)) / C.G);
  return { x: (t.x - p.x) / T, y: vy, z: (t.z - p.z) / T };
}
// 直线型（扣球）：用时间 T 从 p 飞到 t
function drive(p, t, T) {
  return { x: (t.x - p.x) / T, y: (t.y - p.y + 0.5 * C.G * T * T) / T, z: (t.z - p.z) / T };
}
function heightAtX(p, v, x) {
  if (Math.abs(v.x) < 1e-6) return null;
  const t = (x - p.x) / v.x;
  if (t < 0) return null;
  return p.y + v.y * t - 0.5 * C.G * t * t;
}
// 过网吊球：高度不够就把最高点往上加
function overNet(p, t, apex) {
  let v = lob(p, t, apex);
  for (let k = 0; k < 24; k++) {
    const h = heightAtX(p, v, 0);
    if (h === null || h > C.NET_H + C.BALL_R + 0.3) break;
    apex += 0.25;
    v = lob(p, t, apex);
  }
  return v;
}
function spikeVel(p, t) {
  const tt = { ...t };
  for (let k = 0; k < 14; k++) {
    const d = Math.hypot(tt.x - p.x, tt.z - p.z);
    const T = Math.max(0.32, d / 17) * (1 + k * 0.07);
    const v = drive(p, tt, T);
    const h = heightAtX(p, v, 0);
    if (h !== null && h > C.NET_H + C.BALL_R + 0.06) return v;
    if (Math.abs(tt.x) < C.HL - 0.6) tt.x += Math.sign(tt.x) * 0.4; // 打深一点
  }
  return overNet(p, tt, p.y + 1);
}
// 球从现在起下降到高度 h 的时间（到不了就回 null）
export function timeDownTo(b, h) {
  const disc = b.v.y * b.v.y + 2 * C.G * (b.p.y - h);
  if (disc < 0) return null;
  const t = (b.v.y + Math.sqrt(disc)) / C.G;
  return t >= 0 ? t : null;
}
export function ballAt(b, t) {
  return { x: b.p.x + b.v.x * t, y: b.p.y + b.v.y * t - 0.5 * C.G * t * t, z: b.p.z + b.v.z * t };
}
export function predictLand(b) {
  const t = timeDownTo(b, C.BALL_R) ?? 0;
  return { ...ballAt(b, t), t };
}
export function inCourt(x, z, margin = 0) {
  return Math.abs(x) <= C.HL + C.BALL_R + margin && Math.abs(z) <= C.HW + C.BALL_R + margin;
}

// ---------- 建立比赛 ----------
export function createGame(opts = {}) {
  const g = {
    diff: DIFF[opts.difficulty] || DIFF.normal,
    allAI: !!opts.allAI,
    win: opts.win || C.WIN,
    score: [0, 0],
    servingTeam: 0,
    serverIdx: [0, 0],
    server: null,
    state: 'serve', // serve | rally | dead | gameover
    timer: 0,
    time: 0,
    winner: null,
    rallyHits: 0,
    events: [],
    plan: [null, null],
    players: [],
    ball: {
      p: { x: 0, y: 1, z: 0 }, v: { x: 0, y: 0, z: 0 }, spin: 0,
      inPlay: false, touchTeam: null, touches: 0, lastPlayer: null, lastTeam: null,
      flightT: 0, netTouched: false,
    },
  };
  for (let team = 0; team < 2; team++) {
    for (let idx = 0; idx < 2; idx++) {
      g.players.push({
        id: team * 2 + idx, team, idx, x: 0, z: 0, y: 0, vy: 0, speed: 0,
        human: !g.allAI && team === 0 && idx === 0,
        anim: null, animT: 0, hitBuf: 0,
      });
    }
  }
  setupServe(g);
  return g;
}

export const partner = (g, p) => g.players.find((q) => q.team === p.team && q !== p);
const teamPlayers = (g, team) => g.players.filter((q) => q.team === team);
export const humanPlayer = (g) => g.players.find((p) => p.human) || null;

function basePos(p) {
  const s = side(p.team);
  return { x: s * 5.2, z: p.idx === 0 ? -2 : 2 };
}

function setupServe(g) {
  const t = g.servingTeam, s = side(t);
  for (const p of g.players) {
    const b = basePos(p);
    p.x = b.x; p.z = b.z; p.y = 0; p.vy = 0; p.anim = null; p.hitBuf = 0;
  }
  const sv = g.players.find((p) => p.team === t && p.idx === g.serverIdx[t]);
  sv.x = s * (C.HL + 0.9);
  sv.z = sv.idx === 0 ? -1.2 : 1.2;
  const mate = partner(g, sv);
  mate.x = s * 2.6;
  mate.z = -sv.z * 0.8;
  g.server = sv;
  const b = g.ball;
  Object.assign(b, { inPlay: false, touchTeam: null, touches: 0, lastPlayer: null, lastTeam: null, flightT: 0, netTouched: false });
  b.v = { x: 0, y: 0, z: 0 };
  holdBall(g);
  g.plan = [null, null];
  g.state = 'serve';
  g.timer = 0;
  g.rallyHits = 0;
}

function holdBall(g) {
  const sv = g.server, s = side(sv.team);
  g.ball.p = { x: sv.x - s * 0.35, y: 1.05 + sv.y, z: sv.z + 0.3 };
}

function serve(g, aim) {
  const sv = g.server, s = side(sv.team);
  const from = { x: sv.x - s * 0.3, y: 2.55, z: sv.z };
  let tx, tz;
  if (sv.human && aim) {
    tx = -s * (4.6 + aim.fwd * 2.4);
    tz = aim.side * 2.8;
  } else {
    tx = -s * (3 + rng() * 4);
    tz = (rng() * 2 - 1) * 2.8;
  }
  const err = sv.human ? 0.35 : g.diff.aiErr * 0.8;
  tx += gauss() * err; tz += gauss() * err;
  const b = g.ball;
  b.p = from;
  b.v = overNet(from, { x: tx, y: C.BALL_R, z: tz }, 3.6 + rng() * 0.6);
  b.spin = 8;
  b.inPlay = true;
  b.lastTeam = sv.team;
  b.lastPlayer = sv;
  b.touchTeam = sv.team;
  b.touches = 3; // 发球后同队不能再碰
  b.flightT = 0;
  b.netTouched = false;
  sv.anim = 'spike'; sv.animT = 0;
  g.state = 'rally';
  g.events.push({ type: 'serve', team: sv.team, human: sv.human });
  replan(g);
}

// ---------- 击球 ----------
export function canHit(g, p) {
  const b = g.ball;
  if (g.state !== 'rally' || !b.inPlay) return false;
  if (b.lastPlayer === p) return false;
  const n = b.touchTeam === p.team ? b.touches : 0;
  if (n >= 3) return false;
  if (side(p.team) * b.p.x < -0.15) return false; // 球在对面
  if (b.flightT < 0.1) return false;
  const r = C.REACH_R * (p.human ? 1.2 : 1);
  const dx = b.p.x - p.x, dz = b.p.z - p.z;
  if (dx * dx + dz * dz > r * r) return false;
  return b.p.y >= C.REACH_LOW && b.p.y <= C.REACH_TOP + p.y + 0.15;
}

function pickOpenSpot(g, team) {
  // 电脑挑离对手最远的落点
  const s = side(team), opp = teamPlayers(g, 1 - team);
  let best = null, bestD = -1;
  for (let k = 0; k < 8; k++) {
    const c = { x: -s * (2.5 + rng() * (C.HL - 3.5)), z: (rng() * 2 - 1) * (C.HW - 0.9) };
    const d = Math.min(...opp.map((o) => Math.hypot(o.x - c.x, o.z - c.z)));
    if (d > bestD) { bestD = d; best = c; }
  }
  return best;
}

function hitBall(g, p, aim) {
  const b = g.ball, s = side(p.team), mate = partner(g, p);
  const n = b.touchTeam === p.team ? b.touches : 0;
  const incoming = Math.hypot(b.v.x, b.v.y, b.v.z);
  let err = p.human ? 0.3 : g.diff.aiErr;
  if (n === 0 && incoming > 13) err *= 1.7; // 接扣球比较难
  const from = { ...b.p };
  const overhead = b.p.y > 1.8;
  let kind, v;

  if (p.y > 0.3 && Math.abs(b.p.x) < 3.8 && b.p.y > C.NET_H + 0.2) {
    kind = 'spike';
    let t;
    if (p.human && aim) t = { x: -s * (5 + aim.fwd * 2.2), z: aim.side * 3 };
    else t = pickOpenSpot(g, p.team);
    t.x += gauss() * err * 0.8; t.z += gauss() * err * 0.8;
    v = spikeVel(from, { x: t.x, y: C.BALL_R, z: t.z });
  } else if (n === 0) {
    kind = overhead ? 'set' : 'bump';
    const t = { x: s * C.SET_X + gauss() * err * 0.7, y: 2.0, z: gauss() * err };
    v = lob(from, t, 3.9 + rng() * 0.4);
  } else if (n === 1) {
    kind = overhead ? 'set' : 'bump';
    const t = { x: s * C.ATTACK_X + gauss() * err * 0.5, y: 3.0, z: clamp(mate.z, -2.8, 2.8) + gauss() * err * 0.6 };
    v = lob(from, t, 4.8 + rng() * 0.4);
  } else {
    kind = overhead ? 'set' : 'bump';
    let t;
    if (p.human && aim) t = { x: -s * (4.6 + aim.fwd * 2.4), z: aim.side * 3 };
    else t = pickOpenSpot(g, p.team);
    t.x += gauss() * err; t.z += gauss() * err;
    v = overNet(from, { x: t.x, y: C.BALL_R, z: t.z }, 4.0);
  }

  b.v = v;
  b.spin = kind === 'spike' ? 14 : 5;
  if (b.touchTeam !== p.team) { b.touchTeam = p.team; b.touches = 0; }
  b.touches++;
  b.lastPlayer = p;
  b.lastTeam = p.team;
  b.flightT = 0;
  b.netTouched = false;
  p.anim = kind; p.animT = 0; p.hitBuf = 0;
  g.rallyHits++;
  g.events.push({ type: 'hit', kind, team: p.team, human: p.human, touch: b.touches });
  replan(g);
}

// ---------- 电脑的计划（每次球的轨迹改变时重算） ----------
function replan(g) {
  const b = g.ball, land = predictLand(b);
  const incoming = Math.hypot(b.v.x, b.v.y, b.v.z);
  for (let team = 0; team < 2; team++) {
    const s = side(team);
    const n = b.touchTeam === team ? b.touches : 0;
    const plan = { receiver: null, miss: false, spike: false, t0: g.time, n };
    if (b.inPlay && n < 3) {
      if (b.touchTeam === team && n >= 1) {
        plan.receiver = partner(g, b.lastPlayer);
      } else if (b.touchTeam !== team && s * land.x > -0.4) {
        let best = null, bestD = Infinity;
        for (const p of teamPlayers(g, team)) {
          const d = Math.hypot(p.x - land.x, p.z - land.z);
          if (d < bestD) { bestD = d; best = p; }
        }
        plan.receiver = best;
        // 明显出界的球，电脑会放掉（简单难度偶尔还是会去接）
        if (!best.human && !inCourt(land.x, land.z, -0.1) && !inCourt(land.x, land.z, 0.5)) {
          if (rng() > (g.diff === DIFF.easy ? 0.3 : 0.05)) plan.receiver = null;
        }
      }
      const r = plan.receiver;
      if (r && !r.human) {
        plan.miss = rng() < g.diff.aiMiss * (incoming > 13 ? 2 : 1) * (n === 0 ? 1 : 0.4);
        plan.spike = n === 2 && rng() < g.diff.spike;
      }
    }
    g.plan[team] = plan;
  }
}

// 球员该站的点（电脑用；人类的队友也用这个）
function aiTarget(g, p) {
  const b = g.ball, s = side(p.team), plan = g.plan[p.team];
  if (g.state === 'serve') {
    if (p === g.server) return { x: p.x, z: p.z };
    if (p.team === g.servingTeam) return { x: s * 2.6, z: -g.server.z * 0.8 };
    return basePos(p);
  }
  if (g.state !== 'rally' || !plan) return basePos(p);
  const n = b.touchTeam === p.team ? b.touches : 0;

  if (plan.receiver === p) {
    // 去球会下降到可击球高度的位置
    if (g.time - plan.t0 < (plan.n === 0 ? g.diff.react : 0.05)) return { x: p.x, z: p.z };
    let h = plan.n === 1 ? 1.9 : 1.1;
    if (plan.spike) h = C.REACH_TOP + 0.75;
    let t = timeDownTo(b, h);
    if (t === null) { plan.spike = false; t = timeDownTo(b, 1.1) ?? 0; }
    const q = ballAt(b, t);
    return { x: q.x + s * 0.3, z: q.z };
  }
  const recv = plan.receiver;
  if (recv && recv.team === p.team) {
    if (n === 0) return { x: s * C.SET_X, z: recv.z > 0 ? -0.6 : 0.6 };      // 准备二传
    if (n === 1) return { x: s * (C.ATTACK_X + 2.2), z: clamp(p.z, -2.6, 2.6) }; // 准备进攻
    if (n === 2) return { x: s * 4.2, z: -recv.z * 0.5 };                     // 补位
  }
  return basePos(p);
}

function moveToward(p, tx, tz, speed, dt) {
  const dx = tx - p.x, dz = tz - p.z, d = Math.hypot(dx, dz);
  if (d < 0.04) { p.speed = 0; return; }
  const step = Math.min(d, speed * dt);
  p.x += (dx / d) * step; p.z += (dz / d) * step;
  p.speed = step / dt;
}

function clampPlayer(g, p) {
  const s = side(p.team);
  if (g.state === 'serve' && p === g.server) {
    p.x = s * clamp(s * p.x, C.HL + 0.4, C.HL + 2);
    p.z = clamp(p.z, -C.HW + 0.3, C.HW - 0.3);
    return;
  }
  p.x = s * clamp(s * p.x, 0.45, C.HL + 3);
  p.z = clamp(p.z, -C.HW - 2.5, C.HW + 2.5);
}

function jump(p) {
  if (p.y === 0 && p.vy === 0) { p.vy = C.JUMP_V; p.anim = p.anim || 'jump'; p.animT = 0; }
}

function updateAI(g, p, dt) {
  const t = aiTarget(g, p);
  moveToward(p, t.x, t.z, C.MOVE * (p.team === 1 ? g.diff.aiSpeed : 0.95), dt);
  const plan = g.plan[p.team];
  if (g.state !== 'rally' || !plan || plan.receiver !== p || plan.miss) return;
  const b = g.ball;
  if (plan.spike) {
    const th = timeDownTo(b, C.REACH_TOP + 0.75);
    if (th !== null && th <= APEX_T + 0.03 && Math.hypot(t.x - p.x, t.z - p.z) < 0.9) jump(p);
    if (p.y > 0.3 && b.p.y > C.NET_H + 0.2 && canHit(g, p)) hitBall(g, p);
    else if (p.y === 0 && canHit(g, p) && b.v.y < 0 && b.p.y < 1.3) hitBall(g, p); // 没跳到就垫过去
    return;
  }
  const h = plan.n === 1 ? 1.9 : 1.1;
  if (canHit(g, p) && ((b.v.y < 0 && b.p.y <= h + 0.25) || b.p.y < C.REACH_LOW + 0.35)) hitBall(g, p);
}

function updateHuman(g, p, input, dt) {
  let mx = input.mx || 0, mz = input.mz || 0;
  const m = Math.hypot(mx, mz);
  if (m > 1) { mx /= m; mz /= m; }
  // 画面上方 = 往球网方向（玩家队在 x<0，所以是 +x）
  const sp = C.MOVE * (p.y > 0 ? 0.6 : 1);
  if (g.state === 'serve' && p === g.server) {
    p.z += mz * sp * dt; // 发球时只能左右移动
    p.speed = Math.abs(mz) * sp;
  } else {
    p.x += mx * sp * dt * -side(p.team);
    p.z += mz * sp * dt;
    p.speed = Math.hypot(mx, mz) * sp;
  }
  const aim = { fwd: mx, side: mz };
  if (input.jump && g.state === 'rally') jump(p);
  if (input.hit) {
    if (g.state === 'serve' && p === g.server) { serve(g, aim); return; }
    p.hitBuf = 0.22;
    if (!canHit(g, p)) { p.anim = p.y > 0 ? 'spike' : 'bump'; p.animT = 0; }
  }
  if (p.hitBuf > 0) {
    p.hitBuf -= dt;
    if (canHit(g, p)) hitBall(g, p, aim);
  }
}

// ---------- 得分 ----------
function point(g, loser, reason) {
  const winner = 1 - loser;
  g.score[winner]++;
  g.ball.inPlay = false;
  const switched = winner !== g.servingTeam;
  if (switched) {
    g.servingTeam = winner;
    g.serverIdx[winner] = 1 - g.serverIdx[winner];
  }
  const [a, c] = g.score;
  if (Math.max(a, c) >= g.win && Math.abs(a - c) >= 2) g.winner = winner;
  g.events.push({ type: 'point', winner, reason, score: [...g.score], rally: g.rallyHits });
  g.state = 'dead';
  g.timer = 0;
}

function stepBall(g, dt) {
  const b = g.ball;
  const px = b.p.x;
  b.flightT += dt;
  b.v.y -= C.G * dt;
  b.p.x += b.v.x * dt; b.p.y += b.v.y * dt; b.p.z += b.v.z * dt;

  if (b.inPlay && Math.sign(px) !== Math.sign(b.p.x) && px !== 0) {
    if (Math.abs(b.p.z) < C.NET_HW && b.p.y - C.BALL_R < C.NET_H && b.p.y > 0) {
      // 撞网：弹回原来那一边
      b.p.x = Math.sign(px) * (C.BALL_R + 0.02);
      b.v.x = -b.v.x * 0.25; b.v.z *= 0.6;
      if (b.v.y > 0) b.v.y *= 0.3;
      b.netTouched = true;
      g.events.push({ type: 'net' });
      replan(g);
    } else {
      b.touchTeam = null; b.touches = 0; b.lastPlayer = null;
      replan(g);
    }
  }

  if (b.p.y <= C.BALL_R) {
    b.p.y = C.BALL_R;
    if (b.inPlay) {
      const landTeam = b.p.x < 0 ? 0 : 1;
      if (inCourt(b.p.x, b.p.z)) point(g, landTeam, b.netTouched && b.lastTeam === landTeam ? 'net' : 'in');
      else point(g, b.lastTeam ?? landTeam, 'out');
      g.events.push({ type: 'bounce', x: b.p.x, z: b.p.z });
    }
    // 死球后在地上弹几下
    b.v.y = Math.abs(b.v.y) * 0.45;
    b.v.x *= 0.7; b.v.z *= 0.7;
    if (b.v.y < 0.6) b.v.y = 0;
  }
  b.spin *= 0.995;
}

// input: { mx, mz, hit, jump }（hit/jump 是这一步刚按下）
export function stepGame(g, input = {}) {
  const dt = C.DT;
  g.time += dt;
  if (g.state === 'gameover') return;
  g.timer += dt;

  for (const p of g.players) {
    if (p.human) updateHuman(g, p, input, dt);
    else updateAI(g, p, dt);
    if (p.y > 0 || p.vy > 0) {
      p.vy -= C.PG * dt;
      p.y += p.vy * dt;
      if (p.y <= 0) { p.y = 0; p.vy = 0; }
    }
    clampPlayer(g, p);
    if (p.anim) { p.animT += dt; if (p.animT > 0.45) p.anim = null; }
  }

  if (g.state === 'serve') {
    holdBall(g);
    if (!g.server.human && g.timer > 1.2) serve(g);
  } else if (g.state === 'rally' || g.state === 'dead') {
    stepBall(g, dt);
  }
  if (g.state === 'dead' && g.timer > 1.8) {
    if (g.winner !== null) {
      g.state = 'gameover';
      g.events.push({ type: 'gameover', winner: g.winner, score: [...g.score] });
    } else setupServe(g);
  }
}
