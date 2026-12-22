"""Analyse les prises avec Whisper large-v3-turbo (mlx, local), garde la meilleure
et produit les horodatages ligne par ligne et mot par mot.

Usage : tts_v2/envs/asr/bin/python canzoni/align.py [id ...]
Entrées : canzoni/songs.json, canzoni/raw/<id>/<seed>.wav
Sorties : public/canzoni/<id>.mp3, public/canzoni/canzoni.json (site + app),
          canzoni/report.json (WER par prise, lignes mal alignées).
"""
import difflib, glob, json, os, re, subprocess, sys, unicodedata
import jiwer, mlx_whisper

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
PUB = os.path.join(ROOT, "public", "canzoni")
MODEL = "mlx-community/whisper-large-v3-turbo"
os.makedirs(PUB, exist_ok=True)


def norm(w):
    w = unicodedata.normalize("NFC", w.lower().replace("’", "'"))
    return re.sub(r"[^\w]", "", w)


def transcribe(path, lyrics):
    # Le texte attendu en invite aide Whisper sur la voix chantée, sans
    # l'empêcher de signaler une prise mal chantée (le WER reste mesuré).
    r = mlx_whisper.transcribe(path, path_or_hf_repo=MODEL, language="it", word_timestamps=True,
                               initial_prompt=" ".join(lyrics.split()[:60]),
                               condition_on_previous_text=False)
    words = []
    for seg in r["segments"]:
        for w in seg.get("words", []):
            n = norm(w["word"])
            if n:
                words.append({"n": n, "s": float(w["start"]), "e": float(w["end"])})
    return words


def align(song, words, total):
    lines = [l for sec in song["sections"] for l in sec["lines"]]
    ref = []  # (ligne, mot, forme normalisée)
    for li, (it, _) in enumerate(lines):
        for wi, w in enumerate(it.split()):
            if norm(w):
                ref.append((li, wi, norm(w)))
    sm = difflib.SequenceMatcher(a=[r[2] for r in ref], b=[w["n"] for w in words], autojunk=False)
    times = [None] * len(ref)
    for a, b, n in sm.get_matching_blocks():
        for k in range(n):
            times[a + k] = (words[b + k]["s"], words[b + k]["e"])
    matched = sum(t is not None for t in times)
    # Interpolation des mots non reconnus entre leurs voisins reconnus.
    i = 0
    while i < len(times):
        if times[i] is not None:
            i += 1
            continue
        j = i
        while j < len(times) and times[j] is None:
            j += 1
        lo = times[i - 1][1] if i > 0 else max(0.0, (times[j][0] if j < len(times) else total) - 0.6 * (j - i))
        hi = times[j][0] if j < len(times) else min(total, lo + 0.6 * (j - i))
        step = max(0.05, (hi - lo) / (j - i))
        for k in range(i, j):
            times[k] = (lo + step * (k - i), lo + step * (k - i + 1))
        i = j
    out, weak = [], []
    for li, (it, fr) in enumerate(lines):
        idx = [k for k, r in enumerate(ref) if r[0] == li]
        ws = []
        for wi, w in enumerate(it.split()):
            k = next((k for k in idx if ref[k][1] == wi), None)
            t = times[k] if k is not None else None
            ws.append({"w": w, "s": round(t[0], 2) if t else None, "e": round(t[1], 2) if t else None})
        starts = [w["s"] for w in ws if w["s"] is not None]
        ends = [w["e"] for w in ws if w["e"] is not None]
        out.append({"it": it, "fr": fr, "s": min(starts), "e": max(ends), "words": ws})
    # Lignes dont moins de la moitié des mots ont été entendus par Whisper.
    got = set()
    for a, b, n in sm.get_matching_blocks():
        got.update(range(a, a + n))
    for li in range(len(lines)):
        idx = [k for k, r in enumerate(ref) if r[0] == li]
        if idx and sum(k in got for k in idx) < len(idx) / 2:
            weak.append(li)
    # Monotonie : une ligne ne commence pas avant la précédente.
    for a, b in zip(out, out[1:]):
        if b["s"] < a["s"]:
            b["s"] = a["e"]
    return out, matched / max(1, len(ref)), weak


def duration(path):
    return float(subprocess.check_output(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                                          "-of", "csv=p=0", path]).strip())


def main():
    songs = json.load(open(os.path.join(HERE, "songs.json")))
    only = sys.argv[1:]
    rep_path = os.path.join(HERE, "report.json")
    report = json.load(open(rep_path)) if os.path.exists(rep_path) else {}
    for song in songs:
        if only and song["id"] not in only:
            continue
        takes = sorted(glob.glob(os.path.join(HERE, "raw", song["id"], "*.wav")))
        if not takes:
            continue
        lyrics = " ".join(l[0] for sec in song["sections"] for l in sec["lines"])
        best = None
        rep = {"takes": {}}
        for t in takes:
            words = transcribe(t, lyrics)
            hyp = " ".join(w["n"] for w in words)
            wer = jiwer.wer(" ".join(norm(w) for w in lyrics.split() if norm(w)), hyp or "x")
            total = duration(t)
            lines, cover, weak = align(song, words, total)
            score = wer + 0.02 * len(weak)
            rep["takes"][os.path.basename(t)] = {"wer": round(wer, 3), "cover": round(cover, 3), "weak": weak}
            print(f"{song['id']} {os.path.basename(t)} WER {wer:.2f} couverture {cover:.0%} lignes faibles {weak}", flush=True)
            if best is None or score < best[0]:
                best = (score, t, lines, wer, total, weak)
        _, t, lines, wer, total, weak = best
        rep.update(best=os.path.basename(t), wer=round(wer, 3), weak=weak)
        report[song["id"]] = rep
        mp3 = os.path.join(PUB, f"{song['id']}.mp3")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", t, "-af", "loudnorm=I=-16:TP=-1.5",
                        "-codec:a", "libmp3lame", "-b:a", "128k", mp3], check=True)
        os.makedirs(os.path.join(HERE, "timings"), exist_ok=True)
        json.dump({"duration": round(total, 2), "lines": lines},
                  open(os.path.join(HERE, "timings", f"{song['id']}.json"), "w"), ensure_ascii=False)
        json.dump(report, open(rep_path, "w"), ensure_ascii=False, indent=1)
    build_catalog(songs)


def build_catalog(songs):
    """Assemble public/canzoni/canzoni.json : métadonnées + horodatages."""
    cat = []
    for n, song in enumerate(songs, 1):
        tp = os.path.join(HERE, "timings", f"{song['id']}.json")
        if not os.path.exists(tp):
            continue
        tm = json.load(open(tp))
        cat.append({k: song[k] for k in ("id", "title", "title_fr", "level", "theme", "grammar", "voice")}
                   | {"n": n, "audio": f"/canzoni/{song['id']}.mp3", "duration": tm["duration"],
                      "vocab": [{"it": a, "fr": b} for a, b in song["vocab"]], "lines": tm["lines"]})
    # Même fichier pour le site (servi) et l'app Flutter (embarqué).
    for dest in (PUB, os.path.join(ROOT, "leggendo_app", "assets", "canzoni")):
        os.makedirs(dest, exist_ok=True)
        json.dump({"version": 1, "songs": cat}, open(os.path.join(dest, "canzoni.json"), "w"),
                  ensure_ascii=False, separators=(",", ":"))
    print(f"catalogue : {len(cat)} chansons -> public/canzoni/canzoni.json")


if __name__ == "__main__":
    main()
