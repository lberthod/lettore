// Dictionnaire italien → français (Dizionario) et tableaux de conjugaison,
// embarqués hors ligne : copie telle quelle de src/dictionary du site
// (voir tool/sync_content.sh). Même découpage que le site (src/lib/dictionary.js) :
//
// - word-index/<k>.json : forme fléchie (minuscules) → lemme, 39 208 formes ;
// - lemmas/<k>.json     : lemme → fiche (fr, pos, definition_it, examples…) ;
// - conjugations/<k>.json : verbe → { temps → { personne → forme } } ;
// - entries.json        : index léger (lemma, fr, isVerb) pour la recherche ;
// - proper-nouns.json   : noms propres (repli).
//
// <k> = initiale a-z, sinon « _ » (shard-key.js). Chaque shard n'est lu et
// décodé qu'à la première demande, puis gardé en mémoire.

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Lit un fichier texte du dictionnaire (chemin relatif à la racine du projet).
typedef DictAssetLoader = Future<String> Function(String path);

Future<String> _bundleLoader(String path) =>
    rootBundle.loadString(path, cache: false);

dynamic _decode(String s) => jsonDecode(s);

class DictExample {
  final String it;
  final String fr;
  const DictExample(this.it, this.fr);
}

/// Fiche d'un lemme.
class DictEntry {
  final String lemma;
  final String fr;

  /// Nature grammaticale, en italien, telle que dans les données
  /// (« verbo (intransitivo, irregolare) », « sostantivo (f.) »…).
  final String pos;
  final String? definitionIt;
  final List<DictExample> examples;
  final List<String> synonyms;
  final bool isVerb;

  /// formale, informale, letterario, dialettale (≈ 10 % des fiches).
  final String? register;

  const DictEntry({
    required this.lemma,
    required this.fr,
    required this.pos,
    this.definitionIt,
    this.examples = const [],
    this.synonyms = const [],
    this.isVerb = false,
    this.register,
  });

  factory DictEntry.fromJson(Map<String, dynamic> j) => DictEntry(
    lemma: j['lemma'] as String,
    fr: (j['fr'] ?? '') as String,
    pos: (j['pos'] ?? '') as String,
    definitionIt: _nonEmpty(j['definition_it']),
    examples: [
      for (final e in (j['examples'] ?? const []) as List)
        if (e is Map && e['it'] is String)
          DictExample(e['it'] as String, (e['fr'] ?? '') as String),
    ],
    synonyms: [
      for (final s in (j['synonyms'] ?? const []) as List)
        if (s is String && s.trim().isNotEmpty) s,
    ],
    isVerb: j['isVerb'] == true,
    register: _nonEmpty(j['register']),
  );

  /// Première traduction (avant la première virgule / barre).
  String get shortFr => fr.split(RegExp(r'\s*[,/;]\s*')).first;
}

String? _nonEmpty(Object? v) =>
    v is String && v.trim().isNotEmpty ? v.trim() : null;

/// Nom propre (ville, personnage, œuvre…), hors dictionnaire courant.
class ProperNoun {
  final String surface;
  final String name;
  final String category;
  final String fr;
  final String? descriptionIt;
  final String? descriptionFr;
  const ProperNoun({
    required this.surface,
    required this.name,
    required this.category,
    required this.fr,
    this.descriptionIt,
    this.descriptionFr,
  });

  factory ProperNoun.fromJson(Map<String, dynamic> j) => ProperNoun(
    surface: (j['surface'] ?? '') as String,
    name: (j['name'] ?? '') as String,
    category: (j['category'] ?? '') as String,
    fr: (j['fr'] ?? '') as String,
    descriptionIt: _nonEmpty(j['description_it']),
    descriptionFr: _nonEmpty(j['description_fr']),
  );
}

/// Un temps de conjugaison : personnes dans l'ordre io → loro.
class ConjTense {
  final String key;
  final String label;
  final List<(String person, String form)> rows;
  const ConjTense(this.key, this.label, this.rows);
}

/// Un mode (Indicativo, Congiuntivo…) et ses temps présents dans les données.
class ConjMood {
  final String label;
  final List<ConjTense> tenses;
  const ConjMood(this.label, this.tenses);
}

/// Table de conjugaison d'un verbe.
///
/// Les données contiennent toujours presente, passatoProssimo, imperfetto,
/// futuro, congiuntivoPresente, condizionale et imperativo (rarement
/// passatoRemoto / congiuntivoImperfetto). L'auxiliaire et le participe
/// passé sont lus dans le passato prossimo ; le gérondif est déduit de
/// l'imparfait (andavo → andando, facevo → facendo), absent des données.
class Conjugation {
  final String verb;
  final Map<String, Map<String, String>> tenses;
  final String? note;

  const Conjugation(this.verb, this.tenses, {this.note});

  static const persons = ['io', 'tu', 'lui/lei', 'noi', 'voi', 'loro'];

  static const tenseLabels = {
    'presente': 'Presente',
    'passatoProssimo': 'Passato prossimo',
    'imperfetto': 'Imperfetto',
    'passatoRemoto': 'Passato remoto',
    'futuro': 'Futuro semplice',
    'congiuntivoPresente': 'Presente',
    'congiuntivoImperfetto': 'Imperfetto',
    'condizionale': 'Presente',
    'imperativo': 'Presente',
  };

  static const _moods = [
    (
      'Indicativo',
      ['presente', 'passatoProssimo', 'imperfetto', 'passatoRemoto', 'futuro'],
    ),
    ('Congiuntivo', ['congiuntivoPresente', 'congiuntivoImperfetto']),
    ('Condizionale', ['condizionale']),
    ('Imperativo', ['imperativo']),
  ];

  factory Conjugation.fromJson(String verb, Map<String, dynamic> j) {
    final tenses = <String, Map<String, String>>{};
    String? note;
    for (final MapEntry(:key, :value) in j.entries) {
      if (value is String) {
        note = value;
        continue;
      }
      if (value is! Map) continue;
      final k = key == 'passato_remoto' ? 'passatoRemoto' : key;
      final rows = <String, String>{};
      for (final MapEntry(key: p, value: f) in value.entries) {
        if (f is! String || f.trim().isEmpty) continue;
        final person = (p == 'lei' || p == 'Lei') ? 'lui/lei' : p as String;
        rows.putIfAbsent(person, () => f.trim());
      }
      tenses[k] = rows;
    }
    return Conjugation(verb, tenses, note: note);
  }

  /// Modes et temps dans l'ordre d'affichage (seulement ceux présents).
  List<ConjMood> get moods => [
    for (final (label, keys) in _moods)
      if (keys.any(tenses.containsKey))
        ConjMood(label, [
          for (final k in keys)
            if (tenses[k] case final t?)
              ConjTense(k, tenseLabels[k]!, [
                for (final p in persons)
                  if (t[p] case final f?) (p, f),
              ]),
        ]),
  ];

  bool get isReflexive => verb.endsWith('rsi');

  /// Pronoms atones en tête d'une forme (« mi sono », « me ne vado », « l'ho »).
  static final _clitic = RegExp(
    r"^((mi|ti|si|ci|vi|me|te|se|ce|ve|ne|lo|la|li|le|gli)\s+|[mtsvcl]')+",
  );

  /// Pronoms soudés à l'infinitif (coricarsi, andarsene, farcela, esserci).
  static final _encliticSuffix = RegExp(
    r'r(si|sene|sela|cela|cene|ci|ne|la|le|lo|li)$',
  );
  static const _essere = {'sono', 'sei', 'è', 'siamo', 'siete'};
  static const _avere = {'ho', 'hai', 'ha', 'abbiamo', 'avete', 'hanno'};

  String? _pp() {
    final t = tenses['passatoProssimo'];
    if (t == null) return null;
    final f = t['io'] ?? t['lui/lei'] ?? (t.isEmpty ? null : t.values.first);
    return f?.replaceFirst(_clitic, '');
  }

  /// « essere » ou « avere » (null si indéterminable).
  String? get auxiliary {
    final f = _pp();
    if (f == null) return null;
    final first = f.split(' ').first;
    if (_essere.contains(first)) return 'essere';
    if (_avere.contains(first)) return 'avere';
    return null;
  }

  /// Participe passé (« andato », « stato/a »).
  String? get pastParticiple {
    final f = _pp();
    if (f == null) return null;
    final i = f.indexOf(' ');
    return i < 0 ? null : f.substring(i + 1).trim();
  }

  /// Gérondif présent, déduit de l'imparfait (non fourni par les données).
  String? get gerund {
    final f = tenses['imperfetto']?['io']?.replaceFirst(_clitic, '');
    if (f == null || f.contains(' ')) return null;
    String? g;
    if (f == 'ero') {
      g = 'essendo';
    } else if (f.endsWith('avo')) {
      g = '${f.substring(0, f.length - 3)}ando';
    } else if (f.endsWith('evo') || f.endsWith('ivo')) {
      g = '${f.substring(0, f.length - 3)}endo';
    }
    if (g == null) return null;
    final suffix = _encliticSuffix.firstMatch(verb)?.group(1);
    return suffix == null ? g : '$g$suffix';
  }
}

/// Résultat de recherche (index léger).
class DictSearchHit {
  final String lemma;
  final String fr;
  final bool isVerb;

  /// Forme fléchie qui a mené au lemme (« andavo » → andare), sinon null.
  final String? viaForm;

  /// true si la correspondance vient de la traduction française.
  final bool viaFrench;

  const DictSearchHit({
    required this.lemma,
    required this.fr,
    required this.isVerb,
    this.viaForm,
    this.viaFrench = false,
  });
}

class _Item {
  final String lemma;
  final String fold;
  final String fr;
  final String frFold;
  final bool isVerb;
  _Item(this.lemma, this.fr, this.isVerb)
    : fold = DictionaryRepo.fold(lemma),
      frFold = DictionaryRepo.fold(fr);
}

class _Catalog {
  final List<_Item> items; // triés par fold
  final Map<String, _Item> byLemma;
  _Catalog(this.items, this.byLemma);
}

class DictionaryRepo {
  DictionaryRepo({
    DictAssetLoader? loader,
    this.base = 'assets/content/dictionary',
  }) : _load = loader ?? _bundleLoader;

  /// Instance partagée (assets embarqués) pour les écrans.
  static final DictionaryRepo instance = DictionaryRepo();

  final String base;
  final DictAssetLoader _load;

  final Map<String, Future<Map<String, dynamic>>> _shards = {};
  final Map<String, List<String>> _sortedForms = {};
  Future<_Catalog>? _catalog;
  Future<List<ProperNoun>>? _properNouns;
  Future<Map<String, dynamic>>? _meta;

  // --- Normalisation ---------------------------------------------------------

  /// Même clé de shard que le site (shard-key.js) : initiale a-z, sinon « _ ».
  static String shardKey(String s) {
    final t = _compose(s).trim();
    if (t.isEmpty) return '_';
    final c = t[0].toLowerCase();
    final u = c.codeUnitAt(0);
    return (u >= 0x61 && u <= 0x7a) ? c : '_';
  }

  static final _combining = RegExp('([aeiouAEIOU])([\u0300\u0301])');
  static const _grave = {
    'a': 'à', 'e': 'è', 'i': 'ì', 'o': 'ò', 'u': 'ù', //
    'A': 'À', 'E': 'È', 'I': 'Ì', 'O': 'Ò', 'U': 'Ù',
  };
  static const _acute = {
    'a': 'á', 'e': 'é', 'i': 'í', 'o': 'ó', 'u': 'ú', //
    'A': 'Á', 'E': 'É', 'I': 'Í', 'O': 'Ó', 'U': 'Ú',
  };

  /// NFC partiel : voyelle + accent combinant → caractère précomposé.
  static String _compose(String s) => s.contains(RegExp('[\u0300\u0301]'))
      ? s.replaceAllMapped(
          _combining,
          (m) => (m[2] == '\u0300' ? _grave : _acute)[m[1]!]!,
        )
      : s;

  static final _edgePunct = RegExp(
    r"^[^\p{L}\p{N}']+|[^\p{L}\p{N}']+$",
    unicode: true,
  );

  /// Comme normalize() du site : NFC, trim, apostrophes typographiques → ',
  /// ponctuation de bord retirée. La casse est conservée (voir [lookupKeys]).
  static String clean(String s) =>
      _compose(s)
          .replaceAll(RegExp('[’‘´`ʼ]'), "'")
          .trim()
          .replaceAll(_edgePunct, '')
          .replaceAll(RegExp(r'\s+'), ' ');

  /// Minuscules sans accents, pour la recherche tolérante (« citta » → città).
  static String fold(String s) {
    final b = StringBuffer();
    for (final r in clean(s).toLowerCase().runes) {
      final c = String.fromCharCode(r);
      b.write(_fold[c] ?? c);
    }
    return b.toString();
  }

  static const _fold = {
    'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', //
    'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', //
    'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', //
    'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', //
    'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', //
    'ç': 'c', 'œ': 'oe', 'æ': 'ae',
  };

  /// Clés essayées dans word-index pour une forme rencontrée dans un texte :
  /// telle quelle, en minuscules, puis sans l'article/préposition élidé
  /// (« dell'acqua » → « acqua »), puis sans l'apostrophe finale.
  static List<String> lookupKeys(String raw) {
    final s = clean(raw);
    if (s.isEmpty) return const [];
    final lower = s.toLowerCase();
    final keys = <String>[s, lower];
    final i = lower.lastIndexOf("'");
    if (i >= 0) {
      final after = lower.substring(i + 1);
      if (after.isNotEmpty) keys.add(after);
      if (i == lower.length - 1 && i > 0) keys.add(lower.substring(0, i));
    }
    // Lemmes à majuscule dans les données (« Abramo »)
    keys.add(lower[0].toUpperCase() + lower.substring(1));
    return keys.toSet().toList();
  }

  // --- Chargement -------------------------------------------------------------

  Future<Map<String, dynamic>> _shard(String dir, String key) =>
      _shards.putIfAbsent('$dir/$key', () async {
        String s;
        try {
          s = await _load('$base/$dir/$key.json');
        } catch (_) {
          return const <String, dynamic>{}; // shard absent (ex. conjugations/h)
        }
        return (await _json(s) as Map).cast<String, dynamic>();
      });

  Future<dynamic> _json(String s) =>
      s.length > 100000 ? compute(_decode, s) : Future.value(jsonDecode(s));

  Future<_Catalog> _loadCatalog() => _catalog ??= () async {
    final list = await _json(await _load('$base/entries.json')) as List;
    final items = [
      for (final e in list)
        _Item(
          e['lemma'] as String,
          (e['fr'] ?? '') as String,
          e['isVerb'] == true,
        ),
    ]..sort((a, b) => a.fold.compareTo(b.fold));
    return _Catalog(items, {for (final i in items) i.lemma: i});
  }();

  /// Précharge l'index de recherche (à appeler à l'ouverture de l'écran).
  Future<void> warmUp() => _loadCatalog();

  /// Compteurs (lemmaCount, verbCount, conjugatedVerbCount, indexedFormCount).
  Future<Map<String, dynamic>> meta() => _meta ??= () async {
    return (jsonDecode(await _load('$base/meta.json')) as Map)
        .cast<String, dynamic>();
  }();

  // --- Consultation ----------------------------------------------------------

  /// Forme fléchie → lemme (« andavo » → « andare », « l'esercizio » →
  /// « esercizio », « È » → « essere »). null si absente de l'index.
  Future<String?> resolveLemma(String form) async {
    for (final k in lookupKeys(form)) {
      final wi = await _shard('word-index', shardKey(k));
      final l = wi[k];
      if (l is String) return l;
    }
    return null;
  }

  /// Fiche d'un lemme exact (sans passer par les formes fléchies).
  Future<DictEntry?> entry(String lemma) async {
    final j = (await _shard('lemmas', shardKey(lemma)))[lemma];
    return j is Map<String, dynamic> ? DictEntry.fromJson(j) : null;
  }

  /// Forme rencontrée (fléchie, élidée, majuscule…) → fiche du lemme.
  Future<DictEntry?> lookup(String form) async {
    final lemma = await resolveLemma(form);
    if (lemma != null) return entry(lemma);
    final c = clean(form);
    return c.isEmpty ? null : entry(c);
  }

  /// Table de conjugaison d'un verbe (infinitif ou forme conjuguée).
  Future<Conjugation?> conjugation(String verb) async {
    final exact = clean(verb).toLowerCase();
    if (exact.isEmpty) return null;
    // Infinitif exact d'abord (« andarsene » a sa propre table), puis lemme.
    for (final v in {exact, ?await resolveLemma(verb)}) {
      final j = (await _shard('conjugations', shardKey(v)))[v];
      if (j is Map<String, dynamic>) return Conjugation.fromJson(v, j);
    }
    return null;
  }

  /// Nom propre (« Firenze », « Pinocchio »…), repli hors dictionnaire.
  Future<ProperNoun?> properNoun(String form) async {
    final key = clean(form).toLowerCase();
    if (key.isEmpty) return null;
    final list = await (_properNouns ??= () async {
      final l = jsonDecode(await _load('$base/proper-nouns.json')) as List;
      return [for (final p in l) ProperNoun.fromJson(p)];
    }());
    for (final p in list) {
      if (p.surface == key) return p;
    }
    return null;
  }

  // --- Recherche -------------------------------------------------------------

  /// Recherche instantanée : lemmes commençant par la requête (accents
  /// ignorés), formes fléchies commençant par la requête (→ leur lemme),
  /// puis traductions françaises contenant la requête (début de mot d'abord).
  Future<List<DictSearchHit>> search(String query, {int limit = 60}) async {
    final raw = clean(query).toLowerCase();
    final q = fold(query);
    if (q.isEmpty) return const [];
    final cat = await _loadCatalog();
    final out = <String, DictSearchHit>{};

    void add(_Item i, {String? via, bool fr = false}) {
      if (out.length >= limit || out.containsKey(i.lemma)) return;
      out[i.lemma] = DictSearchHit(
        lemma: i.lemma,
        fr: i.fr,
        isVerb: i.isVerb,
        viaForm: via,
        viaFrench: fr,
      );
    }

    // 1. Lemmes : préfixe sur la clé sans accents (recherche dichotomique).
    final items = cat.items;
    final lemmaHits = <_Item>[];
    for (
      var i = _lowerBound(items.length, (k) => items[k].fold, q);
      i < items.length && items[i].fold.startsWith(q);
      i++
    ) {
      lemmaHits.add(items[i]);
    }
    // Correspondance exacte (avec accents) en tête, puis les plus courts.
    int exact(_Item i) => i.lemma.toLowerCase() == raw ? 0 : 1;
    lemmaHits.sort((a, b) {
      var c = exact(a).compareTo(exact(b));
      if (c == 0) c = a.fold.length.compareTo(b.fold.length);
      return c != 0 ? c : a.fold.compareTo(b.fold);
    });
    for (final i in lemmaHits) {
      add(i);
    }

    // 2. Formes fléchies (shard de l'initiale), après élision éventuelle.
    final ap = raw.lastIndexOf("'");
    final formQ = ap >= 0 && ap < raw.length - 1 ? raw.substring(ap + 1) : raw;
    if (out.length < limit && formQ.isNotEmpty) {
      final key = shardKey(formQ);
      final wi = await _shard('word-index', key);
      final forms = _sortedForms[key] ??=
          (wi.keys.where((k) => k == k.toLowerCase()).toList()..sort());
      final formHits = <String>[];
      for (
        var i = _lowerBound(forms.length, (k) => forms[k], formQ);
        i < forms.length && forms[i].startsWith(formQ);
        i++
      ) {
        formHits.add(forms[i]);
      }
      formHits.sort((a, b) {
        final c = a.length.compareTo(b.length);
        return c != 0 ? c : a.compareTo(b);
      });
      for (final f in formHits) {
        if (out.length >= limit) break;
        final item = cat.byLemma[wi[f]];
        if (item != null) add(item, via: f == item.lemma ? null : f);
      }
    }

    // 3. Traductions françaises (≥ 2 lettres).
    if (out.length < limit && q.length >= 2) {
      final starts = <_Item>[];
      final inside = <_Item>[];
      final wordStart = RegExp('(^|[^a-z])${RegExp.escape(q)}');
      for (final i in items) {
        if (out.containsKey(i.lemma)) continue;
        if (!i.frFold.contains(q)) continue;
        (wordStart.hasMatch(i.frFold) ? starts : inside).add(i);
      }
      int byLen(_Item a, _Item b) {
        final c = a.fr.length.compareTo(b.fr.length);
        return c != 0 ? c : a.fold.compareTo(b.fold);
      }

      starts.sort(byLen);
      inside.sort(byLen);
      for (final i in [...starts, ...inside]) {
        if (out.length >= limit) break;
        add(i, fr: true);
      }
    }
    return out.values.toList();
  }

  static int _lowerBound(int n, String Function(int) at, String q) {
    var lo = 0, hi = n;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (at(mid).compareTo(q) < 0) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    return lo;
  }
}
