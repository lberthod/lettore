"""Chiffres romains (et « LL. MM. ») en toutes lettres pour la voix italienne.

Le nombre de mots est conservé : l'aligneur associe ainsi chaque mot affiché
(« VI ») au mot prononcé (« sesto »)."""
import re

_VAL = {"I": 1, "V": 5, "X": 10}
_VALID = re.compile(r"X{0,3}(IX|IV|V?I{0,3})")  # 1 à 39
_TOK = re.compile(r"([IVX]+)([.,;:!?)»”\"]*)")
_MESI = {"gennaio", "febbraio", "marzo", "aprile", "maggio", "giugno", "luglio",
         "agosto", "settembre", "ottobre", "novembre", "dicembre"}
_ABBR = {"LL.": "Loro", "MM.": "Maestà."}


def _value(r):
    v = [_VAL[c] for c in r]
    return sum(-a if a < b else a for a, b in zip(v, v[1:] + [0]))


def expand_roman(text):
    from num2words import num2words
    toks = text.split()
    out = []
    for i, tok in enumerate(toks):
        if tok in _ABBR:
            out.append(_ABBR[tok])
            continue
        m = _TOK.fullmatch(tok)
        if not m or not _VALID.fullmatch(m.group(1)):
            out.append(tok)
            continue
        n, tail = _value(m.group(1)), m.group(2)
        after = toks[i + 1].strip(".,;:!?").lower() if i + 1 < len(toks) else ""
        if len(toks) == 1:  # numéro de section : « II. » -> « Due. »
            out.append(num2words(n, lang="it").capitalize() + tail)
        elif after in _MESI:  # « il XX settembre »
            out.append(num2words(n, lang="it") + tail)
        elif i and toks[i - 1][:1].isupper() and (len(m.group(1)) > 1 or tail):
            out.append(num2words(n, lang="it", to="ordinal") + tail)  # « Leone XIII », « Gerolamo I, »
        elif len(m.group(1)) > 1 and after.startswith("secol"):
            out.append(num2words(n, lang="it", to="ordinal") + tail)
        else:
            out.append(tok)
    return " ".join(out)
