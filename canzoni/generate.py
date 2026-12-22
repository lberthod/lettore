"""Génère les chansons de canzoni/songs.json avec ACE-Step 1.5 (MLX, local).

Usage : ~/ai-video/ace-step-1.5/.venv/bin/python canzoni/generate.py [id ...] [--seeds N]
Sortie : canzoni/raw/<id>/<seed>.wav (N prises par chanson, la meilleure est
choisie ensuite par align.py selon le WER Whisper). Incrémental : une prise
déjà présente n'est pas régénérée.
"""
import glob, json, os, shutil, sys, time

ACE = os.path.expanduser("~/ai-video/ace-step-1.5")
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, ACE)
os.chdir(ACE)
os.environ.setdefault("ACESTEP_LM_BACKEND", "mlx")
os.environ.setdefault("TOKENIZERS_PARALLELISM", "false")

from acestep.handler import AceStepHandler
from acestep.llm_inference import LLMHandler
from acestep.inference import GenerationParams, GenerationConfig, generate_music

SEEDS_PER_SONG = 2
args = [a for a in sys.argv[1:] if not a.startswith("--")]
if "--seeds" in sys.argv:
    SEEDS_PER_SONG = int(sys.argv[sys.argv.index("--seeds") + 1])
    args = [a for a in args if a != str(SEEDS_PER_SONG)]

songs = json.load(open(os.path.join(HERE, "songs.json")))
if args:
    songs = [s for s in songs if s["id"] in args]


def lyrics_of(song):
    blocks = []
    for sec in song["sections"]:
        blocks.append(f"[{sec['tag']}]\n" + "\n".join(l[0] for l in sec["lines"]))
    return "\n\n".join(blocks)


def duration_of(song):
    n = sum(len(s["lines"]) for s in song["sections"])
    return int(min(150, max(60, n * 8 * 60 / song["bpm"] + 24)))


dit = AceStepHandler()
msg, ok = dit.initialize_service(project_root=ACE, config_path="acestep-v15-turbo", device="auto", use_mlx_dit=True)
assert ok, msg
llm = LLMHandler()
msg, ok = llm.initialize(checkpoint_dir=os.path.join(ACE, "checkpoints"), lm_model_path="acestep-5Hz-lm-1.7B", backend="mlx", device="auto")
assert ok, msg

for i, song in enumerate(songs, 1):
    out = os.path.join(HERE, "raw", song["id"])
    os.makedirs(out, exist_ok=True)
    base = 1000 + sum(map(ord, song["id"]))
    seeds = [base + k for k in range(SEEDS_PER_SONG)]
    todo = [s for s in seeds if not os.path.exists(os.path.join(out, f"{s}.wav"))]
    if not todo:
        continue
    t0 = time.time()
    voice = "female vocal" if song["voice"] == "female" else "male vocal"
    params = GenerationParams(
        caption=f"{song['style']}, italian lyrics, {voice}, lead vocal upfront in the mix, words clearly articulated",
        lyrics=lyrics_of(song),
        instrumental=False,
        vocal_language="it",
        bpm=song["bpm"],
        timesignature="4",
        duration=duration_of(song),
        inference_steps=8,
        use_cot_caption=False,
        use_cot_language=False,
    )
    tmp = os.path.join(out, "_tmp")
    shutil.rmtree(tmp, ignore_errors=True)
    for seed in todo:
        config = GenerationConfig(batch_size=1, use_random_seed=False, seeds=[seed], audio_format="wav")
        res = generate_music(dit, llm, params, config, save_dir=tmp)
        if not res.success:
            print("ERREUR", song["id"], seed, res.error, flush=True)
            continue
        shutil.move(res.audios[0]["path"], os.path.join(out, f"{seed}.wav"))
    shutil.rmtree(tmp, ignore_errors=True)
    json.dump({"lyrics": lyrics_of(song), "duration": duration_of(song), "seeds": seeds},
              open(os.path.join(out, "meta.json"), "w"), ensure_ascii=False, indent=1)
    print(f"[{i}/{len(songs)}] {song['id']} — {len(todo)} prise(s) en {time.time() - t0:.0f} s", flush=True)

print("FIN GENERATION")
