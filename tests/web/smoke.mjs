// Browser smoke test for the Web export.
// Usage: node tests/web/smoke.mjs <url> <outdir> [desktop|iphone]
import { chromium } from 'playwright';
import fs from 'fs';

const url = process.argv[2] || 'http://localhost:8060/';
const out = process.argv[3] || '/tmp/web';
const mode = process.argv[4] || 'desktop';
fs.mkdirSync(out, { recursive: true });

const browser = await chromium.launch({
  executablePath: '/usr/bin/google-chrome',
  args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist', '--autoplay-policy=no-user-gesture-required'],
});
const ctxOpts = mode === 'iphone'
  ? { viewport: { width: 844, height: 390 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true,
      userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1' }
  : { viewport: { width: 1280, height: 720 } };
const ctx = await browser.newContext(ctxOpts);
const page = await ctx.newPage();
const logs = [];
page.on('console', (m) => logs.push(`[${m.type()}] ${m.text()}`));
page.on('pageerror', (e) => logs.push(`[pageerror] ${e.message}`));
const t0 = Date.now();
await page.goto(url, { waitUntil: 'load' });
let ready = false;
for (let i = 0; i < 240; i++) {
  ready = await page.evaluate(() => window.__spikeRiseReady === true).catch(() => false);
  const err = await page.evaluate(() => window.__spikeRiseError || '').catch(() => '');
  if (ready || err) { if (err) logs.push('[shell-error] ' + err); break; }
  await page.waitForTimeout(500);
}
console.log(`ready=${ready} after ${(Date.now() - t0) / 1000}s`);
await page.waitForTimeout(3000);
await page.screenshot({ path: `${out}/01_title.png` });
const steps = process.env.STEPS ? JSON.parse(process.env.STEPS) : [];
let n = 2;
for (const s of steps) {
  if (s.click) {
    if (mode === 'iphone') await page.touchscreen.tap(s.click[0], s.click[1]);
    else await page.mouse.click(s.click[0], s.click[1]);
  }
  if (s.swipe) {
    // {"swipe":[x0,y0,x1,y1]} — a one-finger drag via CDP touch events
    const cdp = await ctx.newCDPSession(page);
    const [x0, y0, x1, y1] = s.swipe;
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: x0, y: y0 }] });
    for (let k = 1; k <= 12; k++) {
      await cdp.send('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: x0 + (x1 - x0) * k / 12, y: y0 + (y1 - y0) * k / 12 }] });
      await page.waitForTimeout(16);
    }
    await cdp.send('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] });
  }
  if (s.key) await page.keyboard.press(s.key);
  if (s.down) await page.keyboard.down(s.down);
  if (s.up) await page.keyboard.up(s.up);
  if (s.wait) await page.waitForTimeout(s.wait);
  if (s.shot) { await page.screenshot({ path: `${out}/${String(n).padStart(2, '0')}_${s.shot}.png` }); n++; }
}
const ls = await page.evaluate(() => Object.keys(localStorage)).catch(() => []);
console.log('localStorage keys:', JSON.stringify(ls));
fs.writeFileSync(`${out}/console.txt`, logs.join('\n'));
console.log(logs.filter((l) => /error|warn/i.test(l)).slice(0, 30).join('\n'));
await browser.close();
