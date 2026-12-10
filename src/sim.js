// 比赛模拟（6 对 6）：不依赖画面，可以在 Node 里跑测试（见 test/）。
// main.js 每个固定步长呼叫 stepGame(g, input)，再读 g 的状态来画画面，读 g.events 来播音效和特效。
//
// 规则重点：轮转（6 个位置）、每队 3 次触球（拦网不算）、后排进攻要在进攻线后起跳、落地得分制。
// 玩家整场固定操控一个位置（二传/主攻/副攻/接应），其他人由电脑依照各自位置的职责行动。
import { C, DIFF, TACTICS, LINEUP } from './config.js';

export const side = (team) => (team === 0 ? -1 : 1);
export const rightZ = (team) => -side(team); // 该队面向球网时，右手边的 z 方向
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
export const APEX_T = C.JUMP_V / C.PG;
export const BLOCK_APEX_T = C.BLOCK_V / C.PG;
export const isFront = (p) => p.pos === 2 || p.pos === 3 || p.pos === 4;
const dist2d = (a, b) => Math.hypot(a.x - b.x, a.z - b.z);

let rng = Math.random;
export function setRng(fn) { rng = fn; }
function gauss() {
  let u = 0;
  while (!u) u = rng();
  return Math.sqrt(-2 * Math.log(u)) * Math.cos(2 * Math.PI * rng());
}

// ---------- 弹道工具 ----------
function lob(p, t, apex) {
  apex = Math.max(apex, p.y + 0.2, t.y + 0.2);
  const vy = Math.sqrt(2 * C.G * (apex - p.y));
  const T = vy / C.G + Math.sqrt((2 * (apex - t.y)) / C.G);
  return { x: (t.x - p.x) / T, y: vy, z: (t.z - p.z) / T };
}
function drive(p, t, T) {
  return { x: (t.x - p.x) / T, y: (t.y - p.y + 0.5 * C.G * T * T) / T, z: (t.z - p.z) / T };
}
function heightAtX(p, v, x) {
  if (Math.abs(v.x) < 1e-6) return null;
  const t = (x - p.x) / v.x;
  if (t < 0) return null;
  return p.y + v.y * t - 0.5 * C.G * t * t;
}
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
function spikeVel(p, t, speed) {
  const tt = { ...t };
  for (let k = 0; k < 14; k++) {
    const d = Math.hypot(tt.x - p.x, tt.z - p.z);
    const T = Math.max(0.3, d / speed) * (1 + k * 0.07);
    const v = drive(p, tt, T);
    const h = heightAtX(p, v, 0);
    if (h !== null && h > C.NET_H + C.BALL_R + 0.06) return v;
    if (Math.abs(tt.x) < C.HL - 0.6) tt.x += Math.sign(tt.x) * 0.4;
  }
  return overNet(p, tt, p.y + 1);
}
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
// 位置 1~6 的基本站位：[离网距离, 往右手边的距离]
const POS_BASE = { 1: [7, 3], 2: [2.6, 3], 3: [2.6, 0], 4: [2.6, -3], 5: [7, -3], 6: [7.8, 0] };
const NUMS = [1, 7, 4, 9, 12, 5];

function emptyPlan() {
  return { receiver: null, miss: false, spike: false, t0: 0, n: 0, set: null, setDone: false,
    blockers: [], blockSpot: {}, blockJit: {}, blockZ: null, decoys: [], diveTried: false };
}

export function createGame(opts = {}) {
  const diff = DIFF[opts.difficulty] || DIFF.normal;
  const roleIdx = Number.isInteger(opts.role) && opts.role >= 0 && opts.role < 6 ? opts.role : 0;
  const g = {
    diff,
    mateDiff: DIFF.normal,
    allAI: !!opts.allAI,
    assist: opts.assist ?? diff.assist,
    win: opts.win || C.WIN,
    tactic: 'auto',
    score: [0, 0],
    servingTeam: 0,
    server: null,
    state: 'serve', // serve | rally | dead | gameover
    timer: 0,
    time: 0,
    hitstop: 0,
    pend: { hit: false, jump: false, dive: false },
    winner: null,
    rallyHits: 0,
    events: [],
    plan: [emptyPlan(), emptyPlan()],
    players: [],
    teams: [[], []],
    active: null,
    autoNow: false,
    landCache: { x: 0, y: 0, z: 0, t: 0 },
    ball: {
      p: { x: 0, y: 1, z: 0 }, v: { x: 0, y: 0, z: 0 }, spin: 0,
      inPlay: false, touchTeam: null, touches: 0, lastPlayer: null, lastTeam: null,
      flightT: 0, netTouched: false, blockable: false, lastKind: null,
    },
  };
  for (let team = 0; team < 2; team++) {
    for (let i = 0; i < 6; i++) {
      const p = {
        id: team * 6 + i, team, num: NUMS[i], role: LINEUP[i], setter: LINEUP[i] === 'S', pos: i + 1,
        x: 0, z: 0, y: 0, vy: 0, speed: 0, anim: null, animT: 0, hitBuf: 0,
        dive: 0, down: 0, ddx: 0, ddz: 0, takeoffX: 0, decoyed: false,
      };
      g.players.push(p);
      g.teams[team].push(p);
    }
  }
  g.active = g.allAI ? null : g.teams[0][roleIdx];
  setupServe(g);
  return g;
}

const D = (g, team) => (g.allAI || team === 1 ? g.diff : g.mateDiff);
export const humanPlayer = (g) => g.active;

export function basePos(p) {
  const s = side(p.team), R = rightZ(p.team), [bx, bz] = POS_BASE[p.pos];
  return { x: s * bx, z: R * bz };
}

// 发球后各自换到专位：前排 主攻左、副攻中、二传/接应右；后排 二传/接应右后、主攻中后、副攻左后
const SPEC_FRONT = { OH: -3, MB: 0, S: 2.6, OPP: 2.6 };
const SPEC_BACK = { S: 3, OPP: 3, OH: 0, MB: -3 };
export function specialtyPos(p) {
  const s = side(p.team), R = rightZ(p.team);
  if (isFront(p)) return { x: s * 2.4, z: R * SPEC_FRONT[p.role] };
  return { x: s * (p.role === 'OH' ? 7.6 : 6.8), z: R * SPEC_BACK[p.role] };
}
// 接发球的人：两个主攻 + 后排副攻（代替自由人）
const isPasser = (p) => p.role === 'OH' || (p.role === 'MB' && !isFront(p));

function setupServe(g) {
  const t = g.servingTeam;
  for (const p of g.players) {
    const b = basePos(p);
    Object.assign(p, { x: b.x, z: b.z, y: 0, vy: 0, anim: null, hitBuf: 0, dive: 0, down: 0, speed: 0, decoyed: false });
  }
  for (const p of g.teams[t]) if (isFront(p)) p.x = side(t) * 1.0;
  // 接发球站位：三人接球线，二传躲在网前右边准备，前排副攻/接应在网前，后排接应躲在右后方
  const rt = 1 - t, s = side(rt), R = rightZ(rt);
  const passers = g.teams[rt].filter(isPasser).sort((a, b) => R * basePos(a).z - R * basePos(b).z);
  passers.forEach((p, i) => { p.x = s * 6.2; p.z = R * [-2.9, 0, 2.9][i]; });
  for (const p of g.teams[rt]) {
    if (isPasser(p)) continue;
    if (p.setter) { p.x = s * (isFront(p) ? 1.3 : 2.2); p.z = R * (isFront(p) ? 1.4 : 2.2); }
    else if (p.role === 'MB') { p.x = s * 1.6; p.z = 0; }
    else if (isFront(p)) { p.x = s * 1.6; p.z = R * 3; }
    else { p.x = s * 8.2; p.z = R * 3.6; }
  }
  const sv = g.teams[t].find((p) => p.pos === 1);
  sv.x = side(t) * (C.HL + 0.9);
  sv.z = rightZ(t) * 2.2;
  g.server = sv;
  const b = g.ball;
  Object.assign(b, { inPlay: false, touchTeam: null, touches: 0, lastPlayer: null, lastTeam: null,
    flightT: 0, netTouched: false, blockable: false, lastKind: null });
  b.v = { x: 0, y: 0, z: 0 };
  holdBall(g);
  g.plan = [emptyPlan(), emptyPlan()];
  g.state = 'serve';
  g.timer = 0;
  g.rallyHits = 0;
}

function holdBall(g) {
  const sv = g.server, s = side(sv.team);
  g.ball.p = { x: sv.x - s * 0.35, y: 1.05 + sv.y, z: sv.z + 0.3 };
}

function serve(g, aim) {
  const sv = g.server, s = side(sv.team), d = D(g, sv.team);
  const human = sv === g.active && !g.autoNow;
  const from = { x: sv.x - s * 0.3, y: 2.6, z: sv.z };
  let tx, tz, apex = 3.7 + rng() * 0.5;
  if (human && aim) { tx = -s * (5 + aim.fwd * 3); tz = aim.side * 3.4; }
  else {
    tx = -s * (3 + rng() * 5);
    tz = (rng() * 2 - 1) * 3.4;
    if (d === DIFF.hard && rng() < 0.35) apex = 3.0; // 跳发：比较平、比较快
  }
  const err = human ? 0.4 : d.aiErr * 0.8;
  tx += gauss() * err; tz += gauss() * err;
  const b = g.ball;
  b.p = from;
  b.v = overNet(from, { x: tx, y: C.BALL_R, z: tz }, apex);
  b.spin = 8;
  Object.assign(b, { inPlay: true, lastTeam: sv.team, lastPlayer: sv, touchTeam: sv.team, touches: 3,
    flightT: 0, netTouched: false, blockable: false, lastKind: 'serve' });
  sv.anim = 'spike'; sv.animT = 0;
  g.state = 'rally';
  g.hitstop = 0.03;
  g.events.push({ type: 'serve', team: sv.team, human, x: from.x, y: from.y, z: from.z });
  replan(g);
}

// ---------- 击球 ----------
function reachR(g, p) {
  return C.REACH_R * (p === g.active ? 1.2 : 1) * (diving(p) ? 1.35 : 1);
}

// 扑出去的途中，以及刚落地的一瞬间，都还能把球救起来
const diving = (p) => p.dive > 0 || p.down > C.DOWN_T - 0.15;

export function canHit(g, p) {
  const b = g.ball;
  if (g.state !== 'rally' || !b.inPlay || (p.down > 0 && !diving(p))) return false;
  if (b.lastPlayer === p) return false;
  const n = b.touchTeam === p.team ? b.touches : 0;
  if (n >= 3) return false;
  if (side(p.team) * b.p.x < -0.15) return false;
  if (b.flightT < 0.08) return false;
  const r = reachR(g, p);
  const dx = b.p.x - p.x, dz = b.p.z - p.z;
  if (dx * dx + dz * dz > r * r) return false;
  const low = diving(p) ? 0.02 : C.REACH_LOW;
  return b.p.y >= low && b.p.y <= C.REACH_TOP + p.y + 0.15;
}

// 玩家击球的时机好坏（0~1）：接球看高度与距离，扣球看是不是在最高点附近
function quality(g, p) {
  const b = g.ball, r = reachR(g, p), d = Math.hypot(b.p.x - p.x, b.p.z - p.z) / r;
  const n = b.touchTeam === p.team ? b.touches : 0;
  let q;
  if (n === 1 && p.y <= 0.25 && !diving(p)) q = 1 - Math.min(1, Math.abs(b.p.y - 2.1) / 1.4) * 0.6 - d * 0.4; // 传球
  else if (p.y > 0.25) q = 1 - Math.min(1, Math.abs(p.vy) / C.JUMP_V) * 0.6 - d * 0.4;
  else if (diving(p)) q = 0.5;
  else q = 1 - Math.min(1, Math.abs(b.p.y - 0.95) / 1.2) * 0.55 - d * 0.45;
  return clamp(q, 0, 1);
}

function pickOpenSpot(g, team) {
  const s = side(team), opp = g.teams[1 - team];
  let best = null, bestD = -1;
  for (let k = 0; k < 10; k++) {
    const c = { x: -s * (2 + rng() * (C.HL - 3)), z: (rng() * 2 - 1) * (C.HW - 0.8) };
    const d = Math.min(...opp.map((o) => dist2d(o, c)));
    if (d > bestD) { bestD = d; best = c; }
  }
  return best;
}

const HITSTOP = { spike: 0.075, dig: 0.045, dive: 0.05, bump: 0.025, tip: 0.02 };

function hitBall(g, p, aim, q) {
  const b = g.ball, s = side(p.team), R = rightZ(p.team), d = D(g, p.team), plan = g.plan[p.team];
  const n = b.touchTeam === p.team ? b.touches : 0;
  const incoming = Math.hypot(b.v.x, b.v.y, b.v.z);
  const human = p === g.active && !g.autoNow;
  const isDive = diving(p);
  let err = human ? 0.45 * (0.35 + (1 - (q ?? 0.6)) * 1.5) : d.aiErr;
  if (n === 0 && incoming > 13) err *= 1.6;
  if (isDive) err *= 1.5;
  const from = { ...b.p };
  const overhead = b.p.y > 1.8;
  const canSpike = p.y > 0.25 && Math.abs(b.p.x) < 4.3 && b.p.y > C.NET_H + 0.2
    && (isFront(p) || Math.abs(p.takeoffX) >= C.ATTACK_LINE - 0.15);
  let kind, v, power = 0, t;

  if (canSpike) {
    const tipShot = human ? !!aim && aim.fwd < -0.6 : rng() < 0.12;
    if (tipShot) {
      kind = 'tip';
      t = { x: -s * (1.4 + rng() * 1.4), z: human && aim ? aim.side * 3 : (rng() * 2 - 1) * 3.5 };
      v = overNet(from, { x: t.x, y: C.BALL_R, z: t.z }, Math.max(from.y + 0.3, C.NET_H + 1.0));
    } else {
      kind = 'spike';
      t = human && aim ? { x: -s * (5.5 + aim.fwd * 2.5), z: aim.side * 3.4 } : pickOpenSpot(g, p.team);
      t.x += gauss() * err * 0.8; t.z += gauss() * err * 0.8;
      power = human ? 15 + (q ?? 0.6) * 8 : 14 + rng() * 3 + (d === DIFF.hard ? 2 : 0);
      v = spikeVel(from, { x: t.x, y: C.BALL_R, z: t.z }, power);
    }
  } else if (n === 0) {
    kind = isDive ? 'dive' : incoming > 12 ? 'dig' : overhead ? 'set' : 'bump';
    t = { x: s * C.SET_X + gauss() * err * 0.7, y: 2.1, z: R * C.SET_Z + gauss() * err };
    v = lob(from, t, (kind === 'dig' || isDive ? 4.4 : 3.9) + rng() * 0.4);
  } else if (n === 1) {
    kind = overhead ? 'set' : 'bump';
    let st = plan.receiver === p && plan.set ? plan.set : null;
    if (human) { st = chooseSet(g, p.team, p, aimTactic(aim) || g.tactic); plan.set = st; } // 玩家传球：方向键或战术列决定
    if (st) {
      t = { ...st.target };
      t.x += gauss() * err * 0.4; t.z += gauss() * err * 0.5;
      v = lob(from, t, st.apex);
      plan.setDone = true;
      g.events.push({ type: 'set', team: p.team, tac: st.tac.id, name: st.tac.name });
    } else {
      v = lob(from, { x: s * 1.0, y: C.CONTACT_H, z: -R * 3.3 }, 5.6);
    }
  } else {
    kind = overhead ? 'set' : 'bump';
    t = human && aim ? { x: -s * (5 + aim.fwd * 3), z: aim.side * 3.4 } : pickOpenSpot(g, p.team);
    t.x += gauss() * err; t.z += gauss() * err;
    v = overNet(from, { x: t.x, y: C.BALL_R, z: t.z }, 4.0);
  }

  b.v = v;
  b.spin = kind === 'spike' ? 16 : 5;
  if (b.touchTeam !== p.team) { b.touchTeam = p.team; b.touches = 0; }
  b.touches++;
  Object.assign(b, { lastPlayer: p, lastTeam: p.team, flightT: 0, netTouched: false,
    blockable: kind === 'spike' || kind === 'tip', lastKind: kind });
  p.anim = isDive ? 'dive' : kind; p.animT = 0; p.hitBuf = 0;
  g.rallyHits++;
  g.hitstop = HITSTOP[kind] || 0;
  g.events.push({ type: 'hit', kind, team: p.team, role: p.role, setter: p.setter, human, q: human ? q : null, power,
    x: from.x, y: from.y, z: from.z, low: from.y < 0.55, touch: b.touches });
  replan(g);
}

// ---------- 拦网 ----------
function checkBlock(g) {
  const b = g.ball;
  if (!b.inPlay || !b.blockable || Math.abs(b.p.x) > 0.45) return;
  const def = 1 - b.lastTeam, ds = side(def);
  if (Math.sign(b.v.x) !== ds) return;
  for (const p of g.teams[def]) {
    if (!isFront(p) || p.y < 0.25 || Math.abs(p.x) > 1.0) continue;
    const handTop = C.REACH_TOP + p.y + 0.3;
    const dz = b.p.z - p.z;
    if (Math.abs(dz) > 0.55 || b.p.y < C.NET_H - 0.05 || b.p.y > handTop) continue;
    doBlock(g, p, dz, handTop);
    return;
  }
}

function doBlock(g, p, dz, handTop) {
  const b = g.ball, def = p.team, ds = side(def), att = b.lastTeam, as = side(att);
  const a = Math.abs(dz) / 0.55;                        // 0 = 正中手心，1 = 手边缘
  const timing = clamp((handTop - b.p.y) / 0.8, 0, 1);   // 手越高过球越好
  const mates = g.teams[def].filter((q) => q !== p && q.y > 0.25 && Math.abs(q.z - p.z) < 1.2 && Math.abs(q.x) < 1).length;
  const killP = clamp((0.56 - a * 0.5) * (0.5 + timing * 0.5) + mates * 0.08, 0.04, 0.8);
  const r = rng();
  let result;
  if (r < killP) {
    result = 'kill';      // 拦死：球弹回对方场地
    b.p.x = as * 0.3;
    b.v = { x: as * (2.5 + rng() * 2.5), y: -1 - rng() * 2, z: b.v.z * 0.2 + gauss() * 1.2 };
  } else if (a > 0.7 && rng() < 0.5) {
    result = 'out';       // 打手出界
    b.v = { x: b.v.x * 0.6, y: 2.5 + rng(), z: Math.sign(dz || 1) * (5 + rng() * 2) };
  } else {
    result = 'touch';     // 撑起来：球减速飞向己方，拦网不算一次触球
    b.p.x = ds * 0.3;
    b.v = { x: ds * (1.5 + rng() * 2), y: 3 + rng() * 2.5, z: b.v.z * 0.3 + gauss() * 0.8 };
  }
  Object.assign(b, { touchTeam: def, touches: 0, lastPlayer: null, lastTeam: def, blockable: false,
    flightT: 0, netTouched: false, lastKind: 'block-' + result });
  b.spin = 10;
  p.anim = 'block'; p.animT = 0;
  g.hitstop = result === 'kill' ? 0.09 : 0.05;
  g.events.push({ type: 'block', result, team: def, human: p === g.active, x: b.p.x, y: b.p.y, z: b.p.z });
  replan(g);
}

// ---------- 战术与计划（每次球的轨迹改变时重算） ----------
function attackSlots(g, team, setter) {
  const ps = g.teams[team];
  const find = (role, front) => ps.find((q) => q.role === role && isFront(q) === front && q !== setter);
  const slots = { L: find('OH', true) || null, M: find('MB', true) || null, R: null, P: find('OH', false) || null, Rback: false };
  const oppF = find('OPP', true);
  if (oppF) slots.R = oppF;
  else { slots.R = find('OPP', false) || null; slots.Rback = !!slots.R; } // 二传在前排时，接应从后排右边进攻
  return slots;
}

// 玩家传球时用方向键直接选：左＝4号高球、右＝2号位、上＝快攻、下＝后排
function aimTactic(aim) {
  if (!aim) return null;
  if (aim.side < -0.5) return 'high';
  if (aim.side > 0.5) return 'right';
  if (aim.fwd > 0.5) return 'quick';
  if (aim.fwd < -0.5) return 'pipe';
  return null;
}

export function slotTarget(team, tac, back) {
  return { x: side(team) * (back ? 3.4 : tac.x), y: C.CONTACT_H, z: rightZ(team) * tac.z };
}

function chooseSet(g, team, setter, forceId) {
  const slots = attackSlots(g, team, setter);
  const avail = TACTICS.filter((t) => t.slot && slots[t.slot]);
  let id = forceId || (team === 0 && !g.allAI ? g.tactic : 'auto');
  if (!setter.setter && !forceId) id = 'high'; // 二传没办法传时，由别人救急传高球
  let tac = avail.find((t) => t.id === id);
  if (!tac) {
    const d = D(g, team), R = rightZ(team);
    const oppFront = g.teams[1 - team].filter(isFront);
    const base = { high: 3, quick: 2, right: 2, pipe: 1 };
    const w = avail.map((t) => {
      const m = Math.min(...oppFront.map((o) => Math.abs(o.z - R * t.z)));
      return base[t.id] * (1 + d.smart * m);
    });
    let r = rng() * w.reduce((a, c) => a + c, 0);
    tac = avail[avail.length - 1];
    for (let i = 0; i < avail.length; i++) { r -= w[i]; if (r <= 0) { tac = avail[i]; break; } }
  }
  const back = tac.slot === 'R' && slots.Rback;
  return { tac, attacker: slots[tac.slot], target: slotTarget(team, tac, back), apex: tac.apex + (back ? 0.3 : 0), slots };
}

function pickSetter(g, team) {
  const b = g.ball, st = g.teams[team].find((q) => q.setter);
  if (st !== b.lastPlayer && st.down <= 0) return st;
  const opp = g.teams[team].find((q) => q.role === 'OPP'); // 二传接了一传，由接应代传
  if (opp !== b.lastPlayer && opp.down <= 0) return opp;
  const spot = { x: side(team) * C.SET_X, z: rightZ(team) * C.SET_Z };
  let best = null, bd = Infinity;
  for (const q of g.teams[team]) {
    if (q === b.lastPlayer) continue;
    const d = dist2d(q, spot) + (isFront(q) ? 0 : 1) + (q.down > 0 ? 3 : 0);
    if (d < bd) { bd = d; best = q; }
  }
  return best;
}

function chooseBlockers(g, team, plan, cp, tc) {
  const d = D(g, team);
  const spd = C.MOVE * (team === 1 ? d.aiSpeed : 0.95) * 0.95;
  const tAvail = Math.max(0, tc - d.blockReact - BLOCK_APEX_T * 0.7);
  const cand = g.teams[team].filter(isFront).map((p) => ({ p, dz: Math.abs(p.z - cp.z) })).sort((a, b) => a.dz - b.dz);
  const bl = cand.filter((e, i) => i === 0 || e.dz - 0.6 <= spd * tAvail).slice(0, 3).map((e) => e.p);
  bl.sort((a, b) => a.z - b.z);
  const offs = bl.length === 1 ? [0] : bl.length === 2 ? [-0.33, 0.33] : [-0.64, 0, 0.64];
  bl.forEach((p, i) => {
    plan.blockSpot[p.id] = clamp(cp.z + offs[i], -C.HW + 0.2, C.HW - 0.2);
    plan.blockJit[p.id] = gauss() * d.blockJitter;
  });
  plan.blockers = bl;
  plan.blockZ = cp.z;
}

function replan(g) {
  const b = g.ball, land = predictLand(b);
  const incoming = Math.hypot(b.v.x, b.v.y, b.v.z);
  const prev = g.plan;
  const plans = [emptyPlan(), emptyPlan()];
  for (let team = 0; team < 2; team++) {
    const s = side(team), d = D(g, team), plan = plans[team];
    const n = b.touchTeam === team ? b.touches : 0;
    plan.t0 = g.time;
    plan.n = n;
    if (b.inPlay && n < 3) {
      if (b.touchTeam === team && n === 1) {
        plan.receiver = pickSetter(g, team);
        plan.set = chooseSet(g, team, plan.receiver);
      } else if (b.touchTeam === team && n === 2) {
        const pv = prev[team].set;
        const tc = timeDownTo(b, C.CONTACT_H) ?? timeDownTo(b, 1.2) ?? 0;
        const cp = ballAt(b, tc);
        if (pv && pv.attacker && pv.attacker !== b.lastPlayer) plan.receiver = pv.attacker;
        else {
          let best = null, bd = Infinity;
          for (const q of g.teams[team]) if (q !== b.lastPlayer && dist2d(q, cp) < bd) { bd = dist2d(q, cp); best = q; }
          plan.receiver = best;
        }
        plan.set = pv;
        plan.setDone = true;
        if (pv && pv.tac.id !== 'quick' && pv.slots.M && pv.slots.M !== plan.receiver) plan.decoys = [pv.slots.M];
      } else if ((b.touchTeam !== team || n === 0) && s * land.x > -0.4) {
        let best = null, bd = Infinity;
        const serveRecv = b.lastKind === 'serve';
        for (const q of g.teams[team]) {
          let dd = dist2d(q, land);
          if (q.setter) dd += 4;                         // 二传不抢第一球
          if (isFront(q) && q.role === 'MB') dd += 1.2;  // 前排副攻专心拦网/快攻
          if (q.role === 'OPP') dd += 0.4;
          if (serveRecv && !isPasser(q)) dd += 3;        // 接发球由接球线负责
          if (q.down > 0) dd += 3;
          if (dd < bd) { bd = dd; best = q; }
        }
        plan.receiver = best;
        // 明显出界的球，电脑会放掉
        if (best !== g.active && !inCourt(land.x, land.z, 0.5)) {
          if (rng() > (d === DIFF.easy ? 0.3 : 0.05)) plan.receiver = null;
        }
      }
      if (plan.receiver) {
        plan.miss = rng() < d.aiMiss * (incoming > 13 ? 2 : 1) * (n === 0 ? 1 : 0.4);
        plan.spike = n === 2 && rng() < d.spike;
      }
    }
    // 对方传起球准备进攻 → 安排拦网
    const opp = 1 - team;
    if (b.inPlay && b.touchTeam === opp && b.touches === 2) {
      const tc = timeDownTo(b, C.CONTACT_H);
      if (tc !== null) {
        const cp = ballAt(b, tc);
        if (Math.abs(cp.x) < 4.5 && side(opp) * cp.x > 0) chooseBlockers(g, team, plan, cp, tc);
      }
    }
  }
  g.plan = plans;
}

// 玩家在对方传球时可以改战术
export function setTactic(g, id) {
  if (!TACTICS.some((t) => t.id === id)) return;
  g.tactic = id;
  const plan = g.plan[0];
  if (plan.n === 1 && plan.set && !plan.setDone && plan.receiver) plan.set = chooseSet(g, 0, plan.receiver);
}

// ---------- 电脑操控 ----------
function interceptPoint(g, p, plan) {
  const b = g.ball, s = side(p.team);
  if (plan.n === 0 && g.time - plan.t0 < D(g, p.team).react) return { x: p.x, z: p.z };
  let h = plan.n === 1 ? 2.1 : 1.0;
  if (plan.spike) h = C.CONTACT_H;
  let t = timeDownTo(b, h);
  if (t === null) { plan.spike = false; t = timeDownTo(b, 1.0) ?? 0; }
  const q = ballAt(b, t);
  let x = q.x + s * (plan.n === 1 ? 0.2 : 0.3);
  if (plan.spike && !isFront(p)) x = s * Math.max(s * x, C.ATTACK_LINE + 0.1);
  return { x, z: q.z };
}

// 电脑球员（以及画面上给玩家的站位提示）该去的位置
export function aiTarget(g, p) {
  const b = g.ball, s = side(p.team), R = rightZ(p.team), plan = g.plan[p.team], base = specialtyPos(p);
  if (g.state !== 'rally') return { x: p.x, z: p.z };
  if (plan.receiver === p) return interceptPoint(g, p, plan);
  const d = D(g, p.team);
  if (plan.blockers.includes(p)) {
    const z = g.time - plan.t0 < d.blockReact ? p.z : plan.blockSpot[p.id];
    return { x: s * 0.45, z };
  }
  const own = b.inPlay && b.touchTeam === p.team;
  const n = plan.n;
  if (own && (n === 1 || n === 2) && plan.set) {
    const st = plan.set;
    for (const t of TACTICS) {
      if (!t.slot || st.slots[t.slot] !== p) continue;
      const tg = slotTarget(p.team, t, t.slot === 'R' && st.slots.Rback);
      if (n === 1) return { x: tg.x + s * 2.0, z: tg.z * 0.92 }; // 准备助跑
      return { x: tg.x + s * 0.4, z: tg.z };                      // 跑进来（假动作）
    }
    if (p.setter && n === 2) return { x: s * 2.2, z: p.z };
    const at = plan.receiver || st.attacker;
    if (at && n === 2) return { x: at.x + s * 2.0, z: at.z + (p.pos === 5 ? -1.4 : p.pos === 1 ? 1.4 : 0) * R }; // 保护
    return { x: s * 6.5, z: base.z };
  }
  const land = g.landCache;
  if (b.inPlay && (b.touchTeam !== p.team || n === 0) && s * land.x > -0.4) {
    if (p.setter) return { x: s * C.SET_X, z: R * C.SET_Z };  // 二传先跑到传球位置
    if (isFront(p) && p.role === 'MB') return { x: s * 2.2, z: 0 };
    if (isFront(p)) return { x: s * 3.6, z: base.z * 0.9 };
    return { x: s * 7, z: base.z };
  }
  if (b.inPlay && b.touchTeam === 1 - p.team) {
    if (isFront(p)) return plan.blockers.length ? { x: s * 3.2, z: base.z } : { x: s * 0.7, z: base.z * 0.8 };
    const az = plan.blockZ ?? 0;
    if (p.role === 'OH') return { x: s * 8, z: az * 0.4 };
    return { x: s * 6.2, z: base.z + az * 0.25 };
  }
  return { x: isFront(p) ? s * 2.4 : s * 6.8, z: base.z };
}

function moveToward(p, tx, tz, speed, dt) {
  const dx = tx - p.x, dz = tz - p.z, d = Math.hypot(dx, dz);
  if (d < 0.04) { p.speed = 0; return; }
  const step = Math.min(d, speed * dt * (p.y > 0 ? 0.5 : 1));
  p.x += (dx / d) * step; p.z += (dz / d) * step;
  p.speed = step / dt;
}

function jump(p, v, anim) {
  if (p.y === 0 && p.vy === 0 && p.dive <= 0 && p.down <= 0) {
    p.vy = v; p.takeoffX = p.x; p.anim = anim || 'jump'; p.animT = 0;
    return true;
  }
  return false;
}

function startDive(g, p, tx, tz) {
  let dx = tx - p.x, dz = tz - p.z;
  const d = Math.hypot(dx, dz) || 1;
  dx /= d; dz /= d;
  const dur = clamp((d - 0.6) / C.DIVE_V, 0.12, C.DIVE_T); // 扑到刚好够得到的距离就好
  Object.assign(p, { ddx: dx, ddz: dz, dive: dur, anim: 'dive', animT: 0, hitBuf: 0.5 });
  g.events.push({ type: 'dive', team: p.team, human: p === g.active, x: p.x, z: p.z });
}

function updateAI(g, p, dt) {
  if (p.dive > 0 || p.down > 0) return;
  const d = D(g, p.team), plan = g.plan[p.team], b = g.ball, s = side(p.team);
  const t = aiTarget(g, p);
  moveToward(p, t.x, t.z, C.MOVE * (p.team === 1 ? d.aiSpeed : 0.95), dt);
  if (g.state !== 'rally') return;

  if (plan.blockers.includes(p) && p.y === 0 && b.touchTeam === 1 - p.team && b.touches === 2) {
    const tc = timeDownTo(b, C.CONTACT_H);
    if (tc !== null && tc <= BLOCK_APEX_T * 0.8 + (plan.blockJit[p.id] || 0)) jump(p, C.BLOCK_V, 'block');
  }
  if (plan.decoys.includes(p) && !p.decoyed && p.y === 0 && b.flightT > 0.3 && Math.abs(p.x) < 2.5) {
    p.decoyed = true;
    jump(p, C.JUMP_V, 'jump');
  }
  if (plan.receiver !== p || plan.miss) return;

  if (!plan.diveTried) {
    const tl = timeDownTo(b, 0.35);
    if (tl !== null && tl < C.DIVE_T + 0.08) {
      const q = ballAt(b, tl);
      const dd = dist2d(p, q);
      if (s * q.x > -0.2 && dd > C.REACH_R * 0.95) {
        plan.diveTried = true;
        if (dd < C.REACH_R * 1.35 + C.DIVE_RANGE && rng() < d.dive) { startDive(g, p, q.x, q.z); return; }
      }
    }
  }

  if (plan.spike) {
    const th = timeDownTo(b, C.CONTACT_H);
    const legal = isFront(p) || s * p.x >= C.ATTACK_LINE - 0.1;
    if (legal && th !== null && th <= APEX_T + 0.03 && Math.hypot(t.x - p.x, t.z - p.z) < 0.9) jump(p, C.JUMP_V, 'jump');
    if (p.y > 0.3 && b.p.y > C.NET_H + 0.2 && canHit(g, p)) hitBall(g, p);
    else if (p.y === 0 && canHit(g, p) && b.v.y < 0 && b.p.y < 1.3) hitBall(g, p);
    return;
  }
  const h = plan.n === 1 ? 2.1 : 1.0;
  if (canHit(g, p) && ((b.v.y < 0 && b.p.y <= h + 0.25) || b.p.y < C.REACH_LOW + 0.35 || diving(p))) hitBall(g, p);
}

function tryDive(g, p, force, mx, mz) {
  if (p.y > 0 || p.dive > 0 || p.down > 0) return false;
  const b = g.ball, s = side(p.team);
  const n = b.touchTeam === p.team ? b.touches : 0;
  if (b.inPlay && g.state === 'rally' && n < 3 && s * g.landCache.x > -0.3) {
    const tl = timeDownTo(b, 0.3);
    if (tl !== null && tl < 0.55) {
      const q = ballAt(b, tl);
      const dd = dist2d(p, q);
      if (dd > 0.7 && dd < C.REACH_R * 1.6 + C.DIVE_RANGE) { startDive(g, p, q.x, q.z); return true; }
    }
  }
  if (force && g.state === 'rally') {
    let dx = mx * -s, dz = mz;
    if (Math.hypot(dx, dz) < 0.2) { dx = b.p.x - p.x; dz = b.p.z - p.z; }
    startDive(g, p, p.x + dx, p.z + dz);
    return true;
  }
  return false;
}

function updateHuman(g, p, input, dt) {
  let mx = input.mx || 0, mz = input.mz || 0;
  const m = Math.hypot(mx, mz);
  if (m > 1) { mx /= m; mz /= m; }
  const s = side(p.team);
  const aim = { fwd: mx, side: mz };
  if (p.dive <= 0 && p.down <= 0) {
    const sp = C.MOVE * (p.y > 0 ? 0.5 : 1);
    if (g.state === 'serve' && p === g.server) {
      p.z += mz * sp * dt; // 发球时只能左右移动
      p.speed = Math.abs(mz) * sp;
    } else {
      p.x += mx * sp * dt * -s; // 画面上方 = 往球网
      p.z += mz * sp * dt;
      p.speed = Math.hypot(mx, mz) * sp;
    }
  }
  if (input.jump && g.state === 'rally') {
    const nearNet = Math.abs(p.x) < 1.4;
    const blocking = nearNet && g.ball.touchTeam !== p.team;
    jump(p, blocking ? C.BLOCK_V : C.JUMP_V, blocking ? 'block' : 'jump');
  }
  if (input.dive) tryDive(g, p, true, mx, mz);
  if (input.hit) {
    if (g.state === 'serve' && p === g.server) { serve(g, aim); return; }
    if (canHit(g, p)) { hitBall(g, p, aim, quality(g, p)); return; }
    p.hitBuf = 0.25;
    if (!tryDive(g, p, false, mx, mz) && p.dive <= 0) { p.anim = p.y > 0 ? 'spike' : 'bump'; p.animT = 0; }
  }
  if (p.hitBuf > 0) {
    p.hitBuf -= dt;
    const b = g.ball;
    if (canHit(g, p) && (p.y > 0.25 || diving(p) || (b.v.y < 0 && b.p.y <= 1.4) || b.p.y < 0.6)) hitBall(g, p, aim, quality(g, p));
  }
}

// ---------- 得分 ----------
function point(g, loser, reason) {
  const winner = 1 - loser;
  g.score[winner]++;
  g.ball.inPlay = false;
  g.ball.blockable = false;
  if (winner !== g.servingTeam) {
    g.servingTeam = winner;
    for (const q of g.teams[winner]) q.pos = q.pos === 1 ? 6 : q.pos - 1; // 换发球权就轮转
    g.events.push({ type: 'rotate', team: winner });
  }
  const [a, c] = g.score;
  if (Math.max(a, c) >= g.win && Math.abs(a - c) >= 2) g.winner = winner;
  g.events.push({ type: 'point', winner, reason, score: [...g.score], rally: g.rallyHits });
  g.state = 'dead';
  g.timer = 0;
  g.plan = [emptyPlan(), emptyPlan()];
}

const WIN_REASON = { serve: 'ace', spike: 'kill', tip: 'tip', 'block-kill': 'block' };

function stepBall(g, dt) {
  const b = g.ball;
  const px = b.p.x;
  b.flightT += dt;
  b.v.y -= C.G * dt;
  b.p.x += b.v.x * dt; b.p.y += b.v.y * dt; b.p.z += b.v.z * dt;

  if (b.inPlay && Math.sign(px) !== Math.sign(b.p.x) && px !== 0) {
    if (Math.abs(b.p.z) < C.NET_HW && b.p.y - C.BALL_R < C.NET_H && b.p.y > 0) {
      b.p.x = Math.sign(px) * (C.BALL_R + 0.02);
      b.v.x = -b.v.x * 0.25; b.v.z *= 0.6;
      if (b.v.y > 0) b.v.y *= 0.3;
      b.netTouched = true;
      b.blockable = false;
      g.events.push({ type: 'net', x: b.p.x, y: b.p.y, z: b.p.z });
      replan(g);
    } else {
      b.touchTeam = null; b.touches = 0; b.lastPlayer = null;
      replan(g);
    }
  }
  checkBlock(g);

  if (b.p.y <= C.BALL_R) {
    b.p.y = C.BALL_R;
    if (b.inPlay) {
      const landTeam = b.p.x < 0 ? 0 : 1;
      const speed = Math.hypot(b.v.x, b.v.y, b.v.z);
      if (inCourt(b.p.x, b.p.z)) {
        let reason;
        if (b.lastTeam === landTeam) reason = b.netTouched ? 'net' : 'drop';
        else reason = WIN_REASON[b.lastKind] || 'in';
        point(g, landTeam, reason);
      } else {
        point(g, b.lastTeam ?? landTeam, b.lastKind === 'block-out' ? 'blockout' : 'out');
      }
      g.events.push({ type: 'bounce', x: b.p.x, z: b.p.z, hard: speed > 11 });
    }
    b.v.y = Math.abs(b.v.y) * 0.45;
    b.v.x *= 0.7; b.v.z *= 0.7;
    if (b.v.y < 0.6) b.v.y = 0;
  }
  b.spin *= 0.995;
}

function clampPlayer(g, p) {
  const s = side(p.team);
  if (g.state === 'serve' && p === g.server) {
    p.x = s * clamp(s * p.x, C.HL + 0.4, C.HL + 2);
    p.z = clamp(p.z, -C.HW + 0.3, C.HW - 0.3);
    return;
  }
  p.x = s * clamp(s * p.x, 0.35, C.HL + 3);
  p.z = clamp(p.z, -C.HW - 2.5, C.HW + 2.5);
}

// input: { mx, mz, hit, jump, dive }（hit/jump/dive 是这一步刚按下）
export function stepGame(g, input = {}) {
  const dt = C.DT;
  if (g.hitstop > 0) { // 击球瞬间停格，按键先存起来
    g.hitstop -= dt;
    if (input.hit) g.pend.hit = true;
    if (input.jump) g.pend.jump = true;
    if (input.dive) g.pend.dive = true;
    return;
  }
  if (g.pend.hit || g.pend.jump || g.pend.dive) {
    input = { ...input, hit: input.hit || g.pend.hit, jump: input.jump || g.pend.jump, dive: input.dive || g.pend.dive };
    g.pend = { hit: false, jump: false, dive: false };
  }
  g.time += dt;
  if (g.state === 'gameover') return;
  g.timer += dt;
  g.landCache = predictLand(g.ball);
  const plan0 = g.plan[0];
  // 接球辅助：轮到玩家接第一球时由电脑代接
  g.autoNow = !!g.active && g.assist && g.state === 'rally' && plan0.receiver === g.active && plan0.n === 0;

  for (const p of g.players) {
    if (p === g.active && !g.autoNow) updateHuman(g, p, input, dt);
    else updateAI(g, p, dt);
    if (p.dive > 0) {
      p.x += p.ddx * C.DIVE_V * dt; p.z += p.ddz * C.DIVE_V * dt;
      p.speed = C.DIVE_V;
      p.dive -= dt;
      if (p.dive <= 0) { p.dive = 0; p.down = C.DOWN_T; }
    } else if (p.down > 0) {
      p.down = Math.max(0, p.down - dt);
      p.speed = 0;
    }
    if (p.y > 0 || p.vy > 0) {
      p.vy -= C.PG * dt;
      p.y += p.vy * dt;
      if (p.y <= 0) { p.y = 0; p.vy = 0; }
    }
    clampPlayer(g, p);
    if (p.anim && p.dive <= 0 && p.down <= 0) { p.animT += dt; if (p.animT > 0.45) p.anim = null; }
  }

  if (g.state === 'serve') {
    holdBall(g);
    if (g.server !== g.active && g.timer > 1.2) serve(g);
  } else if (g.state === 'rally' || g.state === 'dead') {
    stepBall(g, dt);
  }
  if (g.state === 'dead' && g.timer > 1.9) {
    if (g.winner !== null) {
      g.state = 'gameover';
      g.events.push({ type: 'gameover', winner: g.winner, score: [...g.score] });
    } else setupServe(g);
  }
}
