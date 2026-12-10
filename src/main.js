// 主程式：选单、游戏回圈（固定 60Hz 模拟）、把事件转成音效、特效和提示文字。
import { C, DIFF, TACTICS, PLAYER_NUMS, ZONE_NAMES, ZONE_DUTY, SETTER_DUTY } from './config.js';
import { createGame, stepGame, setTactic } from './sim.js';
import { createRenderer } from './render.js';
import { createInput } from './input.js';
import { createAudio } from './audio.js';

const $ = (s) => document.querySelector(s);
const canvas = $('#view');
const view = createRenderer(canvas);
const input = createInput(document);
const audio = createAudio();

const store = {
  get(k) { try { return localStorage.getItem(k); } catch { return null; } },
  set(k, v) { try { localStorage.setItem(k, v); } catch { /* 无法储存也能玩 */ } },
};
let difficulty = store.get('cv_diff') || 'normal';
if (!DIFF[difficulty]) difficulty = 'normal';
let assist = store.get('cv_assist') === null ? DIFF[difficulty].assist : store.get('cv_assist') === '1';
let winScore = Number(store.get('cv_win')) === 25 ? 25 : 15;
let tactic = 'auto';
let role = Number(store.get('cv_role'));
if (!(role >= 0 && role < 6)) role = 1; // role = 选的是开局在几号位的人（0 = 1号位）
let lastZone = 0;

let game = null;
let paused = true;
let acc = 0;
let last = performance.now();
let toastTimer = 0;

function show(id) {
  for (const el of document.querySelectorAll('.screen')) el.classList.toggle('on', el.id === id);
}
function toast(text, sec = 1.3, cls = '') {
  const el = $('#toast');
  el.textContent = text;
  el.className = 'on ' + cls;
  toastTimer = sec;
}
// 在球的位置跳出小字（完美！、救起来了！）
function popup(text, x, y, z, cls = '') {
  const p = view.project(x, y, z);
  if (p.behind) return;
  const el = document.createElement('div');
  el.className = 'pop ' + cls;
  el.textContent = text;
  el.style.left = `${p.x}px`;
  el.style.top = `${p.y}px`;
  $('#pops').appendChild(el);
  setTimeout(() => el.remove(), 900);
}
function screenFlash(cls) {
  const el = $('#flash');
  el.className = '';
  void el.offsetWidth; // 重新触发动画
  el.className = 'on ' + cls;
}
function vibrate(ms) { try { navigator.vibrate?.(ms); } catch { /* ignore */ } }

function updateScore() {
  $('#scoreA').textContent = game.score[0];
  $('#scoreB').textContent = game.score[1];
  $('#serveA').classList.toggle('on', game.servingTeam === 0);
  $('#serveB').classList.toggle('on', game.servingTeam === 1);
}

// ---------- 战术列 ----------
const tacBar = $('#tactics');
tacBar.innerHTML = TACTICS.map((t, i) => `<button data-tac="${t.id}"><kbd>${i + 1}</kbd>${t.short}</button>`).join('');
function chooseTactic(id) {
  tactic = id;
  for (const b of tacBar.querySelectorAll('button')) b.classList.toggle('sel', b.dataset.tac === id);
  if (game) setTactic(game, id);
}
for (const b of tacBar.querySelectorAll('button')) {
  b.addEventListener('pointerdown', (e) => { e.preventDefault(); chooseTactic(b.dataset.tac); });
}
chooseTactic('auto');

function startGame() {
  audio.unlock();
  game = createGame({ difficulty, assist, win: winScore, role });
  setTactic(game, tactic);
  view.setGame(game);
  input.clear();
  updateScore();
  $('#hud').classList.add('on');
  $('#diffLabel').textContent = `${DIFF[difficulty].name} · ${winScore} 分${assist ? ' · 接球辅助' : ''}`;
  lastZone = 0;
  updateZoneLabel();
  show(null);
  paused = false;
  acc = 0;
  last = performance.now();
  serveHint();
}

function zoneText(p) {
  return p.setter ? `你是二传 #${p.num} · 现在在 ${p.pos}号位（${ZONE_NAMES[p.pos]}）` : `你 #${p.num} · 现在在 ${p.pos}号位（${ZONE_NAMES[p.pos]}）`;
}
// 跟着轮转：显示现在在几号位、要做什么
function updateZoneLabel() {
  const me = game.active;
  if (!me || me.pos === lastZone) return;
  const first = lastZone === 0;
  lastZone = me.pos;
  $('#roleLabel').textContent = zoneText(me);
  if (!first) toast(`轮转！你到 ${me.pos}号位（${ZONE_NAMES[me.pos]}）：${me.setter ? '照样负责传球' : ZONE_DUTY[me.pos]}`, 2.2, 'small');
}

function serveHint() {
  if (game.active && game.server === game.active) toast(input.isTouch ? '轮到你发球：按「击球」' : '轮到你发球：按 J 或空格', 2);
}

function pause(on) {
  if (!game || game.state === 'gameover') return;
  paused = on;
  show(on ? 'pauseMenu' : null);
}

function toMenu() {
  paused = true;
  game = null;
  $('#hud').classList.remove('on');
  show('menu');
}

const REASON = {
  ace: '发球得分 ACE！', kill: '扣杀得分！', block: '拦网得分！', tip: '吊球得分', in: '落地得分',
  drop: '接球失误', net: '触网', out: '出界', blockout: '打手出界',
};

function handleEvents() {
  for (const e of game.events) {
    switch (e.type) {
      case 'hit': {
        audio.hit(e.kind, e.power);
        view.fx.hit(e);
        if (e.kind === 'spike' && e.team === 0) vibrate(35);
        else if (e.human) vibrate(15);
        if (e.human && e.q !== null) {
          if (e.q > 0.82) { popup(e.kind === 'spike' ? '重扣！' : '完美！', e.x, e.y + 0.5, e.z, 'gold'); audio.perfect(); }
          else if (e.q < 0.3) popup('勉强', e.x, e.y + 0.5, e.z, 'dim');
        }
        if (e.team === 0 && (e.kind === 'dive' || (e.low && e.kind === 'dig'))) { popup('救起来了！', e.x, e.y + 0.6, e.z, 'save'); audio.ooh(); }
        else if (e.team === 1 && e.kind === 'dive') popup('救球', e.x, e.y + 0.6, e.z, 'dim');
        break;
      }
      case 'set':
        if (e.team === 0) toast(`战术：${e.name}`, 0.9, 'small');
        break;
      case 'block':
        audio.block(e.result);
        view.fx.block(e);
        vibrate(e.result === 'kill' ? 50 : 20);
        popup(e.result === 'kill' ? '拦死！' : e.result === 'out' ? '打手出界' : '撑起来', e.x, e.y + 0.6, e.z, e.team === 0 ? 'gold' : 'red');
        if (e.result === 'kill') screenFlash(e.team === 0 ? 'good' : 'bad');
        break;
      case 'dive': audio.dive(); view.fx.dive(e); break;
      case 'serve': audio.serve(); break;
      case 'net': audio.net(); view.fx.net(e); break;
      case 'bounce': audio.bounce(e.hard); view.fx.bounce(e); break;
      case 'point': {
        audio.whistle();
        updateScore();
        const mine = e.winner === 0;
        const big = e.reason === 'kill' || e.reason === 'block' || e.reason === 'ace';
        toast(`${mine ? '我方得分！' : '对方得分'}  ${REASON[e.reason] || ''}`, 1.4, mine ? 'good' : 'bad');
        if (mine) { audio.cheer(big); view.cheer(); if (big) screenFlash('good'); }
        setTimeout(() => { if (game && game.state === 'serve') serveHint(); }, 2000);
        break;
      }
      case 'gameover': {
        const won = e.winner === 0;
        won ? audio.win() : audio.lose();
        $('#resultTitle').textContent = won ? '你赢了！' : '这局输了';
        $('#resultScore').textContent = `${e.score[0]} : ${e.score[1]}`;
        show('result');
        break;
      }
      default:
    }
  }
  game.events.length = 0;
}

function frame(now) {
  const dt = Math.min(0.1, (now - last) / 1000);
  last = now;
  if (game && !paused) {
    acc += dt;
    let inp = input.read();
    while (acc >= C.DT) {
      stepGame(game, inp);
      inp = { mx: inp.mx, mz: inp.mz, hit: false, jump: false, dive: false }; // 按键只算一次
      acc -= C.DT;
    }
    handleEvents();
    if (game.state === 'serve') updateZoneLabel(); // 得分提示播完、进入下一球时才显示轮转
  }
  if (game) {
    const info = view.render(game, paused ? 0 : dt);
    const jh = $('#jumpHint');
    jh.textContent = info.jumpText;
    jh.classList.toggle('on', !!info.jumpText);
    tacBar.classList.toggle('hot', game.plan[0].n === 1 && !game.plan[0].setDone);
  } else {
    renderIdle(dt);
  }
  if (toastTimer > 0) {
    toastTimer -= dt;
    if (toastTimer <= 0) $('#toast').classList.remove('on');
  }
  requestAnimationFrame(frame);
}

// 选单背景：电脑自己对打
let demo = null;
function renderIdle(dt) {
  if (!demo || demo.state === 'gameover') { demo = createGame({ difficulty: 'normal', allAI: true }); view.setGame(demo); }
  const steps = Math.round(dt / C.DT);
  for (let i = 0; i < steps; i++) stepGame(demo, {});
  for (const e of demo.events) { if (e.type in view.fx) view.fx[e.type](e); }
  demo.events.length = 0;
  view.render(demo, dt);
}

// ---------- 选单 ----------
const rolesEl = $('#roles');
// 球场图：上面是网，前排 4 3 2，下面后排 5 6 1
const zoneBtn = (pos) => {
  const i = pos - 1, setter = i === 0;
  return `<button data-role="${i}" class="${setter ? 'setter' : ''}">#${PLAYER_NUMS[i]}<small>${pos}号位 ${ZONE_NAMES[pos]}${setter ? ' · 二传' : ''}</small></button>`;
};
rolesEl.innerHTML = [4, 3, 2].map(zoneBtn).join('') + '<div class="attackline"></div>' + [5, 6, 1].map(zoneBtn).join('');
for (const b of rolesEl.querySelectorAll('button')) b.addEventListener('click', () => {
  role = Number(b.dataset.role);
  store.set('cv_role', String(role));
  refreshMenu();
});

function refreshMenu() {
  for (const b of rolesEl.querySelectorAll('button')) b.classList.toggle('sel', Number(b.dataset.role) === role);
  const pos = role + 1;
  $('#roleDesc').textContent = role === 0
    ? `#1 开局在 1号位（右后）。${SETTER_DUTY}。`
    : `#${PLAYER_NUMS[role]} 开局在 ${pos}号位（${ZONE_NAMES[pos]}）：${ZONE_DUTY[pos]}。会跟着轮转，转到哪里就做那里的工作。`;
  for (const b of document.querySelectorAll('[data-diff]')) b.classList.toggle('sel', b.dataset.diff === difficulty);
  for (const b of document.querySelectorAll('[data-win]')) b.classList.toggle('sel', Number(b.dataset.win) === winScore);
  $('#btnAssist').textContent = `接球辅助：${assist ? '开' : '关'}`;
  $('#btnAssist').classList.toggle('sel', assist);
}
for (const b of document.querySelectorAll('[data-diff]')) b.addEventListener('click', () => {
  difficulty = b.dataset.diff;
  store.set('cv_diff', difficulty);
  if (store.get('cv_assist') === null) assist = DIFF[difficulty].assist;
  refreshMenu();
});
for (const b of document.querySelectorAll('[data-win]')) b.addEventListener('click', () => {
  winScore = Number(b.dataset.win);
  store.set('cv_win', String(winScore));
  refreshMenu();
});
$('#btnAssist').addEventListener('click', () => { assist = !assist; store.set('cv_assist', assist ? '1' : '0'); refreshMenu(); });
refreshMenu();

$('#btnStart').addEventListener('click', () => { demo = null; startGame(); });
$('#btnHelp').addEventListener('click', () => show('help'));
$('#btnHelpBack').addEventListener('click', () => show('menu'));
$('#btnPause').addEventListener('click', () => pause(true));
$('#btnResume').addEventListener('click', () => pause(false));
$('#btnRestart').addEventListener('click', startGame);
$('#btnQuit').addEventListener('click', toMenu);
$('#btnAgain').addEventListener('click', startGame);
$('#btnMenu').addEventListener('click', toMenu);
const muteBtn = $('#btnMute');
const setMuteIcon = () => { muteBtn.textContent = audio.muted ? '🔇' : '🔊'; };
setMuteIcon();
muteBtn.addEventListener('click', () => { audio.toggleMute(); setMuteIcon(); });

addEventListener('keydown', (e) => {
  if (e.code === 'Escape' || e.code === 'KeyP') pause(!paused);
  const k = Number(e.key);
  if (k >= 1 && k <= TACTICS.length) chooseTactic(TACTICS[k - 1].id);
});
document.addEventListener('visibilitychange', () => { if (document.hidden) pause(true); });

const onResize = () => view.resize();
addEventListener('resize', onResize);
onResize();
$('#helpKeys').hidden = input.isTouch;
$('#helpTouch').hidden = !input.isTouch;
show('menu');
document.body.setAttribute('data-ready', '1'); // 告诉载入检查：游戏已经启动
requestAnimationFrame(frame);
