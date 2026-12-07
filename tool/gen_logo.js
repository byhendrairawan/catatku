// Membuat semua ikon aplikasi dari assets/brand/logo.svg (Playwright + Chromium).
// Jalankan dari akar repo: node tool/gen_logo.js
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

const root = process.cwd();
const src = fs.readFileSync(path.join(root, 'assets/brand/logo.svg'), 'utf8');
const defs = src.match(/<defs>[\s\S]*?<\/defs>/)[0];
const bg = src.match(/<g id="background">([\s\S]*?)<\/g>/)[1];
const fg = src.match(/<g id="foreground"[\s\S]*?<\/g>\s*<\/svg>/)[0].replace(/<\/svg>$/, '');

const svg = (body) =>
  `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="SIZE" height="SIZE">${defs}${body}</svg>`;
const bgSquare = bg.replace('rx="232"', 'rx="0"');
const scaled = (k) => `<g transform="translate(${512 - 512 * k} ${512 - 512 * k}) scale(${k})">${fg}</g>`;

const variants = {
  full: svg(bg + fg),
  // iOS memotong sudut sendiri: latar penuh tanpa transparansi.
  square: svg(bgSquare + fg),
  // macOS: bentuk membulat dengan sedikit ruang di tepi.
  mac: svg(`<g transform="translate(100 100) scale(.8046875)">${bg + fg}</g>`),
  maskable: svg(bgSquare + scaled(.8)),
  fgOnly: svg(scaled(.6)),
  bgOnly: svg(bgSquare),
};

const jobs = [];
const add = (v, size, out) => jobs.push({ v, size, out });
const res = 'android/app/src/main/res';
for (const [d, s] of Object.entries({ mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 })) {
  add('full', s, `${res}/mipmap-${d}/ic_launcher.png`);
  add('fgOnly', s * 2.25, `${res}/mipmap-${d}/ic_launcher_foreground.png`);
  add('bgOnly', s * 2.25, `${res}/mipmap-${d}/ic_launcher_background.png`);
}
add('full', 512, 'web/icons/Icon-512.png');
add('full', 192, 'web/icons/Icon-192.png');
add('maskable', 512, 'web/icons/Icon-maskable-512.png');
add('maskable', 192, 'web/icons/Icon-maskable-192.png');
add('full', 64, 'web/favicon.png');
for (const s of [16, 32, 64, 128, 256, 512, 1024]) add('mac', s, `macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_${s}.png`);
const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
for (const f of fs.readdirSync(path.join(root, ios)).filter((f) => f.endsWith('.png'))) {
  const m = f.match(/(\d+(?:\.\d+)?)x\1@(\d)x/);
  if (m) add('square', Math.round(+m[1] * +m[2]), `${ios}/${f}`);
}
add('full', 1024, 'assets/brand/logo-1024.png');
for (const s of [16, 24, 32, 48, 64, 128, 256]) add('full', s, `/tmp/catatku-ico-${s}.png`);

(async () => {
  const b = await chromium.launch();
  const p = await b.newPage();
  for (const j of jobs) {
    const size = Math.round(j.size);
    await p.setViewportSize({ width: size, height: size });
    await p.setContent(`<html><body style="margin:0">${variants[j.v].replace(/SIZE/g, size)}</body></html>`);
    const out = j.out.startsWith('/') ? j.out : path.join(root, j.out);
    fs.mkdirSync(path.dirname(out), { recursive: true });
    await p.screenshot({ path: out, omitBackground: j.v !== 'square', clip: { x: 0, y: 0, width: size, height: size } });
  }
  await b.close();
  // Ikon Windows (.ico) berisi beberapa ukuran.
  execFileSync('convert', [16, 24, 32, 48, 64, 128, 256].map((s) => `/tmp/catatku-ico-${s}.png`).concat(['windows/runner/resources/app_icon.ico']));
  console.log(`${jobs.length} ikon dibuat`);
})();
