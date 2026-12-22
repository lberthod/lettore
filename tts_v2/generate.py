#!/usr/bin/env python3
"""Génération incrémentale de l'audio du catalogue (tts_v2).

Lit tts_v2/out/sentences.json (produit par extract_sentences.py) et écrit
  out/audio/<textId>/<n>.mp3
  out/audio/books/<bookId>/<chapterId>/<n>.mp3
(n = index plat 0-based ; les phrases speak=false n'ont pas de fichier).

Incrémental : out/audio/manifest.json mémorise un hash (texte prononcé +
modèle + voix + options) par fichier ; seuls les nouveaux/changés sont
régénérés. Interruptible (Ctrl+C) : le manifeste est sauvé après chaque lot,
les MP3 sont écrits de façon atomique ; relancer reprend où on s'est arrêté.

Exemples (depuis la racine du dépôt) :
  tts_v2/envs/qwen/bin/python tts_v2/generate.py --only a_scuola marco
  tts_v2/envs/qwen/bin/python tts_v2/generate.py --align          # tout
  tts_v2/envs/kokoro/bin/python tts_v2/generate.py --model kokoro:if_sara
"""
import argparse
import hashlib
import json
import os
import re
import signal
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from romani import expand_roman  # noqa: E402
from tts_backends import make_backend, postprocess, qc_flags, synth_batch, write_mp3  # noqa: E402

DEFAULT_MODEL = f"qwen:clone:{os.path.join(HERE, 'voices', 'giulia.wav')}"
PIPELINE_VERSION = "v2.1"


def to_spoken(text):
    """Normalisation avant TTS : nombres en toutes lettres (les modèles lisent
    mal « 1861 »), tirets de dialogue et guillemets retirés."""
    from num2words import num2words
    t = expand_roman(text).replace("’", "'")
    t = re.sub(r"(?<=\d)[.](?=\d{3}\b)", "", t)  # 1.000 -> 1000
    t = re.sub(r"\d+", lambda m: num2words(int(m.group()), lang="it"), t)
    t = re.sub(r"^[\s—–-]+", "", t)
    t = re.sub(r"[«»\"“”]", "", t)
    return " ".join(t.split())


def file_digest(path):
    if not path or not os.path.exists(path):
        return ""
    return hashlib.sha256(open(path, "rb").read()).hexdigest()[:12]


def model_key(spec):
    ref = spec.split(":")[2] if spec.startswith("qwen:clone:") else None
    return f"{spec.split(':')[0]}:{':'.join(spec.split(':')[1:2])}:{os.path.basename(ref) if ref else spec}:{file_digest(ref)}"


def jobs_from(sentences, only):
    """Liste (clé_sortie, index, texte_affiché) des phrases à prononcer."""
    out = []
    for group in ("texts", "books"):
        for k, sents in sentences[group].items():
            outkey = f"books/{k}" if group == "books" else k
            if only and k not in only and outkey not in only and k.split("/")[0] not in only:
                continue
            flags = sentences["speak"][outkey]
            for i, (s, ok) in enumerate(zip(sents, flags)):
                if ok:
                    out.append((outkey, i, s))
    return out


def save_json_atomic(obj, path):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, indent=0)
    os.replace(tmp, path)


def free_device_memory():
    import gc
    gc.collect()
    try:
        import torch
        if torch.backends.mps.is_available():
            torch.mps.empty_cache()
    except Exception:
        pass


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", default=DEFAULT_MODEL,
                    help="spec backend : qwen:clone:<ref.wav> | qwen:custom:Serena | kokoro:if_sara | magpie:4")
    ap.add_argument("--sentences", default=os.path.join(HERE, "out", "sentences.json"))
    ap.add_argument("--out", default=os.path.join(HERE, "out", "audio"))
    ap.add_argument("--only", nargs="*", help="textId, bookId ou bookId/chapterId")
    ap.add_argument("--max-per-run", type=int, default=0,
                    help="s'arrête (code 75) après N phrases : la mémoire MPS fuit, run_full.sh relance")
    ap.add_argument("--batch-chars", type=int, default=2400,
                    help="plafond nb de phrases x longueur de la plus longue (mémoire)")
    ap.add_argument("--batch", type=int, default=32, help="phrases par lot (Qwen : 32 ≈ 1,6 s/phrase sur M5 Pro)")
    ap.add_argument("--limit", type=int, default=0, help="nb max de phrases à générer (test)")
    ap.add_argument("--retries", type=int, default=2, help="régénérations si contrôle qualité KO")
    ap.add_argument("--align", action="store_true",
                    help="après chaque texte, timestamps mot à mot (<n>.json) via envs/align")
    ap.add_argument("--force", action="store_true")
    a = ap.parse_args()

    sentences = json.load(open(a.sentences, encoding="utf-8"))
    os.makedirs(a.out, exist_ok=True)
    man_path = os.path.join(a.out, "manifest.json")
    manifest = json.load(open(man_path, encoding="utf-8")) if os.path.exists(man_path) else {}
    mkey = model_key(a.model)

    todo = []
    for outkey, i, disp in jobs_from(sentences, set(a.only or [])):
        spoken = to_spoken(disp)
        h = hashlib.sha256(f"{PIPELINE_VERSION}|{mkey}|{spoken}".encode()).hexdigest()[:16]
        fid = f"{outkey}/{i}"
        mp3 = os.path.join(a.out, outkey, f"{i}.mp3")
        if not a.force and manifest.get(fid, {}).get("hash") == h and os.path.exists(mp3):
            continue
        todo.append((fid, outkey, i, disp, spoken, h, mp3))
    if a.limit:
        todo = todo[: a.limit]
    print(f"{len(todo)} phrases à générer (modèle {a.model})", flush=True)
    if not todo:
        return

    stop = {"flag": False}
    def on_sigint(*_):
        if stop["flag"]:
            raise KeyboardInterrupt
        stop["flag"] = True
        print("\nInterruption demandée : fin du lot en cours puis arrêt (Ctrl+C à nouveau = immédiat).", flush=True)
    signal.signal(signal.SIGINT, on_sigint)

    be = make_backend(a.model)
    t0 = time.time()
    done = 0
    touched = []

    def run_align(keys):
        if not a.align or not keys:
            return
        py = os.path.join(HERE, "envs", "align", "bin", "python")
        subprocess.run([py, os.path.join(HERE, "align_words.py"), "--audio-dir", a.out,
                        "--sentences", a.sentences, "--keys", *keys], check=False)

    # Lots formés à travers les textes (des lots pleins vont ~2x plus vite que
    # les restes de fin de texte). Un texte est aligné quand toutes ses phrases
    # sont faites, par paquets de textes pour ne charger l'aligneur qu'une fois.
    # longueurs proches dans un lot = moins de remplissage ; tri par fenêtres
    # de 512 phrases pour que les textes se terminent quand même au fil de l'eau
    W = 512
    todo = [j for w in range(0, len(todo), W)
            for j in sorted(todo[w:w + W], key=lambda j: len(j[4]))]
    remaining = {}
    for job in todo:
        remaining[job[1]] = remaining.get(job[1], 0) + 1
    pending_align = []
    # lots limités en nombre (--batch) ET en volume : lot de 32 phrases longues
    # = processus tué par manque de mémoire, sans message (20 déc.)
    lots, cur = [], []
    for job in todo:
        if cur and (len(cur) >= a.batch or
                    (len(cur) + 1) * max(len(job[4]), *(len(j[4]) for j in cur)) > a.batch_chars):
            lots.append(cur)
            cur = []
        cur.append(job)
    if cur:
        lots.append(cur)
    for lot in lots:
        if stop["flag"]:
            break
        results = synth_batch(be, [j[4] for j in lot])
        for job, (wav, sr) in zip(lot, results):
            fid, outkey, i, disp, spoken, h, mp3 = job
            audio, info = postprocess(wav, sr)
            flags, cps = qc_flags(spoken, len(audio) / sr, info)
            tries = 0
            while flags and tries < a.retries:  # nouvelle tentative, en solo
                tries += 1
                audio, info = postprocess(*be.synth(spoken))
                flags, cps = qc_flags(spoken, len(audio) / sr, info)
            write_mp3(audio, sr, mp3)
            manifest[fid] = {"hash": h, "dur": round(len(audio) / sr, 2), "cps": cps,
                             **({"qc": flags} if flags else {}),
                             **({"spoken": spoken} if spoken != disp else {})}
            done += 1
            remaining[outkey] -= 1
            if remaining[outkey] == 0:
                touched.append(outkey)
                pending_align.append(outkey)
        save_json_atomic(manifest, man_path)
        free_device_memory()
        el = time.time() - t0
        print(f"[{done}/{len(todo)}] {lot[-1][1]} — {el/done:.2f} s/phrase, reste ~{(len(todo)-done)*el/done/3600:.1f} h",
              flush=True)
        if len(pending_align) >= 40:
            run_align(pending_align)
            pending_align = []
        if a.max_per_run and done >= a.max_per_run:
            run_align(pending_align)
            save_json_atomic(manifest, man_path)
            print(f"Pause mémoire après {done} phrases (relance par run_full.sh).", flush=True)
            sys.exit(75)
    run_align(pending_align)
    save_json_atomic(manifest, man_path)
    bad = {k: v["qc"] for k, v in manifest.items() if v.get("qc")}
    print(f"Terminé : {done} fichiers en {(time.time()-t0)/60:.1f} min ; {len(bad)} signalés QC dans le manifeste.")


if __name__ == "__main__":
    main()
