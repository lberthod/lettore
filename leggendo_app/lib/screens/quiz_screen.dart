import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models.dart';
import '../store.dart';
import '../ui/theme.dart';

class QuizScreen extends StatefulWidget {
  final String docKey;
  final List<Question> questions;
  const QuizScreen({super.key, required this.docKey, required this.questions});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  int _i = 0;
  int? _picked;
  int _score = 0;
  bool _done = false;

  void _pick(int k) {
    if (_picked != null) return;
    setState(() {
      _picked = k;
      if (k == widget.questions[_i].correct) _score++;
    });
  }

  void _next() {
    if (_i + 1 < widget.questions.length) {
      setState(() {
        _i++;
        _picked = null;
      });
    } else {
      context.read<AppStore>().saveQuiz(
        widget.docKey,
        _score,
        widget.questions.length,
      );
      setState(() => _done = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final n = widget.questions.length;
    if (_done) {
      final perfect = _score == n;
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  perfect ? '🎉' : '👏',
                  style: const TextStyle(fontSize: 64),
                ),
                const SizedBox(height: 12),
                Text(
                  '$_score / $n',
                  style: TextStyle(
                    fontFamily: readingFont,
                    fontSize: 40,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  perfect
                      ? 'Perfetto!'
                      : (_score >= n / 2 ? 'Molto bene!' : 'Continua così!'),
                  style: t.textTheme.titleMedium,
                ),
                const SizedBox(height: 28),
                FilledButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Retour au texte'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final q = widget.questions[_i];
    return Scaffold(
      appBar: AppBar(title: Text('Question ${_i + 1} / $n')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            LinearProgressIndicator(
              value: (_i + (_picked == null ? 0 : 1)) / n,
            ),
            const SizedBox(height: 24),
            Text(
              q.q,
              style: TextStyle(
                fontFamily: readingFont,
                fontSize: 22,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 20),
            for (var k = 0; k < q.options.length; k++)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _Option(
                  text: q.options[k],
                  state: _picked == null
                      ? _OptState.idle
                      : k == q.correct
                      ? _OptState.correct
                      : k == _picked
                      ? _OptState.wrong
                      : _OptState.dim,
                  onTap: () => _pick(k),
                ),
              ),
            if (_picked != null) ...[
              if (q.explanation != null)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: t.colorScheme.surfaceContainerHighest.withValues(
                      alpha: 0.6,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(q.explanation!, style: t.textTheme.bodyMedium),
                ),
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                onPressed: _next,
                child: Text(_i + 1 < n ? 'Suivante' : 'Voir le résultat'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

enum _OptState { idle, correct, wrong, dim }

class _Option extends StatelessWidget {
  final String text;
  final _OptState state;
  final VoidCallback onTap;
  const _Option({required this.text, required this.state, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final (border, bg, icon) = switch (state) {
      _OptState.correct => (
        Colors.green,
        Colors.green.withValues(alpha: 0.1),
        Icons.check_circle,
      ),
      _OptState.wrong => (
        c.error,
        c.error.withValues(alpha: 0.08),
        Icons.cancel,
      ),
      _ => (c.outlineVariant, null, null),
    };
    return Opacity(
      opacity: state == _OptState.dim ? 0.55 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: Border.all(
              color: border,
              width: state == _OptState.idle ? 1 : 2,
            ),
            borderRadius: BorderRadius.circular(14),
            color: bg,
          ),
          child: Row(
            children: [
              Expanded(child: Text(text, style: const TextStyle(fontSize: 16))),
              if (icon != null) Icon(icon, color: border),
            ],
          ),
        ),
      ),
    );
  }
}
