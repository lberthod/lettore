"""Contenu relu à la main pour build_decks.py : paquet « Primi passi »,
traductions choisies et mots écartés.

PRIMI_PASSI : mot | français | nature | article | exemple | traduction | forme
(forme = le mot tel qu'il apparaît dans l'exemple, si différent)
"""

PRIMI_PASSI = """
ciao|salut|int||Ciao, Marco!|Salut, Marco !|
buongiorno|bonjour|int||Buongiorno, signora!|Bonjour, madame !|
buonasera|bonsoir|int||Buonasera a tutti!|Bonsoir à tous !|
buonanotte|bonne nuit|int||Buonanotte, a domani!|Bonne nuit, à demain !|
arrivederci|au revoir|int||Arrivederci e grazie!|Au revoir et merci !|
sì|oui|avv||Sì, va bene.|Oui, d'accord.|
no|non|avv||No, grazie.|Non, merci.|
grazie|merci|int||Grazie mille!|Merci beaucoup !|
prego|de rien, je vous en prie|int||— Grazie! — Prego!|— Merci ! — De rien !|
per favore|s'il te plaît, s'il vous plaît|x||Un caffè, per favore.|Un café, s'il vous plaît.|
scusa|excuse-moi, pardon|int||Scusa, sono in ritardo.|Excuse-moi, je suis en retard.|
scusi|excusez-moi (politesse)|int||Scusi, dov'è la stazione?|Excusez-moi, où est la gare ?|
io|je, moi|x||Io sono francese.|Moi, je suis français.|
tu|tu, toi|x||E tu, di dove sei?|Et toi, tu es d'où ?|
lui|il, lui|x||Lui è mio fratello.|Lui, c'est mon frère.|
lei|elle ; vous (politesse)|x||Lei è mia sorella.|Elle, c'est ma sœur.|
noi|nous|x||Noi abitiamo a Roma.|Nous, nous habitons à Rome.|
voi|vous (plusieurs personnes)|x||Voi siete italiani?|Vous êtes italiens ?|
loro|ils, elles, eux|x||Loro parlano italiano.|Eux, ils parlent italien.|
essere|être|v||Sono di Lione.|Je suis de Lyon.|sono
avere|avoir|v||Ho due figli.|J'ai deux enfants.|ho
chiamarsi|s'appeler|v||Mi chiamo Anna.|Je m'appelle Anna.|chiamo
stare|aller (santé), rester, être|v||Come stai?|Comment vas-tu ?|stai
bene|bien|avv||Sto bene, grazie.|Je vais bien, merci.|
male|mal|avv||Oggi sto male.|Aujourd'hui, je me sens mal.|
non|ne… pas|avv||Non capisco.|Je ne comprends pas.|
chi|qui|x||Chi è?|Qui est-ce ?|
cosa|quoi, que ; chose|x||Cosa vuoi?|Qu'est-ce que tu veux ?|
dove|où|avv||Dove abiti?|Où habites-tu ?|
quando|quand|avv||Quando arriva il treno?|Quand arrive le train ?|
come|comment ; comme|avv||Come ti chiami?|Comment t'appelles-tu ?|
perché|pourquoi ; parce que|avv||Perché ridi?|Pourquoi ris-tu ?|
quanto|combien|avv||Quanto costa?|Combien ça coûte ?|
quale|quel, lequel|x||Quale vuoi?|Lequel veux-tu ?|
e|et|x||Pane e formaggio.|Du pain et du fromage.|
o|ou|x||Tè o caffè?|Thé ou café ?|
ma|mais|x||È piccolo ma bello.|C'est petit mais beau.|
con|avec|x||Vengo con te.|Je viens avec toi.|
senza|sans|x||Un'acqua senza gas.|Une eau sans gaz.|
anche|aussi|avv||Anch'io! Vieni anche tu?|Moi aussi ! Tu viens aussi ?|
molto|très, beaucoup|avv||È molto buono.|C'est très bon.|
più|plus|avv||Parli più piano, per favore.|Parlez plus lentement, s'il vous plaît.|
questo|ce, celui-ci|x||Questo è per te.|Ceci est pour toi.|
quello|celui-là, ce…-là|x||Quello è il mio posto.|Celle-là, c'est ma place.|
qui|ici|avv||Siamo qui!|Nous sommes ici !|
lì|là, là-bas|avv||Il bagno è lì.|Les toilettes sont là.|
destra|droite|n|la|Giri a destra.|Tournez à droite.|
sinistra|gauche|n|la|La farmacia è a sinistra.|La pharmacie est à gauche.|
oggi|aujourd'hui|avv||Oggi è lunedì.|Aujourd'hui, c'est lundi.|
domani|demain|avv||Ci vediamo domani.|On se voit demain.|
ieri|hier|avv||Ieri ero a casa.|Hier, j'étais à la maison.|
adesso|maintenant|avv||Adesso mangiamo.|Maintenant, on mange.|
sempre|toujours|avv||Sei sempre gentile.|Tu es toujours gentil.|
mai|jamais|avv||Non bevo mai caffè.|Je ne bois jamais de café.|
uno|un|num||Ne voglio uno.|J'en veux un.|
due|deux|num||Due biglietti, per favore.|Deux billets, s'il vous plaît.|
tre|trois|num||Ho tre fratelli.|J'ai trois frères.|
quattro|quatre|num||Siamo in quattro.|Nous sommes quatre.|
cinque|cinq|num||Sono le cinque.|Il est cinq heures.|
sei|six|num||Il bar apre alle sei.|Le café ouvre à six heures.|
sette|sept|num||La settimana ha sette giorni.|La semaine a sept jours.|
otto|huit|num||Ceniamo alle otto.|Nous dînons à huit heures.|
nove|neuf|num||Il museo apre alle nove.|Le musée ouvre à neuf heures.|
dieci|dix|num||Costa dieci euro.|Ça coûte dix euros.|
madre|mère|n|la|Mia madre è italiana.|Ma mère est italienne.|
padre|père|n|il|Mio padre lavora a Milano.|Mon père travaille à Milan.|
fratello|frère|n|il|Mio fratello ha dieci anni.|Mon frère a dix ans.|
sorella|sœur|n|la|Mia sorella studia a Bologna.|Ma sœur étudie à Bologne.|
figlio|fils|n|il|Mio figlio va a scuola.|Mon fils va à l'école.|
figlia|fille (de quelqu'un)|n|la|Mia figlia si chiama Giulia.|Ma fille s'appelle Giulia.|
amico|ami|n|l'|Paolo è un amico.|Paolo est un ami.|
uomo|homme|n|l'|Chi è quell'uomo?|Qui est cet homme ?|
donna|femme|n|la|È una donna simpatica.|C'est une femme sympathique.|
bambino|enfant, petit garçon|n|il|Il bambino dorme.|L'enfant dort.|
casa|maison|n|la|Torno a casa.|Je rentre à la maison.|
acqua|eau|n|l'|Vorrei un bicchiere d'acqua.|Je voudrais un verre d'eau.|
pane|pain|n|il|Il pane è fresco.|Le pain est frais.|
caffè|café|n|il|Prendo un caffè.|Je prends un café.|
conto|addition ; compte|n|il|Il conto, per favore!|L'addition, s'il vous plaît !|
bagno|toilettes, salle de bains|n|il|Dov'è il bagno?|Où sont les toilettes ?|
strada|rue, route|n|la|La strada è lunga.|La route est longue.|
stazione|gare|n|la|La stazione è vicina.|La gare est proche.|
treno|train|n|il|Il treno parte alle otto.|Le train part à huit heures.|
biglietto|billet, ticket|n|il|Quanto costa il biglietto?|Combien coûte le billet ?|
buono|bon|a||Il gelato è buono.|La glace est bonne.|
bello|beau|a||Che bello!|Que c'est beau !|
grande|grand|a||Roma è una città grande.|Rome est une grande ville.|
piccolo|petit|a||Il mio paese è piccolo.|Mon village est petit.|
caldo|chaud|a||Il caffè è caldo.|Le café est chaud.|
freddo|froid|a||Oggi fa freddo.|Aujourd'hui, il fait froid.|
volere|vouloir|v||Vuoi un gelato?|Tu veux une glace ?|vuoi
potere|pouvoir|v||Posso entrare?|Je peux entrer ?|posso
dovere|devoir|v||Devo andare.|Je dois y aller.|devo
andare|aller|v||Andiamo al mare!|Allons à la mer !|andiamo
venire|venir|v||Vieni con noi?|Tu viens avec nous ?|vieni
fare|faire|v||Cosa fai stasera?|Que fais-tu ce soir ?|fai
parlare|parler|v||Parlo un po' di italiano.|Je parle un peu italien.|parlo
capire|comprendre|v||Non capisco questa parola.|Je ne comprends pas ce mot.|capisco
mangiare|manger|v||Mangiamo una pizza?|On mange une pizza ?|mangiamo
bere|boire|v||Cosa bevi?|Que bois-tu ?|bevi
pagare|payer|v||Posso pagare con la carta?|Je peux payer par carte ?|
abitare|habiter|v||Abito a Ginevra.|J'habite à Genève.|abito
"""


def primi_passi() -> dict[str, dict]:
    out = {}
    for line in PRIMI_PASSI.strip().splitlines():
        it, fr, pos, art, ex, ex_fr, form = line.split("|")
        card = {"it": it, "fr": fr, "level": "A1", "ex": ex, "exFr": ex_fr, "pos": pos}
        if art:
            card["art"] = art
        if form:
            card["form"] = form
        out[it] = card
    return out


# Traductions choisies pour les cartes (le dictionnaire garde tous les sens).
GLOSS = {
    "piano": "étage", "tanto": "beaucoup de, tant de", "importante": "important",
    "subito": "tout de suite", "maestro": "maître, instituteur", "sentire": "entendre, sentir",
    "prendere": "prendre", "portare": "porter, apporter", "preparare": "préparer",
    "primo": "premier", "speciale": "spécial", "ricordare": "se souvenir de, rappeler",
    "pronto": "prêt", "lasciare": "laisser, quitter", "provare": "essayer, ressentir",
    "guardare": "regarder", "tutto": "tout", "pieno": "plein",
    "volta": "fois", "poco": "peu, un peu de", "ora": "heure ; maintenant",
    "posto": "place, endroit", "calcio": "football ; coup de pied", "minuto": "minute",
    "disegno": "dessin", "ragazzo": "garçon, jeune homme", "tavola": "table", "vita": "vie",
    "banco": "banc, comptoir", "spesso": "souvent ; épais", "lento": "lent", "tempo": "temps",
    "secondo": "deuxième ; selon", "capo": "chef", "leggero": "léger", "riso": "riz ; rire",
    "lavorare": "travailler", "scendere": "descendre", "porta": "porte", "semplice": "simple",
    "locale": "local, salle", "nipote": "neveu, nièce ; petit-fils, petite-fille",
    "dolce": "doux, sucré ; dessert", "attesa": "attente", "fatto": "fait", "gente": "les gens",
    "piacere": "plaire", "vestito": "vêtement, robe, costume", "studiare": "étudier",
    "intellettuale": "intellectuel", "esperto": "expert", "stato": "état",
    "salutare": "saluer", "sedere": "s'asseoir, être assis", "raccogliere": "ramasser, cueillir",
}

# Champs imposés sur une carte calculée (None = retirer le champ).
CARTE = {
    "piano": {"art": "il", "pos": "n"},
    "fine": {"fr": "fin", "art": "la"},
    "verso": {"fr": "vers", "art": None, "pos": "x"},
    "ora": {"ex": "A che ora mangiamo?", "exFr": "À quelle heure mangeons-nous ?",
            "form": None, "textId": None},
    "riso": {"ex": "Oggi mangiamo riso con le verdure.",
             "exFr": "Aujourd'hui, nous mangeons du riz avec des légumes.",
             "form": None, "textId": None},
    "porto": {"ex": 'Il porto è pieno di barche.', "exFr": 'Le port est plein de bateaux.', "form": None, "textId": None},
    "arrivo": {"ex": "L'arrivo del treno è alle otto.", "exFr": "L'arrivée du train est à huit heures.", "form": None, "textId": None},
    "costa": {"ex": 'La costa è piena di spiagge.', "exFr": 'La côte est pleine de plages.', "form": None, "textId": None},
    "rosa": {"ex": 'Mi ha regalato una rosa rossa.', "exFr": "Il m'a offert une rose rouge.", "form": None, "textId": None},
    "parte": {"ex": 'La prima parte del film è bella.', "exFr": 'La première partie du film est belle.', "form": None, "textId": None},
    "voglia": {"ex": 'Ho voglia di un gelato.', "exFr": "J'ai envie d'une glace.", "form": None, "textId": None},
    "stato": {"ex": 'La casa è in buono stato.', "exFr": 'La maison est en bon état.', "form": None, "textId": None},
    "segno": {"ex": 'È un buon segno.', "exFr": "C'est bon signe.", "form": None, "textId": None},
    "taglio": {"ex": 'Mi piace il tuo taglio di capelli.', "exFr": "J'aime ta coupe de cheveux.", "form": None, "textId": None},
    "consegna": {"ex": 'La consegna è gratuita.', "exFr": 'La livraison est gratuite.', "form": None, "textId": None},
    "richiesta": {"ex": 'Ho una piccola richiesta.', "exFr": "J'ai une petite demande.", "form": None, "textId": None},
}

# Participes que le dictionnaire prend pour des noms rares (« visto » = visa),
# ou formes qui mènent au mauvais verbe (« contenta » n'est pas « contentarsi »).
MOTS_EXCLUS = {
    "visto", "contentarsi", "insegna", "paga", "pagano", "serva", "inganno", "seduta",
    "debito", "contesa", "disturbo", "diffuso", "esclusivo", "vite",
}

# Mots trop rares ou trompeurs pour ouvrir le niveau A1 (« legge » y est
# presque toujours « il lit », pas « la loi »).
NON_A1 = {"gladiatore", "combattere", "legge", "bandiera", "re"}

# Textes dont une phrase italienne est à reprendre : pas d'exemples tirés d'eux.
TESTI_ESCLUSI = {
    "diario_del_gladiatore", "robot_smarrito", "diario_giornata_bambino",
    "giorni_a_pompei", "rifugio_dialogo",
}
