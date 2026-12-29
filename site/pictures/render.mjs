// Draws screenshots.html into ../public/images, and writes where the words are in them to ../public/words.js. Needs Playwright, which isn't a part of this repository:
// PLAYWRIGHT=/path/to/node_modules/playwright/index.mjs node site/pictures/render.mjs
import { readFile, writeFile } from 'node:fs/promises';

const { chromium } = await import(process.env.PLAYWRIGHT ?? 'playwright');
const browser = await chromium.launch();
const page = await browser.newPage({ deviceScaleFactor: 2, viewport: { width: 1000, height: 900 } });
await page.goto(new URL('screenshots.html', import.meta.url).href, { waitUntil: 'networkidle' });
await page.evaluate(() => document.fonts.ready);

// The page is a file, which can't import a module, so the function is handed to it.
const read = (await readFile(new URL('text.js', import.meta.url), 'utf8')).replace('export ', '');
const words = await page.evaluate(`${read}; Object.fromEntries([...document.querySelectorAll('section')].map((one) => [one.id, read(one)]).filter(([, lines]) => lines.length))`);
await writeFile(new URL('../public/words.js', import.meta.url),
    `// Written by site/pictures/render.mjs: the words in each screenshot, as [x, y, width, height, word].\nexport default {\n${
        Object.entries(words).map(([id, lines]) => `  ${id}: ${JSON.stringify(lines)},`).join('\n')}\n};\n`);

for (const section of await page.locator('section').all()) {
    const png = (await section.screenshot()).toString('base64');
    const webp = await page.evaluate(async (png) => {
        const image = new Image();
        image.src = `data:image/png;base64,${png}`;
        await image.decode();
        const canvas = Object.assign(document.createElement('canvas'), { width: image.width, height: image.height });
        canvas.getContext('2d').drawImage(image, 0, 0);
        return canvas.toDataURL('image/webp', 0.86).split(',')[1];
    }, png);
    const name = await section.getAttribute('id');
    await writeFile(new URL(`../public/images/${name}.webp`, import.meta.url), Buffer.from(webp, 'base64'));
}
await browser.close();
