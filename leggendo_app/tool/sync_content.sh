#!/usr/bin/env bash
# Copie le catalogue du site (src/texts, src/books) dans les assets Flutter.
# À relancer après chaque modification des textes côté web.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=..
rm -rf assets/content && mkdir -p assets/content/texts assets/content/books
cp "$ROOT"/src/texts/*.json assets/content/texts/
for d in "$ROOT"/src/books/*/; do
  id=$(basename "$d"); mkdir -p "assets/content/books/$id"; cp "$d"*.json "assets/content/books/$id/"
done
cp "$ROOT"/src/books/index.json assets/content/books/index.json
# Dictionnaire (Dizionario + conjugaisons) : copié tel quel, chargé par shard.
mkdir -p assets/content/dictionary
cp "$ROOT"/src/dictionary/*.json assets/content/dictionary/
for sub in lemmas conjugations word-index; do
  mkdir -p "assets/content/dictionary/$sub"; cp "$ROOT/src/dictionary/$sub/"*.json "assets/content/dictionary/$sub/"
done
echo "Contenu synchronisé : $(ls assets/content/texts | wc -l) textes, $(ls -d assets/content/books/*/ | wc -l) livres, dictionnaire $(du -sh assets/content/dictionary | cut -f1)"
