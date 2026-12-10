// 无画面测试：12 个电脑打完整场，检查比赛能正常结束、回合有来有往、拦网/扑救/战术都会出现。
// 执行：node test/sim.test.mjs
import { createGame, stepGame, setRng } from '../src/sim.js';

let seed = 12345;
setRng(() => ((seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296));

let fail = 0;
const check = (ok, msg) => { if (!ok) { console.error('FAIL:', msg); fail++; } };
for (const difficulty of ['easy', 'normal', 'hard']) {
  const spikeZones = {};
  const st = { touch1: 0, touch1Setter: 0, touch2: 0, touch2Setter: 0, games: 0, points: 0, hits: 0, reasons: {}, kinds: {}, blocks: {}, dives: 0, sets: {}, rotations: 0, maxRally: 0, wins: [0, 0] };
  for (let i = 0; i < 12; i++) {
    const g = createGame({ difficulty, allAI: true });
    let steps = 0;
    while (g.state !== 'gameover' && steps < 60 * 60 * 40) {
      stepGame(g, {});
      for (const e of g.events) {
        if (e.type === 'point') { st.points++; st.reasons[e.reason] = (st.reasons[e.reason] || 0) + 1; st.maxRally = Math.max(st.maxRally, e.rally); }
        if (e.type === 'hit') {
          st.hits++; st.kinds[e.kind] = (st.kinds[e.kind] || 0) + 1;
          if (e.kind === 'spike' && !e.setter) { const k = `${e.team}-${e.num}`; (spikeZones[k] ||= new Set()).add(e.role); }
          if (e.touch === 1) { st.touch1++; if (e.setter) st.touch1Setter++; }
          if (e.touch === 2) { st.touch2++; if (e.setter) st.touch2Setter++; }
        }
        if (e.type === 'block') st.blocks[e.result] = (st.blocks[e.result] || 0) + 1;
        if (e.type === 'dive') st.dives++;
        if (e.type === 'set') st.sets[e.tac] = (st.sets[e.tac] || 0) + 1;
        if (e.type === 'rotate') st.rotations++;
      }
      g.events.length = 0;
      steps++;
    }
    check(g.state === 'gameover', `比赛没有结束 ${difficulty} ${g.score}`);
    const [a, b] = g.score;
    check(Math.max(a, b) >= 15 && Math.abs(a - b) >= 2, `比分不合规则 ${g.score}`);
    // 轮转后每队的位置仍然是 1~6 各一个
    for (const t of g.teams) check(t.map((p) => p.pos).sort().join() === '1,2,3,4,5,6', '轮转位置错误');
    st.games++; st.wins[g.winner]++;
  }
  console.log(difficulty, JSON.stringify({ ...st, hitsPerPoint: +(st.hits / st.points).toFixed(2) }));
  check(st.kinds.spike > 0, `没有扣球 ${difficulty}`);
  check(Object.values(st.blocks).reduce((a, c) => a + c, 0) > 0, `没有拦网 ${difficulty}`);
  check(st.dives > 0, `没有扑球 ${difficulty}`);
  check(Object.keys(st.sets).length >= 4, `战术种类太少 ${difficulty}`);
  check(st.rotations > 0, `没有轮转 ${difficulty}`);
  // 位置职责：二传很少接第一球、第二球几乎都由二传传
  // 工作跟着区域走：同一个人会在不同区域（左前/中前/右前/后排）扣球
  const multi = Object.values(spikeZones).filter((z) => z.size >= 3).length;
  check(multi >= 6, `扣球位置没有跟着轮转 ${multi}`);
  check(st.touch1Setter / st.touch1 < 0.06, `二传太常接第一球 ${(st.touch1Setter / st.touch1).toFixed(2)}`);
  check(st.touch2Setter / st.touch2 > 0.85, `第二球不是二传传 ${(st.touch2Setter / st.touch2).toFixed(2)}`);
  check(st.hits / st.points >= 2.5, `回合太短 ${difficulty}`);
}
console.log(fail ? `FAIL (${fail})` : 'PASS');
process.exit(fail ? 1 : 0);
