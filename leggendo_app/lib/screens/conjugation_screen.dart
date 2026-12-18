import 'package:flutter/material.dart';

import '../audio/reader_audio.dart';
import '../dictionary/dictionary_repo.dart';
import '../ui/theme.dart';

/// Tableau de conjugaison d'un verbe (infinitif ou forme conjuguée) :
/// un onglet par mode, une carte par temps, toucher une forme pour l'écouter.
class ConjugationScreen extends StatefulWidget {
  final String verb;
  final DictionaryRepo? repo;
  const ConjugationScreen({super.key, required this.verb, this.repo});

  @override
  State<ConjugationScreen> createState() => _ConjugationScreenState();
}

class _ConjugationScreenState extends State<ConjugationScreen> {
  late Future<(Conjugation?, DictEntry?)> _future;

  @override
  void initState() {
    super.initState();
    final repo = widget.repo ?? DictionaryRepo.instance;
    _future = () async {
      final c = await repo.conjugation(widget.verb);
      return (c, c == null ? null : await repo.entry(c.verb));
    }();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(Conjugation?, DictEntry?)>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return Scaffold(
            appBar: AppBar(title: const Text('Coniugazione')),
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        final (conj, entry) = snap.data ?? (null, null);
        if (conj == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Coniugazione')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text(
                  'Pas de tableau de conjugaison pour « ${widget.verb} ».',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
            ),
          );
        }
        final moods = conj.moods;
        return DefaultTabController(
          length: moods.length,
          child: Scaffold(
            appBar: AppBar(
              title: Text(conj.verb),
              actions: [
                IconButton(
                  tooltip: 'Écouter',
                  icon: const Icon(Icons.volume_up_outlined),
                  onPressed: () => WordSpeaker.say(conj.verb),
                ),
              ],
              bottom: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [for (final m in moods) Tab(text: m.label)],
              ),
            ),
            body: TabBarView(
              children: [
                for (final (i, m) in moods.indexed)
                  ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                    children: [
                      if (i == 0) ...[
                        _Header(conj: conj, entry: entry),
                        const SizedBox(height: 14),
                      ],
                      for (final tense in m.tenses) ...[
                        _TenseCard(tense),
                        const SizedBox(height: 12),
                      ],
                      if (m.label == 'Imperativo')
                        Text(
                          'Forme de politesse (Lei) sur la ligne « lui/lei ». '
                          'Négation à la 2e personne du singulier : '
                          'non + infinitif (non ${_bare(conj.verb)}).',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
                              ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  static String _bare(String v) =>
      v.endsWith('rsi') ? '${v.substring(0, v.length - 3)}rti' : v;
}

class _Header extends StatelessWidget {
  final Conjugation conj;
  final DictEntry? entry;
  const _Header({required this.conj, required this.entry});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final facts = [
      if (conj.auxiliary != null) ('Ausiliare', conj.auxiliary!),
      if (conj.pastParticiple != null)
        ('Participio passato', conj.pastParticiple!),
      if (conj.gerund != null) ('Gerundio', conj.gerund!),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (entry != null) ...[
              Text(entry!.fr, style: t.textTheme.titleMedium),
              if (entry!.pos.isNotEmpty)
                Text(
                  entry!.pos,
                  style: t.textTheme.bodySmall?.copyWith(
                    color: t.colorScheme.onSurfaceVariant,
                  ),
                ),
              if (facts.isNotEmpty) const Divider(height: 22),
            ],
            for (final (label, value) in facts)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: t.textTheme.bodyMedium?.copyWith(
                          color: t.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => WordSpeaker.say(value),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Text(
                          value,
                          style: TextStyle(
                            fontFamily: readingFont,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            if (conj.note != null) ...[
              const SizedBox(height: 8),
              Text(conj.note!, style: t.textTheme.bodySmall),
            ],
          ],
        ),
      ),
    );
  }
}

class _TenseCard extends StatelessWidget {
  final ConjTense tense;
  const _TenseCard(this.tense);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tense.label,
              style: TextStyle(
                fontFamily: readingFont,
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: t.colorScheme.primary,
              ),
            ),
            const SizedBox(height: 6),
            for (final (person, form) in tense.rows)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => WordSpeaker.say(form),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 64,
                        child: Text(
                          person,
                          style: t.textTheme.bodyMedium?.copyWith(
                            color: t.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          form,
                          style: TextStyle(
                            fontFamily: readingFont,
                            fontSize: 17,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.volume_up_outlined,
                        size: 16,
                        color: t.colorScheme.outline,
                      ),
                      const SizedBox(width: 8),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
