import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../audio/reader_audio.dart';
import '../content_repo.dart';
import '../dictionary/entry_card.dart';
import '../models.dart';
import '../premium/premium.dart';
import 'paywall_screen.dart';
import '../store.dart';
import '../ui/art.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'quiz_screen.dart';

typedef DocLoader = Future<ReadingDoc> Function(ContentRepo repo);

class ReaderScreen extends StatefulWidget {
  final DocLoader loader;
  final (Book, BookChapter)? Function()? nextChapter;
  const ReaderScreen({super.key, required this.loader, this.nextChapter});

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _Token {
  final String text;
  final int wordRank; // -1 pour espaces et ponctuation
  TapGestureRecognizer? recognizer;
  _Token(this.text, this.wordRank);
}

class _ReaderScreenState extends State<ReaderScreen>
    with WidgetsBindingObserver {
  static final _wordRe = RegExp(r"(\p{L}[\p{L}'’-]*)", unicode: true);

  ReadingDoc? _doc;
  ReaderAudio? _audio;
  Object? _error;
  final Map<int, List<_Token>> _tokens = {};
  final Map<int, GlobalKey> _paragraphKeys = {};
  final _scroll = ScrollController();

  (int, int)? _selected; // (phrase, token) surligné pendant la fiche
  DateTime? _activeSince;
  int _readSeconds = 0;
  int _maxSeenSentence = 0;
  Timer? _timeTicker;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _activeSince = DateTime.now();
    _store; // initialisé tant que le contexte est actif
    // enregistre le temps de lecture au fil de l'eau (objectif du jour, série)
    _timeTicker = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _commitTime(),
    );
    _load();
    _scroll.addListener(_onScroll);
  }

  Future<void> _load() async {
    try {
      final doc = await widget.loader(context.read<ContentRepo>());
      if (!mounted) return;
      for (final s in doc.sentences) {
        final toks = <_Token>[];
        var rank = 0;
        for (final part in _splitKeep(s.display)) {
          final isWord =
              _wordRe.hasMatch(part) &&
              _wordRe.firstMatch(part)!.group(0) == part;
          final tok = _Token(part, isWord ? rank++ : -1);
          if (isWord) {
            tok.recognizer = TapGestureRecognizer()
              ..onTap = () => _onWordTap(s, toks.indexOf(tok), part);
          }
          toks.add(tok);
        }
        _tokens[s.index] = toks;
      }
      for (var i = 0; i < doc.paragraphs.length; i++) {
        _paragraphKeys[i] = GlobalKey();
      }
      final store = context.read<AppStore>();
      final audio = ReaderAudio(doc)
        ..speed = store.speed
        ..onSentence = (i) {
          _markSentence(i);
          if (store.autoScroll) _scrollToSentence(i);
        };
      audio.addListener(() {
        if (mounted) setState(() {});
      });
      setState(() {
        _doc = doc;
        _audio = audio;
      });
      // reprend là où on s'était arrêté
      final p = store.progressOf(doc.key);
      if (p != null && !p.finished && p.sentence > 0) {
        _maxSeenSentence = p.sentence;
        audio.startAt = p.sentence;
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _scrollToSentence(p.sentence),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// Découpe en gardant mots et séparateurs.
  List<String> _splitKeep(String s) {
    final out = <String>[];
    var last = 0;
    for (final m in _wordRe.allMatches(s)) {
      if (m.start > last) out.add(s.substring(last, m.start));
      out.add(m.group(0)!);
      last = m.end;
    }
    if (last < s.length) out.add(s.substring(last));
    return out;
  }

  // --- Temps de lecture ---

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _activeSince = DateTime.now();
    } else {
      _commitTime(resume: false);
      if (state == AppLifecycleState.paused) _audio?.pause();
    }
  }

  void _flushTime() {
    if (_activeSince != null) {
      _readSeconds += DateTime.now()
          .difference(_activeSince!)
          .inSeconds
          .clamp(0, 3600);
      _activeSince = null;
    }
  }

  late final AppStore _store = context.read<AppStore>();

  void _commitTime({bool resume = true, bool deferred = false}) {
    final wasActive = _activeSince != null;
    _flushTime();
    if (_readSeconds > 0) {
      final secs = _readSeconds;
      _readSeconds = 0;
      // en dispose, l'arbre est verrouillé : on notifie juste après
      deferred
          ? Future.microtask(() => _store.addReadingSeconds(secs))
          : _store.addReadingSeconds(secs);
    }
    if (resume && wasActive) _activeSince = DateTime.now();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timeTicker?.cancel();
    _commitTime(resume: false, deferred: true);
    for (final toks in _tokens.values) {
      for (final t in toks) {
        t.recognizer?.dispose();
      }
    }
    _audio?.dispose();
    _scroll.dispose();
    super.dispose();
  }

  // --- Progression ---

  void _markSentence(int i) {
    final doc = _doc!;
    if (i > _maxSeenSentence) _maxSeenSentence = i;
    context.read<AppStore>().reachSentence(
      doc.key,
      _maxSeenSentence,
      doc.sentences.length,
    );
  }

  void _onScroll() {
    final doc = _doc;
    if (doc == null || _autoMoving || !_scroll.hasClients) return;
    final max = _scroll.position.maxScrollExtent;
    if (max <= 0) return;
    final ratio = (_scroll.offset / max).clamp(0.0, 1.0);
    final i = (ratio * (doc.sentences.length - 1)).round();
    if (i > _maxSeenSentence + 2) _markSentence(i);
  }

  int _scrollRun = 0;

  /// Défilement piloté par l'app : à ne pas compter comme de la lecture.
  bool _autoMoving = false;

  /// Amène la phrase à l'écran. La liste ne construit que les paragraphes
  /// proches : pour une cible lointaine, on saute à la position estimée et on
  /// corrige jusqu'à la trouver.
  Future<void> _scrollToSentence(int sentenceIndex) async {
    final doc = _doc;
    if (doc == null) return;
    final target = doc.sentences
        .firstWhere(
          (s) => s.index == sentenceIndex,
          orElse: () => doc.sentences.first,
        )
        .paragraph;
    int weight(int k) =>
        doc.paragraphs[k].fold(30, (n, s) => n + s.display.length);
    final run = ++_scrollRun;
    _autoMoving = true;
    try {
      for (var step = 0; step < 60; step++) {
        final ctx = _paragraphKeys[target]?.currentContext;
        if (ctx != null && ctx.mounted) {
          await Scrollable.ensureVisible(
            ctx,
            alignment: 0.25,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOut,
          );
          return;
        }
        if (!_scroll.hasClients) return;
        final pos = _scroll.position;
        // hauteur par caractère, mesurée sur les paragraphes construits
        final built = [
          for (final e in _paragraphKeys.entries)
            if (e.value.currentContext != null) e.key,
        ];
        var perChar = 0.8;
        if (built.isNotEmpty) {
          final h = built.fold<double>(
            0,
            (n, k) =>
                n + (_paragraphKeys[k]!.currentContext!.size?.height ?? 0),
          );
          if (h > 0) perChar = h / built.fold<int>(0, (n, k) => n + weight(k));
        }
        final from = built.isEmpty
            ? 0
            : (built.first < target ? built.last : built.first);
        var gap = 0;
        for (var k = min(from, target); k < max(from, target); k++) {
          gap += weight(k);
        }
        final jump = max(gap * perChar, pos.viewportDimension * 0.5);
        final to = pos.pixels + (from <= target ? jump : -jump);
        _scroll.jumpTo(to.clamp(0.0, pos.maxScrollExtent));
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || run != _scrollRun) return;
      }
    } finally {
      if (run == _scrollRun) _autoMoving = false;
    }
  }

  // --- Interaction mots ---

  Future<void> _onWordTap(Sentence s, int tokenIdx, String word) async {
    final doc = _doc!;
    setState(() => _selected = (s.index, tokenIdx));
    await showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _WordSheet(
        word: word,
        translation: doc.translateWord(word),
        sentence: s.display,
        sentenceTranslation: doc.translateSentence(s.display),
        docKey: doc.key,
        onPlaySentence: () => _audio?.playFrom(s.index, continuous: false),
      ),
    );
    if (mounted) setState(() => _selected = null);
  }

  // --- Rendu ---

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    final store = context.watch<AppStore>();
    return Scaffold(
      appBar: AppBar(
        title: doc == null
            ? null
            : Row(
                children: [
                  LevelBadge(doc.level, small: true),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      doc.subtitle ?? '',
                      style: Theme.of(context).textTheme.labelMedium,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
        actions: [
          IconButton(
            tooltip: 'Traductions',
            icon: Icon(
              store.showTranslations
                  ? Icons.translate
                  : Icons.translate_outlined,
              color: store.showTranslations
                  ? Theme.of(context).colorScheme.primary
                  : null,
            ),
            onPressed: () =>
                store.update((s) => s.showTranslations = !s.showTranslations),
          ),
          IconButton(
            tooltip: 'Affichage',
            icon: const Icon(Icons.text_fields),
            onPressed: () => _displaySheet(context),
          ),
        ],
      ),
      body: _error != null
          ? Center(
              child: Text(
                'Impossible d\'ouvrir ce texte.\n$_error',
                textAlign: TextAlign.center,
              ),
            )
          : doc == null
          ? const Center(child: CircularProgressIndicator())
          : _body(doc, store),
      bottomNavigationBar: _audio == null
          ? null
          : _AudioBar(audio: _audio!, store: store),
    );
  }

  Widget _body(ReadingDoc doc, AppStore store) {
    final t = Theme.of(context);
    final size = 20.0 * store.fontScale;
    final base = TextStyle(
      fontFamily: readingFont,
      fontSize: size,
      height: 1.65,
      color: t.colorScheme.onSurface,
    );
    final hl = t.brightness == Brightness.dark
        ? Palette.terracotta.withValues(alpha: 0.28)
        : Palette.highlight.withValues(alpha: 0.75);
    final wordHl = t.colorScheme.primary.withValues(alpha: 0.30);
    final audio = _audio!;

    return ListView(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(22, 8, 22, 40),
      children: [
        Art(
          artOfKey(context.read<ContentRepo>(), doc.key),
          width: double.infinity,
          height: 150,
          radius: 18,
        ),
        const SizedBox(height: 16),
        Text(
          doc.title,
          style: TextStyle(
            fontFamily: readingFont,
            fontSize: size * 1.35,
            height: 1.25,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Touchez un mot pour le traduire',
          style: t.textTheme.bodySmall?.copyWith(
            color: t.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 18),
        for (var pi = 0; pi < doc.paragraphs.length; pi++)
          Padding(
            key: _paragraphKeys[pi],
            padding: const EdgeInsets.only(bottom: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    style: base,
                    children: [
                      for (final s in doc.paragraphs[pi]) ...[
                        for (var ti = 0; ti < _tokens[s.index]!.length; ti++)
                          _span(s, ti, audio, hl, wordHl),
                        const TextSpan(text: ' '),
                      ],
                    ],
                  ),
                ),
                if (store.showTranslations)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      doc.paragraphs[pi]
                          .map((s) => doc.translateSentence(s.display) ?? '')
                          .where((x) => x.isNotEmpty)
                          .join(' '),
                      style: TextStyle(
                        fontSize: size * 0.78,
                        height: 1.45,
                        fontStyle: FontStyle.italic,
                        color: t.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        _EndCard(
          doc: doc,
          onFinish: () => store.finish(doc.key, doc.sentences.length),
          nextChapter: widget.nextChapter,
        ),
      ],
    );
  }

  TextSpan _span(
    Sentence s,
    int ti,
    ReaderAudio audio,
    Color hl,
    Color wordHl,
  ) {
    final tok = _tokens[s.index]![ti];
    final active = audio.current == s.index;
    final isWordActive =
        active && tok.wordRank >= 0 && tok.wordRank == audio.currentWord;
    final selected = _selected == (s.index, ti);
    Color? bg;
    if (selected || isWordActive) {
      bg = wordHl;
    } else if (active) {
      bg = hl;
    }
    return TextSpan(
      text: tok.text,
      recognizer: tok.recognizer,
      style: bg == null ? null : TextStyle(backgroundColor: bg),
    );
  }

  void _displaySheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => Consumer<AppStore>(
        builder: (ctx, s, _) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    const Text('A', style: TextStyle(fontSize: 14)),
                    Expanded(
                      child: Slider(
                        value: s.fontScale,
                        min: 0.8,
                        max: 1.5,
                        divisions: 7,
                        onChanged: (v) => s.update((x) => x.fontScale = v),
                      ),
                    ),
                    const Text('A', style: TextStyle(fontSize: 24)),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Traduction sous chaque paragraphe'),
                  value: s.showTranslations,
                  onChanged: (v) => s.update((x) => x.showTranslations = v),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Suivre la lecture audio'),
                  value: s.autoScroll,
                  onChanged: (v) => s.update((x) => x.autoScroll = v),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WordSheet extends StatelessWidget {
  final String word;
  final String? translation;
  final String sentence;
  final String? sentenceTranslation;
  final String docKey;
  final VoidCallback onPlaySentence;

  const _WordSheet({
    required this.word,
    required this.translation,
    required this.sentence,
    required this.sentenceTranslation,
    required this.docKey,
    required this.onPlaySentence,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final store = context.watch<AppStore>();
    final saved = store.isSaved(word);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    word,
                    style: TextStyle(
                      fontFamily: readingFont,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'Écouter',
                  icon: const Icon(Icons.volume_up),
                  onPressed: () => WordSpeaker.say(word),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  tooltip: saved ? 'Retirer de mes mots' : 'Ajouter à mes mots',
                  isSelected: saved,
                  icon: const Icon(Icons.star_border),
                  selectedIcon: const Icon(Icons.star),
                  onPressed: translation == null
                      ? null
                      : () {
                          if (!saved &&
                              !context.read<Access>().canSaveMoreWords(store)) {
                            showPaywall(context, PaywallReason.words);
                            return;
                          }
                          store.toggleWord(
                            word,
                            translation!,
                            context: sentence,
                            docKey: docKey,
                          );
                        },
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              translation ?? 'Pas de traduction pour ce mot.',
              style: t.textTheme.titleMedium?.copyWith(
                color: translation == null
                    ? t.colorScheme.onSurfaceVariant
                    : null,
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                icon: const Icon(Icons.menu_book_outlined, size: 18),
                label: const Text('Voir dans le dictionnaire'),
                onPressed: () async {
                  final premium = context.read<Access>().premium;
                  final ok = await DailyQuota.consumeDictionaryLookup(
                    premium: premium,
                  );
                  if (!context.mounted) return;
                  Navigator.pop(context);
                  if (ok) {
                    showDictionarySheet(context, word);
                  } else {
                    showPaywall(context, PaywallReason.dictionary);
                  }
                },
              ),
            ),
            const Divider(height: 28),
            Row(
              children: [
                Text(
                  'LA PHRASE',
                  style: t.textTheme.labelSmall?.copyWith(letterSpacing: 1.2),
                ),
                const Spacer(),
                TextButton.icon(
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('Écouter'),
                  onPressed: () {
                    Navigator.pop(context);
                    onPlaySentence();
                  },
                ),
              ],
            ),
            Text(
              sentence,
              style: TextStyle(
                fontFamily: readingFont,
                fontSize: 17,
                height: 1.4,
              ),
            ),
            if (sentenceTranslation != null) ...[
              const SizedBox(height: 6),
              Text(
                sentenceTranslation!,
                style: t.textTheme.bodyMedium?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: t.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AudioBar extends StatelessWidget {
  final ReaderAudio audio;
  final AppStore store;
  const _AudioBar({required this.audio, required this.store});

  static const speeds = [0.75, 0.9, 1.0, 1.15];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final label = switch (audio.source) {
      VoiceSource.studio => 'Voix italienne',
      VoiceSource.system => 'Voix de l\'appareil',
      VoiceSource.none => 'Lecture audio',
    };
    return Material(
      elevation: 8,
      color: t.navigationBarTheme.backgroundColor,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          child: Row(
            children: [
              TextButton(
                onPressed: () {
                  final i = speeds.indexOf(audio.speed);
                  final v = speeds[(i + 1) % speeds.length];
                  audio.setSpeed(v);
                  store.update((s) => s.speed = v);
                },
                child: Text(
                  '${audio.speed}×',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Expanded(
                child: Text(
                  label,
                  style: t.textTheme.labelSmall?.copyWith(
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Phrase précédente',
                icon: const Icon(Icons.skip_previous_rounded),
                onPressed: audio.current < 0 ? null : audio.previous,
              ),
              SizedBox(
                width: 56,
                height: 56,
                child: IconButton.filled(
                  tooltip: audio.playing ? 'Pause' : 'Écouter',
                  iconSize: 32,
                  icon: audio.loading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          audio.playing
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                  onPressed: audio.toggle,
                ),
              ),
              IconButton(
                tooltip: 'Phrase suivante',
                icon: const Icon(Icons.skip_next_rounded),
                onPressed: audio.current < 0 ? null : audio.next,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EndCard extends StatelessWidget {
  final ReadingDoc doc;
  final VoidCallback onFinish;
  final (Book, BookChapter)? Function()? nextChapter;
  const _EndCard({required this.doc, required this.onFinish, this.nextChapter});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final p = context.select<AppStore, DocProgress?>(
      (s) => s.progressOf(doc.key),
    );
    final finished = p?.finished == true;
    final next = nextChapter?.call();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              finished ? 'Fatto! ✓' : 'Fine',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: readingFont,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${doc.wordCount} mots lus',
              textAlign: TextAlign.center,
              style: t.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            if (doc.questions.isNotEmpty)
              FilledButton.icon(
                icon: const Icon(Icons.quiz_outlined),
                label: Text(
                  p?.quizScore == null
                      ? 'Vérifier ma compréhension'
                      : 'Refaire le quiz (${p!.quizScore}/${p.quizTotal})',
                ),
                onPressed: () {
                  onFinish();
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          QuizScreen(docKey: doc.key, questions: doc.questions),
                    ),
                  );
                },
              ),
            if (!finished) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.check),
                label: const Text('Marquer comme lu'),
                onPressed: () {
                  onFinish();
                  celebrate(context);
                },
              ),
            ],
            if (next != null) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                icon: const Icon(Icons.arrow_forward),
                label: const Text('Chapitre suivant'),
                onPressed: () {
                  onFinish();
                  Navigator.of(context).pop();
                  openChapter(context, next.$1, next.$2);
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
