import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../audio/reader_audio.dart';
import '../store.dart';
import '../ui/theme.dart';

/// Révision : on voit le mot italien (et sa phrase), on se teste, on retourne la carte.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({super.key});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late final List<SavedWord> _queue;
  int _i = 0;
  bool _revealed = false;
  int _known = 0;

  @override
  void initState() {
    super.initState();
    _queue = context.read<AppStore>().dueWords.take(20).toList();
  }

  void _grade(bool known) {
    context.read<AppStore>().grade(_queue[_i], known);
    setState(() {
      if (known) _known++;
      _i++;
      _revealed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    if (_i >= _queue.length) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('✨', style: TextStyle(fontSize: 56)),
              const SizedBox(height: 12),
              Text(
                'Ripasso finito',
                style: TextStyle(
                  fontFamily: readingFont,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text('$_known / ${_queue.length} mots retrouvés'),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Terminer'),
              ),
            ],
          ),
        ),
      );
    }

    final w = _queue[_i];
    return Scaffold(
      appBar: AppBar(title: Text('${_i + 1} / ${_queue.length}')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            children: [
              LinearProgressIndicator(value: _i / _queue.length),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(() => _revealed = true),
                child: Card(
                  child: Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(minHeight: 260),
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          w.word,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: readingFont,
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Écouter le mot',
                          icon: const Icon(Icons.volume_up_outlined),
                          onPressed: () => WordSpeaker.say(w.word),
                        ),
                        if (w.context != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            w.context!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: readingFont,
                              fontSize: 16,
                              fontStyle: FontStyle.italic,
                              color: t.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: _revealed
                              ? Text(
                                  w.translation,
                                  key: const ValueKey('a'),
                                  textAlign: TextAlign.center,
                                  style: t.textTheme.titleLarge?.copyWith(
                                    color: t.colorScheme.primary,
                                  ),
                                )
                              : Text(
                                  'Touchez pour voir la traduction',
                                  key: const ValueKey('q'),
                                  style: t.textTheme.bodySmall,
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const Spacer(),
              if (_revealed)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        onPressed: () => _grade(false),
                        child: const Text('À revoir'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(52),
                        ),
                        onPressed: () => _grade(true),
                        child: const Text('Je savais'),
                      ),
                    ),
                  ],
                )
              else
                FilledButton.tonal(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: () => setState(() => _revealed = true),
                  child: const Text('Voir la réponse'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
