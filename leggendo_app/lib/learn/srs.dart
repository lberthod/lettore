// Planificateur de répétition espacée du module Impara.
//
// Choix : SM-2 modernisé (variante d'Anki) plutôt que FSRS.
// - FSRS ne surpasse nettement SM-2 qu'avec des paramètres ajustés sur
//   l'historique de révisions de l'utilisateur (des centaines de notes) ;
//   avec ses poids par défaut et sans optimiseur embarqué, le gain est faible
//   pour une complexité bien plus grande (courbes de stabilité/difficulté).
// - SM-2 à 4 notes corrige déjà l'essentiel des défauts des boîtes de Leitner
//   fixes de store.dart : chaque carte a sa propre facilité (ease), l'intervalle
//   est multiplié par cette facilité (et non lu dans une table commune), un
//   « Difficile » ralentit sans tout perdre, un « Facile » accélère, un retard
//   de révision réussi est récompensé, et un oubli ne renvoie pas à zéro mais
//   en réapprentissage court puis à une fraction de l'ancien intervalle.
// - Étapes d'apprentissage en minutes (1 min, 10 min) pour fixer le mot dans
//   la session avant le premier intervalle en jours.
// - Entièrement déterministe et pur (horloge passée en paramètre) : testable.

enum Rating {
  again('Encore'),
  hard('Difficile'),
  good('Bien'),
  easy('Facile');

  final String label;
  const Rating(this.label);
}

enum CardPhase { fresh, learning, review, relearning }

/// État de mémorisation d'une carte.
class CardState {
  CardPhase phase;

  /// Étape courante en apprentissage / réapprentissage.
  int step;

  /// Facteur de facilité (2,5 au départ, 1,3 minimum).
  double ease;

  /// Intervalle courant en jours (phase review).
  int interval;
  DateTime due;
  int reps;
  int lapses;
  DateTime? lastReview;

  CardState({
    this.phase = CardPhase.fresh,
    this.step = 0,
    this.ease = Scheduler.startEase,
    this.interval = 0,
    DateTime? due,
    this.reps = 0,
    this.lapses = 0,
    this.lastReview,
  }) : due = due ?? DateTime.fromMillisecondsSinceEpoch(0);

  CardState copy() => CardState(
    phase: phase,
    step: step,
    ease: ease,
    interval: interval,
    due: due,
    reps: reps,
    lapses: lapses,
    lastReview: lastReview,
  );

  bool get isNew => phase == CardPhase.fresh;
  bool get inLearning =>
      phase == CardPhase.learning || phase == CardPhase.relearning;

  /// Carte « maîtrisée » : en révision avec un intervalle d'au moins 3 semaines.
  bool get mastered => phase == CardPhase.review && interval >= 21;

  /// À revoir aujourd'hui (avant la fin de la journée locale).
  bool isDueOn(DateTime now) =>
      !isNew &&
      due.isBefore(Scheduler.dayStart(now).add(const Duration(days: 1)));

  Map<String, dynamic> toJson() => {
    'p': phase.index,
    if (step != 0) 's': step,
    'e': double.parse(ease.toStringAsFixed(2)),
    if (interval != 0) 'i': interval,
    'd': due.millisecondsSinceEpoch,
    'r': reps,
    if (lapses != 0) 'l': lapses,
    if (lastReview != null) 'lr': lastReview!.millisecondsSinceEpoch,
  };

  factory CardState.fromJson(Map<String, dynamic> j) => CardState(
    phase: CardPhase.values[(j['p'] ?? 0) as int],
    step: (j['s'] ?? 0) as int,
    ease: ((j['e'] ?? Scheduler.startEase) as num).toDouble(),
    interval: (j['i'] ?? 0) as int,
    due: DateTime.fromMillisecondsSinceEpoch((j['d'] ?? 0) as int),
    reps: (j['r'] ?? 0) as int,
    lapses: (j['l'] ?? 0) as int,
    lastReview: j['lr'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(j['lr'] as int),
  );
}

class Scheduler {
  static const startEase = 2.5;
  static const minEase = 1.3;

  final List<Duration> learningSteps;
  final List<Duration> relearningSteps;
  final int graduatingInterval;
  final int easyInterval;
  final int maxInterval;

  /// Fraction de l'intervalle conservée après un oubli.
  final double lapseFactor;

  const Scheduler({
    this.learningSteps = const [Duration(minutes: 1), Duration(minutes: 10)],
    this.relearningSteps = const [Duration(minutes: 10)],
    this.graduatingInterval = 1,
    this.easyInterval = 4,
    this.maxInterval = 365,
    this.lapseFactor = 0.3,
  });

  static DateTime dayStart(DateTime t) => DateTime(t.year, t.month, t.day);

  DateTime _inDays(DateTime now, int days) =>
      DateTime(now.year, now.month, now.day + days);

  int _clampI(num v) => v.round().clamp(1, maxInterval);

  /// Nouvel état après une note (la carte passée n'est pas modifiée).
  CardState next(CardState s, Rating r, DateTime now) {
    final n = s.copy()
      ..reps = s.reps + 1
      ..lastReview = now;
    switch (s.phase) {
      case CardPhase.fresh:
      case CardPhase.learning:
        n.phase = CardPhase.learning;
        if (s.phase == CardPhase.fresh) n.step = 0;
        _stepping(
          n,
          r,
          now,
          learningSteps,
          graduate: () {
            n.interval = r == Rating.easy ? easyInterval : graduatingInterval;
          },
        );
      case CardPhase.relearning:
        _stepping(
          n,
          r,
          now,
          relearningSteps,
          graduate: () {
            n.interval = r == Rating.easy ? n.interval + 1 : n.interval;
            n.interval = _clampI(n.interval);
          },
        );
      case CardPhase.review:
        _review(n, s, r, now);
    }
    return n;
  }

  void _stepping(
    CardState n,
    Rating r,
    DateTime now,
    List<Duration> steps, {
    required void Function() graduate,
  }) {
    void toReview() {
      graduate();
      n
        ..phase = CardPhase.review
        ..step = 0
        ..due = _inDays(now, n.interval);
    }

    switch (r) {
      case Rating.again:
        n.step = 0;
        n.due = now.add(steps.first);
      case Rating.hard:
        final i = n.step.clamp(0, steps.length - 1);
        final d = i == 0 && steps.length > 1
            ? (steps[0] + steps[1]) ~/ 2
            : steps[i] * 1.5;
        n.due = now.add(d);
      case Rating.good:
        n.step += 1;
        if (n.step >= steps.length) {
          toReview();
        } else {
          n.due = now.add(steps[n.step]);
        }
      case Rating.easy:
        toReview();
    }
  }

  void _review(CardState n, CardState s, Rating r, DateTime now) {
    final cur = s.interval.clamp(1, maxInterval);
    final late = dayStart(now)
        .difference(dayStart(s.due))
        .inDays
        .clamp(0, 3650);
    switch (r) {
      case Rating.again:
        n
          ..lapses = s.lapses + 1
          ..ease = (s.ease - 0.2).clamp(minEase, 5.0)
          ..interval = _clampI(cur * lapseFactor)
          ..phase = CardPhase.relearning
          ..step = 0
          ..due = now.add(relearningSteps.first);
        return;
      case Rating.hard:
        n
          ..ease = (s.ease - 0.15).clamp(minEase, 5.0)
          ..interval = _clampI(_atLeast(cur * 1.2, cur + 1));
      case Rating.good:
        n.interval = _clampI(_atLeast((cur + late / 2) * s.ease, cur + 1));
      case Rating.easy:
        final good = _atLeast((cur + late / 2) * s.ease, cur + 1);
        n
          ..ease = s.ease + 0.15
          ..interval = _clampI(_atLeast((cur + late) * s.ease * 1.3, good + 1));
    }
    n.due = _inDays(now, n.interval);
  }

  static num _atLeast(num v, num min) => v < min ? min : v;

  /// Délai jusqu'à la prochaine révision pour chaque note (affiché sur les
  /// boutons).
  Map<Rating, Duration> preview(CardState s, DateTime now) => {
    for (final r in Rating.values) r: next(s, r, now).due.difference(now),
  };
}

/// Délai lisible : « 1 min », « 10 min », « 3 h », « 4 j », « 2 mois », « 1 an ».
String formatDelay(Duration d) {
  final m = d.inMinutes;
  if (m < 1) return '< 1 min';
  if (m < 60) return '$m min';
  if (d.inHours < 20) return '${d.inHours} h';
  final days = (d.inHours / 24).round();
  if (days < 31) return '$days j';
  if (days < 365) {
    final mo = days / 30;
    return '${mo < 10 ? mo.toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ',') : mo.round()} mois';
  }
  final y = days / 365;
  return '${y.toStringAsFixed(1).replaceAll('.0', '').replaceAll('.', ',')} an${y >= 2 ? 's' : ''}';
}

/// Élément de la file du jour.
class QueueItem {
  final String id;
  final bool isNew;
  const QueueItem(this.id, {required this.isNew});

  @override
  String toString() => '${isNew ? '+' : ''}$id';
}

/// File du jour : cartes dues (apprentissage d'abord, puis les plus en retard)
/// mêlées aux nouvelles cartes, une nouvelle toutes les N révisions pour que
/// les nouveautés ne s'accumulent ni au début ni à la fin.
///
/// [candidates] : cartes concernées, dans l'ordre d'introduction souhaité
/// pour les nouvelles. [newLimit] : nouvelles cartes encore permises
/// aujourd'hui.
List<QueueItem> buildDailyQueue({
  required List<String> candidates,
  required Map<String, CardState> states,
  required DateTime now,
  required int newLimit,
  int reviewLimit = 200,
}) {
  final seen = <String>{};
  final due = <String>[];
  final fresh = <String>[];
  for (final id in candidates) {
    if (!seen.add(id)) continue;
    final s = states[id];
    if (s == null || s.isNew) {
      if (fresh.length < newLimit) fresh.add(id);
    } else if (s.isDueOn(now)) {
      due.add(id);
    }
  }
  due.sort((a, b) {
    final sa = states[a]!, sb = states[b]!;
    if (sa.inLearning != sb.inLearning) return sa.inLearning ? -1 : 1;
    return sa.due.compareTo(sb.due);
  });
  final reviews = due.take(reviewLimit).toList();
  if (fresh.isEmpty) {
    return [for (final id in reviews) QueueItem(id, isNew: false)];
  }
  final gap = (reviews.length / fresh.length).floor().clamp(1, 1 << 20);
  final out = <QueueItem>[];
  var ri = 0;
  for (final id in fresh) {
    for (var k = 0; k < gap && ri < reviews.length; k++) {
      out.add(QueueItem(reviews[ri++], isNew: false));
    }
    out.add(QueueItem(id, isNew: true));
  }
  while (ri < reviews.length) {
    out.add(QueueItem(reviews[ri++], isNew: false));
  }
  return out;
}
