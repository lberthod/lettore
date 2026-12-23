import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../learn/learn_store.dart';
import '../premium/premium.dart';
import 'paywall_screen.dart';
import '../learn/vocab.dart';
import '../store.dart';
import '../ui/art.dart';
import '../ui/theme.dart';
import 'dictionary_screen.dart';
import 'flashcard_session_screen.dart';
import 'words_screen.dart';

/// Accueil Impara : ripasso del giorno, statistiques, decks.
///
/// Nécessite un `LearnStore` chargé (Provider) ; utilise l'`AppStore` s'il est
/// fourni pour importer les mots sauvés et choisir le deck de départ.
class LearnScreen extends StatefulWidget {
  const LearnScreen({super.key});

  @override
  State<LearnScreen> createState() => _LearnScreenState();
}

class _LearnScreenState extends State<LearnScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  void _sync() {
    if (!mounted) return;
    final learn = context.read<LearnStore>();
    AppStore? app;
    try {
      app = context.read<AppStore>();
    } catch (_) {
      app = null;
    }
    if (app != null) learn.syncFromAppStore(app);
    // en gratuit, le ripasso part du seul deck de niveau offert (A1)
    final premium = context.read<Access>().premium;
    learn.ensureDefaultDeck(premium ? (app?.level ?? 'A1') : 'A1');
  }

  Future<void> _open(Deck? deck) async {
    final learn = context.read<LearnStore>();
    if (deck != null && !context.read<Access>().canUseDeck(deck.id)) {
      showPaywall(context, PaywallReason.learn);
      return;
    }
    if (deck != null && deck.kind != DeckKind.mine) {
      learn.setActive(deck.id, true);
    }
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => FlashcardSessionScreen(deck: deck)),
    );
  }

  Future<void> _pickNewPerDay(LearnStore learn) async {
    final v = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Nouvelles cartes par jour',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
            for (final n in const [5, 10, 15, 20, 30])
              ListTile(
                title: Text('$n par jour'),
                subtitle: Text(switch (n) {
                  5 => 'Tranquille, ~5 min',
                  10 => 'Régulier, ~10 min',
                  15 => 'Recommandé, ~15 min',
                  20 => 'Soutenu, ~20 min',
                  _ => 'Intensif, ~30 min',
                }),
                trailing: learn.newPerDay == n ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(ctx, n),
              ),
          ],
        ),
      ),
    );
    if (v != null) learn.setNewPerDay(v);
  }

  @override
  Widget build(BuildContext context) {
    final learn = context.watch<LearnStore>();
    final t = Theme.of(context);

    if (!learn.hasDecks && learn.mineDeck == null) {
      return Scaffold(
        appBar: AppBar(
          title: const Text('Impara'),
          actions: [
            IconButton(
              tooltip: 'Le mie parole',
              icon: const Icon(Icons.star_outline),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) =>
                      Scaffold(appBar: AppBar(), body: const WordsScreen()),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Dizionario',
              icon: const Icon(Icons.menu_book_outlined),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const DictionaryScreen()),
              ),
            ),
          ],
        ),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(40),
            child: Text(
              'Les decks de vocabulaire ne sont pas disponibles dans cette version.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final (due, fresh) = learn.counts();
    final levelDecks = [
      for (final d in learn.library.decks)
        if (d.kind == DeckKind.level && d.id != LearnStore.firstDeckId) d,
    ];
    final themeDecks = [
      for (final d in learn.library.decks)
        if (d.kind == DeckKind.theme) d,
    ];
    final mine = learn.mineDeck;
    final first = learn.library.deck(LearnStore.firstDeckId);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Impara'),
        actions: [
          IconButton(
            tooltip: 'Le mie parole',
            icon: const Icon(Icons.star_outline),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    Scaffold(appBar: AppBar(), body: const WordsScreen()),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Dizionario',
            icon: const Icon(Icons.menu_book_outlined),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const DictionaryScreen())),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: _DailyCard(
              due: due,
              fresh: fresh,
              newPerDay: learn.newPerDay,
              onStart: due + fresh == 0 ? null : () => _open(null),
              onSettings: () => _pickNewPerDay(learn),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Row(
              children: [
                _Stat(
                  icon: Icons.local_fire_department_outlined,
                  value: '${learn.streak}',
                  label: learn.streak > 1 ? 'jours de suite' : 'jour de suite',
                ),
                _Stat(
                  icon: Icons.school_outlined,
                  value: '${learn.learnedCount}',
                  label: 'mots étudiés',
                ),
                _Stat(
                  icon: Icons.verified_outlined,
                  value: '${learn.masteredCount}',
                  label: 'maîtrisés',
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: _Forecast(values: learn.forecast(7), now: learn.clock()),
          ),
          if (mine != null) ...[
            const _Section('Le mie parole'),
            _DeckTile(deck: mine, onTap: () => _open(mine)),
          ],
          if (first != null) ...[
            const _Section('Pour commencer'),
            _DeckTile(deck: first, onTap: () => _open(first)),
          ],
          const _Section('Essenziali'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'Les mots les plus fréquents des textes de chaque niveau. '
              'Les decks marqués d\'un signet alimentent le ripasso del giorno.',
              style: t.textTheme.bodySmall?.copyWith(
                color: t.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          for (final d in levelDecks) _DeckTile(deck: d, onTap: () => _open(d)),
          const _Section('Temi'),
          for (final d in themeDecks) _DeckTile(deck: d, onTap: () => _open(d)),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title;
  const _Section(this.title);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 24, 20, 8),
    child: Text(
      title,
      style: TextStyle(
        fontFamily: readingFont,
        fontSize: 20,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _DailyCard extends StatelessWidget {
  final int due;
  final int fresh;
  final int newPerDay;
  final VoidCallback? onStart;
  final VoidCallback onSettings;
  const _DailyCard({
    required this.due,
    required this.fresh,
    required this.newPerDay,
    required this.onStart,
    required this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final minutes = ((due * 8 + fresh * 20) / 60).ceil();
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 10, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Ripasso del giorno',
                    style: TextStyle(
                      fontFamily: readingFont,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Nouvelles cartes par jour',
                  icon: const Icon(Icons.tune),
                  onPressed: onSettings,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 24,
              runSpacing: 4,
              children: [
                _Count(
                  value: due,
                  label: 'à revoir',
                  color: t.colorScheme.primary,
                ),
                _Count(
                  value: fresh,
                  label: 'nouvelles',
                  color: t.colorScheme.secondary,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(50),
                ),
                icon: Icon(onStart == null ? Icons.check : Icons.play_arrow),
                label: Text(
                  onStart == null
                      ? 'Tout est à jour pour aujourd\'hui'
                      : 'Commencer · ~$minutes min',
                ),
                onPressed: onStart,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '$newPerDay nouvelles cartes par jour au maximum',
              style: t.textTheme.labelSmall?.copyWith(
                color: t.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  final int value;
  final String label;
  final Color color;
  const _Count({required this.value, required this.label, required this.color});

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Text(
        '$value',
        style: TextStyle(
          fontSize: 30,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
      const SizedBox(width: 6),
      Text(label, style: Theme.of(context).textTheme.labelLarge),
    ],
  );
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;
  const _Stat({required this.icon, required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Expanded(
      child: Column(
        children: [
          Icon(icon, size: 20, color: t.colorScheme.primary),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: t.textTheme.labelSmall,
          ),
        ],
      ),
    );
  }
}

/// Prévision des révisions sur 7 jours, en barres.
class _Forecast extends StatelessWidget {
  final List<int> values;
  final DateTime now;
  const _Forecast({required this.values, required this.now});

  static const _days = ['lun.', 'mar.', 'mer.', 'jeu.', 'ven.', 'sam.', 'dim.'];

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final max = values.fold<int>(1, (m, v) => v > m ? v : m);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Prochains 7 jours', style: t.textTheme.titleSmall),
            const SizedBox(height: 10),
            SizedBox(
              // les libellés grandissent avec la taille de texte du téléphone
              height: 60 + MediaQuery.textScalerOf(context).scale(34),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < values.length; i++)
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text('${values[i]}', style: t.textTheme.labelSmall),
                          const SizedBox(height: 2),
                          Container(
                            height: 4 + 48 * values[i] / max,
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            decoration: BoxDecoration(
                              color: i == 0
                                  ? t.colorScheme.primary
                                  : t.colorScheme.primary.withValues(
                                      alpha: 0.35,
                                    ),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            i == 0
                                ? 'auj.'
                                : _days[DateTime(
                                        now.year,
                                        now.month,
                                        now.day + i,
                                      ).weekday -
                                      1],
                            style: t.textTheme.labelSmall?.copyWith(
                              color: t.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeckTile extends StatelessWidget {
  final Deck deck;
  final VoidCallback onTap;
  const _DeckTile({required this.deck, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final learn = context.watch<LearnStore>();
    final t = Theme.of(context);
    final p = learn.progress(deck);
    final active = deck.kind == DeckKind.mine || learn.isActive(deck.id);
    final color = deck.level != null
        ? Palette.levelColors[deck.level] ?? t.colorScheme.primary
        : t.colorScheme.secondary;
    final locked = !context.watch<Access>().canUseDeck(deck.id);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      child: Pressable(
        child: Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
              child: Row(
                children: [
                  if (deck.kind == DeckKind.theme)
                    Art(
                      ArtPath.theme(deck.id.replaceFirst('tema_', '')),
                      width: 64,
                      height: 64,
                      radius: 12,
                      fallback: Center(
                        child: Text(
                          deck.icon,
                          style: const TextStyle(fontSize: 26),
                        ),
                      ),
                    )
                  else
                    SizedBox(
                      width: 40,
                      child: deck.level != null
                          ? LevelBadge(deck.level!)
                          : Text(
                              deck.icon,
                              style: const TextStyle(fontSize: 26),
                            ),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          deck.title,
                          style: TextStyle(
                            fontFamily: readingFont,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (deck.subtitle.isNotEmpty)
                          Text(
                            deck.subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.textTheme.bodySmall?.copyWith(
                              color: t.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: Stack(
                            children: [
                              LinearProgressIndicator(
                                value: p.ratio,
                                minHeight: 5,
                                color: color.withValues(alpha: 0.45),
                                backgroundColor: t.colorScheme.outlineVariant
                                    .withValues(alpha: 0.4),
                              ),
                              LinearProgressIndicator(
                                value: p.total == 0 ? 0 : p.mastered / p.total,
                                minHeight: 5,
                                color: color,
                                backgroundColor: Colors.transparent,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          [
                            '${p.seen}/${p.total} vus',
                            if (p.mastered > 0) '${p.mastered} maîtrisés',
                            if (p.due > 0) '${p.due} à revoir',
                          ].join(' · '),
                          style: t.textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                  if (deck.kind == DeckKind.mine)
                    const SizedBox(width: 12)
                  else
                    IconButton(
                      tooltip: locked && !active
                          ? 'Version complète'
                          : active
                          ? 'Retirer du ripasso del giorno'
                          : 'Ajouter au ripasso del giorno',
                      icon: Icon(
                        locked
                            ? Icons.lock_outline
                            : active
                            ? Icons.bookmark
                            : Icons.bookmark_border,
                        color: active ? t.colorScheme.primary : null,
                      ),
                      onPressed: () {
                        if (!active &&
                            !context.read<Access>().canUseDeck(deck.id)) {
                          showPaywall(context, PaywallReason.learn);
                          return;
                        }
                        learn.setActive(deck.id, !active);
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
