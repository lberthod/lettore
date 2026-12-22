/// Adresse des MP3 pré-générés (tts_v2/out/audio, à publier sur le VPS).
///
/// Arborescence : `<base>/<textId>/<n>.mp3` et
/// `<base>/books/<livre>/<livre>-<chapitre>/<n>.mp3`, avec en option
/// `<n>.json` (temps de chaque mot pour le surlignage).
/// Vide = voix du système uniquement.
const audioBaseUrl = String.fromEnvironment(
  'AUDIO_BASE_URL',
  defaultValue: 'https://leggendo.fr/audio-v2',
);

/// Site qui sert l'audio des chansons CantaLingua (`<base>/canzoni/<id>.mp3`).
const songsBaseUrl = String.fromEnvironment(
  'SONGS_BASE_URL',
  defaultValue: 'https://leggendo.fr',
);
