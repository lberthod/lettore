#!/usr/bin/env python3
"""Génère les 6 phrases-test pour une voix et mesure vitesse / défauts.
Usage : <venv>/bin/python tts_v2/bench.py <spec> <dossier_sortie_nom> [--n-est 18507]
Écrit tts_v2/samples/<nom>/<n>.mp3 et tts_v2/samples/<nom>/metrics.json"""
import json, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from tts_backends import make_backend, postprocess, qc_flags, write_mp3, HERE

from phrases import PHRASES

spec, name = sys.argv[1], sys.argv[2]
n_est = 18507
outdir = os.path.join(HERE, "samples", name)
t0 = time.time(); be = make_backend(spec); load_s = time.time() - t0
be.synth("Ciao, come stai?")  # échauffement (compilation MPS)
rows = []
for i, txt in enumerate(PHRASES, 1):
    t = time.time(); a, sr = be.synth(txt); gen = time.time() - t
    raw_dur = len(a) / sr
    a, info = postprocess(a, sr)
    dur = len(a) / sr
    flags, cps = qc_flags(txt, dur, info)
    write_mp3(a, sr, os.path.join(outdir, f"{i}.mp3"))
    rows.append({"n": i, "gen_s": round(gen, 2), "raw_dur_s": round(raw_dur, 2), "dur_s": round(dur, 2),
                 "rtf": round(gen / max(raw_dur, 1e-3), 3), "cps": cps, "flags": flags, **info})
    print(rows[-1], flush=True)
mean_gen = sum(r["gen_s"] for r in rows) / len(rows)
res = {"spec": spec, "load_s": round(load_s, 1), "mean_gen_s": round(mean_gen, 2),
       "rtf": round(sum(r["gen_s"] for r in rows) / sum(r["raw_dur_s"] for r in rows), 3),
       "est_hours_12000": round(mean_gen * 12000 / 3600, 1),
       "est_hours_catalog": round(mean_gen * n_est / 3600, 1), "rows": rows}
json.dump(res, open(os.path.join(outdir, "metrics.json"), "w"), indent=1, ensure_ascii=False)
print("RESULT", json.dumps({k: v for k, v in res.items() if k != "rows"}))
