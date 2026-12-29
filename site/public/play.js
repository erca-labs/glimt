// The playful parts. Each one shows something that Glimt does.
import { make, picture, search, shots } from './shots.js';

const $ = (selector) => document.querySelector(selector), byId = Object.fromEntries(shots.map((shot) => [shot.id, shot]));
const still = matchMedia('(prefers-reduced-motion: reduce)'), wait = (time) => new Promise((done) => setTimeout(done, still.matches ? 0 : time));
/** Starts an animation again, although it has been shown before. */
function again(node, name) { node.classList.remove(name); node.getBoundingClientRect(); node.classList.add(name); }

// The eye blinks when it is pointed at or pressed

for (const place of document.querySelectorAll('.wordmark, .wink')) for (const kind of ['pointerenter', 'click']) place.addEventListener(kind, () => again(place, 'blink'));

// The same desktop without Glimt, and with it

const desk = $('.desk'), files = $('.files'), eye = $('.eye'), choices = [...document.querySelectorAll('.switch button')];
const names = ['28 at 14.02.51', '28 at 11.44.06', '28 at 10.31.19', '28 at 09.15.40', '27 at 18.07.22', '27 at 17.40.03', '27 at 12.12.58', '26 at 16.09.33', '22 at 16.11.47', '21 at 08.20.15'];
// Where they lie, in per cent of the desktop, and how much they lean. Those last are only for wide screens.
const places = [['train', 40, 13, -2], ['chat', 8, 12, 3], ['poster', 74, 11, -3], ['recipe', 12, 58, -3], ['map', 70, 56, 2], ['weather', 42, 52, 4], ['order', 24, 32, -1], ['chart', 57, 33, 2], ['receipt', 87, 34, 3], ['wifi', 54, 74, -2]];
files.append(...places.map(([id, x, y, lean], at) => {
  const file = make('div', { className: 'file' }, picture(byId[id]), `Screenshot 2026-12-${names[at]}`);
  for (const [name, value] of Object.entries({ x: `${x}%`, y: `${y}%`, r: `${lean}deg`, i: at })) file.style.setProperty(`--${name}`, value);
  return file;
}));
desk.style.setProperty('--late', `${places.length * 0.06 + 0.35}s`);

/** How far each one has to go to the eye. */
function aim() {
  const to = [eye.offsetLeft + eye.offsetWidth / 2, eye.offsetTop + eye.offsetHeight / 2];
  for (const file of files.children) {
    file.style.setProperty('--tx', `${to[0] - file.offsetLeft - file.offsetWidth / 2}px`);
    file.style.setProperty('--ty', `${to[1] - file.offsetTop - file.offsetHeight / 2}px`);
  }
}
let turn = 0, chosen = false;
async function change(tidy) {
  if (desk.classList.contains('with') === tidy) return;
  const mine = ++turn;
  aim();
  desk.classList.toggle('with', tidy);
  for (const choice of choices) choice.setAttribute('aria-pressed', Boolean(choice.dataset.with) === tidy);
  if (still.matches || !tidy) return;
  await wait(480);
  for (let at = 0; at < 3 && mine === turn; at++) { again(eye, 'gulp'); await wait(190); }
  if (mine === turn) again(eye, 'blink');
}
for (const choice of choices) choice.addEventListener('click', () => { chosen = true; change(Boolean(choice.dataset.with)); });

// It begins without, and is tidied once it can be seen.
if (!still.matches) {
  desk.classList.add('still');
  aim();
  change(false);
  desk.getBoundingClientRect();
  desk.classList.remove('still');
  const seen = new IntersectionObserver(async ([{ isIntersecting }]) => {
    if (!isIntersecting) return;
    seen.disconnect();
    await wait(1500);
    if (!chosen) change(true);
  }, { threshold: Math.min(0.3, (innerHeight * 0.3) / desk.offsetHeight) });
  seen.observe(desk);
}

// Taking one and pasting it: a page, a box over a part of it, up into the eye, and then into a message

// The part that is taken is [x, y, width, height] in the made-up window.
const messages = [
  { id: 'recipe', part: [0, 47, 420, 272], words: 'Shall I bake these for Friday?' },
  { id: 'map', part: [190, 205, 370, 275], words: 'It’s only nine minutes away.' },
  { id: 'weather', part: [0, 6, 380, 232], words: 'Bring a hat.' },
  { id: 'poster', part: [0, 0, 390, 325], words: 'Are we going?' },
  { id: 'train', part: [24, 184, 486, 178], words: 'I’ll be there at 11:20.' },
];
const tints = { recipe: '#f3dccb', map: '#cfe5cc', weather: '#bfd8ee', poster: '#c9d5e8', train: '#c5e2da', chat: '#cfe0f8', chart: '#d7daf5', terminal: '#eed3d6', colours: '#f1cfd5', week: '#f6d9cc', wifi: '#dcd9f2', receipt: '#e3dfd8', order: '#cddcf0' };
const scene = $('.scene'), part = (name) => scene.querySelector(name);
const page = part('.page'), draft = part('.draft'), pasted = part('.pasted'), box = part('.box'), cross = part('.cross'), lens = part('.eye'), keys = $('.keys');
let round = still.matches ? 1 : 0, playing = 0;

/** A part of a made-up window. */
function crop({ id, part: [x, y, w, h] }) {
  const image = picture(byId[id]), shot = byId[id], node = make('div', { className: 'crop' }, image);
  node.style.aspectRatio = `${w} / ${h}`;
  Object.assign(image.style, { width: `${(shot.w / w) * 100}%`, left: `${(-x / w) * 100}%`, top: `${(-y / h) * 100}%` });
  return node;
}
function press(name) {
  const step = keys.querySelector(name);
  step.classList.add('down');
  setTimeout(() => step.classList.remove('down'), 260);
}
/** The message as it is when it's done, or while it waits for the picture. */
function write(message, waiting) {
  const piece = crop(message), [, , w, h] = message.part;
  piece.style.width = `min(100%, ${(240 * w) / h}px)`;
  piece.style.visibility = waiting ? 'hidden' : '';
  part('.words').textContent = message.words;
  pasted.replaceChildren(piece);
  return piece;
}

async function play() {
  const mine = ++playing, message = messages[round++ % messages.length], shot = byId[message.id], [x, y, w, h] = message.part;
  const gone = () => mine !== playing;
  for (const old of scene.querySelectorAll('.taken')) old.remove();
  box.hidden = cross.hidden = true;
  lens.classList.remove('saved');
  scene.style.setProperty('--tint', tints[message.id]);
  if (still.matches) return void write(message);

  // The page
  const scale = Math.min((scene.clientHeight - 32 - 48) / shot.h, (scene.clientWidth - 40) / shot.w);
  const image = picture(shot);
  Object.assign(page.style, { width: `${shot.w * scale}px`, height: `${shot.h * scale}px` });
  await image.decode().catch(() => {});
  if (gone()) return;
  page.replaceChildren(image);
  draft.classList.add('away');
  page.classList.remove('away');
  await wait(750);
  if (gone()) return;

  // The box
  press('.take');
  const area = { left: page.offsetLeft - page.offsetWidth / 2 + x * scale, top: page.offsetTop - page.offsetHeight / 2 + y * scale, width: w * scale, height: h * scale };
  const pixels = Object.fromEntries(Object.entries(area).map(([side, size]) => [side, `${size}px`]));
  Object.assign(box.style, pixels);
  const at = (across, along) => `translate(${area.left + across}px, ${area.top + along}px)`;
  cross.style.transform = at(area.width, area.height);
  cross.hidden = false;
  cross.animate([{ transform: at(area.width / 2, area.height + 60), opacity: 0 }, { transform: at(0, 0), opacity: 1 }], { duration: 380, easing: 'ease-out' });
  await wait(400);
  if (gone()) return;
  box.hidden = false;
  const drag = { duration: 720, easing: 'cubic-bezier(.4, 0, .2, 1)' };
  box.animate([{ width: 0, height: 0 }, { width: pixels.width, height: pixels.height }], drag);
  cross.animate([{ transform: at(0, 0) }, { transform: at(area.width, area.height) }], drag);
  await wait(860);
  if (gone()) return;

  // Up into the eye
  box.hidden = cross.hidden = true;
  const taken = crop(message);
  taken.classList.add('taken');
  Object.assign(taken.style, pixels);
  scene.append(taken);
  const up = [lens.offsetLeft + lens.offsetWidth / 2 - area.left - area.width / 2, lens.offsetTop + lens.offsetHeight / 2 - area.top - area.height / 2];
  await taken.animate([
    { filter: 'brightness(1.9)', transform: 'none', easing: 'ease-out' },
    { filter: 'none', transform: 'scale(1.05)', offset: 0.36, easing: 'cubic-bezier(.6, 0, .4, 1)' },
    { filter: 'none', transform: `translate(${up[0]}px, ${up[1]}px) scale(${28 / area.width})` },
  ], { duration: 820 }).finished.catch(() => {});
  taken.remove();
  if (gone()) return;
  lens.classList.add('saved');
  again(lens, 'gulp');
  await wait(450);
  if (gone()) return;

  // Into the message
  const piece = write(message, true);
  page.classList.add('away');
  draft.classList.remove('away');
  await wait(700);
  if (gone()) return;
  press('.paste');
  await wait(140);
  if (gone()) return;
  piece.style.visibility = '';
  piece.classList.add('pop');
  await wait(900);
  if (!gone()) lens.classList.remove('saved');
}
write(messages[0]);
keys.addEventListener('click', play);
// Each time it comes into view, but never over and over.
new IntersectionObserver(([{ isIntersecting }]) => { if (isIntersecting && !still.matches) play(); }, { threshold: 0.65 }).observe(scene);

// The ones that are already on the desktop: the button is pressed once by itself, if nobody does it first

const moving = $('.moving'), lying = $('.lying'), all = $('.all'), back = $('.back'), status = moving.querySelector('.said');
// Where the middle of each one is, in per cent.
const old = [['order', 14, 5, -3], ['receipt', 84, 4, 3], ['chart', 11, 36, 2], ['poster', 88, 37, -2], ['map', 16, 70, 3], ['chat', 82, 71, -3]], others = [['Budget.pdf', 37, 77], ['Notes.txt', 61, 78]];
const place = (node, x, y, lean, at) => { for (const [name, value] of Object.entries({ x: `${x}%`, y: `${y}%`, r: `${lean}deg`, i: at })) node.style.setProperty(`--${name}`, value); return node; };
const paper = () => { const node = document.createElement('div'); node.innerHTML = '<svg viewBox="0 0 50 62"><path d="M5 1h28l12 12v44a4 4 0 0 1-4 4H9a4 4 0 0 1-4-4Z"/><path d="M14 26h22M14 35h22M14 44h14"/></svg>'; return node.firstChild; };
lying.append(...others.map(([name, x, y]) => place(make('div', { className: 'item' }, paper(), name), x, y, 0, 0)),
  ...old.map(([id, x, y, lean], at) => place(make('div', { className: 'item shot' }, picture(byId[id]), 'Screenshot'), x, y, lean, at)));
const row = (...ids) => make('div', {}, ...ids.map((id) => picture(byId[id])));
$('.moved').append(make('b', { textContent: 'Yesterday' }), row('map', 'poster'), make('b', { textContent: 'November' }), row('receipt', 'order'), make('b', { textContent: 'October' }), row('chart', 'chat'));
let asked = 0;
async function move(gone) {
  const mine = ++asked, to = moving.querySelector('.eye');
  for (const one of lying.querySelectorAll('.shot')) {
    one.style.setProperty('--tx', `${to.offsetLeft + to.offsetWidth / 2 - one.offsetLeft}px`);
    one.style.setProperty('--ty', `${to.offsetTop + to.offsetHeight / 2 - lying.offsetTop - one.offsetTop - one.offsetHeight / 2}px`);
  }
  moving.classList.toggle('gone', gone);
  back.classList.toggle('away', !gone);
  if (!gone || still.matches) return;
  await wait(480);
  for (let at = 0; at < 3 && mine === asked; at++) { again(to, 'gulp'); await wait(160); }
}
all.addEventListener('click', () => { move(true); status.textContent = '6 screenshots moved. The other files are still there.'; back.focus({ preventScroll: true }); });
back.addEventListener('click', () => { move(false); status.textContent = ''; all.focus({ preventScroll: true }); });
if (!still.matches) {
  const seen = new IntersectionObserver(async ([{ isIntersecting }]) => {
    if (!isIntersecting) return;
    seen.disconnect();
    await wait(2200);
    if (asked) return;
    all.classList.add('down');
    await wait(180);
    all.classList.remove('down');
    if (!asked) move(true);
  }, { threshold: 0.65 });
  seen.observe(moving);
}

// How it works: the words are marked where they are, and each picture moves once every time it comes into view

const sheet = $('.sheet'), { w: across, h: along, lines } = byId.wifi;
sheet.append(...lines.flat().map(([x, y, w, h]) => {
  const mark = document.createElement('i');
  Object.assign(mark.style, { left: `${(x / across) * 100}%`, top: `${(y / along) * 100}%`, width: `${(w / across) * 100}%`, height: `${(h / along) * 100}%` });
  mark.style.setProperty('--at', y / along);
  return mark;
}));
const passing = new IntersectionObserver((entries) => { for (const { target, isIntersecting } of entries) target.classList.toggle('run', isIntersecting); }, { threshold: 0.6 });
for (const one of document.querySelectorAll('.route, .reading, .joining')) passing.observe(one);

// Searching

const finding = $('.finding'), field = $('#word'), hit = $('.hit'), tries = $('.tries');
let typing = 0, shown;
function find() {
  const query = field.value.trim(), hits = query ? shots.map((shot) => [shot, search(shot, query)]).filter(([, line]) => line) : [];
  for (const one of tries.children) one.setAttribute('aria-pressed', one.textContent === query);
  if (!hits.length) {
    shown = null;
    hit.replaceChildren(make('p', { textContent: query ? `Nothing found for “${query}”` : 'Try a word from one of your screenshots.' }));
    return;
  }
  const [[shot, line]] = hits, words = make('p', {}, line);
  if (hits.length > 1) words.append(make('small', { textContent: `And in ${hits.length - 1} more` }));
  if (shown === shot) { hit.lastChild.replaceWith(words); return; } // Still the same one, so it shouldn't jump.
  const image = picture(shot);
  if (shown !== undefined) image.className = 'pop';
  shown = shot;
  finding.style.setProperty('--tint', tints[shot.id]);
  hit.replaceChildren(image, words);
}
tries.append(...['password', 'headphones', 'cinnamon', 'EADDRINUSE'].map((word) => {
  const button = make('button', { type: 'button', textContent: word });
  button.addEventListener('click', async () => {
    const mine = ++typing;
    for (const one of tries.children) one.setAttribute('aria-pressed', one === button);
    for (let end = still.matches ? word.length : 1; end <= word.length; end++) {
      field.value = word.slice(0, end);
      await wait(55);
      if (mine !== typing) return;
    }
    find();
  });
  return button;
}));
field.addEventListener('input', () => { typing++; find(); });
find();
