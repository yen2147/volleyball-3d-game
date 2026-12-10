// 无画面测试：让四个电脑打完整场，检查比赛能正常结束、回合有来有往。
// 执行：node test/sim.test.mjs
import { createGame, stepGame, setRng } from '../src/sim.js';

let seed = 12345;
setRng(() => ((seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296));

let fail = 0;
for (const difficulty of ['easy', 'normal', 'hard']) {
  const stats = { games: 0, points: 0, hits: 0, reasons: {}, kinds: {}, maxRally: 0, wins: [0, 0] };
  for (let i = 0; i < 20; i++) {
    const g = createGame({ difficulty, allAI: true });
    let steps = 0;
    while (g.state !== 'gameover' && steps < 60 * 60 * 30) {
      stepGame(g, {});
      for (const e of g.events) {
        if (e.type === 'point') { stats.points++; stats.reasons[e.reason] = (stats.reasons[e.reason] || 0) + 1; stats.maxRally = Math.max(stats.maxRally, e.rally); }
        if (e.type === 'hit') { stats.hits++; stats.kinds[e.kind] = (stats.kinds[e.kind] || 0) + 1; }
      }
      g.events.length = 0;
      steps++;
    }
    if (g.state !== 'gameover') { console.error('比赛没有结束', difficulty, g.score); fail++; continue; }
    const [a, b] = g.score;
    if (Math.max(a, b) < 15 || Math.abs(a - b) < 2) { console.error('比分不合规则', g.score); fail++; }
    stats.games++; stats.wins[g.winner]++;
  }
  console.log(difficulty, JSON.stringify({ ...stats, hitsPerPoint: +(stats.hits / stats.points).toFixed(2) }));
  if (stats.kinds.spike === undefined) { console.error('没有出现扣球', difficulty); fail++; }
  if (stats.hits / stats.points < 1.5) { console.error('回合太短', difficulty); fail++; }
}
console.log(fail ? `FAIL (${fail})` : 'PASS');
process.exit(fail ? 1 : 0);
