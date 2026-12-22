import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../audio/reader_audio.dart';
import '../learn/learn_store.dart';
import '../learn/srs.dart';
import '../learn/vocab.dart';
import '../ui/theme.dart';

/// Types d'exercice, alternés pour une mémorisation active.
enum Exercise {
  /// QCM 4 choix IT→FR (première rencontre d'une carte).
  choice,

  /// Carte IT→FR : rappel, puis on retourne la carte.
  recall,

  /// FR→IT : production écrite.
  produce,

  /// Écoute seule, puis réponse.
  listen,

  /// Phrase à trous, saisie au clavier.
  cloze,
}

/// Choisit l'exercice selon la maturité de la carte : QCM pour une nouvelle,
/// reconnaissance et écoute tant qu'elle est jeune, production et phrase à
/// trous ensuite (plus exigeantes, donc plus efficaces une fois le mot connu).
Exercise pickExercise(VocabCard c, CardState s, {int salt = 0}) {
  if (s.isNew) return Exercise.choice;
  final young = s.inLearning || s.interval < 4;
  final options = young
      ? [Exercise.recall, Exercise.listen, Exercise.recall, Exercise.produce]
      : [
          Exercise.produce,
          Exercise.cloze,
          Exercise.listen,
          Exercise.recall,
          Exercise.cloze,
        ];
  if (c.cloze == null) options.removeWhere((e) => e == Exercise.cloze);
  final i = (s.reps + salt + c.id.hashCode.abs()) % options.length;
  return options[i];
}

/// Session de révision : la file du jour d'un deck, ou le « Ripasso del
/// giorno » si [deck] est null. Nécessite un `LearnStore` (Provider).
class FlashcardSessionScreen extends StatefulWidget {
  final Deck? deck;

  /// Nombre maximal de cartes dans la session (répétitions non comprises).
  final int maxCards;

  const FlashcardSessionScreen({super.key, this.deck, this.maxCards = 30});

  @override
  State<FlashcardSessionScreen> createState() => _FlashcardSessionScreenState();
}

class _FlashcardSessionScreenState extends State<FlashcardSessionScreen> {
  late final LearnStore _learn;
  final List<QueueItem> _queue = [];
  final Map<String, int> _repeats = {};
  int _done = 0;
  int _good = 0;
  int _newSeen = 0;
  final Map<Rating, int> _ratings = {};

  // état de la carte courante
  late Exercise _ex;
  bool _answered = false;
  AnswerMatch? _match;
  int? _picked;
  List<String> _choices = const [];
  final _input = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _learn = context.read<LearnStore>();
    _queue.addAll(_learn.queue(deck: widget.deck).take(widget.maxCards));
    _prepare();
  }

  @override
  void dispose() {
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  QueueItem? get _item => _queue.isEmpty ? null : _queue.first;
  VocabCard? get _card => _item == null ? null : _learn.card(_item!.id);

  void _prepare() {
    // cartes disparues du catalogue : ignorées
    while (_queue.isNotEmpty && _learn.card(_queue.first.id) == null) {
      _queue.removeAt(0);
    }
    final c = _card;
    if (c == null) return;
    _answered = false;
    _match = null;
    _picked = null;
    _input.clear();
    _ex = pickExercise(c, _learn.stateOf(c.id), salt: _done);
    if (_ex == Exercise.choice) {
      final ds = _learn.distractors(c, deck: widget.deck);
      final opts = [c.fr, for (final d in ds) d.fr];
      final seed = c.id.hashCode ^ _done;
      opts.sort(
        (a, b) => ((a.hashCode ^ seed) & 0xfff).compareTo(
          (b.hashCode ^ seed) & 0xfff,
        ),
      );
      _choices = opts;
    }
    if (_ex == Exercise.listen || _ex == Exercise.choice) _say(c.it);
    if (_ex == Exercise.produce || _ex == Exercise.cloze) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _focus.requestFocus();
      });
    }
  }

  void _say(String text) {
    WordSpeaker.say(text).catchError((_) {});
  }

  void _reveal() {
    final c = _card!;
    setState(() => _answered = true);
    if (_ex == Exercise.recall || _ex == Exercise.produce) _say(c.it);
  }

  void _submitTyped() {
    final c = _card!;
    if (_answered) return;
    final accepted = _ex == Exercise.cloze
        ? [c.clozeAnswer]
        : [c.it, c.display, ?c.form, ..._learn.synonyms(c)];
    setState(() {
      _match = checkAnswer(_input.text, accepted);
      _answered = true;
    });
    _say(_ex == Exercise.cloze ? (c.ex ?? c.it) : c.it);
  }

  void _pick(int i) {
    if (_answered) return;
    setState(() {
      _picked = i;
      _match = _choices[i] == _card!.fr ? AnswerMatch.exact : AnswerMatch.wrong;
      _answered = true;
    });
  }

  /// Note proposée d'après la réponse (null pour l'auto-évaluation).
  Rating? get _suggested => switch (_match) {
    null => null,
    AnswerMatch.exact => Rating.good,
    AnswerMatch.accents || AnswerMatch.typo => Rating.hard,
    AnswerMatch.wrong => Rating.again,
  };

  void _rate(Rating r) {
    final item = _item!;
    final after = _learn.grade(item.id, r);
    _ratings[r] = (_ratings[r] ?? 0) + 1;
    if (item.isNew) _newSeen++;
    if (r != Rating.again) _good++;
    _done++;
    setState(() {
      _queue.removeAt(0);
      // carte encore en apprentissage : elle revient plus loin dans la session
      final reps = _repeats[item.id] ?? 0;
      if (after.inLearning &&
          after.due.difference(_learn.clock()) <= const Duration(minutes: 30) &&
          reps < 4) {
        _repeats[item.id] = reps + 1;
        final at = (r == Rating.again ? 3 : 6).clamp(0, _queue.length);
        _queue.insert(at, QueueItem(item.id, isNew: false));
      }
      _prepare();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = _card;
    if (c == null) return _finished(context);
    final total = _done + _queue.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.deck?.title ?? 'Ripasso del giorno'),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(4),
          child: LinearProgressIndicator(
            value: total == 0 ? 0 : _done / total,
            minHeight: 4,
          ),
        ),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(
                '${_queue.length}',
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ExerciseHeader(exercise: _ex, card: c),
                    const SizedBox(height: 12),
                    _prompt(context, c),
                    if (_answered) ...[
                      const SizedBox(height: 16),
                      _Feedback(card: c, match: _match, onSay: _say),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: _answered
                  ? _RatingBar(
                      preview: _learn.preview(c.id),
                      suggested: _suggested,
                      onRate: _rate,
                    )
                  : _actions(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actions(BuildContext context) {
    final big = FilledButton.styleFrom(minimumSize: const Size.fromHeight(52));
    switch (_ex) {
      case Exercise.choice:
        return TextButton(
          onPressed: () => setState(() {
            _match = AnswerMatch.wrong;
            _answered = true;
          }),
          child: const Text('Je ne sais pas'),
        );
      case Exercise.recall:
      case Exercise.listen:
        return FilledButton.tonal(
          style: big,
          onPressed: _reveal,
          child: const Text('Voir la réponse'),
        );
      case Exercise.produce:
      case Exercise.cloze:
        return Row(
          children: [
            TextButton(
              onPressed: () {
                _input.clear();
                _submitTyped();
              },
              child: const Text('Je ne sais pas'),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                style: big,
                onPressed: _submitTyped,
                child: const Text('Vérifier'),
              ),
            ),
          ],
        );
    }
  }

  Widget _prompt(BuildContext context, VocabCard c) {
    final t = Theme.of(context);
    final big = TextStyle(
      fontFamily: readingFont,
      fontSize: 34,
      fontWeight: FontWeight.w700,
    );
    switch (_ex) {
      case Exercise.choice:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _WordCard(
              child: Column(
                children: [
                  Text(c.display, textAlign: TextAlign.center, style: big),
                  IconButton(
                    tooltip: 'Écouter le mot',
                    icon: const Icon(Icons.volume_up_outlined),
                    onPressed: () => _say(c.it),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            for (var i = 0; i < _choices.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ChoiceButton(
                  text: _choices[i],
                  state: !_answered
                      ? null
                      : _choices[i] == c.fr
                      ? true
                      : (i == _picked ? false : null),
                  onTap: () => _pick(i),
                ),
              ),
          ],
        );
      case Exercise.recall:
        return _WordCard(
          child: Column(
            children: [
              Text(c.display, textAlign: TextAlign.center, style: big),
              IconButton(
                tooltip: 'Écouter le mot',
                icon: const Icon(Icons.volume_up_outlined),
                onPressed: () => _say(c.it),
              ),
              if (!_answered)
                Text(
                  'Que veut dire ce mot ? Répondez de tête, puis retournez la carte.',
                  textAlign: TextAlign.center,
                  style: t.textTheme.bodySmall,
                ),
            ],
          ),
        );
      case Exercise.listen:
        return _WordCard(
          child: Column(
            children: [
              IconButton.filledTonal(
                tooltip: 'Écouter le mot',
                iconSize: 44,
                padding: const EdgeInsets.all(18),
                icon: const Icon(Icons.volume_up),
                onPressed: () => _say(c.it),
              ),
              const SizedBox(height: 12),
              if (_answered)
                Text(c.display, textAlign: TextAlign.center, style: big)
              else
                Text(
                  'Écoutez. Quel est ce mot, et que veut-il dire ?',
                  textAlign: TextAlign.center,
                  style: t.textTheme.bodyMedium,
                ),
            ],
          ),
        );
      case Exercise.produce:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _WordCard(
              child: Text(
                c.fr,
                textAlign: TextAlign.center,
                style: big.copyWith(fontSize: 26),
              ),
            ),
            const SizedBox(height: 14),
            _AnswerField(
              controller: _input,
              focus: _focus,
              enabled: !_answered,
              hint: 'En italien…',
              onSubmit: _submitTyped,
            ),
          ],
        );
      case Exercise.cloze:
        final (before, _, after) = c.cloze!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _WordCard(
              child: Column(
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: before),
                        TextSpan(
                          text: _answered ? c.clozeAnswer : ' ______ ',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: t.colorScheme.primary,
                          ),
                        ),
                        TextSpan(text: after),
                      ],
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: readingFont, fontSize: 20),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '(${c.fr})',
                    textAlign: TextAlign.center,
                    style: t.textTheme.bodyMedium?.copyWith(
                      color: t.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _AnswerField(
              controller: _input,
              focus: _focus,
              enabled: !_answered,
              hint: 'Le mot manquant…',
              onSubmit: _submitTyped,
            ),
          ],
        );
    }
  }

  Widget _finished(BuildContext context) {
    final t = Theme.of(context);
    final rate = _done == 0 ? 0 : (_good * 100 / _done).round();
    final tomorrow = _learn.forecast(2).last;
    return Scaffold(
      appBar: AppBar(),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _done == 0 ? '🌿' : '✨',
                style: const TextStyle(fontSize: 56),
              ),
              const SizedBox(height: 12),
              Text(
                _done == 0 ? 'Niente da ripassare' : 'Sessione finita',
                style: TextStyle(
                  fontFamily: readingFont,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (_done == 0)
                const Text(
                  'Aucune carte à revoir pour l\'instant. Revenez demain, ou '
                  'augmentez le nombre de nouvelles cartes par jour.',
                  textAlign: TextAlign.center,
                )
              else ...[
                Text(
                  '$_done réponse${_done > 1 ? 's' : ''} · $rate % retrouvées'
                  '${_newSeen > 0 ? ' · $_newSeen nouveau${_newSeen > 1 ? 'x' : ''} mot${_newSeen > 1 ? 's' : ''}' : ''}',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final r in Rating.values)
                      if ((_ratings[r] ?? 0) > 0)
                        Chip(label: Text('${r.label} : ${_ratings[r]}')),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Série : ${_learn.streak} jour${_learn.streak > 1 ? 's' : ''}'
                  ' · demain : $tomorrow carte${tomorrow > 1 ? 's' : ''}',
                  style: t.textTheme.bodySmall?.copyWith(
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 24),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(200, 50)),
                onPressed: () => Navigator.pop(context),
                child: const Text('Terminer'),
              ),
              if (_done > 0 && _learn.queue(deck: widget.deck).isNotEmpty)
                TextButton(
                  onPressed: () => setState(() {
                    _queue.addAll(
                      _learn.queue(deck: widget.deck).take(widget.maxCards),
                    );
                    _prepare();
                  }),
                  child: const Text('Continuer'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExerciseHeader extends StatelessWidget {
  final Exercise exercise;
  final VocabCard card;
  const _ExerciseHeader({required this.exercise, required this.card});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final (icon, label) = switch (exercise) {
      Exercise.choice => (
        Icons.fiber_new_outlined,
        'Nouveau mot · choisissez le sens',
      ),
      Exercise.recall => (Icons.visibility_outlined, 'Italien → français'),
      Exercise.produce => (Icons.edit_outlined, 'Français → italien'),
      Exercise.listen => (Icons.hearing, 'Écoute'),
      Exercise.cloze => (Icons.short_text, 'Phrase à trous'),
    };
    return Row(
      children: [
        Icon(icon, size: 18, color: t.colorScheme.onSurfaceVariant),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            style: t.textTheme.labelLarge?.copyWith(
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        LevelBadge(card.level, small: true),
      ],
    );
  }
}

class _WordCard extends StatelessWidget {
  final Widget child;
  const _WordCard({required this.child});

  @override
  Widget build(BuildContext context) => Card(
    child: Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 170),
      padding: const EdgeInsets.all(22),
      alignment: Alignment.center,
      child: child,
    ),
  );
}

class _ChoiceButton extends StatelessWidget {
  final String text;

  /// null : neutre ; true : bonne réponse ; false : mauvais choix.
  final bool? state;
  final VoidCallback onTap;
  const _ChoiceButton({
    required this.text,
    required this.state,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final color = switch (state) {
      true => t.colorScheme.secondary,
      false => t.colorScheme.error,
      null => t.colorScheme.outlineVariant,
    };
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        side: BorderSide(color: color, width: state == null ? 1 : 2),
        backgroundColor: state == null ? null : color.withValues(alpha: 0.1),
        foregroundColor: t.colorScheme.onSurface,
      ),
      onPressed: onTap,
      child: Row(
        children: [
          Expanded(child: Text(text, style: const TextStyle(fontSize: 16))),
          if (state == true) Icon(Icons.check_circle, color: color),
          if (state == false) Icon(Icons.cancel, color: color),
        ],
      ),
    );
  }
}

class _AnswerField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focus;
  final bool enabled;
  final String hint;
  final VoidCallback onSubmit;
  const _AnswerField({
    required this.controller,
    required this.focus,
    required this.enabled,
    required this.hint,
    required this.onSubmit,
  });

  static const _letters = ['à', 'è', 'é', 'ì', 'ò', 'ù'];

  void _insert(String ch) {
    final v = controller.value;
    final sel = v.selection.isValid
        ? v.selection
        : TextSelection.collapsed(offset: v.text.length);
    final text = v.text.replaceRange(sel.start, sel.end, ch);
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: sel.start + ch.length),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: controller,
        focusNode: focus,
        enabled: enabled,
        autocorrect: false,
        enableSuggestions: false,
        textCapitalization: TextCapitalization.none,
        textInputAction: TextInputAction.done,
        style: TextStyle(fontFamily: readingFont, fontSize: 22),
        decoration: InputDecoration(
          hintText: hint,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onSubmitted: (_) => onSubmit(),
      ),
      if (enabled) ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          children: [
            for (final l in _letters)
              ActionChip(
                label: Text(l, style: const TextStyle(fontSize: 16)),
                onPressed: () {
                  _insert(l);
                  focus.requestFocus();
                },
              ),
          ],
        ),
      ],
    ],
  );
}

/// Retour après réponse : verdict, mot, traduction, exemple.
class _Feedback extends StatelessWidget {
  final VocabCard card;
  final AnswerMatch? match;
  final void Function(String) onSay;
  const _Feedback({
    required this.card,
    required this.match,
    required this.onSay,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final (String? verdict, Color color) = switch (match) {
      null => (null, t.colorScheme.primary),
      AnswerMatch.exact => ('Esatto !', t.colorScheme.secondary),
      AnswerMatch.accents => (
        'Juste, attention aux accents',
        readableOn(Colors.orange.shade800, t.cardTheme.color!),
      ),
      AnswerMatch.typo => (
        'Presque : une lettre de différence',
        readableOn(Colors.orange.shade800, t.cardTheme.color!),
      ),
      AnswerMatch.wrong => ('Pas tout à fait', t.colorScheme.error),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (verdict != null) ...[
              Text(
                verdict,
                style: t.textTheme.titleMedium?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                Expanded(
                  child: Text(
                    card.display,
                    style: TextStyle(
                      fontFamily: readingFont,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Écouter le mot',
                  icon: const Icon(Icons.volume_up_outlined),
                  onPressed: () => onSay(card.it),
                ),
              ],
            ),
            Text(
              card.fr,
              style: t.textTheme.titleMedium?.copyWith(
                color: t.colorScheme.primary,
              ),
            ),
            if (card.ex != null) ...[
              const SizedBox(height: 12),
              InkWell(
                onTap: () => onSay(card.ex!),
                child: Text(
                  card.ex!,
                  style: TextStyle(
                    fontFamily: readingFont,
                    fontSize: 16,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
              if (card.exFr != null) ...[
                const SizedBox(height: 4),
                Text(
                  card.exFr!,
                  style: t.textTheme.bodySmall?.copyWith(
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// Les 4 notes, avec l'intervalle prévu pour chacune.
class _RatingBar extends StatelessWidget {
  final Map<Rating, Duration> preview;
  final Rating? suggested;
  final void Function(Rating) onRate;
  const _RatingBar({
    required this.preview,
    required this.suggested,
    required this.onRate,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Color colorOf(Rating r) => switch (r) {
      Rating.again => t.colorScheme.error,
      Rating.hard => Colors.orange.shade800,
      Rating.good => t.colorScheme.secondary,
      Rating.easy => const Color(0xFF3D85A8),
    };
    return Row(
      children: [
        for (final r in Rating.values)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: _RateButton(
                label: r.label,
                delay: formatDelay(preview[r] ?? Duration.zero),
                color: colorOf(r),
                highlighted: suggested == r,
                onTap: () => onRate(r),
              ),
            ),
          ),
      ],
    );
  }
}

class _RateButton extends StatelessWidget {
  final String label;
  final String delay;
  final Color color;
  final bool highlighted;
  final VoidCallback onTap;
  const _RateButton({
    required this.label,
    required this.delay,
    required this.color,
    required this.highlighted,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final bg = Color.alphaBlend(
      color.withValues(alpha: highlighted ? 1 : 0.12),
      surface,
    );
    // sur le bouton suggéré : texte clair ou sombre selon la couleur
    final fg = highlighted
        ? (contrastRatio(Colors.white, bg) >= 4.5
              ? Colors.white
              : Palette.night)
        : readableOn(color, bg);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.fade,
                softWrap: false,
                style: TextStyle(
                  color: fg,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 2),
              Text(delay, style: TextStyle(color: fg, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}
