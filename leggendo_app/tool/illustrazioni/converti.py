"""PNG générés -> WebP dans assets/art/ (Pillow). Usage : python converti.py SORTIE_PNG"""
import sys
from pathlib import Path
from PIL import Image

src = Path(sys.argv[1]); dst = Path(__file__).resolve().parents[2] / "assets/art"
# images sorties avec un liseré blanc : on rogne les bords
CADRE = {"storia_antica", "storia_moderna", "vita_quotidiana", "musica"}
n = 0
for f in sorted(src.glob("*/*.png")):
    o = dst / f.parent.name / f"{f.stem}.webp"; o.parent.mkdir(parents=True, exist_ok=True)
    im = Image.open(f).convert("RGB")
    if f.stem in CADRE:
        x, y = round(im.width * .055), round(im.height * .055)
        im = im.crop((x, y, im.width - x, im.height - y)).resize(im.size, Image.LANCZOS)
    im.save(o, quality=80, method=6); n += o.stat().st_size
print(f"{n/1e6:.1f} Mo -> {dst}")
