"""Illustrations de l'app, générées en local avec FLUX.2 Klein 4B (licence Apache 2.0).

Usage : ~/ai-video/mflux-venv/bin/python genera.py SORTIE_PNG [groupe/id ...]
Puis   : python3 converti.py SORTIE_PNG   (PNG -> WebP dans assets/art/)
Incrémental : une image déjà présente n'est pas refaite. Un texte « seed »
différent se passe avec groupe/id:SEED.
"""
import os, sys, time, zlib
from pathlib import Path

STYLE = (
    "Flat gouache storybook illustration. {} Bold simple shapes, visible paper grain, soft light, "
    "limited warm palette of terracotta, olive green, ochre, cream and deep brown, mid-century Italian "
    "illustration, full bleed edge to edge composition without any border or frame, no text, no letters."
)
SIZES = {"libri": (512, 768), "canzoni": (512, 512), "temi": (512, 512), "scene": (1024, 640)}
P = {
 "libri": {
  "pinocchio": "A smiling wooden puppet with a long pointed wooden nose, jointed wooden arms, a tall paper cone hat and a red jacket, walking on a Tuscan hill road with cypress trees under a big golden sun.",
  "cappuccetto-rosso": "A little girl in a red hooded cape carrying a wicker basket on a path through a dark forest, a wolf silhouette watching between the tree trunks.",
  "gatto-con-gli-stivali": "A proud ginger cat standing upright in tall leather boots, feathered hat and cape, a castle on a hill behind him.",
  "cenerentola": "Close view of a single glass slipper on wide marble stairs of an Italian Renaissance palazzo at night, arched lit windows, a round pumpkin on the steps, a full moon.",
  "bella-bestia": "A single red rose under a glass dome on a table, a large horned beast silhouette and a young woman in a long dress facing each other by a tall window.",
  "cicala-formica": "A green cicada playing a small violin on a leaf while an ant carries a grain of wheat below, summer wheat field.",
  "colomba-formica": "A white dove on a branch dropping a leaf towards a tiny ant in a stream, reeds and calm water.",
  "leone-topo": "A big sleeping lion with a round mane and a tiny mouse standing on its paw, savanna grass, big sun.",
  "rosso-malpelo": "A red-haired boy with a lantern and a pickaxe at the entrance of a Sicilian sand mine, a grey donkey beside him, volcano Etna in the distance.",
  "il-principe": "A Renaissance prince in profile with a red cap and dark cloak, the skyline of Florence with its cathedral dome behind him.",
  "pollicino": "A tiny boy dropping white pebbles along a moonlit forest path, tall trees, large moon.",
  "pelle-asino": "A young woman wrapped in a long grey hooded cloak with donkey ears over a golden dress, walking in a moonlit olive grove, hills behind.",
  "inferno": "Two robed figures, one in red and one in white, standing at the edge of a vast spiral abyss glowing orange, dark rocks.",
  "figlia-del-re": "A young princess with a small golden crown standing on a castle balcony, looking over hills and a winding river at sunrise.",
  "novelle-della-nonna": "An old grandmother in a shawl telling stories by a stone fireplace to children sitting on the floor, warm firelight.",
  "mattia-pascal": "A bearded man in a 1900s suit and round hat seen from behind on a train platform with a suitcase, steam locomotive.",
 },
 "canzoni": {
  "ciao-come-stai": "Two friends waving hello to each other across a sunny Italian piazza.",
  "uno-due-tre": "Three colourful hot air balloons rising in a row over Tuscan hills.",
  "i-colori": "An artist palette with bright paint blobs and a paintbrush, a rainbow arching over a meadow.",
  "sette-giorni": "Seven round paper lanterns hanging in a row between two old houses.",
  "la-mia-famiglia": "A family of four with grandparents having lunch at a long table under a pergola.",
  "al-bar": "An espresso cup, a croissant on a plate and a moka pot on an Italian bar counter.",
  "mi-piace-la-pasta": "A big steaming plate of spaghetti with tomato sauce and basil, a fork twirling pasta.",
  "che-tempo-fa": "A sky split between smiling sun and rain clouds, a red umbrella on a hill.",
  "il-mio-corpo": "A happy child dancing and stretching arms and legs in a meadow.",
  "casa-mia": "Close view of a cosy Tuscan stone farmhouse filling the picture, green shutters and flower pots, laundry on a line, cypress hills and sky behind.",
  "quattro-stagioni": "One single tree divided into four parts showing spring blossom, summer green, autumn orange and winter snow.",
  "il-giardino-della-nonna": "A garden with a dog, a cat on a wall, a cow and a rooster, flowers everywhere.",
  "io-sono": "A smiling young woman looking at her reflection in a round mirror.",
  "ho-fame": "A hungry boy at a table looking at a huge pizza, holding a knife and fork.",
  "dove-la-stazione": "Inside an old Italian train station platform, a traveller seen from behind holding a map, a big round clock above, a green train waiting.",
  "cosa-mi-metto": "An open wardrobe with a striped scarf, a hat, a dress, a coat and boots.",
  "che-ore-sono": "A large round clock tower at noon with pigeons flying around it.",
  "in-viaggio": "A small vintage red car with luggage on the roof driving along the Amalfi coast.",
  "ti-voglio-bene": "A mother hugging her child on a hill at sunset, two birds in the sky.",
  "buonanotte": "A sleeping cat on a window sill, big crescent moon and stars over a quiet village.",
 },
 "temi": {
  "vita_quotidiana": "An Italian street in the morning with a balcony, a bicycle and a coffee table.",
  "viaggi": "A vintage suitcase and a train crossing a viaduct between hills.",
  "natura_animali": "A fox and an owl in a forest clearing with ferns.",
  "cucina": "Tomatoes, basil, olive oil bottle, garlic and fresh pasta on a wooden table.",
  "storia_antica": "The Roman Colosseum with umbrella pines at sunset.",
  "arte_lingua": "An open book with a quill, a theatre mask and a paint brush.",
  "feste": "A village feast at night with string lights, a brass band and fireworks.",
  "storia_moderna": "A 1950s Italian street with a small scooter and a small vintage car.",
  "sport": "A cyclist climbing a mountain road, a sun behind him.",
  "scuola_lavoro": "A wooden desk with a globe, notebooks, an apple and a lamp.",
  "societa": "People of all ages talking together on an Italian piazza with a fountain.",
  "montagna": "The Dolomites peaks above an alpine hut and a meadow with a cow.",
  "regioni": "A coastal Italian village with colourful houses stacked above the sea.",
  "scienza_tecnologia": "A brass telescope pointing to planets and stars from a rooftop.",
  "registro": "Two people in elegant clothes shaking hands in a hotel lobby.",
 },
 "scene": {
  "mattino": "Wide Tuscan landscape at sunrise, rolling hills, cypress road, small farmhouse, low golden sun, soft morning mist, large empty sky.",
  "pomeriggio": "Wide Tuscan landscape in the afternoon, vineyards and sunflower fields, a hill village with a bell tower, large clear sky with small clouds.",
  "sera": "Tuscan hills at night under a deep blue sky with small stars, one single thin crescent moon, a farmhouse with lit windows, cypress trees.",
  "benvenuti": "A young woman sitting under an olive tree reading an open book, a cat beside her, Tuscan hills and cypress trees, warm sunset.",
  "musica": "One smiling woman singing on a small Italian piazza at dusk with one man sitting on a chair playing an acoustic guitar, string lights above, colourful houses.",
 },
}

if __name__ == "__main__":
    import mlx.core as mx
    mx.set_cache_limit(512 * 1024**2)  # sinon le cache MLX monte à ~18 Go
    from mflux.models.common.config.model_config import ModelConfig
    from mflux.models.flux2.variants import Flux2Klein

    out = Path(sys.argv[1]); want = {}
    for a in sys.argv[2:]:
        k, _, s = a.partition(":"); want[k] = int(s) if s else None
    todo = []
    for g, items in P.items():
        for i, p in items.items():
            k = f"{g}/{i}"
            if want and k not in want: continue
            f = out / f"{k}.png"
            if f.exists() and want.get(k) is None: continue
            todo.append((g, k, p, f, want.get(k) or zlib.crc32(k.encode()) % 10000))
    if not todo: sys.exit("rien à faire")
    m = Flux2Klein(model_config=ModelConfig.flux2_klein_4b(), model_path=os.path.expanduser("~/ai-video/models/flux2-klein-4b-q4"))
    for n, (g, k, p, f, seed) in enumerate(todo, 1):
        t = time.time(); w, h = SIZES[g]; f.parent.mkdir(parents=True, exist_ok=True)
        img = m.generate_image(seed=seed, prompt=STYLE.format(p), num_inference_steps=4, width=w, height=h, guidance=1.0)
        f.unlink(missing_ok=True); img.save(path=str(f))
        del img; mx.clear_cache()
        print(f"[{n}/{len(todo)}] {k} seed {seed} {time.time()-t:.0f}s", flush=True)
    print("FIN", flush=True)
