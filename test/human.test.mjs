// 用「假玩家」透过跟真人一样的输入介面（方向 + 击球/跳/扑球键）打比赛：
// 操控的人会自动切换（接球、进攻、拦网、发球），确认这些都能用、不会卡住。
// 执行：node test/human.test.mjs
import { createGame, stepGame, setRng, setTactic, timeDownTo, ballAt, side, BLOCK_APEX_T } from '../src/sim.js';
import { C } from '../src/config.js';

let seed = 7;
setRng(() => ((seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296));

function bot(g) {
  const inp = { mx: 0, mz: 0, hit: false, jump: false, dive: false };
  const me = g.active;
  if (!me) return inp;
  const plan = g.plan[0], b = g.ball;
  const go = (tx, tz) => {
    const dx = tx - me.x, dz = tz - me.z, d = Math.hypot(dx, dz);
    if (d > 0.08) { inp.mx = (dx * -side(0)) / Math.max(d, 0.3); inp.mz = dz / Math.max(d, 0.3); }
  };
  if (g.state === 'serve' && g.server === me) { if (g.timer > 0.7) { inp.hit = true; inp.mx = 0.3; } return inp; }
  if (g.state !== 'rally') return inp;
  if (plan.receiver === me) {
    const spike = plan.n === 2;
    const h = spike ? C.CONTACT_H : 1.0;
    const t = timeDownTo(b, h);
    if (t !== null) {
      const q = ballAt(b, t);
      go(q.x + side(0) * 0.3, q.z);
      if (spike && t < 0.4 && t > 0.3) inp.jump = true;
      if (t < 0.1) inp.hit = true;
    }
  } else if (plan.n === 1 && plan.set && plan.set.attacker === me) {
    go(plan.set.target.x + side(0) * 1.5, plan.set.target.z);
  } else if (plan.blockers.includes(me)) {
    go(side(0) * 0.45, plan.blockSpot[me.id]);
    const tc = timeDownTo(b, C.CONTACT_H);
    if (tc !== null && tc < BLOCK_APEX_T * 0.8) inp.jump = true;
  }
  return inp;
}

const g = createGame({ difficulty: 'normal' });
const c = { serve: 0, hits: {}, blocks: 0, dives: 0, sets: {}, roles: new Set(), points: [0, 0] };
const tactics = ['auto', 'high', 'quick', 'right', 'pipe'];
let steps = 0;
while (g.state !== 'gameover' && steps < 60 * 60 * 30) {
  if (steps % 600 === 0) setTactic(g, tactics[(steps / 600) % tactics.length]);
  if (g.active) c.roles.add(g.active.id);
  stepGame(g, bot(g));
  for (const e of g.events) {
    if (e.type === 'serve' && e.human) c.serve++;
    if (e.type === 'hit' && e.human) c.hits[e.kind] = (c.hits[e.kind] || 0) + 1;
    if (e.type === 'block' && e.human) c.blocks++;
    if (e.type === 'dive' && e.team === 0) c.dives++;
    if (e.type === 'set' && e.team === 0) c.sets[e.tac] = (c.sets[e.tac] || 0) + 1;
    if (e.type === 'point') c.points[e.winner]++;
  }
  g.events.length = 0;
  steps++;
}
console.log(JSON.stringify({ state: g.state, score: g.score, ...c, roles: c.roles.size }));
const ok = g.state === 'gameover' && c.serve > 0 && (c.hits.spike || 0) > 3 && c.blocks > 0
  && Object.keys(c.sets).length >= 4 && c.roles.size >= 4;
console.log(ok ? 'PASS' : 'FAIL');
process.exit(ok ? 0 : 1);
