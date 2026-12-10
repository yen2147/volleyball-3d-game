// 打包成可以直接部署的网页：dist/index.html + dist/game.js + dist/style.css
// - 全部程序（含 three.js）打包成单一个档案，不需要 import map，旧版 iOS Safari 也能跑
// - 档名后面加版本号，避免手机快取拿到新旧混在一起的档案
// 执行：npm run build
import { build } from 'esbuild';
import { readFileSync, writeFileSync, mkdirSync, rmSync, copyFileSync } from 'fs';
import { createHash } from 'crypto';

rmSync('dist', { recursive: true, force: true });
mkdirSync('dist');
await build({
  entryPoints: ['src/main.js'],
  bundle: true,
  format: 'iife',
  target: ['safari13', 'ios13', 'chrome80', 'firefox78', 'edge88'],
  minify: true,
  legalComments: 'eof',
  outfile: 'dist/game.js',
  logLevel: 'warning',
});
copyFileSync('style.css', 'dist/style.css');
const hash = createHash('sha256').update(readFileSync('dist/game.js')).update(readFileSync('dist/style.css')).digest('hex').slice(0, 10);
let html = readFileSync('index.html', 'utf8');
const swaps = [
  ['<link rel="stylesheet" href="style.css">', `<link rel="stylesheet" href="style.css?v=${hash}">`],
  ['<script type="module" src="src/main.js"></script>', `<script src="game.js?v=${hash}" defer></script>`],
];
for (const [a, b] of swaps) {
  if (!html.includes(a)) throw new Error(`index.html 找不到：${a}`);
  html = html.replace(a, b);
}
writeFileSync('dist/index.html', html);
writeFileSync('dist/.nojekyll', '');
const kb = (f) => (readFileSync(f).length / 1024).toFixed(0) + ' KB';
console.log(`dist/ 完成（版本 ${hash}）：game.js ${kb('dist/game.js')}，index.html ${kb('dist/index.html')}`);
