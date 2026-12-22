// Cartes et decks de vocabulaire du module Impara (assets/learn/decks.json,
// généré par tool/build_decks.py), et vérification tolérante des réponses.

/// Une carte de vocabulaire : un lemme italien, sa traduction et un exemple.
class VocabCard {
  final String id;

  /// Lemme italien (« casa », « prendere »).
  final String it;
  final String fr;
  final String level;

  /// Texte source de l'exemple (null pour les mots importés sans texte).
  final String? textId;

  /// Phrase d'exemple italienne et sa traduction.
  final String? ex;
  final String? exFr;

  /// Forme du mot telle qu'elle apparaît dans l'exemple, si différente.
  final String? form;

  /// Article défini des noms (« il », « la », « l' », « lo »).
  final String? art;

  /// Catégorie : v, n, a, avv, num, int (ou null).
  final String? pos;

  const VocabCard({
    required this.id,
    required this.it,
    required this.fr,
    this.level = 'A1',
    this.textId,
    this.ex,
    this.exFr,
    this.form,
    this.art,
    this.pos,
  });

  /// Mot affiché, avec article pour les noms (« la casa », « l'acqua »).
  String get display {
    final a = art;
    if (a == null || a.isEmpty) return it;
    return a.endsWith("'") ? '$a$it' : '$a $it';
  }

  /// Forme à retrouver dans la phrase à trous.
  String get clozeAnswer => form ?? it;

  /// L'exemple coupé autour de la forme : (avant, mot, après), ou null si la
  /// forme n'apparaît pas comme mot entier.
  (String, String, String)? get cloze {
    final s = ex;
    if (s == null) return null;
    final target = clozeAnswer;
    final re = RegExp(
      '(?<![\\p{L}])${RegExp.escape(target)}(?![\\p{L}])',
      caseSensitive: false,
      unicode: true,
    );
    final m = re.firstMatch(s);
    if (m == null) return null;
    return (s.substring(0, m.start), m.group(0)!, s.substring(m.end));
  }

  factory VocabCard.fromJson(String id, Map<String, dynamic> j) => VocabCard(
    id: id,
    it: j['it'] as String,
    fr: j['fr'] as String,
    level: (j['level'] ?? 'A1') as String,
    textId: j['textId'] as String?,
    ex: j['ex'] as String?,
    exFr: j['exFr'] as String?,
    form: j['form'] as String?,
    art: j['art'] as String?,
    pos: j['pos'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'it': it,
    'fr': fr,
    'level': level,
    'textId': ?textId,
    'ex': ?ex,
    'exFr': ?exFr,
    'form': ?form,
    'art': ?art,
    'pos': ?pos,
  };
}

enum DeckKind { level, theme, mine }

class Deck {
  final String id;
  final DeckKind kind;
  final String title;
  final String subtitle;
  final String icon;
  final String? level;
  final String? theme;

  /// Identifiants des cartes, dans l'ordre d'apprentissage (fréquence).
  final List<String> cardIds;

  const Deck({
    required this.id,
    required this.kind,
    required this.title,
    this.subtitle = '',
    this.icon = '',
    this.level,
    this.theme,
    required this.cardIds,
  });

  factory Deck.fromJson(Map<String, dynamic> j) => Deck(
    id: j['id'] as String,
    kind: switch (j['kind']) {
      'level' => DeckKind.level,
      'mine' => DeckKind.mine,
      _ => DeckKind.theme,
    },
    title: j['title'] as String,
    subtitle: (j['subtitle'] ?? '') as String,
    icon: (j['icon'] ?? '') as String,
    level: j['level'] as String?,
    theme: j['theme'] as String?,
    cardIds: [for (final c in j['cards'] as List) c as String],
  );
}

/// Contenu de decks.json.
class DeckLibrary {
  final Map<String, VocabCard> cards;
  final List<Deck> decks;
  const DeckLibrary(this.cards, this.decks);

  static const empty = DeckLibrary({}, []);

  factory DeckLibrary.fromJson(Map<String, dynamic> j) {
    final cards = <String, VocabCard>{
      for (final e in (j['cards'] as Map<String, dynamic>).entries)
        e.key: VocabCard.fromJson(e.key, e.value as Map<String, dynamic>),
    };
    final decks = [
      for (final d in j['decks'] as List)
        Deck.fromJson(d as Map<String, dynamic>),
    ];
    return DeckLibrary(cards, decks);
  }

  Deck? deck(String id) {
    for (final d in decks) {
      if (d.id == id) return d;
    }
    return null;
  }
}

// --- Vérification des réponses saisies -------------------------------------

enum AnswerMatch {
  /// Réponse exacte.
  exact,

  /// Juste aux accents près (« perche » pour « perché »).
  accents,

  /// Une petite faute de frappe sur un mot assez long.
  typo,
  wrong;

  bool get accepted => this != wrong;
}

const _accents = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', //
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o',
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
  'ç': 'c', 'ñ': 'n',
};

final _articleRe = RegExp(
  r"^(il|lo|la|i|gli|le|un|uno|una|l'|un')\s*",
  caseSensitive: false,
);

/// Minuscules, apostrophes typographiques unifiées, ponctuation et article
/// initial retirés, espaces normalisés.
String normalizeAnswer(String s, {bool keepAccents = true}) {
  var t = s.toLowerCase().replaceAll('’', "'").replaceAll('`', "'").trim();
  t = t.replaceAll(RegExp(r"[^\p{L}' ]", unicode: true), ' ');
  t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  final stripped = t.replaceFirst(_articleRe, '').trim();
  if (stripped.isNotEmpty) t = stripped;
  if (!keepAccents) {
    t = t.split('').map((c) => _accents[c] ?? c).join();
  }
  return t;
}

int _levenshtein(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a[i - 1] == b[j - 1] ? 0 : 1;
      cur[j] = [
        prev[j] + 1,
        cur[j - 1] + 1,
        prev[j - 1] + cost,
      ].reduce((x, y) => x < y ? x : y);
    }
    prev = cur;
  }
  return prev[b.length];
}

/// Compare une saisie à une ou plusieurs réponses acceptées, sans tenir
/// compte de la casse, de l'article ni de la ponctuation ; signale les
/// accents manquants et tolère une faute de frappe sur les mots de 5 lettres
/// et plus.
AnswerMatch checkAnswer(String input, Iterable<String> accepted) {
  final got = normalizeAnswer(input);
  if (got.isEmpty) return AnswerMatch.wrong;
  final gotBare = normalizeAnswer(input, keepAccents: false);
  var best = AnswerMatch.wrong;
  for (final a in accepted) {
    final want = normalizeAnswer(a);
    if (want.isEmpty) continue;
    if (got == want) return AnswerMatch.exact;
    final wantBare = normalizeAnswer(a, keepAccents: false);
    if (gotBare == wantBare) {
      best = AnswerMatch.accents;
    } else if (best == AnswerMatch.wrong &&
        wantBare.length >= 5 &&
        _levenshtein(gotBare, wantBare) <= 1) {
      best = AnswerMatch.typo;
    }
  }
  return best;
}
