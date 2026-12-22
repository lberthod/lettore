#!/usr/bin/env python3
"""Génère les decks de vocabulaire du module Impara (hors ligne, sans dépendance).

Lit ../src/texts/*.json (paragraphes, lexique forme→traduction, phrases
traduites, niveau, thème), ../src/texts/category.json (thèmes) et, s'il est
présent, ../src/dictionary/ (lemmes, index forme→lemme, noms propres).

Écrit leggendo_app/assets/learn/decks.json :

    {
      "version": 1,
      "cards": { "<id>": {"it", "fr", "level", "textId", "ex", "exFr",
                          "form"?, "art"?, "pos"?} },
      "decks": [ {"id", "kind": "level"|"theme", "title", "subtitle",
                  "icon", "level"?, "theme"?, "cards": [ids]} ]
    }

Les cartes sont partagées entre decks (un même mot appris dans « Essenziali A1 »
compte aussi dans « Cucina ») : la progression est stockée par identifiant.

Usage : python3 tool/build_decks.py   (depuis leggendo_app/ ou n'importe où)
"""

from __future__ import annotations

import glob
import json
import math
import os
import re
import sys
from collections import Counter, defaultdict

from carte_manuali import CARTE, GLOSS, MOTS_EXCLUS, NON_A1, TESTI_ESCLUSI, primi_passi

HERE = os.path.dirname(os.path.abspath(__file__))
APP = os.path.dirname(HERE)
ROOT = os.path.dirname(APP)
TEXTS = os.path.join(ROOT, "src", "texts")
DICT = os.path.join(ROOT, "src", "dictionary")
OUT = os.path.join(APP, "assets", "learn", "decks.json")

LEVELS = ["A1", "A2", "B1", "B2", "C1", "C2"]
LEVEL_TARGET = 250  # cartes visées par niveau
LEVEL_MIN_DF = 2  # le mot doit apparaître dans au moins 2 textes du niveau
THEME_TARGET = 100
THEME_MIN_CARDS = 30

THEME_IT = {
    "vita_quotidiana": "Vita quotidiana",
    "cucina": "Cucina e sapori",
    "natura_animali": "Natura e animali",
    "viaggi": "Viaggi e scoperte",
    "montagna": "Montagna e Alpi",
    "regioni": "Regioni e geografia",
    "sport": "Sport e sfide",
    "feste": "Feste e tradizioni",
    "storia_antica": "Storia antica e Rinascimento",
    "storia_moderna": "Storia moderna",
    "societa": "Società e attualità",
    "arte_lingua": "Arte e lingua",
    "scienza_tecnologia": "Scienza e tecnologia",
    "scuola_lavoro": "Scuola, lavoro e città",
    "registro": "Tu e Lei",
}

# Mots-outils et formes trop grammaticales pour faire une carte utile.
STOP = set(
    """
    a ad al allo alla ai agli alle all da dal dallo dalla dai dagli dalle dall
    di d del dello della dei degli delle dell in nel nello nella nei negli nelle
    nell su sul sullo sulla sui sugli sulle sull con col coi per tra fra
    il lo la i gli le l un uno una un' e ed o od ma però se che chi cui non
    né sì no ci ce vi ne si mi ti me te lui lei noi voi loro esso essa essi
    io tu egli ella mio mia miei mie tuo tua tuoi tue suo sua suoi sue nostro
    nostra nostri nostre vostro vostra vostri vostre questo questa questi
    queste quello quella quelli quelle quel quei quegli codesto ciò
    più meno anche così come dove quando quanto quale quali ecco già poi
    pure solo proprio cioè dunque quindi allora mentre perché perciò oppure
    ah oh eh ehi uh beh mah boh mhm ok
    """.split()
)

DET_GENDER = {
    **{w: "m" for w in "il lo del dello al allo nel nello dal dallo sul sullo quel "
       "questo quello uno mio tuo suo nostro vostro".split()},
    **{w: "f" for w in "la della alla nella dalla sulla una questa quella mia tua "
       "sua nostra vostra".split()},
}

# Déterminants qui annoncent un nom : « il posto » n'illustre pas « porre ».
# (la, lo, le, gli, i sont exclus : ce sont aussi des pronoms, « lo vedo ».)
NOUN_DET = set(
    """il un uno una del dello della dei degli delle al allo alla ai agli alle
    nel nello nella nei negli nelle dal dallo dalla dai dagli dalle sul sullo
    sulla sui sugli sulle quel quella quei quelle questa queste questi mio mia
    tuo tua suo sua nostro nostra miei suoi sue mie l dell nell all sull dall
    quest quell gli i ogni qualche""".split()
)

# Mots qui précèdent d'ordinaire un nom : « un porto », pas « vi porto ».
BEFORE_NOUN = NOUN_DET | set(
    """la lo le di d a ad da in con per su senza tra fra e o due tre quattro
    cinque sei sette otto nove dieci venti cento mille molto molta molti molte
    tanto tanta tanti tante poco poca pochi poche altro altra altri altre loro
    questo quello quanti quante più grande grandi piccolo piccola piccoli
    piccole bel bella bello belle bei buon buona nuovo nuova nuovi nuove primo
    prima primi prime ultimo ultima vecchio vecchia che c""".split()
)

TOKEN_RE = re.compile(r"[^\W\d_]+", re.UNICODE)


def tokens(s: str) -> list[str]:
    """Mots d'une phrase ; les élisions (« l'acqua », « dell'arte ») gardent
    la partie lexicale : TOKEN_RE coupe naturellement sur l'apostrophe."""
    return TOKEN_RE.findall(s.replace("’", "'"))


def split_sentences(p: str) -> list[str]:
    m = re.findall(r"[^.!?]+[.!?]*\s*", p)
    return m or [p]


FR_PRON = re.compile(
    r"^(je|j'|tu|il|elle|on|nous|vous|ils|elles|qu'il|qu'elle|que|qu'|les|le|la|l')(\s|$)",
    re.IGNORECASE,
)
FR_INF = re.compile(r"^(se |s'|s’)?\S+(er|ir|re|oir)\b", re.IGNORECASE)


def clean_gloss(fr: str, limit: int = 48, verb: bool = False) -> str:
    fr = re.sub(r"\s*\([^)]*\)", "", fr).strip()
    fr = re.sub(r"\s+", " ", fr)
    parts = []
    for x in re.split(r"\s*[,;/]\s*", fr):
        x = x.strip()
        if x and x.lower() not in (q.lower() for q in parts):
            parts.append(x)
    if verb:
        # le dictionnaire mêle parfois des formes conjuguées (« tu savais,
        # savoir », « les prendre ») : on garde les infinitifs
        inf = [x for x in parts if not FR_PRON.match(x) and FR_INF.match(x)]
        if not inf:
            inf = [FR_PRON.sub("", x).strip() for x in parts]
            inf = [x for x in inf if FR_INF.match(x)]
        if inf:
            parts = inf
    if not parts:
        return fr
    out = parts[0]
    for p in parts[1:]:
        if len(out) + 2 + len(p) > limit:
            break
        out += ", " + p
    return out


def short_gloss(fr: str, senses: int = 3) -> str:
    """Une carte se retient mieux avec trois sens au plus."""
    return ", ".join(fr.split(", ")[:senses])


def clean_sentence(s: str) -> str:
    s = re.sub(r"\s+", " ", s).strip()
    return re.sub(r"^[—–\-«»\"“”\s]+", "", s).strip()


def coarse_pos(pos: str | None) -> tuple[str | None, str | None]:
    """(catégorie courte, genre) ou (None, None) pour exclure le lemme."""
    if not pos:
        return "x", None
    p = pos.lower()
    head = re.split(r"[\s/(;,]", p, maxsplit=1)[0]
    if "proprio" in p:
        return None, None
    if head == "verbo":
        return "v", None
    if head in ("sostantivo", "nome"):
        q = re.sub(r"\(?plurale[^)]*\)?", "", p)
        f = bool(re.search(r"femminil|\(f\b|\bf\.|\(f\)", q))
        m = bool(re.search(r"maschil|\(m\b|\bm\.|\(m\)", q))
        return "n", ("f" if f and not m else "m" if m and not f else None)
    if head == "aggettivo":
        if "pronome" in p or "possessiv" in p or "dimostrativ" in p:
            return None, None
        if "numerale" in p:
            return "num", None
        return "a", None
    if head == "avverbio":
        if "pronome" in p:
            return None, None
        return "avv", None
    if head in ("numerale", "numero"):
        return "num", None
    if head == "interiezione":
        return "int", None
    if head == "locuzione" and ("avverb" in p or "nominal" in p):
        return "x", None
    return None, None


def article(word: str, g: str | None) -> str | None:
    if g is None or " " in word:
        return None
    w = word.lower()
    if w[0] in "aeiouàèéìòù":
        return "l'"
    if g == "f":
        return "la"
    if re.match(r"(s[^aeiou]|z|gn|ps|pn|x|y|i[aeiou])", w):
        return "lo"
    return "il"


def load_dictionary():
    index, lemmas, proper, short = {}, {}, set(), {}
    if not os.path.isdir(DICT):
        return index, lemmas, proper, short
    for f in glob.glob(os.path.join(DICT, "word-index", "*.json")):
        with open(f, encoding="utf-8") as fh:
            for k, v in json.load(fh).items():
                index[k.lower()] = v
    for f in glob.glob(os.path.join(DICT, "lemmas", "*.json")):
        with open(f, encoding="utf-8") as fh:
            lemmas.update(json.load(fh))
    pn = os.path.join(DICT, "proper-nouns.json")
    if os.path.exists(pn):
        with open(pn, encoding="utf-8") as fh:
            proper = {x["surface"].lower() for x in json.load(fh)}
    en = os.path.join(DICT, "entries.json")
    if os.path.exists(en):
        # traductions courtes, plus propres que celles des fiches détaillées
        with open(en, encoding="utf-8") as fh:
            short = {x["lemma"]: x.get("fr") or "" for x in json.load(fh)}
    return index, lemmas, proper, short


def main() -> int:
    with open(os.path.join(TEXTS, "category.json"), encoding="utf-8") as fh:
        taxonomy = json.load(fh)
    themes = taxonomy.get("themes") or taxonomy.get("categories") or []

    texts = []
    for f in sorted(glob.glob(os.path.join(TEXTS, "*.json"))):
        name = os.path.basename(f)
        if name in ("index.json", "category.json"):
            continue
        with open(f, encoding="utf-8") as fh:
            d = json.load(fh)
        if d.get("level") not in LEVELS or not d.get("paragraphs"):
            continue
        d["id"] = d.get("id") or name[:-5]
        texts.append(d)

    w_index, w_lemmas, w_proper, w_short = load_dictionary()
    use_dict = bool(w_index)

    # --- Comptages sur les paragraphes -----------------------------------
    occ = defaultdict(Counter)  # level -> form -> occurrences
    df = defaultdict(Counter)  # level -> form -> nb de textes
    theme_occ = defaultdict(Counter)
    theme_df = defaultdict(Counter)
    all_df = Counter()
    lower_mid = Counter()  # forme vue en minuscule
    upper_mid = Counter()  # forme vue capitalisée hors début de phrase
    gloss = defaultdict(Counter)  # form -> traductions du lexique des textes
    first_level = {}
    det_g = defaultdict(Counter)  # form -> genre des déterminants qui la précèdent

    for t in texts:
        lv, th = t["level"], t.get("category")
        seen = set()
        for p in t["paragraphs"]:
            for s in split_sentences(p):
                toks = tokens(s)
                for i, raw in enumerate(toks):
                    w = raw.lower()
                    if i > 0:
                        g = DET_GENDER.get(toks[i - 1].lower())
                        if g:
                            det_g[w][g] += 1
                    if i > 0:
                        (upper_mid if raw[0].isupper() else lower_mid)[w] += 1
                    elif raw[0].islower():
                        lower_mid[w] += 1
                    occ[lv][w] += 1
                    if th:
                        theme_occ[th][w] += 1
                    seen.add(w)
        for w in seen:
            df[lv][w] += 1
            all_df[w] += 1
            if th:
                theme_df[th][w] += 1
            if w not in first_level or LEVELS.index(lv) < LEVELS.index(first_level[w]):
                first_level[w] = lv
        for k, v in (t.get("words") or {}).items():
            gloss[k.lower().replace("’", "'")][str(v)] += 1

    def is_proper(w: str) -> bool:
        if upper_mid[w] and upper_mid[w] >= lower_mid[w]:
            return True
        return w in w_proper and lower_mid[w] == 0

    # --- Forme -> unité d'apprentissage (lemme si connu) ------------------
    unit_info = {}  # unit -> dict(it, fr, pos, art) or None (exclu)

    def unit_of(w: str):
        if w in STOP or w_index.get(w, w) in MOTS_EXCLUS or len(w) < 2 or is_proper(w):
            return None
        lemma = w_index.get(w) if use_dict else None
        key = lemma.lower() if lemma else w
        if key in unit_info:
            return key if unit_info[key] else None
        info = None
        if lemma:
            entry = w_lemmas.get(lemma)
            if lemma[0].isupper() or lemma.lower() in STOP:
                info = None
            elif entry:
                pos, g = coarse_pos(entry.get("pos"))
                if pos and not (pos == "int" and len(lemma) < 4):
                    fr = clean_gloss(w_short.get(lemma) or entry.get("fr") or "",
                                     verb=pos == "v")
                    if not fr and gloss[w]:
                        fr = clean_gloss(gloss[w].most_common(1)[0][0])
                    if pos == "n" and g is None:
                        c = det_g[lemma.lower()]
                        tot = c["m"] + c["f"]
                        if tot >= 2 and max(c["m"], c["f"]) >= 0.8 * tot:
                            g = "m" if c["m"] > c["f"] else "f"
                    if fr:
                        info = {"it": lemma, "fr": fr, "pos": pos,
                                "art": article(lemma, g) if pos == "n" else None}
            elif gloss[w]:
                info = {"it": lemma, "fr": clean_gloss(gloss[w].most_common(1)[0][0]),
                        "pos": None, "art": None}
        elif gloss[w] and len(w) >= 3:
            info = {"it": w, "fr": clean_gloss(gloss[w].most_common(1)[0][0]),
                    "pos": None, "art": None}
        if info and (not info["fr"] or info["fr"].lower() == info["it"].lower()
                     and len(info["it"]) < 4):
            info = None
        unit_info[key] = info
        return key if info else None

    # Textes contenant chaque unité (au moins une de ses formes)
    unit_docs = defaultdict(set)
    for t in texts:
        for p in t["paragraphs"]:
            for raw in tokens(p):
                u = unit_of(raw.lower())
                if u:
                    unit_docs[u].add(t["id"])
    text_level = {t["id"]: t["level"] for t in texts}
    text_theme = {t["id"]: t.get("category") for t in texts}

    # --- Index des phrases traduites (pour les exemples) ------------------
    sent_by_form = defaultdict(list)  # form -> [(level, theme, textId, it, fr, n)]
    for t in texts:
        for it, fr in (t.get("sentences") or {}).items():
            it_c, fr_c = clean_sentence(it), clean_sentence(str(fr))
            toks = tokens(it_c)
            n = len(toks)
            if n < 3 or n > 22 or not fr_c:
                continue
            if t["id"] in TESTI_ESCLUSI:
                continue
            low = [x.lower() for x in toks]
            for w in set(low):
                i = low.index(w)
                after_det = i > 0 and low[i - 1] in NOUN_DET
                sent_by_form[w].append(
                    (t["level"], t.get("category"), t["id"], it_c, fr_c, n, after_det,
                     i > 0 and low[i - 1] in BEFORE_NOUN))

    forms_of = defaultdict(Counter)  # unit -> form -> total occurrences
    for lv in LEVELS:
        for w, c in occ[lv].items():
            u = unit_of(w)
            if u:
                forms_of[u][w] += c

    def pick_example(unit: str, levels: set[str], theme: str | None = None):
        best = None
        forms = forms_of[unit]
        pos = unit_info[unit].get("pos")
        for f, fc in forms.most_common(8):
            for lv, th, tid, it, fr, n, after_det, noun_ok in sent_by_form.get(f, []):
                if lv not in levels:
                    continue
                # un verbe précédé d'un déterminant est en fait un nom
                if pos == "v" and after_det and not f.endswith("re"):
                    continue
                score = abs(n - 9) + (0 if theme is None or th == theme else 4)
                score -= min(fc, 50) / 50  # forme fréquente préférée
                if pos == "n" and not noun_ok:
                    score += 6  # « un porto » plutôt que « vi porto »
                cand = (score, len(it), tid, it, fr, f, lv)
                if best is None or cand < best:
                    best = cand
        return best

    cards = {}

    def make_card(unit: str, level: str, levels: set[str], theme: str | None = None):
        if unit in cards:
            return unit
        ex = pick_example(unit, levels, theme) or pick_example(unit, set(LEVELS), theme)
        if not ex:
            return None
        _, _, tid, it, fr, form, _ = ex
        info = unit_info[unit]
        c = {"it": info["it"], "fr": GLOSS.get(unit) or short_gloss(info["fr"]), "level": level, "textId": tid,
             "ex": it, "exFr": fr}
        if form != info["it"].lower():
            c["form"] = form
        if info.get("art"):
            c["art"] = info["art"]
        if info.get("pos"):
            c["pos"] = info["pos"]
        c.update(CARTE.get(unit, {}))
        for k in [k for k, v in c.items() if v is None]:
            del c[k]
        cards[unit] = c
        return unit

    # --- Primi passi : écrit à la main, avant les paquets calculés ---------
    primi = primi_passi()
    cards.update(primi)
    decks = [{
        "id": "primi_passi",
        "kind": "level",
        "title": "Primi passi",
        "subtitle": f"Les {len(primi)} premiers mots : saluer, demander, compter",
        "icon": "👋",
        "cards": list(primi),
    }]

    # --- Essenziali par niveau -------------------------------------------
    assigned = set(primi)
    for i, lv in enumerate(LEVELS):
        u_occ, u_df = Counter(), Counter()
        for w, c in occ[lv].items():
            u = unit_of(w)
            if u:
                u_occ[u] += c
        # df au niveau du lemme : nb de textes du niveau contenant une forme
        for u in u_occ:
            u_df[u] = sum(1 for d in unit_docs[u] if text_level[d] == lv)
        ranked = sorted(
            (u for u in u_occ if u not in assigned and u_df[u] >= LEVEL_MIN_DF
             and not (lv == "A1" and u in NON_A1)),
            key=lambda u: (-(math.sqrt(u_occ[u]) * u_df[u]), u),
        )
        ids = []
        for u in ranked:
            if len(ids) >= LEVEL_TARGET:
                break
            cid = make_card(u, lv, {lv})
            if cid:
                ids.append(cid)
                assigned.add(u)
        decks.append({
            "id": f"essenziali_{lv}",
            "kind": "level",
            "level": lv,
            "title": f"Essenziali {lv}",
            "subtitle": f"Les {len(ids)} mots les plus fréquents des textes {lv}",
            "icon": "⭐",
            "cards": ids,
        })

    # --- Decks par thème --------------------------------------------------
    n_texts = len(texts)
    for th in themes:
        tid = th["id"]
        if not theme_occ[tid]:
            continue
        u_occ, u_df, u_all_df, u_level = Counter(), Counter(), Counter(), {}
        for w, c in theme_occ[tid].items():
            u = unit_of(w)
            if not u:
                continue
            u_occ[u] += c
            u_df[u] = sum(1 for d in unit_docs[u] if text_theme[d] == tid)
            u_all_df[u] = len(unit_docs[u])
            lv = first_level.get(w, "C2")
            if u not in u_level or LEVELS.index(lv) < LEVELS.index(u_level[u]):
                u_level[u] = lv
        # spécificité du mot pour le thème (tf-idf simplifié)
        ranked = sorted(
            # mots spécifiques : présents dans 2+ textes du thème mais pas partout
            (u for u in u_occ if u_df[u] >= 2 and u_all_df[u] < n_texts * 0.1),
            key=lambda u: (-(u_occ[u] * math.log(n_texts / (1 + u_all_df[u])) * u_df[u]), u),
        )
        theme_levels = {t["level"] for t in texts if t.get("category") == tid}
        ids = []
        for u in ranked:
            if len(ids) >= THEME_TARGET:
                break
            cid = make_card(u, cards[u]["level"] if u in cards else u_level[u],
                            theme_levels, tid)
            if cid:
                ids.append(cid)
        if len(ids) < THEME_MIN_CARDS:
            continue
        lv_order = {lv: i for i, lv in enumerate(LEVELS)}
        rank = {c: i for i, c in enumerate(ids)}
        ids.sort(key=lambda c: (lv_order[cards[c]["level"]], rank[c]))
        decks.append({
            "id": f"tema_{tid}",
            "kind": "theme",
            "theme": tid,
            "title": THEME_IT.get(tid, th.get("name", tid)),
            "subtitle": th.get("name", ""),
            "icon": th.get("icon", ""),
            "cards": ids,
        })

    out = {"version": 1, "cards": cards, "decks": decks}
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as fh:
        json.dump(out, fh, ensure_ascii=False, separators=(",", ":"))

    size = os.path.getsize(OUT)
    print(f"{len(texts)} textes, dictionnaire {'oui' if use_dict else 'non'}")
    for d in decks:
        print(f"  {d['id']:<28} {len(d['cards']):>4} cartes")
    print(f"{len(cards)} cartes uniques, {size / 1024:.0f} Ko -> {os.path.relpath(OUT, ROOT)}")
    if size > 3 * 1024 * 1024:
        print("ATTENTION : fichier > 3 Mo", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
