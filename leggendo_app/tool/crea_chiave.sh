#!/usr/bin/env bash
# Crée la clé de publication Google Play. À lancer une seule fois, soi-même :
# le mot de passe est demandé ici et n'est affiché nulle part.
#   bash leggendo_app/tool/crea_chiave.sh
set -euo pipefail
cd "$(dirname "$0")/../android"
KEYTOOL="${KEYTOOL:-/opt/homebrew/opt/openjdk@17/bin/keytool}"
DIR="${LEGGENDO_KEY_DIR:-$HOME/.leggendo-cles}"
STORE="$DIR/leggendo-upload.jks"
PROPS="${LEGGENDO_KEY_PROPS:-key.properties}"

if [ -e "$STORE" ] || [ -e "$PROPS" ]; then
  echo "Une clé existe déjà ($STORE ou $PROPS). Rien n'a été modifié."; exit 1
fi
echo "Choisissez un mot de passe : 12 caractères au moins, lettres, chiffres et - _ . seulement."
read -r -s -p "Mot de passe : " PASS; echo
read -r -s -p "Encore une fois : " PASS2; echo
[ "$PASS" = "$PASS2" ] || { echo "Les deux ne correspondent pas."; exit 1; }
[[ "$PASS" =~ ^[A-Za-z0-9._-]{12,}$ ]] || { echo "Mot de passe trop court ou caractère non accepté."; exit 1; }

umask 077
mkdir -p "$DIR"
export PASS
"$KEYTOOL" -genkeypair -keystore "$STORE" -storetype PKCS12 -alias upload \
  -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Leggendo" \
  -storepass:env PASS -keypass:env PASS
printf 'storeFile=%s\nstorePassword=%s\nkeyAlias=upload\nkeyPassword=%s\n' \
  "$STORE" "$PASS" "$PASS" > "$PROPS"

echo
echo "Clé créée : $STORE"
echo "À faire maintenant : copiez ce fichier et le mot de passe dans votre gestionnaire de mots de passe."
