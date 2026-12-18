#!/usr/bin/env python3
"""Construit compare.html (statique, chemins relatifs) depuis samples/*/metrics.json + asr.json."""
import html, json, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from phrases import PHRASES

N_CATALOG = json.load(open(os.path.join(HERE, "out/sentences.json")))["counts"]["speakable"] if os.path.exists(os.path.join(HERE, "out/sentences.json")) else 18507
QWEN_BATCH_S = 1.16  # s/phrase mesuré en lots de 12 (voix giulia, MPS)

MODELS = {
 "kokoro": ("Kokoro-82M", "Apache-2.0", "https://huggingface.co/hexgrad/Kokoro-82M", "82 M param. (~0,6 Go avec toutes les voix)",
            "Voix italiennes natives mais notées C (1-10 h de données) ; phonémisation espeak-ng."),
 "qwen17_custom": ("Qwen3-TTS 1.7B CustomVoice", "Apache-2.0", "https://huggingface.co/Qwen/Qwen3-TTS-12Hz-1.7B-CustomVoice",
                   "1,7 B (~8,4 Go en cache)", "Voix préréglées chinoises/anglaises/japonaises/coréennes : aucune voix italienne native."),
 "qwen17_design": ("Qwen3-TTS 1.7B VoiceDesign → Base (voix figée)", "Apache-2.0", "https://huggingface.co/Qwen/Qwen3-TTS-12Hz-1.7B-Base",
                   "1,7 B (~8,5 Go Base + VoiceDesign pour créer la voix une fois)",
                   "Voix italienne native décrite en texte (VoiceDesign), puis clonée par le modèle Base pour rester identique sur tout le catalogue."),
 "magpie": ("NVIDIA Magpie TTS Multilingual 357M", "NVIDIA Open Model License (usage commercial autorisé)",
            "https://huggingface.co/nvidia/magpie_tts_multilingual_357m", "357 M (~3,5 Go avec codec)",
            "5 voix anglaises seulement ; NeMo conçu pour GPU NVIDIA, très lent sur Mac."),
}

def fam(v):
    for k in MODELS:
        if v.startswith(k):
            return k

voices = sorted(d for d in os.listdir(os.path.join(HERE, "samples"))
                if d != "chatterbox_old" and os.path.exists(os.path.join(HERE, "samples", d, "metrics.json")))
order = ["qwen17_design_giulia", "qwen17_design_marco", "kokoro_if_sara", "kokoro_im_nicola",
         "qwen17_custom_serena", "qwen17_custom_ryan", "magpie_sofia"]
voices = [v for v in order if v in voices] + [v for v in voices if v not in order]
M = {v: json.load(open(os.path.join(HERE, "samples", v, "metrics.json"))) for v in voices}
A = {v: (json.load(open(os.path.join(HERE, "samples", v, "asr.json"))) if os.path.exists(os.path.join(HERE, "samples", v, "asr.json")) else {}) for v in voices}
old_txt = json.load(open(os.path.join(HERE, "samples/chatterbox_old/texts.json")))
e = html.escape

def h(s): return f"{s:.1f} h"

rows = []
for v in voices:
    m, f = M[v], MODELS[fam(v)]
    wer = [r["wer"] for r in A[v].values()]
    est = h(m["mean_gen_s"] * N_CATALOG / 3600)
    if v.startswith(("qwen17_design", "qwen17_custom")):
        est += f" (séquentiel) / <b>{h(QWEN_BATCH_S * N_CATALOG / 3600)}</b> en lots de 12"
    flags = sorted({fl for r in m["rows"] for fl in r["flags"]})
    rows.append(f"<tr><td><b>{e(v)}</b></td><td><a href='{f[2]}'>{e(f[0])}</a></td><td>{e(f[1])}</td><td>{e(f[3])}</td>"
                f"<td>{m['mean_gen_s']:.2f} s</td><td>{m['rtf']:.2f}</td><td>{h(m['mean_gen_s']*12000/3600)}</td><td>{est}</td>"
                f"<td>{(sum(wer)/len(wer)*100 if wer else 0):.1f} %</td><td>{e(', '.join(flags) or 'aucun')}</td><td>{e(f[4])}</td></tr>")

grid = []
for i, p in enumerate(PHRASES, 1):
    cells = []
    for v in voices:
        r = M[v]["rows"][i - 1]
        a = A[v].get(str(i), {})
        warn = " ⚠" if a.get("wer", 0) > 0.05 else ""
        cells.append(f"<td><audio controls preload='none' src='samples/{v}/{i}.mp3'></audio>"
                     f"<div class='m'>{r['dur_s']} s · gen {r['gen_s']} s · WER {a.get('wer',0)*100:.0f} %{warn}</div>"
                     + (f"<div class='m'>Whisper : {e(a['hyp'])}</div>" if warn else "") + "</td>")
    old = ""
    if i <= 2:
        old = (f"<audio controls preload='none' src='samples/chatterbox_old/ref{i}.mp3'></audio>"
               f"<div class='m'>(autre phrase) {e(old_txt[f'ref{i}'])}</div>")
    else:
        old = "<span class='m'>—</span>"
    grid.append(f"<tr><th>{i}. {e(p)}</th>{''.join(cells)}<td>{old}</td></tr>")

test_audio = ""
sent = os.path.join(HERE, "out/sentences.json")
if os.path.exists(os.path.join(HERE, "out/audio/a_scuola/0.mp3")):
    s = json.load(open(sent))["texts"]["a_scuola"]
    test_audio = "".join(f"<li>{e(t)}<br><audio controls preload='none' src='out/audio/a_scuola/{n}.mp3'></audio></li>"
                         for n, t in enumerate(s[:4]))

page = f"""<!doctype html><html lang="fr"><meta charset="utf-8"><title>Leggendo — comparaison TTS v2</title>
<style>body{{font:14px system-ui,sans-serif;margin:20px;max-width:1800px}}table{{border-collapse:collapse;margin:12px 0}}
td,th{{border:1px solid #ccc;padding:6px;vertical-align:top}}th{{text-align:left;background:#f6f6f6;max-width:260px}}
audio{{width:210px;height:32px}}.m{{color:#666;font-size:11px;max-width:220px}}.reco{{background:#eef7ee;border:1px solid #9c9;padding:10px 14px}}</style>
<h1>Leggendo — choix du TTS italien local (v2)</h1>
<div class="reco"><b>Recommandation : Qwen3-TTS 1.7B, voix « giulia » (VoiceDesign → figée par le modèle Base), Apache-2.0.</b><br>
C'est la seule option à la fois italienne native, naturelle et identique d'une phrase à l'autre : la voix est décrite en texte (aucune personne réelle clonée) puis figée par un clip de référence. Intelligibilité Whisper : WER ~1 %.<br>
Coût : RTF 0,6 en séquentiel et ~0,18 en lots de 12 sur MPS, soit environ {h(QWEN_BATCH_S * N_CATALOG / 3600)} pour les {N_CATALOG} phrases du catalogue (une nuit).<br>
Plan B : Kokoro (if_sara / im_nicola). Il est 10 à 15 fois plus rapide (~2 h) et sans défaut détecté, mais ses voix italiennes sont notées C par leur auteur et la prosodie est plus plate. Qwen CustomVoice n'a pas de voix italienne native. Magpie est écarté : voix anglaises seulement et ~170 h sur Mac.<br>
<i>Les mesures sont automatiques (durée, débit, silences, WER Whisper). Le choix final doit se faire à l'écoute du tableau ci-dessous.</i></div>
<h2>Modèles et mesures</h2>
<table><tr><th>Voix</th><th>Modèle (fiche)</th><th>Licence</th><th>Taille</th><th>Gén. moy./phrase</th><th>RTF</th><th>12 000 phrases</th><th>Catalogue ({N_CATALOG} phrases)</th><th>WER Whisper</th><th>Défauts auto</th><th>Remarque</th></tr>
{''.join(rows)}
<tr><td><b>chatterbox_old</b></td><td><a href="https://huggingface.co/ResembleAI/chatterbox">Chatterbox multilingue</a> (voix actuelle)</td><td>MIT</td><td>~0,5 B</td><td colspan="7">Référence : 2 MP3 existants de public/audio (phrases différentes).</td></tr></table>
<h2>Écoute : phrase × voix</h2>
<table><tr><th>Phrase</th>{''.join(f'<th>{e(v)}</th>' for v in voices)}<th>Ancienne voix Chatterbox</th></tr>{''.join(grid)}</table>
<h2>Test de generate.py (a_scuola, voix recommandée, nombres en lettres)</h2><ol start="0">{test_audio}</ol>
<p class="m">Mac M5 Pro, MPS, bf16 (Qwen) / fp32 (Kokoro, Magpie). Débit « normal » : 12 à 18 caractères/s. RTF = temps de calcul / durée audio. Généré par build_compare.py.</p>
</html>"""
open(os.path.join(HERE, "compare.html"), "w", encoding="utf-8").write(page)
print("ok compare.html", len(page))
