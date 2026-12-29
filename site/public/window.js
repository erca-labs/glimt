// The window at the top works: a click copies a screenshot, and the field searches the words in them.
import { copy, make, picture, search, shots } from './shots.js';

const $ = (selector) => document.querySelector(selector);
const list = $('.list'), field = $('#search'), said = $('.said');

/** Which ones go in a row together, as in Wall.swift: rows about 150 high, with little cut off. */
function rows(shapes) {
  const inner = 372, gap = 12, costs = [0], starts = [0];
  const full = (row) => (inner - gap * (row.length - 1)) / row.reduce((sum, shape) => sum + shape, 0);
  const limit = (count) => (shapes.length === 1 ? 340 : count === 1 ? 160 : 220);
  for (let end = 1; end <= shapes.length; end++) {
    let least = Infinity, start = end - 1;
    for (let count = 1; count <= Math.min(3, end); count++) {
      const row = shapes.slice(end - count, end), height = full(row);
      if (count > 1 && row.some((shape) => shape * height < 106)) continue;
      const cost = costs[end - count] + Math.log(Math.min(height, limit(count)) / 150) ** 2 + 2 * Math.max(Math.log(height / limit(count)), 0);
      if (cost < least) [least, start] = [cost, end - count];
    }
    costs.push(least);
    starts.push(start);
  }
  const found = [];
  for (let end = shapes.length; end > 0; end = starts[end]) {
    const height = full(shapes.slice(starts[end], end));
    found.unshift({ start: starts[end], end, cut: Math.max(height / limit(end - starts[end]), 1) });
  }
  return found;
}

function tile(shot, cut, line) {
  const label = make('b', { textContent: 'Copy' }), node = make('button', { type: 'button', className: 'tile' }, picture(shot), label);
  node.style.setProperty('--shape', (shot.w / shot.h) * cut);
  node.style.flexGrow = shot.w / shot.h;
  if (line) node.append(make('span', { className: 'line' }, line));
  node.addEventListener('click', async () => {
    said.textContent = label.textContent = await copy(shot);
    label.classList.add('on');
    clearTimeout(node.timer);
    node.timer = setTimeout(() => { label.textContent = 'Copy'; said.textContent = ''; label.classList.remove('on'); }, 1400);
  });
  return node;
}

function section(title, some, lines) {
  list.append(make('h3', { textContent: title }));
  for (const { start, end, cut } of rows(some.map(({ w, h }) => w / h))) {
    list.append(make('div', { className: 'row' }, ...some.slice(start, end).map((shot) => tile(shot, cut, lines?.get(shot)))));
  }
}

function draw() {
  const query = field.value.trim();
  list.replaceChildren();
  list.scrollTop = 0;
  if (!query) {
    const [newest, ...rest] = shots, big = tile(newest, 1);
    big.classList.add('big');
    list.append(make('h3', { textContent: 'Just now' }), make('div', { className: 'row' }, big));
    for (const title of new Set(rest.map((shot) => shot.section))) section(title, rest.filter((shot) => shot.section === title));
    return;
  }
  const lines = new Map(shots.map((shot) => [shot, search(shot, query)]).filter(([, line]) => line)), hits = [...lines.keys()];
  for (const title of new Set(hits.map((shot) => shot.section))) section(title.replace('Earlier today', 'Today'), hits.filter((shot) => shot.section === title), lines);
  if (hits.length) return;
  const clear = make('button', { type: 'button', textContent: 'Clear Search' });
  clear.addEventListener('click', () => { field.value = ''; draw(); field.focus(); });
  list.append(make('div', { className: 'none' }, make('strong', { textContent: `Nothing found for “${query}”` }), 'Glimt searches the text inside screenshots.', clear));
}
field.addEventListener('input', draw);
draw();

// Only somebody who uses the window should have it scroll.
for (const kind of ['pointerdown', 'focusin']) document.addEventListener(kind, ({ target }) => list.classList.toggle('used', $('.window').contains(target)));

(function clock() {
  const now = new Date(), day = now.toLocaleDateString('en-GB', { weekday: 'short', day: 'numeric', month: 'short' }).replace(',', '');
  $('time').textContent = `${day} ${now.toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit' })}`;
  setTimeout(clock, 60_000 - (now % 60_000));
})();

// A phone has no use for a Mac app, but its owner may have a Mac.
if (matchMedia('(hover: none) and (pointer: coarse)').matches) {
  for (const button of document.querySelectorAll('a.button[href$=".dmg"]')) {
    const send = make('button', { type: 'button', className: button.className, textContent: 'Send the link to my Mac' });
    send.addEventListener('click', async () => {
      const page = { title: 'Glimt', url: location.href };
      try { if (navigator.share) return await navigator.share(page); } catch (error) { if (error.name === 'AbortError') return; }
      try { await navigator.clipboard.writeText(page.url); send.textContent = 'Link copied'; } catch { send.textContent = 'Open this page on your Mac'; }
    });
    button.replaceWith(send);
  }
}
