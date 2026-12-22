#!/usr/bin/env python3
"""Contrôle d'intelligibilité 100 % local : transcrit chaque sample avec
Whisper large-v3-turbo (mlx-whisper) et calcule le WER vs le texte attendu.
Usage : envs/asr/bin/python qc_asr.py  -> samples/<voix>/asr.json"""
import glob, json, os, re, sys
import jiwer, mlx_whisper
from num2words import num2words
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from phrases import PHRASES
MODEL = "mlx-community/whisper-large-v3-turbo"

def norm(t):
    t = t.lower().replace("’", "'")
    t = re.sub(r"\d+", lambda m: " " + num2words(int(m.group()), lang="it") + " ", t)
    t = re.sub(r"[^\w' ]+", " ", t)
    t = t.replace("'", " ")
    return " ".join(t.split())

def main():
  for d in sorted(glob.glob(os.path.join(HERE, "samples", "*"))):
    texts = {str(i): p for i, p in enumerate(PHRASES, 1)}
    if os.path.exists(os.path.join(d, "texts.json")):
        texts = json.load(open(os.path.join(d, "texts.json")))
    res = {}
    for k, ref in texts.items():
        f = os.path.join(d, f"{k}.mp3")
        if not os.path.exists(f):
            continue
        hyp = mlx_whisper.transcribe(f, path_or_hf_repo=MODEL, language="it")["text"].strip()
        res[k] = {"hyp": hyp, "wer": round(jiwer.wer(norm(ref), norm(hyp)), 3)}
    json.dump(res, open(os.path.join(d, "asr.json"), "w"), ensure_ascii=False, indent=1)
    w = [r["wer"] for r in res.values()]
    print(os.path.basename(d), "WER moyen", round(sum(w) / max(1, len(w)), 3),
          [k for k, r in res.items() if r["wer"] > 0.1])


if __name__ == "__main__":
    main()
