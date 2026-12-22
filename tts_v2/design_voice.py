#!/usr/bin/env python3
"""Crée une voix italienne de référence avec Qwen3-TTS VoiceDesign (description
textuelle, aucune personne réelle clonée), à figer ensuite via le modèle Base
(spec 'qwen:clone:tts_v2/voices/<nom>.wav').
Usage : envs/qwen/bin/python design_voice.py <nom> "<description>" [seed]"""
import os, sys
import soundfile as sf
import torch
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from tts_backends import Qwen, postprocess, HERE

REF_TEXT = ("Buongiorno a tutti. Oggi leggiamo insieme una breve storia: "
            "ascoltate con attenzione, e ripetete ogni frase con calma.")
name, desc = sys.argv[1], sys.argv[2]
seed = int(sys.argv[3]) if len(sys.argv) > 3 else 0
torch.manual_seed(seed)
q = Qwen("design", instruct=desc)
a, sr = q.synth(REF_TEXT)
a, _ = postprocess(a, sr)
out = os.path.join(HERE, "voices", name)
sf.write(out + ".wav", a, sr)
open(out + ".txt", "w", encoding="utf-8").write(REF_TEXT)
print("ok", out + ".wav", len(a) / sr)
