"""Backends TTS locaux pour tts_v2 (aucun appel réseau hors téléchargement
initial des poids depuis Hugging Face). Chaque backend expose
  synth(text) -> (np.ndarray float32 mono, sample_rate)
Import paresseux : chaque modèle vit dans son propre venv (tts_v2/envs/<nom>).
"""
import os
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))


def pick_device():
    import torch
    if torch.backends.mps.is_available():
        return "mps"
    return "cpu"


def max_tokens_for(texts, hz=12):
    """Plafond de génération (codes audio à 12 Hz) : sans lui, une phrase qui
    « oublie » de s'arrêter fait tourner tout le lot jusqu'à 4096 codes (~5 min).
    Base : 8 caractères/s au plus lent, marge x1,6, minimum 4 s."""
    longest = max(len(t) for t in texts)
    return int(max(4.0, longest / 8.0) * hz * 1.6) + 24


class Kokoro:
    name = "kokoro"
    def __init__(self, voice="if_sara", device=None, speed=1.0):
        from kokoro import KPipeline
        self.voice, self.speed = voice, speed
        self.pipe = KPipeline(lang_code="i", repo_id="hexgrad/Kokoro-82M",
                              device=device or pick_device())
    def synth(self, text):
        chunks = [np.asarray(a, dtype=np.float32) for _, _, a in
                  self.pipe(text, voice=self.voice, speed=self.speed)]
        return np.concatenate(chunks) if chunks else np.zeros(0, np.float32), 24000


class Qwen:
    """mode=custom : voix préréglée (speaker=Serena, Ryan, ...).
    mode=design : VoiceDesign (instruct = description de la voix).
    mode=clone  : modèle Base + clip de référence (ref_wav/ref_text), p. ex.
                  produit une fois par VoiceDesign -> voix fixe et stable."""
    name = "qwen"
    def __init__(self, mode="custom", speaker="Serena", size="1.7B", instruct=None,
                 ref_wav=None, ref_text=None, device=None, dtype="bfloat16"):
        import torch
        from qwen_tts import Qwen3TTSModel
        repo = {"custom": f"Qwen/Qwen3-TTS-12Hz-{size}-CustomVoice",
                "design": "Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign",
                "clone": f"Qwen/Qwen3-TTS-12Hz-{size}-Base"}[mode]
        dev = device or pick_device()
        self.mode, self.speaker, self.instruct = mode, speaker, instruct
        self.model = Qwen3TTSModel.from_pretrained(
            repo, device_map=dev, dtype=getattr(torch, dtype), attn_implementation="sdpa")
        self.prompt = None
        if mode == "clone":
            self.prompt = self.model.create_voice_clone_prompt(ref_audio=ref_wav, ref_text=ref_text)
    def synth(self, text):
        if self.mode == "custom":
            wavs, sr = self.model.generate_custom_voice(text=text, language="Italian",
                                                        speaker=self.speaker, instruct=self.instruct or "")
        elif self.mode == "design":
            wavs, sr = self.model.generate_voice_design(text=text, language="Italian",
                                                        instruct=self.instruct)
        else:
            wavs, sr = self.model.generate_voice_clone(text=text, language="Italian",
                                                       voice_clone_prompt=self.prompt,
                                                       max_new_tokens=max_tokens_for([text]))
        return np.asarray(wavs[0], dtype=np.float32), sr

    def synth_batch(self, texts):
        n = len(texts)
        if self.mode == "custom":
            wavs, sr = self.model.generate_custom_voice(text=texts, language=["Italian"] * n,
                                                        speaker=[self.speaker] * n,
                                                        instruct=[self.instruct or ""] * n)
        elif self.mode == "clone":
            wavs, sr = self.model.generate_voice_clone(text=texts, language=["Italian"] * n,
                                                       voice_clone_prompt=self.prompt,
                                                       max_new_tokens=max_tokens_for(texts))
        else:
            return [self.synth(t) for t in texts]
        return [(np.asarray(w, dtype=np.float32), sr) for w in wavs]


class Magpie:
    name = "magpie"
    def __init__(self, speaker_index=4, device=None):
        from nemo.collections.tts.models import MagpieTTSModel
        self.model = MagpieTTSModel.from_pretrained("nvidia/magpie_tts_multilingual_357m")
        self.model.eval().to(device or pick_device())
        self.spk = speaker_index
    def synth(self, text):
        import torch
        with torch.inference_mode():
            audio, alen = self.model.do_tts(text, language="it", apply_TN=False,
                                            speaker_index=self.spk)
        a = audio[0, : int(alen[0])].float().cpu().numpy()
        return a, int(self.model.sample_rate)


def synth_batch(be, texts):
    if hasattr(be, "synth_batch") and len(texts) > 1:
        return be.synth_batch(texts)
    return [be.synth(t) for t in texts]


def make_backend(spec):
    """spec ex. 'kokoro:if_sara', 'qwen:custom:Serena', 'qwen:clone:<ref.wav>',
    'magpie:4'."""
    parts = spec.split(":")
    if parts[0] == "kokoro":
        return Kokoro(voice=parts[1] if len(parts) > 1 else "if_sara")
    if parts[0] == "qwen":
        mode = parts[1]
        if mode == "custom":
            return Qwen("custom", speaker=parts[2], size=parts[3] if len(parts) > 3 else "1.7B")
        if mode == "clone":
            ref = parts[2]
            txt = open(os.path.splitext(ref)[0] + ".txt", encoding="utf-8").read().strip()
            return Qwen("clone", ref_wav=ref, ref_text=txt, size=parts[3] if len(parts) > 3 else "1.7B")
    if parts[0] == "magpie":
        return Magpie(int(parts[1]) if len(parts) > 1 else 4)
    raise ValueError(spec)


# ---------- post-traitement / contrôle qualité ----------

def postprocess(a, sr, thresh_db=-45, pad_s=0.12):
    """Coupe silence initial/final (garde pad_s). Renvoie audio + infos."""
    a = np.asarray(a, dtype=np.float32)
    if a.size == 0:
        return a, {"empty": True}
    fl = int(sr * 0.02)
    n = len(a) // fl
    if n < 2:
        return a, {}
    rms = np.sqrt((a[: n * fl].reshape(n, fl) ** 2).mean(1) + 1e-12)
    db = 20 * np.log10(rms)
    sp = np.where(db > thresh_db)[0]
    if sp.size == 0:
        return a, {"silent": True}
    lead = sp[0] * 0.02
    tail = (n - 1 - sp[-1]) * 0.02
    s = max(0, sp[0] * fl - int(pad_s * sr))
    e = min(len(a), (sp[-1] + 1) * fl + int(pad_s * sr))
    # plus long silence interne (indice d'hallucination / coupure)
    gaps = np.diff(sp) - 1
    max_gap = float(gaps.max() * 0.02) if gaps.size else 0.0
    peak = float(np.abs(a).max())
    out = a[s:e]
    if peak > 0.99:
        out = out / peak * 0.95
    return out, {"lead_s": round(lead, 2), "tail_s": round(tail, 2), "max_gap_s": round(max_gap, 2)}


def qc_flags(text, dur, info):
    """Défauts détectables automatiquement. Débit italien lu ~13-17 car./s."""
    flags = []
    n = max(1, len(text))
    cps = n / dur if dur > 0 else 0
    if dur < 0.3:
        flags.append("vide/trop court")
    elif cps < 7:
        flags.append(f"trop long ({cps:.1f} car/s, hallucination ?)")
    elif cps > 25:
        flags.append(f"trop court ({cps:.1f} car/s, mots sautés ?)")
    # silences initial/final : coupés automatiquement par postprocess(),
    # donc non bloquants (info conservée dans metrics.json du bench).
    if info.get("max_gap_s", 0) > 0.8:
        flags.append(f"pause interne {info['max_gap_s']}s")
    return flags, round(cps, 1)


def write_mp3(a, sr, path):
    import subprocess
    import soundfile as sf
    import tempfile
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix=".wav", delete=False) as t:
        sf.write(t.name, a, sr)
        tmp = t.name
    tmp_out = path + ".part.mp3"
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-ac", "1", "-ar", "24000",
                    "-codec:a", "libmp3lame", "-b:a", "64k", tmp_out], check=True)
    os.replace(tmp_out, path)  # écriture atomique
    os.unlink(tmp)
