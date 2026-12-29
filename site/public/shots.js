// The screenshots in the window, which are made up. site/pictures draws them.
import words from './words.js';

const sample = (id, w, h, section, alt) => ({ id, w, h, section, alt, lines: words[id] });
export const shots = [
  sample('train', 744, 424, 'Earlier today', 'Train ticket from Göteborg to Stockholm in a browser'),
  sample('chat', 380, 372, 'Earlier today', 'Messages about dinner on Friday'),
  sample('chart', 560, 420, 'Earlier today', 'Electricity used in a year, on a power company’s page'),
  sample('terminal', 760, 300, 'Earlier today', 'Error message in a terminal'),
  sample('recipe', 420, 480, 'Yesterday', 'Recipe for cinnamon buns on a web page'),
  sample('map', 560, 480, 'Yesterday', 'Map with the way to Café Linnea'),
  sample('poster', 390, 520, 'Yesterday', 'Page about a concert with Norrsken'),
  sample('colours', 780, 520, 'Yesterday', 'Colours for a bakery’s website in a drawing program'),
  sample('week', 930, 330, 'This Week', 'Calendar for a week in January'),
  sample('weather', 380, 380, 'This Week', 'Weather in Göteborg'),
  sample('wifi', 560, 380, 'This Week', 'Email from a hotel with the wifi password'),
  sample('receipt', 390, 500, 'November', 'Receipt from a hardware shop'),
  sample('order', 560, 500, 'November', 'Order of headphones on a shop’s page'),
];

export const make = (tag, props, ...children) => { const node = Object.assign(document.createElement(tag), props); node.append(...children); return node; };
export const picture = (shot) => Object.assign(new Image(shot.w, shot.h), { src: `images/${shot.id}.webp`, alt: shot.alt, draggable: false });

/** Copies the screenshot, and gives the words that say how it went. */
export async function copy(shot) {
  const png = async () => {
    const image = picture(shot);
    await image.decode();
    const canvas = make('canvas', { width: image.naturalWidth, height: image.naturalHeight });
    canvas.getContext('2d').drawImage(image, 0, 0);
    return new Promise((done, fail) => canvas.toBlob((blob) => (blob ? done(blob) : fail(new Error('No picture'))), 'image/png'));
  };
  // Safari only allows this if the clipboard is given a promise at once.
  try { await navigator.clipboard.write([new ClipboardItem({ 'image/png': png() })]); return 'Copied'; }
  catch { return 'Your browser can’t copy this'; }
}

// Searching

const plain = (text) => text.toLowerCase().normalize('NFD').replace(/\p{M}/gu, '');
const written = (line) => line.map((word) => word[4]).join(' ');

/** The line with most of what was searched for, with it marked. Nothing if some of it isn't in the picture. */
export function search(shot, query) {
  const wanted = plain(query).split(/\s+/).filter(Boolean), lines = shot.lines.map(written);
  if (!wanted.every((want) => lines.some((line) => plain(line).includes(want)))) return null;
  const count = (line) => wanted.filter((want) => plain(line).includes(want)).length;
  return marked(lines.reduce((best, line) => (count(line) > count(best) ? line : best)), [plain(query.trim()), ...wanted]);
}

function marked(text, wanted) {
  const parts = document.createDocumentFragment(), low = plain(text);
  let from = 0;
  while (from < text.length) {
    const [at, length] = wanted.map((want) => [low.indexOf(want, from), want.length]).filter(([one]) => one >= 0).sort((a, b) => a[0] - b[0] || b[1] - a[1])[0] ?? [];
    if (at === undefined) break;
    parts.append(text.slice(from, at), make('mark', { textContent: text.slice(at, at + length) }));
    from = at + length;
  }
  parts.append(text.slice(from));
  return parts;
}
