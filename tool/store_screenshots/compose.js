// Puts the captured screens in a phone with a headline, at each store's sizes.
// See README.md in this folder.
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const root = path.join(__dirname, '../..');
const shots = process.env.SHOTS || path.join(root, 'build/store_screenshots');
const out = path.join(root, 'store/listing/screenshots');
const data = (file, type) => `data:${type};base64,${fs.readFileSync(file).toString('base64')}`;

// The words between * are lime. Only the first three show in App Store searches.
const panels = [
  ['game', 'Find *padel players* for your game'],
  ['browse', 'Join padel games *in your city*'],
  ['score', 'Score *tournaments* live'],
  ['host', 'Host a match and *split the cost*'],
  ['chat', 'Plan it in the *match chat*'],
  ['tournament', 'Run *leagues* and *knockouts*'],
  ['home', 'All your matches *in one place*'],
];
// The two App Store sizes have nearly the same shape.
const sizes = { 'app-store': [1320, 2868], 'app-store-medium': [1206, 2622], 'google-play': [1440, 2560] };

const fonts = path.join(root, 'build/store_fonts');
const bold = fs.readdirSync(fonts).find((f) => f.startsWith('PlusJakartaSans_800'));
const css = `
@font-face { font-family: Jakarta; src: url(${data(path.join(fonts, bold), 'font/ttf')}) }
@font-face { font-family: Archivo; src: url(${data(path.join(root, 'website/fonts/archivo-black.woff2'), 'font/woff2')}) }
* { margin: 0; box-sizing: border-box }
body { font-family: Jakarta; color: #fff; overflow: hidden; width: 100vw; height: 100vh;
  background: radial-gradient(120% 60% at 50% 45%, #3f6be0, #2447b5 45%, #16245a) }
b { color: #d4ef5f; font-weight: inherit }`;

const status = `<div class="status"><span>9:41</span><svg viewBox="0 0 62 14" fill="#fff">
  <rect x="0" y="9" width="3" height="4" rx="1"/><rect x="4.5" y="6.5" width="3" height="6.5" rx="1"/>
  <rect x="9" y="4" width="3" height="9" rx="1"/><rect x="13.5" y="1" width="3" height="12" rx="1"/>
  <rect x="34.5" y="1.5" width="22" height="11" rx="3.5" fill="none" stroke="#fff" opacity=".5"/>
  <rect x="36.5" y="3.5" width="18" height="7" rx="2"/><rect x="58" y="5" width="1.6" height="4" rx=".8" opacity=".5"/>
  <path d="M25.5 12.8 23.2 10a3.4 3.4 0 0 1 4.6 0zM21.6 8.2l-1.4-1.6a8 8 0 0 1 10.6 0l-1.4 1.6a5.8 5.8 0 0 0-7.8 0zM18.8 5l-1.3-1.5a12 12 0 0 1 16 0L32.2 5a10 10 0 0 0-13.4 0z"/>
</svg></div>`;

// Laid out 440 wide, then enlarged to the store's size.
const panel = (shot, text, width, zoom) => `<style>${css}
h1, .phone { zoom: ${zoom} }
h1 { font-size: 41px; line-height: 1.12; letter-spacing: -.02em; text-align: center; text-wrap: balance;
  height: 144px; padding: 0 28px; display: grid; place-content: center; margin-top: 14px }
.phone { position: relative; width: ${width}px; margin: 0 auto; border-radius: 52px; padding: 9px;
  background: #0b1230; box-shadow: 0 0 0 1.5px #6d86d8, 0 30px 60px #0a123699 }
.phone img { display: block; width: 100%; border-radius: 43px }
.status { position: absolute; top: 25px; left: 40px; right: 34px; display: flex; justify-content: space-between; align-items: center; font-size: 15px }
.status svg { width: 66px }
</style><h1><span>${text.replace(/\*(.+?)\*/g, '<b>$1</b>')}</span></h1>
<div class="phone"><img src="${data(path.join(shots, `${shot}.png`), 'image/png')}">${status}</div>`;

const graphic = `<style>${css}
body { background: radial-gradient(70% 120% at 76% 50%, #3f6be0, #2447b5 45%, #16245a) }
.words { position: absolute; left: 64px; top: 104px }
h1 { font: 78px/.98 Archivo; letter-spacing: -.03em } p { font-size: 29px; line-height: 1.3; margin-top: 26px }
.court { position: absolute; right: 6px; top: 6px; width: 580px }
</style><img class="court" src="${data(path.join(shots, 'court.png'), 'image/png')}">
<div class="words"><h1>padel<br><b>partner</b></h1><p>Find players.<br>Fill your court.</p></div>`;

(async () => {
  const browser = await chromium.launch();
  const draw = async (html, [w, h], scale, file, type) => {
    const page = await browser.newPage({ viewport: { width: w / scale, height: h / scale }, deviceScaleFactor: scale });
    await page.setContent(html);
    await page.evaluate(() => document.fonts.ready);
    await page.screenshot({ path: file, ...(type === 'jpeg' ? { type, quality: 92 } : {}) });
    await page.close();
  };
  for (const [name, size] of Object.entries(sizes)) {
    const dir = path.join(out, name);
    fs.rmSync(dir, { recursive: true, force: true });
    fs.mkdirSync(dir, { recursive: true });
    const phone = name === 'google-play' ? 340 : 366;
    await Promise.all(panels.map(([shot, text], i) =>
      draw(panel(shot, text, phone, size[0] / 2 / 440), size, 2, path.join(dir, `${i + 1}-${shot}.jpg`), 'jpeg')));
  }
  await draw(graphic, [1024, 500], 1, path.join(root, 'store/listing/feature-graphic.png'), 'png');
  await browser.close();
})();
