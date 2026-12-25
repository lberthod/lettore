"""Bannière Google Play (1024×500) dessinée en SVG, dans le style de l'icône.
Usage : python3 tool/icona/banniera.py   (rendu par Chrome sans fenêtre)"""
import re, subprocess, tempfile
from pathlib import Path

QUI = Path(__file__).resolve().parent
OUT = QUI.parents[1] / "store/banniere-1024x500.png"
CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
js = (QUI / "icona.cjs").read_text()
pezzo = lambda n: re.search(rf"const {n} = `(.*?)`", js, re.S).group(1)  # mêmes dessins que l'icône


def cipresso(x, y, h):
    w = h * .17
    return (f'<rect x="{x-1.5}" y="{y-6}" width="3" height="10" fill="#6B4A2E"/>'
            f'<path d="M{x} {y-h} C{x+w} {y-h*.6} {x+w*1.2} {y-h*.15} {x} {y} C{x-w*1.2} {y-h*.15} {x-w} {y-h*.6} {x} {y-h}Z" fill="#3E4B2A"/>'
            f'<path d="M{x} {y-h} C{x+w} {y-h*.6} {x+w*1.2} {y-h*.15} {x} {y} C{x+w*.5} {y-h*.3} {x+w*.3} {y-h*.7} {x} {y-h}Z" fill="#323D22"/>')


def casa(x, y, w, h, muro, porta=False):
    r = h * .42
    s = f'<rect x="{x}" y="{y-h}" width="{w}" height="{h}" fill="{muro}"/><rect x="{x+w*.68}" y="{y-h}" width="{w*.32}" height="{h}" fill="#A9432B" opacity=".13"/>'
    s += f'<path d="M{x-4} {y-h} L{x+w*.5} {y-h-r} L{x+w+4} {y-h}Z" fill="#B84E32"/>'
    for i in range(max(1, int(w // 20))):
        s += f'<rect x="{x+8+i*19}" y="{y-h*.74}" width="6" height="9" rx="3" fill="#7A4A33"/>'
    return s + (f'<path d="M{x+w*.4} {y} v-13 a5 5 0 0 1 10 0 v13Z" fill="#7A4A33"/>' if porta else "")


def girasole(x, y, r):
    s = f'<path d="M{x} {y} Q{x+r*.25} {y+r*2} {x} {y+r*5}" stroke="#3E4B2A" stroke-width="{r*.2}" fill="none"/>'
    s += f'<ellipse cx="{x+r*.8}" cy="{y+r*2.1}" rx="{r*.75}" ry="{r*.34}" fill="#4B5A30" transform="rotate(-28 {x+r*.8} {y+r*2.1})"/>'
    s += f'<ellipse cx="{x-r*.75}" cy="{y+r*2.6}" rx="{r*.75}" ry="{r*.34}" fill="#4B5A30" transform="rotate(28 {x-r*.75} {y+r*2.6})"/>'
    for k, c in ((0, "#E5A02F"), (15, "#F6C445")):
        for i in range(12):
            s += f'<ellipse cx="{x}" cy="{y-r*.72}" rx="{r*.19}" ry="{r*.42}" fill="{c}" transform="rotate({i*30+k} {x} {y})"/>'
    return s + f'<circle cx="{x}" cy="{y}" r="{r*.46}" fill="#6B3F22"/><circle cx="{x}" cy="{y}" r="{r*.27}" fill="#4A2A17"/>'


vigne = "".join(f'<path d="M{620+i*46} {330+abs(i-4)*1.5} Q{560+i*52} 370 {470+i*62} 430" stroke="#6F8044" stroke-width="7" stroke-linecap="round" stroke-dasharray="1 11" fill="none"/>' for i in range(10))
borgo = (casa(596, 262, 44, 34, "#F3DDB6") + casa(690, 262, 52, 36, "#EFCFA0") + casa(632, 264, 64, 48, "#F8E7C8", True)
         + '<rect x="668" y="150" width="24" height="104" fill="#F3DDB6"/><rect x="684" y="150" width="8" height="104" fill="#A9432B" opacity=".15"/>'
         '<path d="M664 150 L680 122 L696 150Z" fill="#B84E32"/><path d="M675 178 v-10 a5 5 0 0 1 10 0 v10Z" fill="#7A4A33"/>')
fiori = "".join(girasole(x, y, r) for x, y, r in
                [(30, 446, 17), (96, 462, 20), (170, 452, 16), (240, 468, 20), (318, 458, 17), (392, 470, 20), (468, 456, 17),
                 (540, 468, 21), (616, 456, 18), (690, 470, 21), (768, 458, 18), (842, 470, 21), (916, 454, 19), (988, 466, 22)])
nuvola = lambda x, y, k: f'<g transform="translate({x} {y}) scale({k})" fill="#FFF6E3" opacity=".85"><circle cx="30" cy="20" r="18"/><circle cx="58" cy="12" r="24"/><circle cx="88" cy="20" r="17"/><rect x="8" y="20" width="102" height="18" rx="9"/></g>'

svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 500" width="1024" height="500">{pezzo("DEFS")}
<defs><linearGradient id="cielo" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#F0A673"/><stop offset=".4" stop-color="#F9D09A"/><stop offset=".75" stop-color="#FDEBCB"/></linearGradient>
<linearGradient id="luce" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#FFF6E6" stop-opacity=".88"/><stop offset=".42" stop-color="#FFF6E6" stop-opacity=".78"/><stop offset=".62" stop-color="#FFF6E6" stop-opacity="0"/></linearGradient>
<clipPath id="ic"><rect x="19" y="19" width="70" height="70" rx="16"/></clipPath></defs>
<rect width="1024" height="500" fill="url(#cielo)"/>
<circle cx="640" cy="150" r="88" fill="#FFE9A9"/>{nuvola(560, 60, .8)}{nuvola(900, 40, .9)}
<rect width="1024" height="500" fill="url(#luce)"/>
<path d="M0 318 Q150 280 330 292 T660 250 T1024 230 V500 H0Z" fill="#D9C48F"/>

<path d="M0 330 Q200 262 420 300 Q560 240 700 258 Q850 262 1024 290 V500 H0Z" fill="#A3AE68"/>
{borgo}{cipresso(574, 272, 74)}{cipresso(556, 278, 54)}{cipresso(752, 268, 60)}
<path d="M0 372 Q260 322 520 342 T1024 326 V500 H0Z" fill="#8A9A55"/>{vigne}
<path d="M0 432 Q240 398 520 422 T1024 408 V500 H0Z" fill="#5C6B3C"/>{fiori}
<g font-family="Georgia, serif"><text x="64" y="160" font-size="92" font-weight="bold" fill="#3A2418">Leggendo</text>
<g font-size="32" fill="#7C2D1C"><text x="66" y="216">L’italien en lisant,</text><text x="66" y="258">en écoutant, en chantant</text></g></g>
<rect x="762" y="108" width="248" height="248" rx="58" fill="#3A2418" opacity=".2"/><rect x="756" y="98" width="248" height="248" rx="58" fill="#FFFDF8"/>
<svg x="760" y="100" width="240" height="240" viewBox="18 18 72 72"><g clip-path="url(#ic)">{pezzo("BG")}{pezzo("BOOK")}</g></svg></svg>'''

with tempfile.TemporaryDirectory() as t:
    h = Path(t) / "b.html"; h.write_text(f'<meta charset="utf-8"><style>*{{margin:0}}svg{{display:block}}</style>{svg}')
    subprocess.run([CHROME, "--headless", "--disable-gpu", "--hide-scrollbars", f"--user-data-dir={t}/p",
                    "--window-size=1024,500", f"--screenshot={OUT}", h.as_uri()], check=True, capture_output=True, timeout=60)
print(OUT)
