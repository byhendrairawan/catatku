// Ikon aplikasi pilihan di Android, dari assets/brand/logo.svg (Playwright).
// Jalankan dari akar repo: node tool/gen_app_icons.js
// Ikon bawaan dibuat tool/gen_logo.js. Nama tiap ikon harus sama dengan
// AppIcon.kt, AndroidManifest.xml, dan lib/platform/device.dart.
const { chromium } = require('playwright');
const fs = require('fs');
const path = require('path');

const src = fs.readFileSync('assets/brand/logo.svg', 'utf8');
const defs = src.match(/<defs>([\s\S]*?)<\/defs>/)[1];
const book = src.match(/<g id="foreground"[\s\S]*?<\/g>\s*<\/svg>/)[0].replace(/<\/svg>$/, '');
const grad = (a, b, c) => `<linearGradient id="bg" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="${a}"/><stop offset=".55" stop-color="${b}"/><stop offset="1" stop-color="${c}"/></linearGradient>`;
const rest = defs.replace(/<linearGradient id="bg"[\s\S]*?<\/linearGradient>/, '');
const star = (x, y, r, o = 1) => `<circle cx="${x}" cy="${y}" r="${r}" fill="#FFE9C0" opacity="${o}"/>`;

// Cipi, sama bentuknya dengan lib/ui/widgets/mascot.dart (kanvas 100 x 100).
const cipi = `<g transform="translate(112 92) scale(8)">
  <path d="M78 66Q94 60 96 50Q90 64 80 74Z" fill="#0F6B57"/>
  <ellipse cx="50" cy="57" rx="33" ry="31" fill="url(#badan)"/>
  <path d="M44 29Q44 16 54 14Q49 20 52 28Q56 19 63 19Q57 24 57 30Z" fill="#2BB58C"/>
  <ellipse cx="50" cy="67" rx="20" ry="17" fill="#FFF4D9"/>
  <ellipse cx="38" cy="36" rx="8" ry="4.5" fill="#fff" opacity=".22"/>
  <ellipse cx="19" cy="67" rx="7.5" ry="13" transform="rotate(18 19 62)" fill="#0C5A49"/>
  <ellipse cx="81" cy="67" rx="7.5" ry="13" transform="rotate(-18 81 62)" fill="#0C5A49"/>
  <g fill="#13241F"><circle cx="40" cy="47" r="4.6"/><circle cx="60" cy="47" r="4.6"/></g>
  <g fill="#fff"><circle cx="41.5" cy="45.3" r="1.6"/><circle cx="61.5" cy="45.3" r="1.6"/></g>
  <g fill="#FF8FA3" opacity=".6"><ellipse cx="32" cy="55" rx="4" ry="2.5"/><ellipse cx="68" cy="55" rx="4" ry="2.5"/></g>
  <path d="M45 53Q50 50 55 53Q51 60 50 60Q49 60 45 53Z" fill="#F5B83D"/></g>`;

const icons = {
  malam: {
    defs: grad('#0A0F1A', '#1A2540', '#33466E') + rest,
    bg: `<circle cx="820" cy="210" r="300" fill="#F2C67C" opacity=".12"/>${star(210, 190, 9)}${star(330, 120, 6, .7)}${star(140, 420, 6, .6)}${star(880, 760, 8, .8)}${star(760, 900, 6, .6)}${star(230, 850, 7, .7)}`,
    fg: book.replace(/#0F6B57/g, '#22335A'),
  },
  kertas: {
    defs: grad('#F3A07E', '#F8C39C', '#FBE9D4') + rest,
    bg: '<circle cx="790" cy="250" r="190" fill="#FFDF8A"/><path d="M0 800Q180 640 380 770T760 740T1024 700V1024H0Z" fill="#8FC0B4"/><path d="M0 900Q260 780 520 890T1024 840V1024H0Z" fill="#2B7479"/>',
    fg: book.replace(/#0F6B57/g, '#1D5560'),
  },
  cipi: {
    defs: grad('#FFE7A8', '#FFD36B', '#F6B53C') + rest + '<linearGradient id="badan" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#2BB58C"/><stop offset="1" stop-color="#0F6B57"/></linearGradient>',
    bg: '<circle cx="180" cy="160" r="260" fill="#fff" opacity=".22"/>',
    fg: cipi,
  },
};

const svg = (d, body) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="100%" height="100%"><defs>${d}</defs>${body}</svg>`;
const res = 'android/app/src/main/res';
const jobs = [];
for (const [name, i] of Object.entries(icons)) {
  const back = (r) => `<rect width="1024" height="1024" rx="${r}" fill="url(#bg)"/>${i.bg}`;
  const full = svg(i.defs, `<clipPath id="k"><rect width="1024" height="1024" rx="232"/></clipPath><g clip-path="url(#k)">${back(0)}${i.fg}</g>`);
  const fg = svg(i.defs, `<g transform="translate(204.8 204.8) scale(.6)">${i.fg}</g>`);
  const bg = svg(i.defs, back(0));
  for (const [d, s] of Object.entries({ mdpi: 48, hdpi: 72, xhdpi: 96, xxhdpi: 144, xxxhdpi: 192 })) {
    jobs.push([full, s, `${res}/mipmap-${d}/ic_${name}.png`]);
    jobs.push([fg, s * 2.25, `${res}/mipmap-${d}/ic_${name}_foreground.png`]);
    jobs.push([bg, s * 2.25, `${res}/mipmap-${d}/ic_${name}_background.png`]);
  }
  jobs.push([full, 192, `assets/brand/ikon-${name}.png`]);
  fs.writeFileSync(`${res}/mipmap-anydpi-v26/ic_${name}.xml`, `<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_${name}_background"/>
    <foreground android:drawable="@mipmap/ic_${name}_foreground"/>
</adaptive-icon>
`);
}
const plain = src.replace('width="1024" height="1024">', 'width="100%" height="100%">');
jobs.push([plain, 192, 'assets/brand/ikon-zamrud.png']);

(async () => {
  const b = await chromium.launch();
  const p = await b.newPage();
  for (const [body, size, out] of jobs) {
    await p.setViewportSize({ width: size, height: size });
    await p.setContent(`<body style="margin:0;display:flex">${body}`);
    fs.mkdirSync(path.dirname(out), { recursive: true });
    await p.screenshot({ path: out, omitBackground: true });
  }
  await b.close();
  console.log(jobs.length, 'berkas');
})();
