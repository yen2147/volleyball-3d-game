// 主程式：选单、游戏回圈（固定 60Hz 模拟）、把事件转成音效和提示文字。
import { C, DIFF } from './config.js';
import { createGame, stepGame, humanPlayer } from './sim.js';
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
let game = null;
let paused = true;
let acc = 0;
let last = performance.now();
let toastTimer = 0;

function show(id) {
  for (const el of document.querySelectorAll('.screen')) el.classList.toggle('on', el.id === id);
}
function toast(text, sec = 1.3) {
  const el = $('#toast');
  el.textContent = text;
  el.classList.add('on');
  toastTimer = sec;
}
function updateScore() {
  $('#scoreA').textContent = game.score[0];
  $('#scoreB').textContent = game.score[1];
  $('#serveA').classList.toggle('on', game.servingTeam === 0);
  $('#serveB').classList.toggle('on', game.servingTeam === 1);
}

function startGame() {
  audio.unlock();
  game = createGame({ difficulty });
  view.setGame(game);
  input.clear();
  updateScore();
  $('#hud').classList.add('on');
  $('#diffLabel').textContent = DIFF[difficulty].name;
  show(null);
  paused = false;
  acc = 0;
  last = performance.now();
  serveHint();
}

function serveHint() {
  const me = humanPlayer(game);
  if (game.server === me) toast(input.isTouch ? '轮到你发球：按「击球」' : '轮到你发球：按 J 或空格', 2);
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

const REASON = { in: '落地得分', out: '出界', net: '触网' };

function handleEvents() {
  for (const e of game.events) {
    if (e.type === 'hit') audio.hit(e.kind);
    else if (e.type === 'serve') audio.serve();
    else if (e.type === 'net') audio.net();
    else if (e.type === 'bounce') audio.bounce();
    else if (e.type === 'point') {
      audio.whistle();
      updateScore();
      const mine = e.winner === 0;
      toast(`${mine ? '我方得分！' : '对方得分'}  ${REASON[e.reason] || ''}`);
      if (mine) { audio.cheer(); view.cheer(); }
      setTimeout(() => { if (game && game.state === 'serve') serveHint(); }, 1900);
    } else if (e.type === 'gameover') {
      const won = e.winner === 0;
      won ? audio.win() : audio.lose();
      $('#resultTitle').textContent = won ? '你赢了！' : '这局输了';
      $('#resultScore').textContent = `${e.score[0]} : ${e.score[1]}`;
      show('result');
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
      inp = { mx: inp.mx, mz: inp.mz, hit: false, jump: false }; // 按键只算一次
      acc -= C.DT;
    }
    handleEvents();
  }
  if (game) {
    const info = view.render(game, paused ? 0 : dt);
    $('#jumpHint').classList.toggle('on', !!info.jumpNow);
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
  if (!demo || demo.state === 'gameover') { demo = createGame({ difficulty: 'hard', allAI: true }); view.setGame(demo); }
  const steps = Math.round(dt / C.DT);
  for (let i = 0; i < steps; i++) stepGame(demo, {});
  demo.events.length = 0;
  view.render(demo, dt);
}

// ---------- UI ----------
function setDiff(d) {
  difficulty = d;
  store.set('cv_diff', d);
  for (const b of document.querySelectorAll('[data-diff]')) b.classList.toggle('sel', b.dataset.diff === d);
}
for (const b of document.querySelectorAll('[data-diff]')) b.addEventListener('click', () => setDiff(b.dataset.diff));
setDiff(difficulty);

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
});
document.addEventListener('visibilitychange', () => { if (document.hidden) pause(true); });

const onResize = () => view.resize();
addEventListener('resize', onResize);
onResize();
$('#helpKeys').hidden = input.isTouch;
$('#helpTouch').hidden = !input.isTouch;
show('menu');
requestAnimationFrame(frame);
