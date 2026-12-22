#!/bin/zsh
# Génération complète du catalogue, relancée automatiquement si le processus
# est tué (reprise incrémentale via le manifeste). Ctrl-C deux fois pour arrêter.
cd "$(dirname "$0")/.."
LOG=tts_v2/logs/full-2026-12-18.log
for i in {1..500}; do
  caffeinate -i tts_v2/envs/qwen/bin/python -u tts_v2/generate.py --align --max-per-run 800 "$@" >> $LOG 2>&1
  code=$?
  grep -q "^Termin" <(tail -3 $LOG) && { echo "Génération terminée."; exit 0; }
  [ $code -eq 130 ] && exit 130
  [ $code -eq 75 ] && continue
  echo "$(date '+%d/%m %H:%M') arrêt (code $code), relance $i" | tee -a $LOG
  sleep 10
done
