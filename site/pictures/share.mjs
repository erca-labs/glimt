// Draws the picture for shared links (../public/images/share.jpg) and the one in the README (../../docs/glimt.webp), out of the
// landing page itself. Run it again when the window or the headline there changes. Needs Playwright, like render.mjs:
// PLAYWRIGHT=/path/to/node_modules/playwright/index.mjs node site/pictures/share.mjs
import { readFile, writeFile } from 'node:fs/promises';

const { chromium } = await import(process.env.PLAYWRIGHT ?? 'playwright');
const site = new URL('../public/', import.meta.url);
const types = { html: 'text/html', css: 'text/css', js: 'text/javascript', svg: 'image/svg+xml', webp: 'image/webp', woff2: 'font/woff2' };

// Inter stands in for the Mac's own font, as in screenshots.html.
const both = `
  :root { --system: Inter, sans-serif; }
  .top, .switch, .files, .said, main, footer, .intro .button { display: none !important; }
  body { overflow: hidden; } *, ::before, ::after { animation: none !important; transition: none !important; }
  .desk { max-width: none; margin: 0; padding: 0; position: absolute; } .window { position: absolute; margin: 0; transform-origin: 0 0; }
  .hero { position: absolute; inset: 0; overflow: hidden; } .intro { padding: 0; text-align: left; position: absolute; } header.wrap { position: static; }
  .mark { display: flex; align-items: center; } .mark svg { fill: currentColor; }`;

const pictures = {
  '../public/images/share.jpg': { width: 1200, height: 630, scale: 1.5, css: `
    .hero::before, .hero::after { inset: 0; } .hills { bottom: 0; height: 100%; -webkit-mask: none; mask: none; }
    .intro { left: 72px; top: 0; width: 520px; height: 630px; display: flex; flex-direction: column; justify-content: center; }
    .mark { gap: 12px; margin-bottom: 30px; font-size: 34px; font-weight: 650; letter-spacing: -.02em; } .mark svg { width: 40px; height: 40px; }
    h1 { font-size: 72px; } .intro p { display: none; } .intro small { margin-top: 26px; font-size: 25px; color: #3b4448; }
    .desk { left: 624px; top: 64px; width: 640px; height: 640px; border-radius: 28px; background-position: 62% 0; background-size: auto 165%; box-shadow: 0 24px 70px #0b1c2440; }
    .menubar { height: 42px; padding-left: 216px; font-size: 17px; gap: 18px; } .menubar .eye { width: 54px; height: 34px; border-radius: 17px; } .eye svg { width: 26px; height: 26px; } .wifi { width: 23px; height: 18px; } .battery { width: 35px; height: 17px; }
    .window { left: 30px; top: 52px; transform: scale(1.24) !important; }` },
  '../../docs/glimt.webp': { width: 1280, height: 600, scale: 1.5, round: true, css: `
    html, body { background: none; } .hero::before, .hero::after, .hills { display: none; }
    .desk { inset: 0; border-radius: 28px; background-position: 55% 15%; background-size: 134%; }
    .desk::before { content: ''; position: absolute; inset: 42px 0 0; background: linear-gradient(90deg, #10242cb8, #10242c8c 38%, #10242c00 62%); }
    .intro { z-index: 1; left: 72px; top: 0; width: 520px; height: 630px; display: flex; flex-direction: column; justify-content: center; color: #fff; }
    .mark { gap: 12px; margin-bottom: 26px; font-size: 34px; font-weight: 650; letter-spacing: -.02em; } .mark svg { width: 40px; height: 40px; }
    h1 { font-size: 72px; } .intro p { display: none; } .intro small { margin-top: 26px; font-size: 24px; color: #fff; }
    .menubar { height: 42px; padding-left: 892px; font-size: 17px; gap: 18px; } .menubar .eye { width: 54px; height: 34px; border-radius: 17px; } .eye svg { width: 26px; height: 26px; } .wifi { width: 23px; height: 18px; } .battery { width: 35px; height: 17px; }
    .window { left: 671px; top: 54px; transform: scale(1.24) !important; }` },
};

const browser = await chromium.launch();
await Promise.all(Object.entries(pictures).map(async ([file, { width, height, scale, round, css }]) => {
  const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor: scale, colorScheme: 'light', reducedMotion: 'reduce' });
  await page.route('http://glimt.test/**', async (route) => {
    const path = new URL(route.request().url()).pathname.slice(1) || 'index.html';
    await route.fulfill({ body: await readFile(new URL(path, site)), contentType: types[path.split('.').pop()] });
  });
  await page.goto('http://glimt.test/', { waitUntil: 'networkidle' });
  await page.addStyleTag({ url: 'https://fonts.googleapis.com/css2?family=Inter:wght@400..700&display=block' });
  await page.addStyleTag({ content: both + css });
  await page.evaluate(async () => {
    const mark = Object.assign(document.createElement('div'), { className: 'mark' });
    mark.append(document.querySelector('.wordmark svg').cloneNode(true), 'Glimt');
    document.querySelector('.intro').prepend(mark);
    document.querySelector('.intro small').textContent = 'Free and open source, for Mac';
    document.querySelector('.desk').classList.add('with');
    document.querySelector('time').textContent = 'Fri 14:20';
    await document.fonts.ready;
    await Promise.all([...document.querySelectorAll('.window img')].map((one) => one.decode()));
  });
  await page.waitForTimeout(400);
  const png = await page.screenshot({ omitBackground: round });
  const [type, quality] = file.endsWith('jpg') ? ['image/jpeg', 0.86] : ['image/webp', 0.88];
  const made = await page.evaluate(async ([png, type, quality]) => {
    const image = new Image();
    image.src = `data:image/png;base64,${png}`;
    await image.decode();
    const canvas = Object.assign(document.createElement('canvas'), { width: image.width, height: image.height });
    canvas.getContext('2d').drawImage(image, 0, 0);
    return canvas.toDataURL(type, quality).split(',')[1];
  }, [png.toString('base64'), type, quality]);
  await writeFile(new URL(file, import.meta.url), Buffer.from(made, 'base64'));
}));
await browser.close();
