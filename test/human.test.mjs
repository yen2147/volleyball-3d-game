// 用「假玩家」透过跟真人一样的输入介面（方向 + 击球/跳键）打比赛，6 个位置各打一场：
// 玩家整场固定一个人，确认该位置的工作（发球、接球、舉球、扣球、拦网）都做得到、比赛不会卡住。
// 执行：node test/human.test.mjs
import { createGame, stepGame, setRng, timeDownTo, ballAt, side, aiTarget, BLOCK_APEX_T } from '../src/sim.js';
import { C, PLAYER_NUMS } from '../src/config.js';

let seed = 7;
setRng(() => ((seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296));

function bot(g, k) {
  const inp = { mx: 0, mz: 0, hit: false, jump: false, dive: false };
  const me = g.active, plan = g.plan[0], b = g.ball;
  const go = (tx, tz) => {
    const dx = tx - me.x, dz = tz - me.z, d = Math.hypot(dx, dz);
    if (d > 0.08) { inp.mx = (dx * -side(0)) / Math.max(d, 0.3); inp.mz = dz / Math.max(d, 0.3); }
  };
  if (g.state === 'serve') { if (g.server === me && g.timer > 0.7) { inp.hit = true; inp.mx = 0.3; } return inp; }
  if (g.state !== 'rally') return inp;
  if (plan.receiver === me) {
    const h = plan.n === 2 ? C.CONTACT_H : plan.n === 1 ? 2.1 : 1.0;
    const t = timeDownTo(b, h);
    if (t !== null) {
      const q = ballAt(b, t);
      go(q.x + side(0) * 0.3, q.z);
      if (plan.n === 2 && t < 0.4 && t > 0.3) inp.jump = true;
      if (t < 0.1) {
        inp.hit = true;
        if (plan.n === 1) { const dirs = [[0, -1], [0, 1], [1, 0], [-1, 0], [0, 0]]; [inp.mx, inp.mz] = dirs[k % 5]; } // 舉球换不同方向
      }
    }
  } else if (plan.n === 1 && plan.set && plan.set.attacker === me) {
    go(plan.set.target.x + side(0) * 1.5, plan.set.target.z);
  } else if (plan.blockers.includes(me)) {
    go(side(0) * 0.45, plan.blockSpot[me.id]);
    const tc = timeDownTo(b, C.CONTACT_H);
    if (tc !== null && tc < BLOCK_APEX_T * 0.8) inp.jump = true;
  } else {
    const t = aiTarget(g, me); // 照站位提示跑位
    go(t.x, t.z);
  }
  return inp;
}

let fail = 0;
for (let role = 0; role < 6; role++) {
  const g = createGame({ difficulty: 'normal', role });
  const me = g.active;
  const c = { serve: 0, hits: {}, sets: {}, blocks: 0, zones: new Set() };
  let steps = 0, k = 0;
  while (g.state !== 'gameover' && steps < 60 * 60 * 30) {
    if (g.active !== me) { console.error('操控的人被切换了'); fail++; break; }
    c.zones.add(me.pos);
    stepGame(g, bot(g, k));
    for (const e of g.events) {
      if (e.type === 'serve' && e.human) c.serve++;
      if (e.type === 'hit' && e.human) { c.hits[e.kind] = (c.hits[e.kind] || 0) + 1; if (e.touch === 2) k++; }
      if (e.type === 'set' && e.team === 0 && me.setter) c.sets[e.tac] = (c.sets[e.tac] || 0) + 1;
      if (e.type === 'block' && e.human) c.blocks++;
    }
    g.events.length = 0;
    steps++;
  }
  let ok = g.state === 'gameover' && c.serve > 0 && c.zones.size >= 3; // 有跟着轮转到不同区域
  if (me.setter) ok &&= (c.hits.set || 0) + (c.hits.bump || 0) > 10 && Object.keys(c.sets).length >= 3;
  else ok &&= (c.hits.spike || 0) > 0;
  console.log(`${me.setter ? '二传 ' : ''}#${me.num} 开局${role + 1}号位`, JSON.stringify({ score: g.score, ...c, zones: [...c.zones].sort() }), ok ? 'ok' : 'FAIL');
  if (!ok) fail++;
}
console.log(fail ? 'FAIL' : 'PASS');
process.exit(fail ? 1 : 0);
