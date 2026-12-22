import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

/// CantaLingua : chansons d'apprentissage (canzoni/ à la racine du dépôt,
/// générées par ACE-Step puis alignées par Whisper). Les paroles et leurs
/// horodatages sont embarqués (assets/canzoni/canzoni.json, copie de
/// public/canzoni/canzoni.json) ; l'audio vient de [songsBaseUrl] puis du
/// cache local.

class SongWord {
  final String w;
  final double s;
  final double e;
  const SongWord(this.w, this.s, this.e);
}

class SongLine {
  final String it;
  final String fr;
  final double start;
  final double end;
  final List<SongWord> words;
  const SongLine(this.it, this.fr, this.start, this.end, this.words);
}

class Song {
  final String id;
  final int n;
  final String title;
  final String titleFr;
  final String level;
  final String theme;
  final String grammar;
  final String audio;
  final double duration;
  final List<(String, String)> vocab;
  final List<SongLine> lines;

  Song.fromJson(Map<String, dynamic> j)
    : id = j['id'],
      n = j['n'],
      title = j['title'],
      titleFr = j['title_fr'],
      level = j['level'],
      theme = j['theme'],
      grammar = j['grammar'],
      audio = j['audio'],
      duration = (j['duration'] as num).toDouble(),
      vocab = [
        for (final v in j['vocab'] as List)
          (v['it'] as String, v['fr'] as String),
      ],
      lines = [
        for (final l in j['lines'] as List)
          SongLine(
            l['it'],
            l['fr'],
            (l['s'] as num).toDouble(),
            (l['e'] as num).toDouble(),
            [
              for (final w in l['words'] as List)
                SongWord(
                  w['w'],
                  (w['s'] as num?)?.toDouble() ?? (l['s'] as num).toDouble(),
                  (w['e'] as num?)?.toDouble() ?? (l['e'] as num).toDouble(),
                ),
            ],
          ),
      ];
}

class SongProgress {
  final bool listened;
  final int? best;
  const SongProgress({this.listened = false, this.best});
}

class CanzoniRepo extends ChangeNotifier {
  List<Song> songs = [];
  final Map<String, SongProgress> _progress = {};
  SharedPreferences? _p;
  static const _key = 'canzoni.v1';

  Future<void> load() async {
    try {
      final raw = await rootBundle.loadString('assets/canzoni/canzoni.json');
      songs = [
        for (final s in (jsonDecode(raw)['songs'] as List))
          Song.fromJson(s as Map<String, dynamic>),
      ];
    } catch (e) {
      debugPrint('CantaLingua : catalogue absent ($e)');
    }
    _p = await SharedPreferences.getInstance();
    final saved = _p!.getString(_key);
    if (saved != null) {
      (jsonDecode(saved) as Map<String, dynamic>).forEach((k, v) {
        _progress[k] = SongProgress(listened: v['l'] == true, best: v['b']);
      });
    }
  }

  SongProgress progressOf(String id) => _progress[id] ?? const SongProgress();

  void markListened(String id) {
    if (progressOf(id).listened) return;
    _progress[id] = SongProgress(listened: true, best: progressOf(id).best);
    _save();
  }

  void recordScore(String id, int pct) {
    final prev = progressOf(id).best ?? 0;
    _progress[id] = SongProgress(listened: true, best: pct > prev ? pct : prev);
    _save();
  }

  void _save() {
    _p?.setString(
      _key,
      jsonEncode({
        for (final e in _progress.entries)
          e.key: {'l': e.value.listened, 'b': e.value.best},
      }),
    );
    notifyListeners();
  }

  /// Chemin local du MP3, téléchargé au premier besoin puis gardé en cache.
  static Future<String> localAudio(Song s) async {
    final dir = await getApplicationSupportDirectory();
    final f = File('${dir.path}/canzoni/${s.id}.mp3');
    if (await f.exists() && await f.length() > 0) return f.path;
    await f.parent.create(recursive: true);
    final res = await http
        .get(Uri.parse('$songsBaseUrl${s.audio}'))
        .timeout(const Duration(seconds: 60));
    if (res.statusCode != 200) {
      throw HttpException('HTTP ${res.statusCode}');
    }
    final tmp = File('${f.path}.part');
    await tmp.writeAsBytes(res.bodyBytes, flush: true);
    await tmp.rename(f.path);
    return f.path;
  }
}

const _stop = {
  'il',
  'lo',
  'la',
  'i',
  'gli',
  'le',
  'un',
  'una',
  'uno',
  'di',
  'a',
  'da',
  'in',
  'con',
  'su',
  'per',
  'tra',
  'fra',
  'e',
  'o',
  'ma',
  'che',
  'non',
  'mi',
  'ti',
  'si',
  'ci',
  'vi',
  'è',
  'sono',
  'sei',
  'ho',
  'hai',
  'ha',
  'io',
  'tu',
  'lui',
  'lei',
  'noi',
  'voi',
  'loro',
  'del',
  'della',
  'al',
  'alla',
  'nel',
  'nella',
  'sul',
  'sulla',
  'poi',
  'se',
  'come',
  'mio',
  'mia',
};

String normWord(String w) => w
    .toLowerCase()
    .replaceAll('’', "'")
    .replaceAll(RegExp(r"[^\p{L}\p{N}']", unicode: true), '');

/// Même choix du mot à trouer que le site (src/lib/canzoni.js, pickGap) :
/// le mot le plus long hors mots-outils, bonus s'il est dans le vocabulaire.
int pickGap(SongLine line, List<(String, String)> vocab) {
  final vocabWords = {
    for (final v in vocab)
      for (final w in v.$1.split(RegExp(r'\s+')))
        if (normWord(w).length > 2) normWord(w),
  };
  var best = -1;
  var bestScore = -1;
  for (var i = 0; i < line.words.length; i++) {
    final n = normWord(line.words[i].w).replaceFirst(RegExp(r"^[a-z]+'"), '');
    if (n.length < 3 || _stop.contains(n)) continue;
    final score =
        n.length + (vocabWords.contains(normWord(line.words[i].w)) ? 6 : 0);
    if (score > bestScore) {
      bestScore = score;
      best = i;
    }
  }
  return best;
}

String fmtTime(double s) =>
    '${s ~/ 60}:${(s % 60).floor().toString().padLeft(2, '0')}';
