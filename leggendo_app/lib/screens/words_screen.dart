import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../audio/reader_audio.dart';
import '../store.dart';
import '../ui/theme.dart';
import '../learn/learn_store.dart';
import 'flashcard_session_screen.dart';

class WordsScreen extends StatelessWidget {
  const WordsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppStore>();
    final t = Theme.of(context);
    final all = s.words.values.toList()
      ..sort((a, b) => b.added.compareTo(a.added));
    final learn = context.watch<LearnStore>();
    final due =
        learn.counts(deck: learn.mineDeck).$1 +
        learn.counts(deck: learn.mineDeck).$2;
    final mastered = all.where((w) => w.mastered).length;

    return SafeArea(
      child: all.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(40),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.star_border,
                      size: 56,
                      color: t.colorScheme.primary,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Le tue parole',
                      style: TextStyle(
                        fontFamily: readingFont,
                        fontSize: 24,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'En lisant, touchez un mot puis l\'étoile : il arrive ici et revient '
                      'en révision juste avant que vous l\'oubliiez.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              children: [
                Text(
                  'Le tue parole',
                  style: TextStyle(
                    fontFamily: readingFont,
                    fontSize: 28,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _Stat(label: 'mots', value: '${all.length}'),
                    _Stat(label: 'à réviser', value: '$due'),
                    _Stat(label: 'maîtrisés', value: '$mastered'),
                  ],
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                  icon: const Icon(Icons.style),
                  label: Text(
                    due > 0
                        ? 'Réviser $due mot${due > 1 ? 's' : ''}'
                        : 'Rien à réviser, revenez plus tard',
                  ),
                  onPressed: due == 0
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) =>
                                FlashcardSessionScreen(deck: learn.mineDeck),
                          ),
                        ),
                ),
                const SizedBox(height: 16),
                for (final w in all)
                  Dismissible(
                    key: ValueKey(w.word),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: 20),
                      color: t.colorScheme.error.withValues(alpha: 0.15),
                      child: Icon(
                        Icons.delete_outline,
                        color: t.colorScheme.error,
                      ),
                    ),
                    onDismissed: (_) => s.toggleWord(w.word, w.translation),
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        w.word,
                        style: TextStyle(
                          fontFamily: readingFont,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        w.translation,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      leading: _BoxDots(box: w.box),
                      trailing: IconButton(
                        tooltip: 'Écouter le mot',
                        icon: const Icon(Icons.volume_up_outlined),
                        onPressed: () => WordSpeaker.say(w.word),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final String value;
  const _Stat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
        ),
        Text(label, style: Theme.of(context).textTheme.labelMedium),
      ],
    ),
  );
}

/// Niveau de mémorisation (boîte de Leitner) en petits points.
class _BoxDots extends StatelessWidget {
  final int box;
  const _BoxDots({required this.box});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final max = SavedWord.intervals.length - 1;
    return SizedBox(
      width: 28,
      child: Wrap(
        spacing: 2,
        runSpacing: 2,
        children: [
          for (var i = 0; i < max; i++)
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i < box ? c.secondary : c.outlineVariant,
              ),
            ),
        ],
      ),
    );
  }
}
