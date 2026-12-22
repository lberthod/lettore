import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../audio/reader_audio.dart';
import '../screens/conjugation_screen.dart';
import '../premium/premium.dart';
import '../screens/paywall_screen.dart';
import '../store.dart';
import '../ui/theme.dart';
import 'dictionary_repo.dart';

/// Ouvre la fiche du dictionnaire d'une forme rencontrée dans une bottom sheet.
Future<void> showDictionarySheet(
  BuildContext context,
  String form, {
  DictionaryRepo? repo,
}) {
  return showModalBottomSheet(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
          child: DictionaryEntryCard(form: form, repo: repo),
        ),
      ),
    ),
  );
}

/// Fiche du Dizionario d'une forme (fléchie, élidée, majuscule…) :
/// lemme, nature, traduction, définition, exemples, synonymes, écoute, ⭐,
/// lien vers la conjugaison. Colonne non défilante, à placer dans un
/// conteneur défilant (bottom sheet, page).
class DictionaryEntryCard extends StatefulWidget {
  /// Forme rencontrée (« andavo », « l'esercizio »…).
  final String form;

  /// Fiche déjà chargée (évite une relecture).
  final DictEntry? initialEntry;

  final DictionaryRepo? repo;

  /// Ouvre la conjugaison ; par défaut, pousse [ConjugationScreen].
  final void Function(String verb)? onOpenConjugation;

  /// Toucher un synonyme ; par défaut, la carte affiche sa fiche.
  final void Function(String lemma)? onOpenLemma;

  const DictionaryEntryCard({
    super.key,
    required this.form,
    this.repo,
    this.onOpenConjugation,
    this.onOpenLemma,
  }) : initialEntry = null;

  DictionaryEntryCard.fromEntry(
    DictEntry entry, {
    super.key,
    this.repo,
    this.onOpenConjugation,
    this.onOpenLemma,
  }) : form = entry.lemma,
       initialEntry = entry;

  @override
  State<DictionaryEntryCard> createState() => _DictionaryEntryCardState();
}

class _DictionaryEntryCardState extends State<DictionaryEntryCard> {
  late String _form;
  Future<(DictEntry?, ProperNoun?)>? _future;
  final List<String> _history = [];

  DictionaryRepo get _repo => widget.repo ?? DictionaryRepo.instance;

  @override
  void initState() {
    super.initState();
    _open(widget.form, initial: widget.initialEntry);
  }

  @override
  void didUpdateWidget(DictionaryEntryCard old) {
    super.didUpdateWidget(old);
    if (old.form != widget.form || old.initialEntry != widget.initialEntry) {
      _history.clear();
      _open(widget.form, initial: widget.initialEntry);
    }
  }

  void _open(String form, {DictEntry? initial}) {
    _form = form;
    _future = initial != null
        ? Future.value((initial, null))
        : () async {
            final e = await _repo.lookup(form);
            return (e, e == null ? await _repo.properNoun(form) : null);
          }();
  }

  void _goTo(String lemma) {
    if (widget.onOpenLemma != null) return widget.onOpenLemma!(lemma);
    setState(() {
      _history.add(_form);
      _open(lemma);
    });
  }

  void _back() => setState(() => _open(_history.removeLast()));

  void _conjugate(String verb) {
    if (widget.onOpenConjugation != null) {
      return widget.onOpenConjugation!(verb);
    }
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ConjugationScreen(verb: verb, repo: widget.repo),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(DictEntry?, ProperNoun?)>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 160,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final (entry, proper) = snap.data ?? (null, null);
        final body = entry != null
            ? _EntryBody(
                entry: entry,
                form: _form,
                onSynonym: _goTo,
                onConjugate: _conjugate,
              )
            : proper != null
            ? _ProperNounBody(proper)
            : _Missing(_form);
        if (_history.isEmpty) return body;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton.icon(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.arrow_back, size: 18),
              label: Text(_history.last),
              onPressed: _back,
            ),
            body,
          ],
        );
      },
    );
  }
}

class _EntryBody extends StatelessWidget {
  final DictEntry entry;
  final String form;
  final void Function(String) onSynonym;
  final void Function(String) onConjugate;
  const _EntryBody({
    required this.entry,
    required this.form,
    required this.onSynonym,
    required this.onConjugate,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final store = context.watch<AppStore>();
    final saved = store.isSaved(entry.lemma);
    final cleaned = DictionaryRepo.clean(form);
    final showForm =
        cleaned.isNotEmpty &&
        cleaned.toLowerCase() != entry.lemma.toLowerCase();
    final muted = t.colorScheme.onSurfaceVariant;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                entry.lemma,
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
              onPressed: () => WordSpeaker.say(entry.lemma),
            ),
            const SizedBox(width: 6),
            IconButton.filledTonal(
              tooltip: saved ? 'Retirer de mes mots' : 'Ajouter à mes mots',
              isSelected: saved,
              icon: const Icon(Icons.star_border),
              selectedIcon: const Icon(Icons.star),
              onPressed: () {
                final access = context.read<Access?>();
                if (!saved && access?.canSaveMoreWords(store) == false) {
                  showPaywall(context, PaywallReason.words);
                  return;
                }
                store.toggleWord(
                  entry.lemma,
                  entry.fr,
                  context: entry.examples.isEmpty
                      ? null
                      : entry.examples.first.it,
                );
              },
            ),
          ],
        ),
        if (showForm)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              '« $cleaned » est une forme de ce mot',
              style: t.textTheme.bodySmall?.copyWith(color: muted),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            if (entry.pos.isNotEmpty) _Tag(entry.pos, color: Palette.olive),
            if (entry.register != null)
              _Tag(entry.register!, color: Palette.terracotta),
          ],
        ),
        const SizedBox(height: 10),
        Text(entry.fr, style: t.textTheme.titleMedium),
        if (entry.definitionIt != null) ...[
          const SizedBox(height: 8),
          Text(
            entry.definitionIt!,
            style: TextStyle(
              fontFamily: readingFont,
              fontSize: 16,
              height: 1.4,
              fontStyle: FontStyle.italic,
              color: muted,
            ),
          ),
        ],
        if (entry.isVerb) ...[
          const SizedBox(height: 12),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.table_chart_outlined, size: 18),
            label: const Text('Coniugazione'),
            onPressed: () => onConjugate(entry.lemma),
          ),
        ],
        if (entry.examples.isNotEmpty) ...[
          const Divider(height: 28),
          Text(
            'ESEMPI',
            style: t.textTheme.labelSmall?.copyWith(letterSpacing: 1.2),
          ),
          const SizedBox(height: 6),
          for (final ex in entry.examples)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ex.it,
                          style: TextStyle(
                            fontFamily: readingFont,
                            fontSize: 17,
                            height: 1.4,
                          ),
                        ),
                        if (ex.fr.isNotEmpty)
                          Text(
                            ex.fr,
                            style: t.textTheme.bodyMedium?.copyWith(
                              fontStyle: FontStyle.italic,
                              color: muted,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Écouter l\'exemple',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.play_arrow_rounded),
                    onPressed: () => WordSpeaker.say(ex.it),
                  ),
                ],
              ),
            ),
        ],
        if (entry.synonyms.isNotEmpty) ...[
          const Divider(height: 24),
          Text(
            'SINONIMI',
            style: t.textTheme.labelSmall?.copyWith(letterSpacing: 1.2),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in entry.synonyms)
                ActionChip(
                  label: Text(s, style: TextStyle(fontFamily: readingFont)),
                  onPressed: () => onSynonym(s),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _ProperNounBody extends StatelessWidget {
  final ProperNoun p;
  const _ProperNounBody(this.p);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                p.name,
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
              onPressed: () => WordSpeaker.say(p.name),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _Tag('nome proprio · ${p.category}', color: Palette.olive),
        const SizedBox(height: 10),
        Text(p.fr, style: t.textTheme.titleMedium),
        if (p.descriptionFr != null) ...[
          const SizedBox(height: 8),
          Text(p.descriptionFr!, style: t.textTheme.bodyMedium),
        ],
        if (p.descriptionIt != null) ...[
          const SizedBox(height: 6),
          Text(
            p.descriptionIt!,
            style: TextStyle(
              fontFamily: readingFont,
              fontStyle: FontStyle.italic,
              color: t.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _Missing extends StatelessWidget {
  final String form;
  const _Missing(this.form);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.menu_book_outlined,
            size: 40,
            color: t.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text(
            '« ${DictionaryRepo.clean(form)} » n\'est pas dans le dictionnaire.',
            textAlign: TextAlign.center,
            style: t.textTheme.bodyLarge,
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  const _Tag(this.text, {required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: Theme.of(context).brightness == Brightness.dark
              ? Color.lerp(color, Colors.white, 0.4)
              : color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
