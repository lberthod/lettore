import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mot sauvegardé, révisé en répétition espacée (boîtes de Leitner).
class SavedWord {
  final String word;
  final String translation;
  final String? context;
  final String? docKey;
  int box;
  DateTime due;
  final DateTime added;

  SavedWord({
    required this.word,
    required this.translation,
    this.context,
    this.docKey,
    this.box = 0,
    DateTime? due,
    DateTime? added,
  }) : due = due ?? DateTime.now(),
       added = added ?? DateTime.now();

  /// Intervalles en jours par boîte.
  static const intervals = [0, 1, 3, 7, 16, 35, 90];

  bool get isDue => !due.isAfter(DateTime.now());
  bool get mastered => box >= intervals.length - 1;

  void grade(bool known) {
    box = known ? (box + 1).clamp(0, intervals.length - 1) : 0;
    final days = known ? intervals[box] : 0;
    due = DateTime.now().add(Duration(days: days, minutes: known ? 0 : 10));
  }

  Map<String, dynamic> toJson() => {
    'w': word,
    't': translation,
    'c': context,
    'd': docKey,
    'b': box,
    'due': due.toIso8601String(),
    'a': added.toIso8601String(),
  };

  factory SavedWord.fromJson(Map<String, dynamic> j) => SavedWord(
    word: j['w'],
    translation: j['t'],
    context: j['c'],
    docKey: j['d'],
    box: j['b'] ?? 0,
    due: DateTime.tryParse(j['due'] ?? ''),
    added: DateTime.tryParse(j['a'] ?? ''),
  );
}

class DocProgress {
  int sentence; // dernière phrase atteinte
  int total;
  bool finished;
  int? quizScore;
  int? quizTotal;
  DateTime updated;

  DocProgress({
    this.sentence = 0,
    this.total = 1,
    this.finished = false,
    this.quizScore,
    this.quizTotal,
    DateTime? updated,
  }) : updated = updated ?? DateTime.now();

  double get ratio => finished ? 1 : (total == 0 ? 0 : (sentence + 1) / total);

  Map<String, dynamic> toJson() => {
    's': sentence,
    'n': total,
    'f': finished,
    'qs': quizScore,
    'qt': quizTotal,
    'u': updated.toIso8601String(),
  };

  factory DocProgress.fromJson(Map<String, dynamic> j) => DocProgress(
    sentence: j['s'] ?? 0,
    total: j['n'] ?? 1,
    finished: j['f'] ?? false,
    quizScore: j['qs'],
    quizTotal: j['qt'],
    updated: DateTime.tryParse(j['u'] ?? ''),
  );
}

/// État persistant de l'app (local uniquement : pas de compte, pas de serveur).
class AppStore extends ChangeNotifier {
  late SharedPreferences _p;

  // Réglages
  String level = 'A1';
  bool onboarded = false;
  double speed = 1.0;
  double fontScale = 1.0;
  ThemeMode themeMode = ThemeMode.system;
  bool showTranslations = false;
  bool autoScroll = true;
  int dailyGoalMinutes = 10;

  final Map<String, DocProgress> progress = {};
  final Map<String, SavedWord> words = {};

  /// Minutes de lecture par jour (yyyy-mm-dd).
  final Map<String, int> activity = {};

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    level = _p.getString('level') ?? 'A1';
    onboarded = _p.getBool('onboarded') ?? false;
    speed = _p.getDouble('speed') ?? 1.0;
    fontScale = _p.getDouble('fontScale') ?? 1.0;
    themeMode = ThemeMode.values[_p.getInt('themeMode') ?? 0];
    showTranslations = _p.getBool('showTranslations') ?? false;
    autoScroll = _p.getBool('autoScroll') ?? true;
    dailyGoalMinutes = _p.getInt('dailyGoal') ?? 10;
    _decodeMap('progress', (k, v) => progress[k] = DocProgress.fromJson(v));
    _decodeMap('words', (k, v) => words[k] = SavedWord.fromJson(v));
    _decodeMap('activity', (k, v) => activity[k] = v as int);
  }

  void _decodeMap(String key, void Function(String, dynamic) put) {
    final raw = _p.getString(key);
    if (raw == null) return;
    try {
      (jsonDecode(raw) as Map<String, dynamic>).forEach(put);
    } catch (_) {}
  }

  void _save() {
    _p.setString('level', level);
    _p.setBool('onboarded', onboarded);
    _p.setDouble('speed', speed);
    _p.setDouble('fontScale', fontScale);
    _p.setInt('themeMode', themeMode.index);
    _p.setBool('showTranslations', showTranslations);
    _p.setBool('autoScroll', autoScroll);
    _p.setInt('dailyGoal', dailyGoalMinutes);
    _p.setString(
      'progress',
      jsonEncode(progress.map((k, v) => MapEntry(k, v.toJson()))),
    );
    _p.setString(
      'words',
      jsonEncode(words.map((k, v) => MapEntry(k, v.toJson()))),
    );
    _p.setString('activity', jsonEncode(activity));
  }

  void update(void Function(AppStore s) f) {
    f(this);
    _save();
    notifyListeners();
  }

  // --- Progression ---

  DocProgress? progressOf(String key) => progress[key];

  void reachSentence(String key, int sentence, int total) {
    final p = progress.putIfAbsent(key, () => DocProgress(total: total));
    p.total = total;
    if (sentence > p.sentence || p.finished) p.sentence = sentence;
    p.updated = DateTime.now();
    _save();
    notifyListeners();
  }

  void finish(String key, int total) {
    final p = progress.putIfAbsent(key, () => DocProgress(total: total));
    p
      ..finished = true
      ..sentence = total - 1
      ..updated = DateTime.now();
    _save();
    notifyListeners();
  }

  void saveQuiz(String key, int score, int total) {
    final p = progress.putIfAbsent(key, () => DocProgress());
    p
      ..quizScore = score
      ..quizTotal = total
      ..updated = DateTime.now();
    _save();
    notifyListeners();
  }

  /// Documents commencés et non terminés, du plus récent au plus ancien.
  List<MapEntry<String, DocProgress>> get inProgress {
    final l =
        progress.entries
            .where((e) => !e.value.finished && e.value.sentence > 0)
            .toList()
          ..sort((a, b) => b.value.updated.compareTo(a.value.updated));
    return l;
  }

  int get finishedCount => progress.values.where((p) => p.finished).length;

  // --- Activité / série ---

  static String dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  void addReadingSeconds(int seconds) {
    if (seconds <= 0) return;
    final k = dayKey(DateTime.now());
    // stocké en secondes pour ne pas perdre les petites sessions
    activity[k] = (activity[k] ?? 0) + seconds;
    _save();
    notifyListeners();
  }

  int get todayMinutes =>
      ((activity[dayKey(DateTime.now())] ?? 0) / 60).floor();

  /// Jours consécutifs avec au moins une minute de lecture (aujourd'hui inclus
  /// s'il compte déjà, sinon la série d'hier reste valable).
  int get streak {
    var d = DateTime.now();
    if ((activity[dayKey(d)] ?? 0) < 60) {
      d = d.subtract(const Duration(days: 1));
    }
    var n = 0;
    while ((activity[dayKey(d)] ?? 0) >= 60) {
      n++;
      d = d.subtract(const Duration(days: 1));
    }
    return n;
  }

  // --- Mots ---

  bool isSaved(String word) => words.containsKey(word.toLowerCase());

  void toggleWord(
    String word,
    String translation, {
    String? context,
    String? docKey,
  }) {
    final k = word.toLowerCase();
    if (words.remove(k) == null) {
      words[k] = SavedWord(
        word: k,
        translation: translation,
        context: context,
        docKey: docKey,
      );
    }
    _save();
    notifyListeners();
  }

  List<SavedWord> get dueWords =>
      words.values.where((w) => w.isDue).toList()
        ..sort((a, b) => a.due.compareTo(b.due));

  void grade(SavedWord w, bool known) {
    w.grade(known);
    _save();
    notifyListeners();
  }
}
