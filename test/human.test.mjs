// 用简单的「假玩家」透过跟真人一样的输入介面（摇杆方向 + 击球/跳键）打比赛，
// 确认人类球员能发球、接球、扣球，不会卡住。执行：node test/human.test.mjs
import { createGame, stepGame, setRng, humanPlayer, timeDownTo, ballAt, side } from '../src/sim.js';
import { C } from '../src/config.js';

let seed = 7;
setRng(() => ((seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296));

const g = createGame({ difficulty: 'normal' });
const me = humanPlayer(g);
const counts = { serve: 0, hit: 0, spike: 0, points: [0, 0] };
let steps = 0, serveWait = 0;
while (g.state !== 'gameover' && steps < 60 * 60 * 20) {
  const inp = { mx: 0, mz: 0, hit: false, jump: false };
  const plan = g.plan[0];
  if (g.state === 'serve' && g.server === me) {
    if (++serveWait > 40) { inp.hit = true; inp.mx = 0.3; serveWait = 0; }
  } else if (g.state === 'rally' && plan && plan.receiver === me) {
    const spike = plan.n === 2;
    const h = spike ? C.REACH_TOP + 0.6 : plan.n === 1 ? 1.9 : 1.1;
    const t = timeDownTo(g.ball, h);
    if (t !== null) {
      const q = ballAt(g.ball, t);
      const tx = q.x + side(0) * 0.3, tz = q.z;
      const dx = tx - me.x, dz = tz - me.z, d = Math.hypot(dx, dz);
      if (d > 0.1) { inp.mx = (dx * -side(0)) / Math.max(d, 0.3); inp.mz = dz / Math.max(d, 0.3); }
      if (spike && t < 0.4 && t > 0.3) inp.jump = true;
      if (t < 0.12) inp.hit = true;
    }
  }
  stepGame(g, inp);
  for (const e of g.events) {
    if (e.type === 'serve' && e.human) counts.serve++;
    if (e.type === 'hit' && e.human) { counts.hit++; if (e.kind === 'spike') counts.spike++; }
    if (e.type === 'point') counts.points[e.winner]++;
  }
  g.events.length = 0;
  steps++;
}
console.log(JSON.stringify({ state: g.state, score: g.score, ...counts }));
const ok = g.state === 'gameover' && counts.serve > 0 && counts.hit > 10 && counts.spike > 0;
console.log(ok ? 'PASS' : 'FAIL');
process.exit(ok ? 0 : 1);
