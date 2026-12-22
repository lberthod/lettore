// Icône de l'app (Android adaptative + anciennes tailles, iOS) à partir de SVG.
// Usage : node icona.cjs <dossier de playwright>   (rendu par Chrome sans fenêtre)
const { chromium } = require(process.argv[2] || 'playwright')
const fs = require('fs'), path = require('path')
const APP = path.resolve(__dirname, '../..')
// Repère 108×108 : zone sûre des icônes adaptatives = cercle de 66 au centre.
const DEFS = `<defs>
 <linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#E98A5B"/><stop offset=".55" stop-color="#F6C27F"/><stop offset="1" stop-color="#FBE3B8"/></linearGradient>
 <linearGradient id="l" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#FFFDF8"/><stop offset="1" stop-color="#EBDCC3"/></linearGradient>
 <linearGradient id="r" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#EFE2CC"/><stop offset="1" stop-color="#FFFDF8"/></linearGradient></defs>`
const BG = `<rect width="108" height="108" fill="url(#sky)"/><circle cx="54" cy="40" r="21" fill="#FFE9A9"/>
 <path d="M0 70 Q26 50 54 63 T108 56 V108 H0Z" fill="#8A9A55"/><path d="M0 82 Q34 64 66 76 T108 74 V108 H0Z" fill="#5C6B3C"/>
 <g fill="#3E4B2A"><ellipse cx="20" cy="58" rx="3.4" ry="12"/><ellipse cx="28" cy="61" rx="2.7" ry="9"/><ellipse cx="88" cy="56" rx="3.2" ry="11"/></g>`
const BOOK = `<g stroke-linejoin="round"><path d="M54 47 C46 40.5 35 39.5 26 42.5 V75 C35 72 46 73 54 79 C62 73 73 72 82 75 V42.5 C73 39.5 62 40.5 54 47Z" fill="#A9432B"/>
 <path d="M54 48.5 C47 43 37.5 42 29 44.3 V71.3 C37.5 69.3 47 70.3 54 75.5Z" fill="url(#l)"/><path d="M54 48.5 C61 43 70.5 42 79 44.3 V71.3 C70.5 69.3 61 70.3 54 75.5Z" fill="url(#r)"/></g>
 <g stroke="#C4553A" stroke-width="2.1" stroke-linecap="round" fill="none"><path d="M34 50.5 q7 -1 14 2"/><path d="M34 56.5 q7 -1 14 2"/><path d="M34 62.5 q5 -.700 9 .600"/><path d="M60 52.5 q7 -3 14 -2"/><path d="M60 58.5 q7 -3 14 -2"/><path d="M60 64.5 q5 -2 9 -1.9"/></g>`
const MONO = `<path fill="#000" d="M52.5 49 C46 43 36 41.5 27 44 V73.5 C36 71.3 46 72.5 52.5 78Z M55.5 49 C62 43 72 41.5 81 44 V73.5 C72 71.3 62 72.5 55.5 78Z"/>`
const svg = (body, vb = '0 0 108 108', clip = '') => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${vb}" width="100%" height="100%">${DEFS}${clip}${body}</svg>`
;(async () => {
  const b = await chromium.launch({ channel: 'chrome' }); const p = await b.newPage()
  const shot = async (s, px, out, alpha = true) => {
    await p.setViewportSize({ width: px, height: px })
    await p.setContent(`<style>*{margin:0}svg{display:block;width:${px}px;height:${px}px}</style>${s}`)
    fs.mkdirSync(path.dirname(out), { recursive: true }); await p.screenshot({ path: out, omitBackground: alpha })
  }
  const res = `${APP}/android/app/src/main/res`
  const VB = '18 18 72 72' // partie visible d'une icône adaptative
  const round = svg(`<g clip-path="url(#c)">${BG}${BOOK}</g>`, VB, '<clipPath id="c"><rect x="19" y="19" width="70" height="70" rx="16"/></clipPath>')
  for (const [d, k] of Object.entries({ mdpi: 1, hdpi: 1.5, xhdpi: 2, xxhdpi: 3, xxxhdpi: 4 })) {
    await shot(round, 48 * k, `${res}/mipmap-${d}/ic_launcher.png`)
    await shot(svg(BG), 108 * k, `${res}/mipmap-${d}/ic_launcher_background.png`)
    await shot(svg(BOOK), 108 * k, `${res}/mipmap-${d}/ic_launcher_foreground.png`)
    await shot(svg(MONO), 108 * k, `${res}/mipmap-${d}/ic_launcher_monochrome.png`)
  }
  fs.mkdirSync(`${res}/mipmap-anydpi-v26`, { recursive: true })
  fs.writeFileSync(`${res}/mipmap-anydpi-v26/ic_launcher.xml`, `<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>
</adaptive-icon>
`)
  // iOS : carré plein, sans transparence
  const ios = `${APP}/ios/Runner/Assets.xcassets/AppIcon.appiconset`
  for (const i of JSON.parse(fs.readFileSync(`${ios}/Contents.json`)).images)
    if (i.filename) await shot(svg(BG + BOOK, VB), Math.round(parseFloat(i.size) * parseInt(i.scale)), `${ios}/${i.filename}`, false)
  await b.close()
})()
