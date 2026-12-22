#!/usr/bin/env python3
"""Alignement forcé mot à mot (italien), 100 % local.

Modèle acoustique : jonatasgrosman/wav2vec2-large-xlsr-53-italian (Apache-2.0,
CTC sur caractères) + torchaudio.functional.forced_align (Viterbi CTC).
On n'utilise PAS MMS_FA (poids CC-BY-NC, incompatible usage commercial).

Sortie : [{"w": "Scusi,", "s": 0.12, "e": 0.48}, ...] — "w" = mot tel
qu'affiché (ponctuation collée incluse), les tokens sans lettre ni chiffre
(—, «, ») sont ignorés.

Usage CLI : python align_words.py <fichier.mp3> "<phrase>" [sortie.json]
       lot : python align_words.py --audio-dir out/audio --sentences out/sentences.json --keys a_scuola
"""
import json
import re
import subprocess
import sys
import unicodedata

import warnings
import numpy as np
warnings.filterwarnings("ignore", message=".*forced_align.*")

sys.path.insert(0, __import__("os").path.dirname(__import__("os").path.abspath(__file__)))
from romani import expand_roman  # noqa: E402

MODEL_ID = "jonatasgrosman/wav2vec2-large-xlsr-53-italian"
SR = 16000


def _norm_word(w, vocab):
    from num2words import num2words
    w = w.replace("’", "'").replace("‘", "'").lower()
    w = re.sub(r"\d+", lambda m: " " + num2words(int(m.group()), lang="it") + " ", w)
    out = []
    for ch in w:
        if ch in vocab:
            out.append(ch)
        else:
            base = unicodedata.normalize("NFD", ch)[0]
            if base in vocab and base.isalpha():
                out.append(base)
    s = "".join(out).strip("'-")
    return s


def load_audio(path):
    raw = subprocess.run(["ffmpeg", "-loglevel", "error", "-i", path, "-ac", "1", "-ar", str(SR),
                          "-f", "f32le", "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype=np.float32).copy()


class Aligner:
    def __init__(self, device="cpu"):
        import torch
        from transformers import Wav2Vec2ForCTC, Wav2Vec2Processor
        self.torch = torch
        self.proc = Wav2Vec2Processor.from_pretrained(MODEL_ID)
        self.model = Wav2Vec2ForCTC.from_pretrained(MODEL_ID).to(device).eval()
        self.device = device
        self.vocab = self.proc.tokenizer.get_vocab()
        self.blank = self.vocab["<pad>"]

    def align(self, audio, text, sr=SR):
        torch = self.torch
        import torchaudio.functional as F
        if sr != SR:
            import torchaudio
            audio = torchaudio.functional.resample(torch.tensor(audio), sr, SR).numpy()
        words = []
        for tok, said in zip(text.split(), expand_roman(text).split()):
            n = _norm_word(said, self.vocab)
            if n:
                words.append((tok, n.replace(" ", "|")))
        if not words:
            return []
        targets = []
        spans = []  # (start_idx, end_idx) dans targets pour chaque mot
        for i, (_, n) in enumerate(words):
            if i:
                targets.append(self.vocab["|"])
            st = len(targets)
            targets += [self.vocab[c] for c in n]
            spans.append((st, len(targets) - 1))
        x = (audio - audio.mean()) / (audio.std() + 1e-7)
        with torch.inference_mode():
            logits = self.model(torch.tensor(x)[None].to(self.device)).logits
            lp = torch.log_softmax(logits.float(), -1).cpu()
        T = lp.shape[1]
        if T < len(targets):
            return []
        ali, _ = F.forced_align(lp, torch.tensor([targets], dtype=torch.int32), blank=self.blank)
        ali = ali[0].tolist()
        # frame -> index de token cible (en suivant le chemin CTC)
        tok_frames = [[] for _ in targets]
        ti, prev = -1, self.blank
        for f, lab in enumerate(ali):
            if lab != self.blank and (lab != prev or prev == self.blank):
                ti += 1
            if lab != self.blank and ti < len(targets):
                tok_frames[ti].append(f)
            prev = lab
        stride = len(audio) / SR / T  # ~0.02 s
        res = []
        for (disp, _), (a, b) in zip(words, spans):
            fr = [f for k in range(a, b + 1) for f in tok_frames[k]]
            if not fr:
                continue
            res.append({"w": disp, "s": round(min(fr) * stride, 2), "e": round((max(fr) + 1) * stride, 2)})
        return res


def align_dir(audio_dir, sentences_path, keys, force=False):
    """Mode lot : pour chaque clé (textId ou books/<b>/<c>), écrit <n>.json à
    côté de chaque <n>.mp3 (incrémental : saute si le .json est plus récent)."""
    import os
    sents = json.load(open(sentences_path, encoding="utf-8"))
    al = None
    for key in keys:
        lst = sents["books"][key[6:]] if key.startswith("books/") else sents["texts"][key]
        for i, text in enumerate(lst):
            mp3 = os.path.join(audio_dir, key, f"{i}.mp3")
            js = mp3[:-4] + ".json"
            if not os.path.exists(mp3):
                continue
            if not force and os.path.exists(js) and os.path.getmtime(js) >= os.path.getmtime(mp3):
                continue
            al = al or Aligner()
            r = al.align(load_audio(mp3), text)
            with open(js, "w", encoding="utf-8") as f:
                json.dump(r, f, ensure_ascii=False)
        print(f"alignement {key} ok", flush=True)


if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "--audio-dir":
        import argparse
        ap = argparse.ArgumentParser()
        ap.add_argument("--audio-dir"); ap.add_argument("--sentences"); ap.add_argument("--keys", nargs="+")
        ap.add_argument("--force", action="store_true")
        x = ap.parse_args()
        align_dir(x.audio_dir, x.sentences, x.keys, x.force)
        sys.exit(0)
    al = Aligner()
    r = al.align(load_audio(sys.argv[1]), sys.argv[2])
    s = json.dumps(r, ensure_ascii=False)
    if len(sys.argv) > 3:
        open(sys.argv[3], "w", encoding="utf-8").write(s)
    print(s)
