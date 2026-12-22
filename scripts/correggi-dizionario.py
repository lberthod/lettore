#!/usr/bin/env python3
"""Corrections relues à la main du dictionnaire (src/dictionary).

Relançable sans risque : une donnée déjà corrigée n'est pas modifiée.
Usage : python3 scripts/correggi-dizionario.py  (puis leggendo_app/tool/sync_content.sh)
"""
import glob, json, os, re

D = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "src", "dictionary")

# 1. Formes à rattacher au nom ou à l'adjectif plutôt qu'à un verbe homographe.
INDEX = {
    "posto": "posto", "posti": "posto", "posta": "posta", "punto": "punto", "porto": "porto",
    "racconto": "racconto", "racconti": "racconto", "gioco": "gioco", "giochi": "gioco",
    "grido": "grido", "cammino": "cammino", "raccolta": "raccolta", "raccolte": "raccolta",
    "proposta": "proposta", "proposte": "proposta", "abito": "abito", "abiti": "abito",
    "carica": "carica", "fermo": "fermo", "duro": "duro", "noto": "noto", "pratico": "pratico",
    "lastrico": "lastrico", "incasso": "incasso", "balzano": "balzano", "isolato": "isolato",
    "raso": "raso", "suocera": "suocera", "botte": "botte", "istantanea": "istantanea",
    "radicalmente": "radicalmente", "manina": "manina",
    "disegni": "disegno", "controlli": "controllo", "inviti": "invito", "corsi": "corso",
    "resti": "resto", "consigli": "consiglio", "servi": "servo", "calci": "calcio",
    "salti": "salto", "sorrisi": "sorriso", "entrate": "entrata", "arrivi": "arrivo",
    "temi": "tema", "regni": "regno", "premi": "premio", "ferite": "ferita", "cerchi": "cerchio",
}

# 2. Fiches manquantes : lemme -> (nature, traduction, définition, ex. it, ex. fr, synonymes, formes)
NEW = {
    "ricordo": ("sostantivo (m.)", "souvenir", "Ciò che resta nella memoria di una persona, di un luogo o di un fatto.",
                "Ho un bel ricordo di quella vacanza.", "J'ai un bon souvenir de ces vacances.", ["memoria"], ["ricordo", "ricordi"]),
    "attesa": ("sostantivo (f.)", "attente", "Il tempo che si passa aspettando qualcuno o qualcosa.",
               "L'attesa alla stazione è stata lunga.", "L'attente à la gare a été longue.", [], ["attesa", "attese"]),
    "critica": ("sostantivo (f.)", "critique", "Giudizio su un'opera o sul comportamento di qualcuno.",
                "Il film ha ricevuto una buona critica.", "Le film a reçu une bonne critique.", ["giudizio"], ["critica", "critiche"]),
    "scavo": ("sostantivo (m.)", "fouille, excavation", "Lavoro con cui si toglie la terra, per costruire o per cercare resti antichi.",
              "Gli scavi di Pompei sono famosi in tutto il mondo.", "Les fouilles de Pompéi sont célèbres dans le monde entier.", [], ["scavo", "scavi"]),
    "dipinto": ("sostantivo (m.)", "tableau, peinture", "Opera realizzata con i colori su tela, legno o muro.",
                "Il dipinto è appeso in salotto.", "Le tableau est accroché dans le salon.", ["quadro"], ["dipinto", "dipinti"]),
    "battuta": ("sostantivo (f.)", "plaisanterie, bon mot ; réplique", "Frase spiritosa, oppure frase detta da un attore.",
                "Marco fa sempre una battuta per farci ridere.", "Marco fait toujours une plaisanterie pour nous faire rire.", ["scherzo"], ["battuta", "battute"]),
    "governo": ("sostantivo (m.)", "gouvernement", "L'insieme delle persone che dirigono uno Stato.",
                "Il governo ha approvato una nuova legge.", "Le gouvernement a approuvé une nouvelle loi.", [], ["governo", "governi"]),
    "serva": ("sostantivo (f.)", "servante, domestique", "Donna che un tempo lavorava al servizio di una famiglia.",
              "La serva aprì la porta agli ospiti.", "La servante ouvrit la porte aux invités.", ["domestica"], ["serva", "serve"]),
    "tocco": ("sostantivo (m.)", "touche, toucher", "Contatto leggero, oppure piccolo dettaglio che migliora qualcosa.",
              "I fiori danno un tocco di colore alla stanza.", "Les fleurs donnent une touche de couleur à la pièce.", [], ["tocco"]),
    "comando": ("sostantivo (m.)", "ordre, commandement ; commande", "Ordine dato da chi ha autorità.",
                "Il cane ubbidisce al comando del padrone.", "Le chien obéit à l'ordre de son maître.", ["ordine"], ["comando"]),
    "contenuto": ("sostantivo (m.)", "contenu", "Ciò che si trova dentro qualcosa, oppure l'argomento di un testo.",
                  "Controlla il contenuto della valigia.", "Vérifie le contenu de la valise.", [], ["contenuto", "contenuti"]),
    "caduta": ("sostantivo (f.)", "chute", "Il fatto di cadere.",
               "Dopo la caduta si è rialzata subito.", "Après la chute, elle s'est relevée tout de suite.", [], ["caduta", "cadute"]),
    "casco": ("sostantivo (m.)", "casque", "Copricapo rigido che protegge la testa.",
              "In moto metti sempre il casco!", "À moto, mets toujours ton casque !", [], ["casco", "caschi"]),
    "rientro": ("sostantivo (m.)", "retour, rentrée", "Il fatto di tornare a casa o al lavoro.",
                "Il rientro dalle vacanze è sempre difficile.", "Le retour de vacances est toujours difficile.", ["ritorno"], ["rientro"]),
    "fischio": ("sostantivo (m.)", "sifflement, coup de sifflet", "Suono acuto fatto con le labbra o con un fischietto.",
                "Al fischio dell'arbitro la partita è finita.", "Au coup de sifflet de l'arbitre, le match est terminé.", [], ["fischio", "fischi"]),
    "tenda": ("sostantivo (f.)", "rideau ; tente", "Telo appeso davanti a una finestra, oppure riparo usato in campeggio.",
              "Apri le tende, c'è il sole!", "Ouvre les rideaux, il y a du soleil !", [], ["tenda", "tende"]),
    "sinistra": ("sostantivo (f.)", "gauche", "Il lato dalla parte del cuore, opposto alla destra.",
                 "Alla fine della strada giri a sinistra.", "Au bout de la rue, tournez à gauche.", [], ["sinistra"]),
    "prego": ("interiezione", "je vous en prie, je t'en prie, de rien", "Si dice per rispondere a «grazie» o per invitare qualcuno a fare qualcosa.",
              "— Grazie mille! — Prego!", "— Merci beaucoup ! — De rien !", [], ["prego"]),
}

# 3. Traductions : lemme -> (fiche détaillée ; index court : None = la même)
FR = {
    "agire": "agir", "aiutare": "aider", "arredare": "meubler, aménager", "caratterizzare": "caractériser",
    "combattere": "combattre, lutter", "compilare": "remplir (un formulaire), compiler", "confermare": "confirmer",
    "conoscere": "connaître", "consigliare": "conseiller", "contraddire": "contredire", "crescere": "grandir, croître, pousser",
    "crollare": "s'effondrer, s'écrouler", "curare": "soigner, prendre soin de", "definire": "définir",
    "diventare": "devenir", "eliminare": "éliminer", "emergere": "émerger", "finanziare": "financer",
    "fiorire": "fleurir", "fotografare": "photographier", "friggere": "frire", "funzionare": "fonctionner, marcher",
    "incoronare": "couronner", "indebolire": "affaiblir, rendre plus faible", "influenzare": "influencer, avoir un effet sur",
    "innovare": "innover", "mescolare": "mélanger, mêler", "mettere": "mettre, poser, placer",
    "occuparsi": "s'occuper (de)", "organizzare": "organiser", "ottenere": "obtenir", "persistere": "persister",
    "pesare": "peser", "prendere": "prendre, saisir ; attraper", "progettare": "concevoir, projeter, planifier",
    "raffigurare": "représenter, figurer", "regalare": "offrir (en cadeau), faire cadeau de", "restare": "rester, demeurer",
    "rifugiarsi": "se réfugier", "riorganizzare": "réorganiser", "riscoprire": "redécouvrir",
    "risolvere": "résoudre ; (risolversi) se décider", "riuscire": "réussir, parvenir à", "salire": "monter, grimper",
    "sapere": "savoir, connaître", "scandalizzare": "scandaliser, choquer", "sembrare": "sembler, paraître, avoir l'air",
    "sfruttare": "exploiter, tirer parti de, profiter de", "soggiornare": "séjourner", "stabilizzare": "stabiliser",
    "stupire": "étonner, stupéfier, surprendre", "subire": "subir, endurer", "sviluppare": "développer, mettre au point",
    "svolgere": "effectuer, exercer, dérouler", "tamponare": "tamponner, heurter", "tenere": "tenir, garder",
    "tornare": "revenir, retourner, rentrer", "valorizzare": "valoriser, mettre en valeur", "verificare": "vérifier, contrôler",
    "visitare": "visiter", "volere": "vouloir", "migliorare": "améliorer, s'améliorer",
    "mondo": "monde", "parco": "parc", "foro": "trou ; forum (place antique)",
    "piano": "étage ; plan, projet ; (adverbe) doucement, lentement ; (adjectif) plat ; piano",
    "vite": "vigne ; vis ; (pluriel de « vita ») vies",
    "grida": "cris (pluriel de « grido ») ; édit, proclamation publique (ancien)",
}

P = ["io", "tu", "lui/lei", "noi", "voi", "loro"]

# 4. Conjugaisons régulières en -are à recalculer (radicaux faux, « i » en trop).
REGULAR = """accalappiare accigliarsi accorciare additare allegare allegrare allenarsi ampliare
apprestare appropriarsi auscultare baluginare beffare beneficare biascicare bisbigliare collegare conciliare
contrariare cooperare coricarsi corredare disiderare disseminare foderare rimproverare roteare rovinare rovistare schioccare
sforacchiare spennacchiare strigliare svelare umiliare""".split()

IRREGULAR_ARE = set("""andare andarsene riandarsene fare rifare rifarsi disfare soddisfare sopraffare confarsi
farcela dare stare starci starsene astrarsi distrarsi""".split())


def soft(s, x):
    if x[0] in "ie" and s[-1] in "cg":
        return s + "h" + x
    if s.endswith("i") and x[0] == "i":
        return s[:-1] + x
    if x[0] == "e" and re.search(r"(c|g|sc)i$", s) and s != "associ":
        return s[:-1] + x
    return s + x


def regular_are(verb):
    b = re.sub(r"ar(e|si)$", "", verb)
    r = lambda ends: dict(zip(P, [soft(b, e) for e in ends]))
    return {
        "presente": r(["o", "i", "a", "iamo", "ate", "ano"]),
        "imperfetto": r(["avo", "avi", "ava", "avamo", "avate", "avano"]),
        "futuro": r(["erò", "erai", "erà", "eremo", "erete", "eranno"]),
        "condizionale": r(["erei", "eresti", "erebbe", "eremmo", "ereste", "erebbero"]),
        "congiuntivoPresente": r(["i", "i", "i", "iamo", "iate", "ino"]),
        "imperativo": dict(zip(P[1:], [soft(b, e) for e in ["a", "i", "iamo", "ate", "ino"]])),
    }


def reflexive(form, p):
    """Impératif pronominal : alzati, si alzi, alziamoci, alzatevi, si alzino."""
    return {"tu": form + "ti", "noi": form + "ci", "voi": form + "vi"}.get(p, "si " + form)


# « i » accentué (invìo) : la forme en « ii » est correcte
STRESSED_I = set("avviare avviarsi deviare disiare inviare ovviare riavviare rinviare spiare sviare traviare".split())

CLITIC = re.compile(r"^(?:che (?:io|tu|lui/lei|noi|voi|loro) )?((?:(?:mi|ti|si|ci|vi) )?)(.*)$")

AVERE = ["ho", "hai", "ha", "abbiamo", "avete", "hanno"]


def dump(path, data):
    """Réécrit le fichier dans son format d'origine (indenté ou compact)."""
    with open(path, encoding="utf-8") as fh:
        old = fh.read()
    compact = "\n" not in old.strip()
    text = json.dumps(data, ensure_ascii=False, **(
        {"separators": (",", ":")} if compact else {"indent": 2}))
    with open(path, "w", encoding="utf-8") as fh:
        fh.write(text + ("\n" if old.endswith("\n") else ""))


def shards(sub):
    out = {}
    for f in glob.glob(os.path.join(D, sub, "*.json")):
        with open(f, encoding="utf-8") as fh:
            out[os.path.basename(f)[:-5]] = json.load(fh)
    return out


def key(s):
    c = s[0].lower()
    return c if "a" <= c <= "z" else "_"


def main():
    idx, lem, conj = shards("word-index"), shards("lemmas"), shards("conjugations")
    entries = json.load(open(os.path.join(D, "entries.json"), encoding="utf-8"))
    by = {e["lemma"]: e for e in entries}
    n = {"index": 0, "fiches": 0, "traductions": 0, "conjugaisons": 0}

    for lemma, (pos, fr, df, it, exfr, syn, forms) in NEW.items():
        if lemma not in lem[key(lemma)]:
            lem[key(lemma)][lemma] = {
                "definition_it": df, "examples": [{"fr": exfr, "it": it}], "fr": fr,
                "isVerb": False, "lemma": lemma, "pos": pos, "synonyms": syn}
            at = next((i for i, e in enumerate(entries) if e["lemma"].lower() > lemma and i > 0
                       and entries[i - 1]["lemma"].lower() <= lemma), len(entries))
            entries.insert(at, {"lemma": lemma, "fr": fr, "isVerb": False})
            by[lemma] = entries[at]
            n["fiches"] += 1
        for f in forms:
            INDEX[f] = lemma
    # un infinitif pronominal qui a sa propre fiche (« chiamarsi ») y mène
    for k, shard in idx.items():
        for form, lemma in shard.items():
            if form != lemma and re.search(r"(rsi|rsene)$", form) and form in lem[k]:
                INDEX.setdefault(form, form)
    for form, lemma in INDEX.items():
        assert lemma in lem[key(lemma)], lemma
        if idx[key(form)].get(form) != lemma:
            idx[key(form)][form] = lemma
            n["index"] += 1

    for lemma, fr in FR.items():
        for e in (lem[key(lemma)][lemma], by[lemma]):
            if e["fr"] != fr:
                e["fr"] = fr
                n["traductions"] += 1

    def put(verb, tense, person, form):
        t = conj[key(verb)][verb][tense]
        if t.get(person) != form:
            t[person] = form
            n["conjugaisons"] += 1

    for verb in REGULAR:
        table = conj[key(verb)][verb]
        for tense, rows in regular_are(verb).items():
            if tense == "imperativo":
                for p, form in rows.items():
                    if p in table[tense]:
                        put(verb, tense, p, reflexive(form, p) if verb.endswith("si") else form)
                continue
            for p, form in rows.items():
                old = table[tense].get(p)
                if old is None:
                    continue
                put(verb, tense, p, CLITIC.match(old).group(1) + form)
    put("deviare", "congiuntivoPresente", "loro", "deviino")
    for verb, note, pp in (
        ("saltare", "Avec « essere » pour un déplacement : sono saltato giù dal muro.", "saltato"),
        ("fallire", "Avec « essere » pour une entreprise qui fait faillite : la ditta è fallita.", "fallito")):
        for p, a in zip(P, AVERE):
            put(verb, "passatoProssimo", p, f"{a} {pp}")
        conj[key(verb)][verb].setdefault("note", note)
    for verb, forms in {
        "dormire": "dormi dorma dormiamo dormite dormano",
        "domare": "doma domi domiamo domate domino",
        "esistere": "esisti esista esistiamo esistete esistano",
        "esortare": "esorta esorti esortiamo esortate esortino",
        "esorcizzare": "esorcizza esorcizzi esorcizziamo esorcizzate esorcizzino"}.items():
        conj[key(verb)][verb].setdefault("imperativo", {})
        for p, f in zip(P[1:], forms.split()):
            put(verb, "imperativo", p, f)

    # Contrôle : toute conjugaison régulière en -are suit le modèle.
    for shard in conj.values():
        for verb, t in shard.items():
            if not re.search(r"ar(e|si)$", verb) or verb in IRREGULAR_ARE or verb == "risonare":
                continue
            for tense, rows in regular_are(verb).items():
                for p, want in rows.items():
                    got = (t.get(tense) or {}).get(p)
                    if not isinstance(got, str) or got in ("—", "-", ""):
                        continue
                    if tense == "imperativo" and verb.endswith("si"):
                        ok = got in (reflexive(want, p), want + "si")
                    else:
                        body = CLITIC.match(got).group(2)
                        ok = body == want or verb in STRESSED_I and body.replace("ii", "i") == want
                    if not ok:
                        print("à vérifier :", verb, tense, p, got, "| modèle", want)

    for sub, data in (("word-index", idx), ("lemmas", lem), ("conjugations", conj)):
        for k, v in data.items():
            path = os.path.join(D, sub, k + ".json")
            if json.load(open(path, encoding="utf-8")) != v:
                dump(path, v)
    dump(os.path.join(D, "entries.json"), entries)
    meta_path = os.path.join(D, "meta.json")
    meta = json.load(open(meta_path, encoding="utf-8"))
    meta["lemmaCount"] = len(entries)
    dump(meta_path, meta)
    print(n)


if __name__ == "__main__":
    main()
