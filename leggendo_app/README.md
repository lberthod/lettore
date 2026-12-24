# Leggendo — app mobile (Flutter, iOS et Android)

Lire en italien avec traduction au toucher, audio phrase par phrase, quiz et révision des mots.
Gratuit, sans compte, hors ligne : tout le catalogue est embarqué, les progrès restent sur l'appareil.

## Démarrer

```bash
./tool/sync_content.sh      # copie ../src/texts et ../src/books dans assets/content
flutter pub get
flutter run                 # simulateur iOS ou appareil
flutter test
```

Le catalogue n'est pas versionné ici (`assets/content/` est ignoré) : il vient du site,
relancer `sync_content.sh` après toute modification des textes.

## Écrans

- **Oggi** : objectif du jour, série de jours, mots à réviser, « Riprendi », sélection du jour au niveau choisi, Classici.
- **Biblioteca** : 466 textes filtrables (niveau, genre, thème, non lus, recherche) et 16 livres (Classici).
- **Lecteur** : toucher un mot → traduction + phrase traduite + écoute + ⭐ ; traduction sous chaque paragraphe ;
  lecture audio continue avec surlignage de la phrase et du mot, vitesse 0,75–1,15× ; reprise à la dernière phrase ;
  quiz, « marquer comme lu », chapitre suivant.
- **Parole** : mots sauvegardés, révision espacée (boîtes de Leitner 0/1/3/7/16/35/90 jours).
- **Réglages** : niveau, objectif, thème clair/sombre, cache audio.

## Audio

Pour chaque phrase, `lib/audio/reader_audio.dart` cherche dans l'ordre :

1. le MP3 en cache local ;
2. `AUDIO_BASE_URL/<texte>/<n>.mp3` (par défaut `https://leggendo.fr/audio-v2`), mis en cache ;
3. la voix italienne du système (repli, toujours disponible hors ligne).

`<n>` est l'index plat de la phrase, découpée comme sur le site (`ReadingDoc.splitSentences`),
identique au script `../tts_v2/extract_sentences.py`. Un `<n>.json` optionnel
(`[{"w","s","e"}]`) active le surlignage mot à mot sur la voix studio.

```bash
flutter run --dart-define=AUDIO_BASE_URL=http://localhost:8000   # tester des MP3 locaux
```

## Build Android

Nécessite un JDK 17 (absent sur ce Mac au 18 déc. 2026) : `brew install --cask temurin@17`.

## Démo et version complète

Achat unique à vie (`fr.leggendo.premium`, non consommable, 5 CHF ou palier le plus proche), via
`in_app_purchase` (StoreKit / Play Billing), avec « Restaurer ». Règles dans `lib/premium/premium.dart` (`Access`) :

| Démo | Version complète |
|---|---|
| Tous les textes A1 + 10 « assaggi » par niveau A2–C2 | 466 textes |
| 2 premiers chapitres de chaque Classico | Classici complets |
| 100 mots gardés, 8 chansons, decks Primi passi, Essenziali A1, voyages et cuisine, 15 recherches Dizionario / jour | Impara complet, Dizionario, conjugaisons, mots illimités |

Le produit doit être créé avec cet identifiant dans App Store Connect et la Play Console.
L'achat est mémorisé localement (pas de serveur de vérification des reçus).
En debug, la page Premium propose « Simuler l'achat ».

## Impara et Dizionario

- `tool/build_decks.py` → `assets/learn/decks.json` (decks Essenziali A1–C2 et 14 thèmes, tirés des textes).
- `lib/learn/` : SM-2 type Anki, file du jour, 15 nouvelles cartes/jour ; exercices QCM, IT→FR, FR→IT écrit, écoute, phrase à trous.
- `lib/dictionary/` : dictionnaire du site embarqué (11 368 lemmes, 2 507 verbes, 39 208 formes), chargé par shard.
