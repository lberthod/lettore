import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import 'package:wakelock_plus/wakelock_plus.dart';

import '../config.dart';
import '../models.dart';

class WordTiming {
  final String word;
  final double start;
  final double end;
  const WordTiming(this.word, this.start, this.end);
}

/// Associe les temps de l'aligneur (mots séparés par des espaces, ponctuation
/// incluse, mots éventuellement manquants) aux mots de l'app (tokens commençant
/// par une lettre). Renvoie, pour chaque rang de mot de l'app, son début en
/// secondes, ou null s'il n'a pas pu être retrouvé.
List<double?> alignTimingsToWords(String display, List<WordTiming> timings) {
  String letters(String w) =>
      w.toLowerCase().replaceAll(RegExp(r'[^\p{L}]', unicode: true), '');
  final appWords = RegExp(
    r"\p{L}[\p{L}'’-]*",
    unicode: true,
  ).allMatches(display).map((m) => letters(m.group(0)!)).toList();
  final keys = [for (final t in timings) letters(t.word)];
  final out = List<double?>.filled(appWords.length, null);
  var j = 0;
  for (var k = 0; k < appWords.length; k++) {
    // l'aligneur peut fusionner (« po' ») ou sauter un mot : petite fenêtre
    for (var t = j; t < timings.length && t < j + 4; t++) {
      if (keys[t].isNotEmpty &&
          (keys[t] == appWords[k] ||
              keys[t].startsWith(appWords[k]) ||
              appWords[k].startsWith(keys[t]))) {
        out[k] = timings[t].start;
        j = t + 1;
        break;
      }
    }
  }
  return out;
}

enum VoiceSource { none, studio, system }

/// Lecture phrase par phrase d'un document.
///
/// Pour chaque phrase : MP3 pré-généré (cache local, sinon téléchargé depuis
/// [audioBaseUrl]), et à défaut la synthèse vocale du système. Les MP3 sont
/// gardés en cache : un texte écouté une fois se réécoute hors ligne.
class ReaderAudio extends ChangeNotifier {
  final ReadingDoc doc;
  final List<Sentence> _sentences;

  ReaderAudio(this.doc)
    : _sentences = doc.sentences.where((s) => s.speakable).toList() {
    _playerSub = _player.playerStateStream.listen((st) {
      if (st.processingState != ProcessingState.completed) {
        _followPlayer();
      } else if (_usingPlayer && _started) {
        _started = false; // une seule fin par phrase
        _onSentenceDone();
      }
    });
    _posSub = _player.positionStream.listen(_onPosition);
  }

  final AudioPlayer _player = AudioPlayer();
  FlutterTts get _tts => SystemVoice.tts;
  StreamSubscription? _playerSub;
  StreamSubscription? _posSub;
  bool _usingPlayer = false;
  bool _remoteMissing = false;

  /// Après une panne réseau, on laisse passer un moment avant de réessayer.
  DateTime? _offlineUntil;

  /// La phrase en cours a bien été lancée dans le lecteur.
  bool _started = false;
  int _session = 0;

  /// Phrase où commencer à la première écoute (reprise de lecture).
  int startAt = 0;

  /// Index plat de la phrase courante (Sentence.index), -1 si aucune.
  int current = -1;

  /// Rang du mot en cours dans la phrase courante (-1 si inconnu).
  int currentWord = -1;
  bool playing = false;
  bool loading = false;
  bool continuous = true;
  double speed = 1.0;
  VoiceSource source = VoiceSource.none;
  List<double?>? _timings;

  /// Appelé à chaque nouvelle phrase lue (progression, défilement).
  void Function(int sentenceIndex)? onSentence;
  VoidCallback? onFinished;

  int _pos(int sentenceIndex) =>
      _sentences.indexWhere((s) => s.index == sentenceIndex);

  Future<void> playFrom(int sentenceIndex, {bool continuous = true}) async {
    this.continuous = continuous;
    var i = _pos(sentenceIndex);
    if (i < 0) {
      i = _sentences.indexWhere((s) => s.index > sentenceIndex);
      if (i < 0) return;
    }
    await _playAt(i);
  }

  /// Casque débranché, appel… : le lecteur s'arrête ou repart sans nous.
  void _followPlayer() {
    if (!_usingPlayer ||
        !_started ||
        _player.processingState != ProcessingState.ready ||
        playing == _player.playing) {
      return;
    }
    playing = _player.playing;
    notifyListeners();
  }

  bool _awake = false;

  /// Garde l'écran allumé tant que la lecture avance.
  @override
  void notifyListeners() {
    if (playing != _awake) {
      _awake = playing;
      keepAwake(playing);
    }
    super.notifyListeners();
  }

  Future<void> toggle() async {
    if (playing) {
      await pause();
    } else if (current >= 0 &&
        _usingPlayer &&
        _player.processingState == ProcessingState.ready) {
      playing = true;
      notifyListeners();
      _player.play();
    } else {
      await playFrom(current < 0 ? startAt : current);
    }
  }

  Future<void> pause() async {
    _session++;
    playing = false;
    notifyListeners();
    if (_usingPlayer) {
      await _player.pause();
    } else {
      await _tts.stop();
    }
  }

  Future<void> stop() async {
    _session++;
    playing = false;
    current = -1;
    currentWord = -1;
    notifyListeners();
    await _player.stop();
    await _tts.stop();
  }

  Future<void> next() async {
    final i = _pos(current);
    if (i + 1 < _sentences.length) await _playAt(i + 1);
  }

  Future<void> previous() async {
    final i = _pos(current);
    await _playAt(i > 0 ? i - 1 : 0);
  }

  Future<void> setSpeed(double v) async {
    speed = v;
    notifyListeners();
    await _player.setSpeed(v);
  }

  Future<void> _playAt(int i) async {
    final session = ++_session;
    final s = _sentences[i];
    current = s.index;
    currentWord = -1;
    _timings = null;
    playing = true;
    loading = true;
    _started = false;
    notifyListeners();
    onSentence?.call(s.index);
    await _player.stop();
    await _tts.stop();

    final file = await _studioFile(s.index);
    if (session != _session) return;
    loading = false;
    if (file != null) {
      _usingPlayer = true;
      source = VoiceSource.studio;
      final raw = await _loadTimings(s.index);
      if (session != _session) return;
      _timings = raw == null || s.spoken != s.display
          ? null
          : alignTimingsToWords(s.display, raw);
      notifyListeners();
      try {
        await _player.setFilePath(file.path);
        await _player.setSpeed(speed);
        if (session != _session) return;
        _player.play();
        _started = true;
        _prefetch(i + 1);
        _prefetch(i + 2);
        return;
      } on PlayerInterruptedException {
        return; // une autre phrase a été demandée : le fichier est bon
      } catch (_) {
        if (session != _session) return;
        // fichier corrompu : on le supprime et on bascule sur la voix système
        try {
          await file.delete();
        } catch (_) {}
      }
    }
    _usingPlayer = false;
    source = VoiceSource.system;
    notifyListeners();
    await _speakSystem(s.spoken, session);
  }

  void _onSentenceDone() {
    if (!playing) return;
    final i = _pos(current);
    if (continuous && i + 1 < _sentences.length) {
      _playAt(i + 1);
    } else {
      playing = false;
      currentWord = -1;
      notifyListeners();
      if (i + 1 >= _sentences.length) onFinished?.call();
    }
  }

  // --- Surlignage mot à mot ---

  void _onPosition(Duration p) {
    final t = _timings;
    if (!_usingPlayer || t == null) return;
    final sec = p.inMilliseconds / 1000;
    var w = -1;
    for (var k = 0; k < t.length; k++) {
      final st = t[k];
      if (st != null && sec >= st) w = k;
    }
    if (w != currentWord) {
      currentWord = w;
      notifyListeners();
    }
  }

  void _onTtsProgress(int charStart) {
    final i = _pos(current);
    if (i < 0) return;
    final s = _sentences[i];
    if (s.spoken != s.display) return;
    final before = s.spoken.substring(0, charStart.clamp(0, s.spoken.length));
    final w = RegExp(
      r"\p{L}[\p{L}'’-]*",
      unicode: true,
    ).allMatches(before).length;
    if (w != currentWord) {
      currentWord = w;
      notifyListeners();
    }
  }

  // --- Voix système ---

  Future<void> _speakSystem(String text, int session) => SystemVoice.speak(
    text,
    // 0.5 = débit normal sur iOS et Android
    rate: (0.5 * speed).clamp(0.1, 1.0),
    isCurrent: () => session == _session,
    onDone: _onSentenceDone,
    onProgress: _onTtsProgress,
    // la voix est prise pour prononcer un mot : la lecture se met en pause
    onTaken: () {
      _session++;
      playing = false;
      notifyListeners();
    },
  );

  // --- Cache et téléchargement des MP3 ---

  static Directory? _root;
  static int _parts = 0;

  static Future<Directory> _cacheRoot() async {
    return _root ??= Directory(
      '${(await getApplicationSupportDirectory()).path}/audio',
    );
  }

  Future<File?> _studioFile(int n) async {
    final root = await _cacheRoot();
    final f = File('${root.path}/${doc.audioPath}/$n.mp3');
    if (await f.exists()) return f;
    if (_remoteMissing || audioBaseUrl.isEmpty) return null;
    if (_offlineUntil?.isAfter(DateTime.now()) ?? false) return null;
    try {
      final r = await http
          .get(Uri.parse('$audioBaseUrl/${doc.audioPath}/$n.mp3'))
          .timeout(const Duration(seconds: 6));
      final type = r.headers['content-type'] ?? '';
      // le serveur renvoie index.html (200) pour un chemin inconnu : on vérifie le type
      if (r.statusCode != 200 ||
          !type.contains('audio') ||
          r.bodyBytes.length < 200) {
        if (n == 0 || r.statusCode == 404 || type.contains('html')) {
          _remoteMissing = true;
        }
        return null;
      }
      await f.parent.create(recursive: true);
      // écrit à part puis renommé : jamais de fichier à moitié téléchargé
      final tmp = File('${f.path}.${_parts++}.part');
      await tmp.writeAsBytes(r.bodyBytes, flush: true);
      return await tmp.rename(f.path);
    } catch (_) {
      // hors ligne : voix du téléphone, puis nouvel essai un peu plus tard
      _offlineUntil = DateTime.now().add(const Duration(seconds: 20));
      return null;
    }
  }

  Future<List<WordTiming>?> _loadTimings(int n) async {
    final root = await _cacheRoot();
    final f = File('${root.path}/${doc.audioPath}/$n.json');
    try {
      String? raw;
      if (await f.exists()) {
        raw = await f.readAsString();
      } else if (audioBaseUrl.isNotEmpty) {
        final r = await http
            .get(Uri.parse('$audioBaseUrl/${doc.audioPath}/$n.json'))
            .timeout(const Duration(seconds: 4));
        if (r.statusCode == 200 &&
            (r.headers['content-type'] ?? '').contains('json')) {
          raw = utf8.decode(r.bodyBytes);
          await f.writeAsString(raw);
        }
      }
      if (raw == null) return null;
      return [
        for (final w in jsonDecode(raw) as List)
          WordTiming(
            '${w['w']}',
            (w['s'] as num).toDouble(),
            (w['e'] as num).toDouble(),
          ),
      ];
    } catch (_) {
      return null;
    }
  }

  void _prefetch(int i) {
    if (i < _sentences.length && !_remoteMissing) {
      _studioFile(_sentences[i].index)
          .then((_) => _loadTimings(_sentences[i].index));
    }
  }

  /// Taille du cache audio (réglages).
  static Future<int> cacheBytes() async {
    final root = await _cacheRoot();
    if (!await root.exists()) return 0;
    var n = 0;
    await for (final e in root.list(recursive: true)) {
      if (e is File) n += await e.length();
    }
    return n;
  }

  static Future<void> clearCache() async {
    final root = await _cacheRoot();
    if (await root.exists()) await root.delete(recursive: true);
  }

  @override
  void dispose() {
    _session++;
    _playerSub?.cancel();
    _posSub?.cancel();
    _player.dispose();
    if (!_usingPlayer && playing) _tts.stop();
    if (_awake) keepAwake(false);
    super.dispose();
  }
}

/// Garde l'écran allumé pendant l'écoute (sans effet si indisponible).
Future<void> keepAwake(bool on) async {
  try {
    await WakelockPlus.toggle(enable: on);
  } catch (_) {}
}

/// Voix du téléphone, partagée : flutter_tts n'a qu'un canal, deux instances
/// se voleraient les événements de fin de phrase.
abstract final class SystemVoice {
  static final FlutterTts tts = FlutterTts();
  static bool _ready = false;
  static bool Function()? _isCurrent;
  static VoidCallback? _onTaken;

  static Future<void> speak(
    String text, {
    required double rate,
    required bool Function() isCurrent,
    VoidCallback? onDone,
    void Function(int start)? onProgress,
    VoidCallback? onTaken,
  }) async {
    final wasSpeaking = _isCurrent?.call() ?? false;
    final previous = _onTaken;
    _isCurrent = isCurrent;
    _onTaken = onTaken;
    if (wasSpeaking) previous?.call();
    await tts.stop();
    await _prepare();
    if (!isCurrent()) return;
    tts.setCompletionHandler(() {
      if (isCurrent()) onDone?.call();
    });
    tts.setProgressHandler((_, start, _, _) {
      if (isCurrent()) onProgress?.call(start);
    });
    await tts.setSpeechRate(rate);
    if (isCurrent()) await tts.speak(text);
  }

  static Future<void> _prepare() async {
    if (_ready) return;
    await tts.setLanguage('it-IT');
    await tts.awaitSpeakCompletion(false);
    try {
      // préfère une voix « premium/enhanced » italienne si installée
      final voices = (await tts.getVoices) as List?;
      final it =
          voices
              ?.cast<Map>()
              .where((v) => '${v['locale']}'.toLowerCase().startsWith('it'))
              .toList() ??
          [];
      it.sort((a, b) => _rank(b).compareTo(_rank(a)));
      if (it.isNotEmpty) {
        await tts.setVoice({
          'name': '${it.first['name']}',
          'locale': '${it.first['locale']}',
        });
      }
    } catch (_) {}
    _ready = true;
  }

  static int _rank(Map v) {
    final s = '${v['name']} ${v['quality']}'.toLowerCase();
    if (s.contains('premium')) return 3;
    if (s.contains('enhanced') || s.contains('neural')) return 2;
    return 1;
  }
}

/// Lecture ponctuelle d'un mot (fiche de traduction, révision).
class WordSpeaker {
  static int _n = 0;

  static Future<void> say(String text) {
    final id = ++_n;
    return SystemVoice.speak(text, rate: 0.45, isCurrent: () => id == _n);
  }
}
