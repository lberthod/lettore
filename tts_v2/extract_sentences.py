#!/usr/bin/env python3
"""Extrait la liste plate des phrases à prononcer pour tout le catalogue.

Découpage identique à l'app Flutter :
  - pour chaque paragraphe p : re.findall(r"[^.!?]+[.!?]*\\s*", p) or [p], .strip() ;
  - si ttsParagraphs[pi] existe et donne le même nombre de phrases, on
    prononce la version ttsParagraphs (même index) ;
  - index plat 0-based sur tout le texte ; une phrase sans lettre garde son
    index mais est marquée speak=false.

Sortie : tts_v2/out/sentences.json
  {"texts": {"<textId>": ["...", ...]},
   "books": {"<bookId>/<chapterId>": [...]},
   "speak": {"<clé>": [true/false, ...]},   # même longueur que la liste
   "counts": {...}}
Usage : python tts_v2/extract_sentences.py [--root <dépôt>]
"""
import argparse
import json
import re
from pathlib import Path

SPLIT_RE = re.compile(r"[^.!?]+[.!?]*\s*")
LETTER_RE = re.compile(r"[^\W\d_]", re.UNICODE)  # au moins une lettre


def split_paragraph(p):
    return [s.strip() for s in (SPLIT_RE.findall(p) or [p])]


def sentences_for(doc):
    paras = doc.get("paragraphs") or []
    tts = doc.get("ttsParagraphs") or []
    out = []
    for pi, p in enumerate(paras):
        shown = split_paragraph(p or "")
        if pi < len(tts) and isinstance(tts[pi], str):
            spoken = split_paragraph(tts[pi])
            if len(spoken) == len(shown):
                shown = spoken
        out.extend(shown)
    return out


def speakable(s):
    return LETTER_RE.search(s) is not None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=str(Path(__file__).resolve().parent.parent))
    ap.add_argument("--out", default=None)
    a = ap.parse_args()
    root = Path(a.root)
    out_path = Path(a.out) if a.out else root / "tts_v2/out/sentences.json"

    res = {"texts": {}, "books": {}, "speak": {}}
    for f in sorted((root / "src/texts").glob("*.json")):
        if f.name in ("index.json", "category.json"):
            continue
        doc = json.loads(f.read_text(encoding="utf-8"))
        if not isinstance(doc, dict) or "paragraphs" not in doc:
            continue
        key = doc.get("id") or f.stem
        res["texts"][key] = sentences_for(doc)
    for f in sorted((root / "src/books").glob("*/*.json")):
        if f.name in ("book.json", "index.json"):
            continue
        doc = json.loads(f.read_text(encoding="utf-8"))
        if not isinstance(doc, dict) or "paragraphs" not in doc:
            continue
        res["books"][f"{f.parent.name}/{f.stem}"] = sentences_for(doc)

    n_total = n_speak = 0
    for group in ("texts", "books"):
        for k, sents in res[group].items():
            flags = [speakable(s) for s in sents]
            res["speak"][(f"books/{k}" if group == "books" else k)] = flags
            n_total += len(sents)
            n_speak += sum(flags)
    res["counts"] = {
        "texts": len(res["texts"]),
        "chapters": len(res["books"]),
        "sentences": n_total,
        "speakable": n_speak,
        "chars_speakable": sum(
            len(s) for g in ("texts", "books") for k, v in res[g].items()
            for s, ok in zip(v, res["speak"][(f"books/{k}" if g == "books" else k)]) if ok
        ),
    }
    out_path.parent.mkdir(parents=True, exist_ok=True)
    out_path.write_text(json.dumps(res, ensure_ascii=False, indent=1), encoding="utf-8")
    print(json.dumps(res["counts"]), "->", out_path)


if __name__ == "__main__":
    main()
