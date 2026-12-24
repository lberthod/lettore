# Publier Leggendo sur Google Play

## 1. Une seule fois

1. Ouvrir le compte sur https://play.google.com/console (25 $), vérifier son identité, puis créer le profil de paiement.
2. Mettre en ligne la page https://leggendo.fr/confidentialite à jour (section 5, « Application mobile »).
3. Créer la clé de publication, depuis la racine du dépôt :

   ```bash
   bash leggendo_app/tool/crea_chiave.sh
   ```

   Garder `~/.leggendo-cles/leggendo-upload.jks` et le mot de passe dans un gestionnaire de mots de passe. Ne jamais les commiter.

## 2. Construire le fichier à envoyer

```bash
cd leggendo_app && flutter build appbundle --release
```

Résultat : `build/app/outputs/bundle/release/app-release.aab`. Sans clé, il est signé en mode test et Google le refuse.
Ne pas ajouter `PREMIUM_UNLOCKED=true` : tout serait débloqué pour tout le monde.

À chaque nouvel envoi, augmenter le nombre après le `+` dans `pubspec.yaml` (`1.0.0+1`, puis `1.0.1+2`).

## 3. Dans la Play Console

1. Créer l'application « Leggendo », accepter la signature par Google Play.
2. Remplir la fiche et les questionnaires avec `FICHE.md`.
3. Envoyer le `.aab` en **test interne**, puis créer le produit `fr.leggendo.premium`.
4. Ajouter son adresse aux testeurs de licence et faire un achat test, puis « Restaurer un achat ».
5. Lancer le **test fermé**. Un compte personnel créé après le 13 novembre 2023 doit réunir au moins 12 testeurs, inscrits 14 jours d'affilée ; en viser 15.
6. Demander l'accès à la production, puis publier.

L'app installée par câble a une autre signature : il faut la désinstaller avant d'installer celle de Google Play, et la progression du téléphone peut être perdue.
