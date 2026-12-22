// Modèles du contenu, alignés sur les JSON du site (src/texts, src/books).

const levels = ['A1', 'A2', 'B1', 'B2', 'C1', 'C2'];

class Facet {
  final String id;
  final String name;
  final String icon;
  const Facet(this.id, this.name, this.icon);

  factory Facet.fromJson(Map<String, dynamic> j) => Facet(
    j['id'] as String,
    j['name'] as String,
    (j['icon'] ?? '') as String,
  );
}

class Taxonomy {
  final List<Facet> genres;
  final List<Facet> themes;
  const Taxonomy(this.genres, this.themes);

  factory Taxonomy.fromJson(Map<String, dynamic> j) => Taxonomy(
    [for (final g in j['genres'] as List) Facet.fromJson(g)],
    [
      for (final t in (j['themes'] ?? j['categories'] ?? []) as List)
        Facet.fromJson(t),
    ],
  );

  Facet? genre(String? id) => _find(genres, id);
  Facet? theme(String? id) => _find(themes, id);
  static Facet? _find(List<Facet> l, String? id) {
    for (final f in l) {
      if (f.id == id) return f;
    }
    return null;
  }
}

/// Entrée de l'index du catalogue (texts/index.json).
class TextMeta {
  final String id;
  final String title;
  final String level;
  final String excerpt;
  final int wordCount;
  final String? genre;
  final String? theme;

  const TextMeta({
    required this.id,
    required this.title,
    required this.level,
    required this.excerpt,
    required this.wordCount,
    this.genre,
    this.theme,
  });

  factory TextMeta.fromJson(Map<String, dynamic> j) => TextMeta(
    id: j['id'] as String,
    title: j['title'] as String,
    level: j['level'] as String,
    excerpt: (j['excerpt'] ?? '') as String,
    wordCount: (j['wordCount'] ?? 0) as int,
    genre: j['genre'] as String?,
    theme: j['category'] as String?,
  );

  /// Minutes de lecture estimées (≈ 100 mots/min pour un apprenant).
  int get minutes => (wordCount / 100).ceil().clamp(1, 60);
}

class Question {
  final String q;
  final List<String> options;
  final int correct;
  final String? explanation;
  const Question(this.q, this.options, this.correct, this.explanation);

  factory Question.fromJson(Map<String, dynamic> j) => Question(
    // quatre livres nomment ce champ « question »
    (j['q'] ?? j['question']) as String,
    [for (final o in j['options'] as List) o as String],
    j['correct'] as int,
    j['explanation'] as String?,
  );
}

/// Une phrase du texte, telle qu'affichée et telle que prononcée.
class Sentence {
  /// Index plat sur tout le document : sert aussi de nom au fichier audio.
  final int index;
  final int paragraph;
  final String display;
  final String spoken;
  const Sentence(this.index, this.paragraph, this.display, this.spoken);

  bool get speakable => RegExp(r'\p{L}', unicode: true).hasMatch(spoken);
}

/// Document lisible : un texte du catalogue ou un chapitre de livre.
class ReadingDoc {
  /// Identifiant de progression ("marco", "book:pinocchio/01").
  final String key;

  /// Chemin audio relatif ("marco", "books/pinocchio/pinocchio-01").
  final String audioPath;
  final String title;
  final String? subtitle;
  final String level;
  final List<List<Sentence>> paragraphs;
  final Map<String, String> words;
  final Map<String, String> sentenceTranslations;
  final List<Question> questions;

  ReadingDoc({
    required this.key,
    required this.audioPath,
    required this.title,
    this.subtitle,
    required this.level,
    required this.paragraphs,
    required this.words,
    required this.sentenceTranslations,
    required this.questions,
  });

  List<Sentence> get sentences => [for (final p in paragraphs) ...p];

  static final _splitRe = RegExp(r'[^.!?]+[.!?]*\s*');

  /// Même découpage que le lecteur web (ReaderView.vue) et que le script de
  /// génération audio (tts_v2/extract_sentences.py) : l'index d'une phrase
  /// désigne donc le même fichier MP3 partout.
  static List<String> splitSentences(String p) {
    final m = _splitRe.allMatches(p).map((e) => e.group(0)!).toList();
    return m.isEmpty ? [p] : m;
  }

  factory ReadingDoc.fromJson(
    Map<String, dynamic> j, {
    required String key,
    required String audioPath,
    required String level,
    String? subtitle,
  }) {
    final paras = [for (final p in j['paragraphs'] as List) p as String];
    final tts = j['ttsParagraphs'] as List?;
    var idx = 0;
    final out = <List<Sentence>>[];
    for (var pi = 0; pi < paras.length; pi++) {
      final shown = splitSentences(paras[pi]);
      final spokenRaw = (tts != null && pi < tts.length && tts[pi] is String)
          ? splitSentences(tts[pi] as String)
          : null;
      final useSpoken = spokenRaw != null && spokenRaw.length == shown.length;
      out.add([
        for (var si = 0; si < shown.length; si++)
          Sentence(
            idx++,
            pi,
            shown[si].trim(),
            (useSpoken ? spokenRaw[si] : shown[si]).trim(),
          ),
      ]);
    }
    return ReadingDoc(
      key: key,
      audioPath: audioPath,
      title: j['title'] as String,
      subtitle: subtitle,
      level: level,
      paragraphs: out,
      words: {
        for (final e in ((j['words'] ?? {}) as Map).entries)
          e.key as String: e.value.toString(),
      },
      sentenceTranslations: {
        for (final e in ((j['sentences'] ?? {}) as Map).entries)
          e.key as String: e.value.toString(),
      },
      questions: [
        for (final q in (j['questions'] ?? []) as List) Question.fromJson(q),
      ],
    );
  }

  String? translateSentence(String s) =>
      sentenceTranslations[s.trim().replaceAll(RegExp(r'\s+'), ' ')];

  /// Traduction d'un mot : forme exacte, puis sans apostrophe finale, puis
  /// partie après l'élision (« l'esercizio » → « esercizio »).
  String? translateWord(String raw) {
    final w = raw.toLowerCase().replaceAll('’', "'");
    final candidates = [
      w,
      w.replaceAll(RegExp(r"'$"), ''),
      if (w.contains("'")) w.substring(w.lastIndexOf("'") + 1),
    ];
    for (final c in candidates) {
      final t = words[c];
      if (t != null) return t;
    }
    return null;
  }

  int get wordCount => sentences.fold(
    0,
    (n, s) => n + RegExp(r'\p{L}+', unicode: true).allMatches(s.display).length,
  );
}

class BookChapter {
  final String id;
  final String title;
  const BookChapter(this.id, this.title);
}

class Book {
  final String id;
  final String title;
  final String author;
  final String level;
  final String? levelNote;
  final int wordCount;
  final List<BookChapter> chapters;

  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.level,
    this.levelNote,
    required this.wordCount,
    required this.chapters,
  });
}
