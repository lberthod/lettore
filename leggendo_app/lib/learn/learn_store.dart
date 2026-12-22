import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../store.dart';
import 'srs.dart';
import 'vocab.dart';

/// Progression d'un deck.
class DeckProgress {
  final int total;
  final int seen;
  final int mastered;
  final int due;
  final int fresh;
  const DeckProgress({
    required this.total,
    required this.seen,
    required this.mastered,
    required this.due,
    required this.fresh,
  });

  double get ratio => total == 0 ? 0 : seen / total;
}

/// État persistant du module Impara (clés shared_preferences `learn.*`).
///
/// À fournir via `ChangeNotifierProvider<LearnStore>` après `await load()`.
class LearnStore extends ChangeNotifier {
  static const assetPath = 'assets/learn/decks.json';
  static const mineDeckId = 'mine';

  /// « Primi passi » : les tout premiers mots, avant les paquets de niveau.
  static const firstDeckId = 'primi_passi';

  static const _kStates = 'learn.states';
  static const _kMine = 'learn.mine';
  static const _kMineIds = 'learn.mineIds';
  static const _kReviews = 'learn.reviews';
  static const _kNewDays = 'learn.newDays';
  static const _kNewPerDay = 'learn.newPerDay';
  static const _kActive = 'learn.active';
  static const _kMuted = 'learn.muted';

  final DateTime Function() clock;
  final Scheduler scheduler;

  LearnStore({DateTime Function()? clock, this.scheduler = const Scheduler()})
    : clock = clock ?? DateTime.now;

  SharedPreferences? _p;
  DeckLibrary library = DeckLibrary.empty;

  /// Nouvelles cartes par jour (réglable).
  int newPerDay = 15;

  final Map<String, CardState> states = {};

  /// Cartes importées des mots sauvés qui n'existent pas dans decks.json.
  final Map<String, VocabCard> _mineCards = {};

  /// Ordre du deck « Le mie parole » (ids de cartes, du plus ancien au plus récent).
  final List<String> _mineIds = [];

  /// Mots retirés de « Le mie parole » : plus révisés, mais leur progression
  /// est gardée au cas où on les rajoute.
  final Set<String> _muted = {};

  /// Révisions par jour (yyyy-mm-dd) et nouvelles cartes introduites par jour.
  final Map<String, int> reviewsByDay = {};
  final Map<String, int> newByDay = {};

  /// Decks dont les nouvelles cartes alimentent le « Ripasso del giorno ».
  final List<String> activeDecks = [];

  bool get hasDecks => library.decks.isNotEmpty;

  /// Charge l'état et les decks. [library] permet de fournir les decks sans
  /// passer par les assets (tests).
  Future<void> load({DeckLibrary? library}) async {
    _p = await SharedPreferences.getInstance();
    this.library = library ?? await loadAsset();
    final p = _p!;
    newPerDay = p.getInt(_kNewPerDay) ?? 15;
    _decode(_kStates, (k, v) => states[k] = CardState.fromJson(v));
    _decode(_kMine, (k, v) => _mineCards[k] = VocabCard.fromJson(k, v));
    _decode(_kReviews, (k, v) => reviewsByDay[k] = v as int);
    _decode(_kNewDays, (k, v) => newByDay[k] = v as int);
    _mineIds
      ..clear()
      ..addAll(p.getStringList(_kMineIds) ?? const []);
    _muted
      ..clear()
      ..addAll(p.getStringList(_kMuted) ?? const []);
    activeDecks
      ..clear()
      ..addAll(p.getStringList(_kActive) ?? const []);
    notifyListeners();
  }

  /// decks.json embarqué ; bibliothèque vide si l'asset manque.
  static Future<DeckLibrary> loadAsset() async {
    try {
      return DeckLibrary.fromJson(
        jsonDecode(await rootBundle.loadString(assetPath))
            as Map<String, dynamic>,
      );
    } catch (_) {
      return DeckLibrary.empty;
    }
  }

  void _decode(String key, void Function(String, dynamic) put) {
    final raw = _p?.getString(key);
    if (raw == null) return;
    try {
      (jsonDecode(raw) as Map<String, dynamic>).forEach(put);
    } catch (_) {}
  }

  void _save() {
    final p = _p;
    if (p == null) return;
    p.setString(
      _kStates,
      jsonEncode(states.map((k, v) => MapEntry(k, v.toJson()))),
    );
    p.setString(
      _kMine,
      jsonEncode(_mineCards.map((k, v) => MapEntry(k, v.toJson()))),
    );
    p.setStringList(_kMineIds, _mineIds);
    p.setString(_kReviews, jsonEncode(reviewsByDay));
    p.setString(_kNewDays, jsonEncode(newByDay));
    p.setInt(_kNewPerDay, newPerDay);
    p.setStringList(_kActive, activeDecks);
    p.setStringList(_kMuted, _muted.toList());
  }

  void _changed() {
    _save();
    notifyListeners();
  }

  // --- Decks et cartes -------------------------------------------------

  Deck? get mineDeck => _mineIds.isEmpty
      ? null
      : Deck(
          id: mineDeckId,
          kind: DeckKind.mine,
          title: 'Le mie parole',
          subtitle: 'Les mots sauvegardés en lisant',
          icon: '⭐',
          cardIds: List.unmodifiable(_mineIds),
        );

  /// Tous les decks : « Le mie parole » (s'il existe), niveaux, thèmes.
  List<Deck> get decks => [?mineDeck, ...library.decks];

  Deck? deck(String id) => id == mineDeckId ? mineDeck : library.deck(id);

  VocabCard? card(String id) => library.cards[id] ?? _mineCards[id];

  CardState stateOf(String id) => states[id] ?? CardState();

  // --- Mots sauvés en lisant -------------------------------------------

  /// Importe les mots sauvés (AppStore.words) dans « Le mie parole ».
  /// Un mot qui existe déjà dans les decks réutilise la carte existante (même
  /// progression) ; sinon une carte est créée avec la phrase de contexte.
  /// La boîte de Leitner déjà atteinte est reprise comme intervalle de départ.
  /// Retourne le nombre de mots ajoutés.
  int importSavedWords(Iterable<SavedWord> words) {
    final byLemma = <String, String>{
      for (final c in library.cards.values) c.it.toLowerCase(): c.id,
    };
    final sorted = words.toList()..sort((a, b) => a.added.compareTo(b.added));
    var added = 0;
    final now = clock();
    for (final w in sorted) {
      final key = w.word.toLowerCase().trim();
      if (key.isEmpty) continue;
      final id = byLemma[key] ?? 'mine:$key';
      if (_mineIds.contains(id)) continue;
      if (!library.cards.containsKey(id)) {
        _mineCards[id] = VocabCard(
          id: id,
          it: key,
          fr: w.translation,
          ex: w.context,
          textId: w.docKey,
          level: 'A1',
        );
      }
      _mineIds.add(id);
      _muted.remove(id);
      added++;
      if (!states.containsKey(id) && w.box >= 2) {
        final i =
            SavedWord.intervals[w.box.clamp(0, SavedWord.intervals.length - 1)];
        states[id] = CardState(
          phase: CardPhase.review,
          interval: i,
          due: w.due.isBefore(now) ? now : w.due,
          reps: w.box,
          lastReview: now,
        );
      }
    }
    if (added > 0) _changed();
    return added;
  }

  /// Aligne « Le mie parole » sur les mots de l'AppStore : ajoute les nouveaux
  /// et retire ceux dont l'étoile a été enlevée. Retourne le nombre d'ajouts.
  int syncFromAppStore(AppStore app) {
    final added = importSavedWords(app.words.values);
    final words = {for (final w in app.words.keys) w.toLowerCase().trim()};
    final gone = [
      for (final id in _mineIds)
        if (!words.contains(card(id)?.it.toLowerCase())) id,
    ];
    if (gone.isNotEmpty) {
      _mineIds.removeWhere(gone.contains);
      _muted.addAll(gone);
      _changed();
    }
    return added;
  }

  /// Une carte retirée reste révisée si un deck actif la contient.
  Set<String> _silenced() => _muted.isEmpty
      ? const {}
      : _muted.difference({
          for (final id in activeDecks) ...?library.deck(id)?.cardIds,
        });

  // --- Réglages / decks actifs -----------------------------------------

  void setNewPerDay(int n) {
    newPerDay = n.clamp(0, 100);
    _changed();
  }

  bool isActive(String deckId) => activeDecks.contains(deckId);

  void setActive(String deckId, bool active) {
    if (active == isActive(deckId)) return;
    active ? activeDecks.add(deckId) : activeDecks.remove(deckId);
    _changed();
  }

  /// Active le deck « Essenziali » du niveau de l'utilisateur si aucun deck
  /// n'est encore actif ; un débutant commence par « Primi passi ».
  void ensureDefaultDeck(String level) {
    if (activeDecks.isNotEmpty || !hasDecks) return;
    final d = library.deck('essenziali_$level') ?? library.decks.first;
    if (level == 'A1' && library.deck(firstDeckId) != null) {
      activeDecks.add(firstDeckId);
    }
    if (!activeDecks.contains(d.id)) activeDecks.add(d.id);
    _changed();
  }

  // --- Files ------------------------------------------------------------

  static String dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  int get newToday => newByDay[dayKey(clock())] ?? 0;
  int get reviewsToday => reviewsByDay[dayKey(clock())] ?? 0;
  int get newRemainingToday => (newPerDay - newToday).clamp(0, newPerDay);

  /// Candidats de la file globale : toutes les cartes déjà vues, puis les
  /// nouvelles des decks actifs (et des mots sauvés) en alternance.
  List<String> _globalCandidates() {
    bool fresh(String id) => states[id]?.isNew ?? true;
    // tant que « Primi passi » n'est pas fini, il passe avant les autres decks
    final first = isActive(firstDeckId)
        ? library.deck(firstDeckId)?.cardIds ?? const <String>[]
        : const <String>[];
    final sources = [
      if (_mineIds.isNotEmpty) _mineIds,
      if (first.any(fresh))
        first
      else
        for (final id in activeDecks) ?library.deck(id)?.cardIds,
    ];
    final silenced = _silenced();
    final out = <String>[
      for (final e in states.entries)
        if (!e.value.isNew && !silenced.contains(e.key)) e.key,
    ];
    final its = [for (final s in sources) s.iterator];
    var any = true;
    while (any) {
      any = false;
      for (final it in its) {
        while (it.moveNext()) {
          final s = states[it.current];
          if (s == null || s.isNew) {
            out.add(it.current);
            any = true;
            break;
          }
        }
      }
    }
    return out;
  }

  /// File du jour pour un deck, ou le « Ripasso del giorno » si [deck] est null.
  List<QueueItem> queue({Deck? deck, int reviewLimit = 200}) => buildDailyQueue(
    candidates: deck?.cardIds ?? _globalCandidates(),
    states: states,
    now: clock(),
    newLimit: newRemainingToday,
    reviewLimit: reviewLimit,
  );

  /// (cartes dues, nouvelles) de la file du jour.
  (int due, int fresh) counts({Deck? deck}) {
    final q = queue(deck: deck);
    final n = q.where((e) => e.isNew).length;
    return (q.length - n, n);
  }

  DeckProgress progress(Deck deck) {
    final now = clock();
    var seen = 0, mastered = 0, due = 0;
    for (final id in deck.cardIds) {
      final s = states[id];
      if (s == null || s.isNew) continue;
      seen++;
      if (s.mastered) mastered++;
      if (s.isDueOn(now)) due++;
    }
    return DeckProgress(
      total: deck.cardIds.length,
      seen: seen,
      mastered: mastered,
      due: due,
      fresh: deck.cardIds.length - seen,
    );
  }

  // --- Notation ---------------------------------------------------------

  Map<Rating, Duration> preview(String id) =>
      scheduler.preview(stateOf(id), clock());

  CardState grade(String id, Rating r) {
    final now = clock();
    final before = stateOf(id);
    final k = dayKey(now);
    if (before.isNew) newByDay[k] = (newByDay[k] ?? 0) + 1;
    reviewsByDay[k] = (reviewsByDay[k] ?? 0) + 1;
    final after = scheduler.next(before, r, now);
    states[id] = after;
    _changed();
    return after;
  }

  // --- Statistiques -----------------------------------------------------

  /// Jours consécutifs avec au moins une révision (la série d'hier reste
  /// valable tant qu'aujourd'hui n'est pas fini).
  int get streak {
    var d = clock();
    if ((reviewsByDay[dayKey(d)] ?? 0) == 0) {
      d = DateTime(d.year, d.month, d.day - 1);
    }
    var n = 0;
    while ((reviewsByDay[dayKey(d)] ?? 0) > 0) {
      n++;
      d = DateTime(d.year, d.month, d.day - 1);
    }
    return n;
  }

  int get learnedCount => states.values.where((s) => !s.isNew).length;
  int get masteredCount => states.values.where((s) => s.mastered).length;

  /// Cartes à revoir pour chacun des [days] prochains jours (le jour 0 inclut
  /// le retard et les cartes en cours d'apprentissage).
  List<int> forecast([int days = 7]) {
    final today = Scheduler.dayStart(clock());
    final out = List<int>.filled(days, 0);
    final silenced = _silenced();
    for (final MapEntry(key: id, value: s) in states.entries) {
      if (s.isNew || silenced.contains(id)) continue;
      final d = Scheduler.dayStart(s.due).difference(today).inHours;
      final i = d <= 0 ? 0 : (d / 24).round();
      if (i < days) out[i]++;
    }
    return out;
  }

  /// Mots des autres cartes de même sens : « acquistare » est une réponse
  /// juste pour « acheter », au même titre que « comprare ».
  List<String> synonyms(VocabCard c) {
    Set<String> senses(String fr) => {
      for (final s in fr.toLowerCase().split(RegExp('[,;]')))
        s.replaceAll(RegExp(r'\([^)]*\)'), '').trim(),
    };
    final main = senses(c.fr).first;
    return [
      for (final o in library.cards.values)
        if (o.id != c.id && o.pos == c.pos && senses(o.fr).first == main) o.it,
    ];
  }

  /// Autres cartes du même deck (ou de la bibliothèque) pour les QCM.
  List<VocabCard> distractors(VocabCard c, {int n = 3, Deck? deck}) {
    final pool = <VocabCard>[];
    final ids = deck?.cardIds ?? library.cards.keys.toList();
    for (final id in ids) {
      final o = card(id);
      if (o == null || o.id == c.id || o.fr == c.fr) continue;
      // hors deck : mêmes niveaux, pour des choix de difficulté comparable
      if (deck == null && o.level != c.level) continue;
      pool.add(o);
    }
    if (pool.length < n) {
      for (final o in library.cards.values) {
        if (o.id != c.id && o.fr != c.fr && !pool.contains(o)) pool.add(o);
        if (pool.length > 50) break;
      }
    }
    // même catégorie grammaticale d'abord, choix stable mais varié par carte
    final seed = c.id.hashCode;
    pool.sort((a, b) {
      final pa = a.pos == c.pos ? 0 : 1, pb = b.pos == c.pos ? 0 : 1;
      if (pa != pb) return pa - pb;
      return ((a.id.hashCode ^ seed) & 0xffff).compareTo(
        (b.id.hashCode ^ seed) & 0xffff,
      );
    });
    return pool.take(n).toList();
  }
}
